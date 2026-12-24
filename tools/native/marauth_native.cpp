// gmsv_marauth: optional server-side accelerator for the Marauth framework's Lua loader.
//
// The framework runs without it. When it is installed in garrysmod/lua/bin as gmsv_marauth_<platform>.dll
// (win32, win64, linux, linux64) the boot sequence requires it and uses what it offers:
//
//   marauth.native.ScanTree(root, out)
//       Walks garrysmod/gamemodes/<root> natively and writes every .lua file it finds into `out`, keyed by its
//       LUA-relative path and valued with its last-write time in microseconds since the Unix epoch. Returns the
//       number of files. One call replaces thousands of file.Time lookups.
//
//   marauth.native.PrioritizeGamemodeLua()
//       Moves garrysmod/gamemodes/ to the front of the server's Lua search path ("lsv"). Every include,
//       AddCSLuaFile and LUA-path file call otherwise probes each mounted addon's lua/ folder first, which costs
//       the better part of a millisecond per call on a server with a dozen folder addons. Returns true when the
//       folder is first afterwards, plus a status string. Refuses, and changes nothing, whenever the filesystem
//       cannot be found or its vtable cannot be proven to be laid out the way this module expects.
//
//   marauth.native.GetSearchPath(pathID)
//       The filesystem's search path list for `pathID` ("lsv", "MOD", ...) as an array, for diagnostics.
//
//   marauth.native.GetFileSystemStatus()
//       Why PrioritizeGamemodeLua would refuse (or "ok"), plus the leading bytes of the vtable slots the layout
//       check inspects, so the signatures below can be refreshed after a Garry's Mod update.
//
//   marauth.native.GetVersion()
//       This module's version number.
//
// The filesystem is reached through a hand-written interface rather than the Source SDK header. Garry's Mod
// builds IFileSystem on the Source 2013 IAppSystem (five methods), while the sourcesdk-minimal headers describe
// the later nine-method one, so every IFileSystem method the header declares is four vtable slots off on these
// binaries. Before anything is called, the layout is proven: on Linux by matching the vtable entries against the
// exported method symbols, on Windows (where nothing is exported) by matching the machine code of two tiny,
// distinctive methods at the slots they must occupy.

#include <GarrysMod/Lua/Interface.h>

#include <cstdint>
#include <cstdio>
#include <cstring>
#include <string>
#include <vector>

#if defined( _WIN32 )
    #define WIN32_LEAN_AND_MEAN
    #include <windows.h>
#else
    #include <dirent.h>
    #include <dlfcn.h>
    #include <link.h>
    #include <limits.h>
    #include <stdlib.h>
    #include <strings.h>
    #include <sys/stat.h>
#endif

namespace
{
    constexpr int MODULE_VERSION = 1;
    constexpr int MAX_SCAN_DEPTH = 24;
    constexpr int SEARCH_PATH_BUFFER = 1 << 16;

    /// Version string the filesystem registers under, where it registers at all.
    constexpr char FILESYSTEM_INTERFACE_VERSION[] = "VFileSystem022";

    /// SearchPathAdd_t values.
    constexpr int PATH_ADD_TO_HEAD = 0;
    constexpr int PATH_ADD_TO_TAIL = 1;

    /// IAppSystem as Source 2013 declares it.
    class IAppSystemCompat
    {
    public:
        virtual bool Connect( void *factory ) = 0;
        virtual void Disconnect( ) = 0;
        virtual void *QueryInterface( const char *name ) = 0;
        virtual int Init( ) = 0;
        virtual void Shutdown( ) = 0;
    };

    /// The leading IFileSystem methods, in declaration order, on top of the Source 2013 IAppSystem. Only the search path methods are ever called; the rest exist to keep the slots where the engine has them.
    class IFileSystemCompat : public IAppSystemCompat
    {
    public:
        virtual bool IsSteam( ) const = 0;
        virtual int MountSteamContent( int extraAppID ) = 0;
        virtual void AddSearchPath( const char *path, const char *pathID, int addType ) = 0;
        virtual bool RemoveSearchPath( const char *path, const char *pathID ) = 0;
        virtual void RemoveAllSearchPaths( ) = 0;
        virtual void RemoveSearchPaths( const char *pathID ) = 0;
        virtual void MarkPathIDByRequestOnly( const char *pathID, bool bRequestOnly ) = 0;
        virtual const char *RelativePathToFullPath( const char *fileName, const char *pathID, char *dest, int maxLength, int filter, int *pathType ) = 0;
        virtual int GetSearchPath( const char *pathID, bool bGetPackFiles, char *dest, int maxLength ) = 0;
    };

    /// Vtable slots of the methods the layout check looks at, counted from the start of the vtable.
    constexpr size_t SLOT_ADD_SEARCH_PATH = 7;
    constexpr size_t SLOT_REMOVE_SEARCH_PATH = 8;
    constexpr size_t SLOT_GET_SEARCH_PATH = 13;
    constexpr size_t SLOT_UNLOAD_MODULE = 26;
    constexpr size_t SLOT_FIND_IS_DIRECTORY = 29;

    void **GetVtable( void *object )
    {
        return *reinterpret_cast<void ***>( object );
    }

    std::string DescribeSlot( void *object, size_t slot )
    {
        const auto *code = reinterpret_cast<const uint8_t *>( GetVtable( object )[slot] );

        std::string text = std::to_string( slot ) + ":";
        char byte[4];
        for ( int i = 0; i < 12; ++i )
        {
            snprintf( byte, sizeof( byte ), " %02X", code[i] );
            text += byte;
        }

        return text;
    }

    bool EndsWithInsensitive( const std::string &text, const char *suffix )
    {
        size_t length = strlen( suffix );
        if ( text.size( ) < length )
            return false;

        for ( size_t i = 0; i < length; ++i )
        {
            char a = text[text.size( ) - length + i];
            char b = suffix[i];

            if ( a >= 'A' && a <= 'Z' )
                a = static_cast<char>( a - 'A' + 'a' );

            if ( a != b )
                return false;
        }

        return true;
    }

#if defined( _WIN32 )

    constexpr int64_t FILETIME_UNIX_EPOCH = 116444736000000000LL;

    /// RTTI name of the filesystem implementation. A dedicated server links it into dedicated.dll without exposing it through CreateInterface, so it is located through its run-time type information instead.
    constexpr char FILESYSTEM_TYPE_NAME[] = ".?AVCFileSystem_Stdio@@";

    /// Machine code the Windows layout check expects. UnloadModule forwards its argument to Sys_UnloadModule and FindIsDirectory tests FILE_ATTRIBUTE_DIRECTORY on the find data it is handed; both are distinctive enough that a slot table shifted by even one entry cannot match. Refresh with GetFileSystemStatus() if an engine update recompiles them.
#if defined( _WIN64 )
    constexpr uint8_t UNLOAD_MODULE_CODE[] = { 0x48, 0x8B, 0xCA, 0xE9 };
    constexpr uint8_t FIND_IS_DIRECTORY_CODE[] = { 0x8B, 0x02, 0xC1, 0xE8, 0x04, 0x24, 0x01, 0xC3 };
#else
    constexpr uint8_t UNLOAD_MODULE_CODE[] = { 0x55, 0x8B, 0xEC, 0xFF, 0x75, 0x08, 0xE8 };
    constexpr uint8_t FIND_IS_DIRECTORY_CODE[] = { 0x55, 0x8B, 0xEC, 0x8B, 0x45, 0x08, 0x8B, 0x00, 0xC1, 0xE8, 0x04, 0x24 };
#endif

    using CreateInterfaceFn = void *( * )( const char *, int * );

    struct Section
    {
        uint8_t *start = nullptr;
        size_t size = 0;
    };

    struct ModuleImage
    {
        uint8_t *base = nullptr;
        std::vector<Section> readOnly;
        std::vector<Section> writable;
    };

    bool LoadModuleImage( HMODULE module, ModuleImage &image )
    {
        auto *base = reinterpret_cast<uint8_t *>( module );
        auto *dos = reinterpret_cast<IMAGE_DOS_HEADER *>( base );
        if ( dos->e_magic != IMAGE_DOS_SIGNATURE )
            return false;

        auto *nt = reinterpret_cast<IMAGE_NT_HEADERS *>( base + dos->e_lfanew );
        if ( nt->Signature != IMAGE_NT_SIGNATURE )
            return false;

        image.base = base;

        IMAGE_SECTION_HEADER *section = IMAGE_FIRST_SECTION( nt );
        for ( WORD i = 0; i < nt->FileHeader.NumberOfSections; ++i, ++section )
        {
            Section entry;
            entry.start = base + section->VirtualAddress;
            entry.size = section->Misc.VirtualSize;

            DWORD flags = section->Characteristics;
            if ( ( flags & IMAGE_SCN_MEM_EXECUTE ) != 0 )
                continue;

            if ( ( flags & IMAGE_SCN_MEM_WRITE ) != 0 )
                image.writable.push_back( entry );
            else
                image.readOnly.push_back( entry );
        }

        return true;
    }

    uint8_t *FindBytes( const std::vector<Section> &sections, const void *needle, size_t length )
    {
        for ( const Section &section : sections )
        {
            if ( section.size < length )
                continue;

            uint8_t *end = section.start + section.size - length;
            for ( uint8_t *cursor = section.start; cursor <= end; ++cursor )
            {
                if ( memcmp( cursor, needle, length ) == 0 )
                    return cursor;
            }
        }

        return nullptr;
    }

    std::vector<uint8_t *> FindPointers( const std::vector<Section> &sections, uintptr_t value )
    {
        std::vector<uint8_t *> hits;

        for ( const Section &section : sections )
        {
            if ( section.size < sizeof( uintptr_t ) )
                continue;

            uint8_t *end = section.start + section.size - sizeof( uintptr_t );
            for ( uint8_t *cursor = section.start; cursor <= end; cursor += sizeof( uintptr_t ) )
            {
                if ( *reinterpret_cast<uintptr_t *>( cursor ) == value )
                    hits.push_back( cursor );
            }
        }

        return hits;
    }

    /// True when `cursor` is the complete object locator for the primary vtable of the type described at `typeDescriptor`. The 64-bit locator holds image-relative offsets and points back at itself; the 32-bit one holds plain pointers.
    bool IsPrimaryLocator( [[maybe_unused]] const ModuleImage &image, const uint8_t *cursor, const uint8_t *typeDescriptor )
    {
        const auto *fields = reinterpret_cast<const uint32_t *>( cursor );

#if defined( _WIN64 )
        return fields[0] == 1 && fields[1] == 0 && fields[3] == static_cast<uint32_t>( typeDescriptor - image.base ) && fields[5] == static_cast<uint32_t>( cursor - image.base );
#else
        return fields[0] == 0 && fields[1] == 0 && fields[3] == static_cast<uint32_t>( reinterpret_cast<uintptr_t>( typeDescriptor ) );
#endif
    }

    /// Finds the one static instance of the class whose RTTI name is `typeName`: type descriptor, then its complete object locator at offset zero, then the vtable that locator sits in front of, then the object whose first word is that vtable.
    void *FindStaticInstance( HMODULE module, const char *typeName )
    {
        ModuleImage image;
        if ( !LoadModuleImage( module, image ) )
            return nullptr;

        uint8_t *name = FindBytes( image.writable, typeName, strlen( typeName ) + 1 );
        if ( name == nullptr )
            return nullptr;

        uint8_t *typeDescriptor = name - 2 * sizeof( void * );

        uint8_t *locator = nullptr;
        for ( const Section &section : image.readOnly )
        {
            if ( section.size < 24 )
                continue;

            uint8_t *end = section.start + section.size - 24;
            for ( uint8_t *cursor = section.start; cursor <= end && locator == nullptr; cursor += 4 )
            {
                if ( IsPrimaryLocator( image, cursor, typeDescriptor ) )
                    locator = cursor;
            }
        }

        if ( locator == nullptr )
            return nullptr;

        std::vector<uint8_t *> locatorRefs = FindPointers( image.readOnly, reinterpret_cast<uintptr_t>( locator ) );
        if ( locatorRefs.size( ) != 1 )
            return nullptr;

        uint8_t *vtable = locatorRefs.front( ) + sizeof( void * );

        std::vector<uint8_t *> instances = FindPointers( image.writable, reinterpret_cast<uintptr_t>( vtable ) );
        if ( instances.size( ) != 1 )
            return nullptr;

        return instances.front( );
    }

    bool SlotStartsWith( void *object, size_t slot, const uint8_t *code, size_t length )
    {
        return memcmp( GetVtable( object )[slot], code, length ) == 0;
    }

    bool HasExpectedLayout( void *object )
    {
        return SlotStartsWith( object, SLOT_UNLOAD_MODULE, UNLOAD_MODULE_CODE, sizeof( UNLOAD_MODULE_CODE ) )
            && SlotStartsWith( object, SLOT_FIND_IS_DIRECTORY, FIND_IS_DIRECTORY_CODE, sizeof( FIND_IS_DIRECTORY_CODE ) );
    }

    void *FindFileSystemObject( )
    {
        if ( HMODULE stdio = GetModuleHandleA( "filesystem_stdio.dll" ) )
        {
            auto factory = reinterpret_cast<CreateInterfaceFn>( GetProcAddress( stdio, "CreateInterface" ) );
            if ( factory != nullptr )
            {
                if ( void *object = factory( FILESYSTEM_INTERFACE_VERSION, nullptr ) )
                    return object;
            }
        }

        if ( HMODULE dedicated = GetModuleHandleA( "dedicated.dll" ) )
            return FindStaticInstance( dedicated, FILESYSTEM_TYPE_NAME );

        return nullptr;
    }

    std::string GetOwnModulePath( )
    {
        HMODULE self = nullptr;
        GetModuleHandleExW( GET_MODULE_HANDLE_EX_FLAG_FROM_ADDRESS | GET_MODULE_HANDLE_EX_FLAG_UNCHANGED_REFCOUNT, reinterpret_cast<LPCWSTR>( &GetOwnModulePath ), &self );
        if ( self == nullptr )
            return std::string( );

        wchar_t path[MAX_PATH * 4] = { 0 };
        DWORD length = GetModuleFileNameW( self, path, static_cast<DWORD>( sizeof( path ) / sizeof( path[0] ) ) );
        if ( length == 0 )
            return std::string( );

        int size = WideCharToMultiByte( CP_UTF8, 0, path, static_cast<int>( length ), nullptr, 0, nullptr, nullptr );
        std::string narrow( static_cast<size_t>( size ), '\0' );
        WideCharToMultiByte( CP_UTF8, 0, path, static_cast<int>( length ), narrow.data( ), size, nullptr, nullptr );

        return narrow;
    }

    std::wstring Widen( const std::string &text )
    {
        if ( text.empty( ) )
            return std::wstring( );

        int length = MultiByteToWideChar( CP_UTF8, 0, text.data( ), static_cast<int>( text.size( ) ), nullptr, 0 );
        std::wstring wide( static_cast<size_t>( length ), L'\0' );
        MultiByteToWideChar( CP_UTF8, 0, text.data( ), static_cast<int>( text.size( ) ), wide.data( ), length );

        return wide;
    }

    std::string Narrow( const wchar_t *text )
    {
        int length = WideCharToMultiByte( CP_UTF8, 0, text, -1, nullptr, 0, nullptr, nullptr );
        if ( length <= 1 )
            return std::string( );

        std::string narrow( static_cast<size_t>( length - 1 ), '\0' );
        WideCharToMultiByte( CP_UTF8, 0, text, -1, narrow.data( ), length, nullptr, nullptr );

        return narrow;
    }

    /// The filesystem reports paths in the system code page; this converts one of ours to match before comparing.
    std::string ToSearchPathEncoding( const std::string &utf8 )
    {
        std::wstring wide = Widen( utf8 );
        int length = WideCharToMultiByte( CP_ACP, 0, wide.c_str( ), -1, nullptr, 0, nullptr, nullptr );
        if ( length <= 1 )
            return utf8;

        std::string narrow( static_cast<size_t>( length - 1 ), '\0' );
        WideCharToMultiByte( CP_ACP, 0, wide.c_str( ), -1, narrow.data( ), length, nullptr, nullptr );

        return narrow;
    }

    double ToUnixMicroseconds( const FILETIME &time )
    {
        ULARGE_INTEGER value;
        value.LowPart = time.dwLowDateTime;
        value.HighPart = time.dwHighDateTime;

        int64_t ticks = static_cast<int64_t>( value.QuadPart ) - FILETIME_UNIX_EPOCH;
        return static_cast<double>( ticks / 10 );
    }

    void ScanDirectory( GarrysMod::Lua::ILua *LUA, int outIndex, const std::wstring &absolute, const std::string &relative, int depth, int &count )
    {
        if ( depth > MAX_SCAN_DEPTH )
            return;

        WIN32_FIND_DATAW data;
        HANDLE handle = FindFirstFileExW( ( absolute + L"\\*" ).c_str( ), FindExInfoBasic, &data, FindExSearchNameMatch, nullptr, FIND_FIRST_EX_LARGE_FETCH );
        if ( handle == INVALID_HANDLE_VALUE )
            return;

        do
        {
            const wchar_t *name = data.cFileName;
            if ( wcscmp( name, L"." ) == 0 || wcscmp( name, L".." ) == 0 )
                continue;

            std::string childRelative = relative + "/" + Narrow( name );

            if ( ( data.dwFileAttributes & FILE_ATTRIBUTE_DIRECTORY ) != 0 )
            {
                ScanDirectory( LUA, outIndex, absolute + L"\\" + name, childRelative, depth + 1, count );
                continue;
            }

            if ( !EndsWithInsensitive( childRelative, ".lua" ) )
                continue;

            LUA->PushString( childRelative.c_str( ) );
            LUA->PushNumber( ToUnixMicroseconds( data.ftLastWriteTime ) );
            LUA->SetTable( outIndex );

            ++count;
        }
        while ( FindNextFileW( handle, &data ) );

        FindClose( handle );
    }

    void ScanRoot( GarrysMod::Lua::ILua *LUA, int outIndex, const std::string &absolute, const std::string &root, int &count )
    {
        std::wstring wide = Widen( absolute );
        for ( wchar_t &character : wide )
        {
            if ( character == L'/' )
                character = L'\\';
        }

        ScanDirectory( LUA, outIndex, wide, root, 0, count );
    }

#else

    /// Mangled names of the methods that must sit in the search path slots. The Linux binaries export their symbols, so the layout can be proven exactly instead of inferred.
    constexpr const char *ADD_SEARCH_PATH_SYMBOL = "_ZN15CBaseFileSystem13AddSearchPathEPKcS1_15SearchPathAdd_t";
    constexpr const char *REMOVE_SEARCH_PATH_SYMBOL = "_ZN15CBaseFileSystem16RemoveSearchPathEPKcS1_";
    constexpr const char *GET_SEARCH_PATH_SYMBOL = "_ZN15CBaseFileSystem13GetSearchPathEPKcbPci";

    using CreateInterfaceFn = void *( * )( const char *, int * );

    /// Base names of the shared objects that may own the filesystem, in the order they are tried.
    constexpr const char *FILESYSTEM_OBJECTS[] = { "filesystem_stdio.so", "filesystem_stdio_srv.so", "dedicated_srv.so", "dedicated.so", "server_srv.so", "server.so", "engine_srv.so", "engine.so" };

    struct LoadedObjects
    {
        std::vector<std::string> paths;
    };

    int CollectLoadedObject( struct dl_phdr_info *info, size_t, void *data )
    {
        if ( info->dlpi_name != nullptr && info->dlpi_name[0] != '\0' )
            static_cast<LoadedObjects *>( data )->paths.emplace_back( info->dlpi_name );

        return 0;
    }

    void *OpenLoadedObject( const char *baseName )
    {
        LoadedObjects objects;
        dl_iterate_phdr( CollectLoadedObject, &objects );

        for ( const std::string &path : objects.paths )
        {
            size_t slash = path.find_last_of( '/' );
            std::string leaf = slash == std::string::npos ? path : path.substr( slash + 1 );

            if ( leaf == baseName )
                return dlopen( path.c_str( ), RTLD_NOW | RTLD_NOLOAD );
        }

        return nullptr;
    }

    bool SlotIsSymbol( void *object, size_t slot, const char *symbol )
    {
        Dl_info info;
        void *target = GetVtable( object )[slot];

        if ( dladdr( target, &info ) == 0 || info.dli_sname == nullptr )
            return false;

        return info.dli_saddr == target && strcmp( info.dli_sname, symbol ) == 0;
    }

    bool HasExpectedLayout( void *object )
    {
        return SlotIsSymbol( object, SLOT_ADD_SEARCH_PATH, ADD_SEARCH_PATH_SYMBOL )
            && SlotIsSymbol( object, SLOT_REMOVE_SEARCH_PATH, REMOVE_SEARCH_PATH_SYMBOL )
            && SlotIsSymbol( object, SLOT_GET_SEARCH_PATH, GET_SEARCH_PATH_SYMBOL );
    }

    void *FindFileSystemObject( )
    {
        for ( const char *baseName : FILESYSTEM_OBJECTS )
        {
            void *handle = OpenLoadedObject( baseName );
            if ( handle == nullptr )
                continue;

            if ( auto factory = reinterpret_cast<CreateInterfaceFn>( dlsym( handle, "CreateInterface" ) ) )
            {
                if ( void *object = factory( FILESYSTEM_INTERFACE_VERSION, nullptr ) )
                    return object;
            }

            if ( auto global = reinterpret_cast<void **>( dlsym( handle, "g_pFullFileSystem" ) ) )
            {
                if ( *global != nullptr )
                    return *global;
            }
        }

        return nullptr;
    }

    std::string GetOwnModulePath( )
    {
        Dl_info info;
        if ( dladdr( reinterpret_cast<void *>( &GetOwnModulePath ), &info ) == 0 || info.dli_fname == nullptr )
            return std::string( );

        char resolved[PATH_MAX];
        if ( realpath( info.dli_fname, resolved ) == nullptr )
            return std::string( info.dli_fname );

        return std::string( resolved );
    }

    std::string ToSearchPathEncoding( const std::string &utf8 )
    {
        return utf8;
    }

    void ScanDirectory( GarrysMod::Lua::ILua *LUA, int outIndex, const std::string &absolute, const std::string &relative, int depth, int &count )
    {
        if ( depth > MAX_SCAN_DEPTH )
            return;

        DIR *directory = opendir( absolute.c_str( ) );
        if ( directory == nullptr )
            return;

        while ( struct dirent *entry = readdir( directory ) )
        {
            const char *name = entry->d_name;
            if ( strcmp( name, "." ) == 0 || strcmp( name, ".." ) == 0 )
                continue;

            std::string childAbsolute = absolute + "/" + name;
            std::string childRelative = relative + "/" + name;

            struct stat status;
            if ( stat( childAbsolute.c_str( ), &status ) != 0 )
                continue;

            if ( S_ISDIR( status.st_mode ) )
            {
                ScanDirectory( LUA, outIndex, childAbsolute, childRelative, depth + 1, count );
                continue;
            }

            if ( !S_ISREG( status.st_mode ) || !EndsWithInsensitive( childRelative, ".lua" ) )
                continue;

            double microseconds = static_cast<double>( status.st_mtim.tv_sec ) * 1000000.0 + static_cast<double>( status.st_mtim.tv_nsec / 1000 );

            LUA->PushString( childRelative.c_str( ) );
            LUA->PushNumber( microseconds );
            LUA->SetTable( outIndex );

            ++count;
        }

        closedir( directory );
    }

    void ScanRoot( GarrysMod::Lua::ILua *LUA, int outIndex, const std::string &absolute, const std::string &root, int &count )
    {
        ScanDirectory( LUA, outIndex, absolute, root, 0, count );
    }

#endif

    /// The game folder (garrysmod/) with a trailing separator, worked out from where this module was loaded from: <game>/lua/bin/gmsv_marauth_<platform>.dll.
    const std::string &GetGameDirectory( )
    {
        static std::string directory;
        static bool bResolved = false;

        if ( bResolved )
            return directory;

        bResolved = true;

        std::string path = GetOwnModulePath( );
        for ( char &character : path )
        {
            if ( character == '\\' )
                character = '/';
        }

        static const char *expected[] = { "bin", "lua" };

        size_t end = path.find_last_of( '/' );
        for ( const char *component : expected )
        {
            if ( end == std::string::npos || end == 0 )
                return directory;

            size_t start = path.find_last_of( '/', end - 1 );
            if ( start == std::string::npos )
                return directory;

            std::string leaf = path.substr( start + 1, end - start - 1 );
            if ( leaf.size( ) != strlen( component ) || !EndsWithInsensitive( leaf, component ) )
                return directory;

            end = start;
        }

        directory = path.substr( 0, end + 1 );
        return directory;
    }

    /// The filesystem object once its layout has been proven, or nullptr with `failure` saying why. Resolved once.
    IFileSystemCompat *GetFileSystem( std::string &failure, void **rawObject = nullptr )
    {
        static IFileSystemCompat *fileSystem = nullptr;
        static void *candidate = nullptr;
        static bool bResolved = false;
        static std::string resolveFailure;

        if ( !bResolved )
        {
            bResolved = true;
            candidate = FindFileSystemObject( );

            if ( candidate == nullptr )
                resolveFailure = "filesystem not found";
            else if ( !HasExpectedLayout( candidate ) )
                resolveFailure = "filesystem vtable does not match the expected layout; left untouched";
            else
                fileSystem = static_cast<IFileSystemCompat *>( candidate );
        }

        if ( rawObject != nullptr )
            *rawObject = candidate;

        failure = resolveFailure;
        return fileSystem;
    }

    std::vector<std::string> GetSearchPaths( IFileSystemCompat *fileSystem, const char *pathID )
    {
        std::vector<std::string> paths;
        std::vector<char> buffer( SEARCH_PATH_BUFFER, '\0' );

        int length = fileSystem->GetSearchPath( pathID, false, buffer.data( ), SEARCH_PATH_BUFFER );
        if ( length <= 0 || buffer[0] == '\0' )
            return paths;

        buffer[SEARCH_PATH_BUFFER - 1] = '\0';

        std::string current;
        for ( const char *cursor = buffer.data( ); *cursor != '\0'; ++cursor )
        {
            if ( *cursor == ';' )
            {
                if ( !current.empty( ) )
                    paths.push_back( current );

                current.clear( );
                continue;
            }

            current.push_back( *cursor );
        }

        if ( !current.empty( ) )
            paths.push_back( current );

        return paths;
    }

    /// Lower-cases and unifies separators so two spellings of one folder compare equal, with exactly one trailing separator.
    std::string NormalizeDirectory( std::string path )
    {
        for ( char &character : path )
        {
            if ( character == '\\' )
                character = '/';

#if defined( _WIN32 )
            if ( character >= 'A' && character <= 'Z' )
                character = static_cast<char>( character - 'A' + 'a' );
#endif
        }

        if ( path.empty( ) || path.back( ) != '/' )
            path.push_back( '/' );

        return path;
    }

    bool LooksAbsolute( const std::string &path )
    {
        return ( path.size( ) > 2 && path[1] == ':' ) || ( !path.empty( ) && ( path[0] == '/' || path[0] == '\\' ) );
    }

    int Refuse( GarrysMod::Lua::ILua *LUA, const std::string &reason )
    {
        LUA->PushBool( false );
        LUA->PushString( reason.c_str( ) );
        return 2;
    }

    LUA_FUNCTION( GetVersion )
    {
        LUA->PushNumber( MODULE_VERSION );
        return 1;
    }

    LUA_FUNCTION( GetFileSystemStatus )
    {
        std::string failure;
        void *object = nullptr;
        IFileSystemCompat *fileSystem = GetFileSystem( failure, &object );

        std::string status = fileSystem != nullptr ? "ok" : failure;
        if ( object != nullptr )
        {
            for ( size_t slot : { SLOT_ADD_SEARCH_PATH, SLOT_REMOVE_SEARCH_PATH, SLOT_GET_SEARCH_PATH, SLOT_UNLOAD_MODULE, SLOT_FIND_IS_DIRECTORY } )
                status += "\n" + DescribeSlot( object, slot );
        }

        LUA->PushString( status.c_str( ) );
        return 1;
    }

    LUA_FUNCTION( GetSearchPath )
    {
        LUA->CheckType( 1, GarrysMod::Lua::Type::String );

        std::string failure;
        IFileSystemCompat *fileSystem = GetFileSystem( failure );

        LUA->CreateTable( );
        if ( fileSystem == nullptr )
            return 1;

        std::vector<std::string> paths = GetSearchPaths( fileSystem, LUA->GetString( 1 ) );
        for ( size_t i = 0; i < paths.size( ); ++i )
        {
            LUA->PushNumber( static_cast<double>( i + 1 ) );
            LUA->PushString( paths[i].c_str( ) );
            LUA->SetTable( -3 );
        }

        return 1;
    }

    LUA_FUNCTION( PrioritizeGamemodeLua )
    {
        std::string failure;
        IFileSystemCompat *fileSystem = GetFileSystem( failure );
        if ( fileSystem == nullptr )
            return Refuse( LUA, failure );

        const std::string &gameDirectory = GetGameDirectory( );
        if ( gameDirectory.empty( ) )
            return Refuse( LUA, "could not resolve the game folder" );

        std::string wantedGame = NormalizeDirectory( ToSearchPathEncoding( gameDirectory ) );

        bool bModMatches = false;
        for ( const std::string &path : GetSearchPaths( fileSystem, "MOD" ) )
            bModMatches = bModMatches || NormalizeDirectory( path ) == wantedGame;

        if ( !bModMatches )
            return Refuse( LUA, "the MOD search path does not contain the game folder; left untouched" );

        std::string wanted = wantedGame + "gamemodes/";
        std::vector<std::string> paths = GetSearchPaths( fileSystem, "lsv" );

        size_t found = paths.size( );
        for ( size_t i = 0; i < paths.size( ); ++i )
        {
            if ( !LooksAbsolute( paths[i] ) )
                return Refuse( LUA, "unexpected Lua search path listing; left untouched" );

            if ( NormalizeDirectory( paths[i] ) == wanted )
                found = i;
        }

        if ( found == paths.size( ) )
            return Refuse( LUA, "the gamemodes folder is not on the Lua search path" );

        if ( found == 0 )
        {
            LUA->PushBool( true );
            LUA->PushString( "already first" );
            return 2;
        }

        std::string original = paths[found];

        fileSystem->RemoveSearchPath( original.c_str( ), "lsv" );
        fileSystem->AddSearchPath( original.c_str( ), "lsv", PATH_ADD_TO_HEAD );

        std::vector<std::string> after = GetSearchPaths( fileSystem, "lsv" );
        if ( after.size( ) != paths.size( ) || NormalizeDirectory( after.front( ) ) != wanted )
        {
            bool bPresent = false;
            for ( const std::string &path : after )
                bPresent = bPresent || NormalizeDirectory( path ) == wanted;

            if ( !bPresent )
                fileSystem->AddSearchPath( original.c_str( ), "lsv", PATH_ADD_TO_TAIL );

            return Refuse( LUA, "the filesystem did not accept the new order" );
        }

        LUA->PushBool( true );
        LUA->PushString( ( "moved from position " + std::to_string( found + 1 ) + " of " + std::to_string( paths.size( ) ) ).c_str( ) );
        return 2;
    }

    LUA_FUNCTION( ScanTree )
    {
        LUA->CheckType( 1, GarrysMod::Lua::Type::String );
        LUA->CheckType( 2, GarrysMod::Lua::Type::Table );

        std::string root = LUA->GetString( 1 );
        if ( root.empty( ) || root.find( ".." ) != std::string::npos || root.find( ':' ) != std::string::npos || root[0] == '/' || root[0] == '\\' )
        {
            LUA->PushNumber( 0 );
            return 1;
        }

        const std::string &gameDirectory = GetGameDirectory( );
        if ( gameDirectory.empty( ) )
        {
            LUA->PushNumber( 0 );
            return 1;
        }

        while ( !root.empty( ) && ( root.back( ) == '/' || root.back( ) == '\\' ) )
            root.pop_back( );

        int count = 0;
        ScanRoot( LUA, 2, gameDirectory + "gamemodes/" + root, root, count );

        LUA->PushNumber( count );
        return 1;
    }
}

GMOD_MODULE_OPEN( )
{
    LUA->PushSpecial( GarrysMod::Lua::SPECIAL_GLOB );
    LUA->GetField( -1, "marauth" );

    if ( !LUA->IsType( -1, GarrysMod::Lua::Type::Table ) )
    {
        LUA->Pop( );
        LUA->CreateTable( );
        LUA->Push( -1 );
        LUA->SetField( -3, "marauth" );
    }

    LUA->CreateTable( );

    LUA->PushCFunction( GetVersion );
    LUA->SetField( -2, "GetVersion" );

    LUA->PushCFunction( GetFileSystemStatus );
    LUA->SetField( -2, "GetFileSystemStatus" );

    LUA->PushCFunction( GetSearchPath );
    LUA->SetField( -2, "GetSearchPath" );

    LUA->PushCFunction( PrioritizeGamemodeLua );
    LUA->SetField( -2, "PrioritizeGamemodeLua" );

    LUA->PushCFunction( ScanTree );
    LUA->SetField( -2, "ScanTree" );

    LUA->SetField( -2, "native" );
    LUA->Pop( 2 );

    return 0;
}

GMOD_MODULE_CLOSE( )
{
    return 0;
}
