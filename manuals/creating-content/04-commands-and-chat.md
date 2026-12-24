# Commands and Chat Classes

Commands are the `/name` and `!name` lines players type in the chatbox. Chat classes are the kinds of chat line the chatbox can carry, such as in-character speech, OOC, `/me` and radio. Both are call-based: one `marauth.command:Add(name, def)` or `marauth.chat:Add(uniqueID, def)` call from a `shared/` file, so the server and every client know about it. Put the call in an addon's `shared/` folder, as the skeleton does in `addons/welcome/shared/commands.lua`, or in an `sh_` file under a schema's `src/`. Bad input prints an error at boot and the definition is skipped.

For the reference API, see [marauth.command](../../libraries/marauth/command.md) and [marauth.chat](../../libraries/marauth/chat.md). For the file layout, see [Creating a Schema](../02-creating-a-schema.md) and [Addons and File Loading](../03-addons-and-file-loading.md).

## Minimal example

### Command

```lua
marauth.command:Add("hello", {
    description = "Say hello back.",
    OnRun = function(def, caller)
        return "Hello, " .. caller:Nick() .. "."
    end,
})
```

A player types `/hello` and sees the returned line in chat.

### Chat class

```lua
marauth.chat:Add("hush", {
    prefixes     = { "/hush" },
    hearDistance = 150,
    OnRun = function(this, speaker, text, data)
        return "<color=200,200,200>" .. speaker:GetDisplayName() .. " murmurs, \"" .. text .. "\"</color>"
    end,
})
```

A player types `/hush` followed by a space and some text. Players within 150 units see the line. `OnRun` runs on each listener's client and returns the markup the chatbox shows.

---

## Command definitions: marauth.command:Add(name, def)

Registered by `src/services/command/sh_command.lua`. Realm: shared.

`Add` lower-cases `name` and stores it as the canonical name. Leave the `/` or `!` off the name. The framework writes its defaults onto `def` (`name`, `displayName`, `description`, `arguments`, `bAllowConsole`, `bAdminOnly`, `bSuperAdminOnly`, `bManagementOnly`, `bIgnoreImmunity`, `category`, `privilege`, `minAccess`). It then registers the privilege, stores the definition under the name and every alias, and fires `OnCommandRegistered`. It returns nothing. Adding the same name again replaces the entry, so a reload is safe.

### Identity

| Field | Type | Default | Description |
| --- | --- | --- | --- |
| `displayName` | string | the command name | Stored on the definition. No framework code reads it, so `/help` and the chatbox show the canonical name. |
| `description` | string | `"No description available."` | Shown by `/help`, in the chatbox preview and in the usage line. |
| `category` | string | `"General"` | The group the command is listed under in `/help` and the chatbox preview. |
| `aliases` | array of string | none | Extra names that dispatch to the command. A leading `/` or `!` is removed. `/help` does not list aliases. |

### Access

| Field | Type | Default | Description |
| --- | --- | --- | --- |
| `bAllowConsole` | boolean | `true` | When `false`, a caller that is not a player is refused with `This command cannot be run from console!`. Only the value `false` turns this off. |
| `bAdminOnly` | boolean | `false` | Sets the tier of the privilege this command writes to admin. It does not block a group that holds the privilege. |
| `bSuperAdminOnly` | boolean | `false` | Sets the tier of the privilege this command writes to superadmin. |
| `bManagementOnly` | boolean | `false` | Superadmin tier. For an owned privilege it also sets `general.management` as the parent, so a group granted Management holds the command. Implies `bSuperAdminOnly`. |
| `privilege` | string | `"command.<name>"` | The privilege id the command answers to. See [Privileges and admin flags](#privileges-and-admin-flags). |
| `bIgnoreImmunity` | boolean | `false` | Skips the immunity check on player and character arguments. Use it for commands that only move the caller or only read state. |
| `bNoActivity` | boolean | `false` | Read by the admin addon. When `true`, runs of this command are not reported in the staff activity feed. |

### Arguments

`arguments` is an array of argument definitions, read in order. Each one is a table:

| Field | Type | Default | Description |
| --- | --- | --- | --- |
| `name` | string | `"arg<index>"` | Shown in error messages and in the usage line from `/help`. |
| `type` | `MARAUTH_TYPE.*` | required | How the token is parsed. See [Argument types](#argument-types). |
| `optional` | boolean | `false` | The caller may leave the argument out. |
| `default` | any | nil | Used when an optional argument is left out. |
| `choices` | array | none | For `string` and `text` only. The input must match one choice, ignoring case. |
| `min` | number | none | For `number` only. The value must be at least this. |
| `max` | number | none | For `number` only. The value must be at most this. |
| `decimals` | integer | none | For `number` only. Rounds the value to this many decimals after the bounds check. |

#### Argument types

Each `MARAUTH_TYPE` value is parsed and validated by `marauth.command:ConvertArgument`. Parsing starts from the raw argument tail, which is split on spaces. A double-quoted span is one token, and its quote marks are removed, so `"two words"` is one token. Runs of spaces collapse.

| Constant | Value | Parsed from | Validated by | Handler receives |
| --- | --- | --- | --- | --- |
| `MARAUTH_TYPE.player` | 1 | one token | `marauth.util:FindPlayer`. A SteamID64, a `STEAM_0:x:y` id or a `[U:1:n]` id matches exactly and never falls back to a name. Anything else matches the character name or the Steam name, exact match first, then partial. No match: `player not found`. Several matches: `ambiguous (matched: ...)`, listing the candidates. | `Player` |
| `MARAUTH_TYPE.character` | 2 | one token | Searches the active characters of connected players. An exact name wins. Otherwise one partial match wins. With no partial match it falls back to the player search and uses that player's character. Offline characters are not searched. Errors: `character not found`, or `ambiguous`. | the character table (`CHARACTER`) |
| `MARAUTH_TYPE.number` | 3 | one token | `tonumber`. Failure: `must be a number`. Bounds: `must be at least N` and `must be at most N`. Bounds are checked before `decimals` rounds the value with `math.Round`. | number |
| `MARAUTH_TYPE.string` | 5 | one token | Any text. With `choices`, the input must match a choice ignoring case, or the error is `must be one of: a, b, c`. The handler gets the token as typed, not the choice's casing. | string |
| `MARAUTH_TYPE.text` | 4 | every remaining token, joined with single spaces | Takes the rest of the line, so it must be the last argument. `choices` are checked as for `string`. | string |
| `MARAUTH_TYPE.bool` | 6 | one token | Case-insensitive `true`, `yes`, `y`, `on` or `1` gives `true`. `false`, `no`, `n`, `off` or `0` gives `false`. Anything else: `must be true/false, yes/no, or 1/0`. | boolean |

Argument errors reach the caller in one of two forms:

- `Missing required argument: <name>` when a required argument has no token.
- `Invalid argument '<name>': <message>` when a token fails its type.

The first optional argument that is left out ends the loop. Later arguments are not checked, and their defaults are not applied. Put optional arguments last.

### Handlers and checks

| Field | Signature | Return | Description |
| --- | --- | --- | --- |
| `OnRun` | `function(def, caller, ...)` | a string to show, and an optional second value for the activity feed (see [Output](#output)) | The handler for players, and for other callers when `OnConsole` is not set. Each declared argument follows the caller, in order. An optional argument left out with no default is `nil`. |
| `OnConsole` | `function(def, caller, ...)` | same as `OnRun` | Used when the caller is not a player. `caller` is nil. Falls back to `OnRun`. No bundled command sets it. |
| `CanRun` | `function(def, caller)` | `false` with an optional reason refuses the run. Any other return allows it. | An absolute veto after the privilege check. The framework calls it as a method, `def:CanRun(caller)`, so the first argument is the definition. It also runs for console when `bAllowConsole` is set, with `caller` nil. |
| `chatClass` | string | n/a | Names a chat class. When the command has neither `OnRun` nor `OnConsole`, its `text` argument is sent with `marauth.chat:Send` under that class. Nothing bundled sets it. See [Notes](#notes). |

`OnRun` and `OnConsole` are called as plain functions with the definition as the first argument (`pcall(handler, def, caller, ...)`).

### Privileges and admin flags

Every command answers to one privilege. The privilege id is `privilege` if you set it, otherwise `command.<name>`. The admin flags do not gate a command directly. They set the default tier of the privilege, and a usergroup can be granted or denied the privilege on top of that. The usergroup editor in the admin addon does this. See [Privileges, Notifications, Logs and Credits](10-staff-and-feedback.md) and [marauth.usergroup](../../libraries/marauth/usergroup.md).

| Definition | Privilege id | Written by this command | Tier written | Command `minAccess` |
| --- | --- | --- | --- | --- |
| No `privilege` | `command.<name>` | Yes | superadmin if `bSuperAdminOnly` or `bManagementOnly`, admin if `bAdminOnly`, otherwise user | Same as the tier written |
| `privilege` not yet registered | The id you give | Yes, with the same tier rules | Same, but never below admin | Same, never below admin |
| `privilege` already registered | The id you give | No. The definition that registered it stands. | Not written | Never below admin |

A named privilege never drops below admin, even when the command sets no admin flags. A typo or a load-order slip therefore fails closed. The tier also decides immunity, see [Access checks](#access-checks).

### Access checks

`marauth.command:HasAccess(caller, def)` runs these checks in order. The first refusal stops the run and returns its reason.

1. Console gate: a caller that is not a player needs `bAllowConsole`.
2. Privilege: `caller:HasPrivilege(privilege)`. Console always passes. A refusal reads `You do not have permission to use this command!`.
3. `CanRun`, called as `def:CanRun(caller)`. Only `false` refuses.
4. The `CanPlayerRunCommand` hook. Only `false` refuses.

`marauth.command:Run` then continues with these steps:

- Arguments are parsed with `ExtractArgs`. A parse error refuses the run.
- Immunity is checked, see below.
- The handler runs under `pcall`. A Lua error is logged on the server and the caller gets `Command execution failed`.
- The `PostPlayerRunCommand` hook runs, only after a successful handler.

`bAdminOnly` and `bSuperAdminOnly` are not checked in step 2 or anywhere else in the run. A group granted a command's privilege can run it at any tier.

#### Immunity

Immunity is checked on `MARAUTH_TYPE.player` and `MARAUTH_TYPE.character` arguments only. It applies when:

- the command's `minAccess` is not `user`, and
- `bIgnoreImmunity` is not `true`.

A command with no privilege and no admin flags is `user` tier, so it is never gated. A command that names a `privilege` is never `user` tier (see the table above), so immunity applies to it. Console is not gated. A caller naming themselves is not gated. The caller must otherwise be allowed to act on the target. Two players in the same usergroup may act on each other. Otherwise the caller needs strictly higher immunity, or the `general.ignoreImmunity` privilege. A refusal reads `<name> outranks you.`

### Output

The first return value of the handler is shown to the caller. Only a non-empty string is shown.

| Source | Where it shows |
| --- | --- |
| A non-empty string from the handler | `marauth.command:PrintResult`. Each line goes to the caller with `ChatPrint`. A line over 200 characters is wrapped at a space. A console caller gets it in the server console. |
| A refusal or argument error, typed in the chatbox | Same as above. The chatbox routes the line through `marauth.chat:HandleSay`, which prints the reason with `PrintResult`. |
| A refusal or argument error, sent by `marauth.command:Send` | The `command.error` net message, in the chatbox error color. |
| A Lua error in the handler | Logged on the server. The caller gets `Command execution failed` by the route above. |
| Any other return value | Not shown. |

The second return value is the activity text, read by the admin addon's staff activity feed. It is shown to admins after a successful run:

- A string is used as the sentence after the actor's name, for example `"moved a player"`.
- `true` uses the first return value, lower-cased at its first letter.
- Nothing gives the default line, `<actor> ran /<name> <arguments>: <result>`.

### Calling commands from code

- `marauth.command:Run(caller, name, rawArgs)` (server) runs the full check path and returns `ok, result`. The result is the handler's first return on success, or the refusal reason on failure. Pass a player as `caller` so the privilege, immunity and `bAllowConsole` checks apply to a real person.
- `marauth.command:HasAccess(caller, def)` (shared) runs steps 1 to 4 without running the handler.
- `marauth.command:Send(text)` (client) sends a `/name arguments` line to the server through `command.run`. The client must have the command registered, because `Send` checks its own registry first. The server runs the full check path again.

### Console use

No framework concommand runs a marauth command. Console access comes from code that calls `marauth.command:Run(nil, name, rawArgs)`. With a nil caller the privilege check passes, `CanRun` still runs, `OnConsole` runs if it is set and `OnRun` runs otherwise, and output goes to the server console. Set `bAllowConsole = false` on any command that must never run without a player.

---

## Chat class definitions: marauth.chat:Add(uniqueID, def)

Registered by `src/services/chat/sh_chat.lua`. Realm: shared. The baseline classes are in `src/services/chat/sh_classes.lua`.

`Add` stores the table under `uniqueID` in `marauth.chat.classes`, fills the defaults, rebuilds the prefix index, and fires `OnChatClassRegistered`. It returns nothing. Adding the same id again replaces the class.

Defaults set by `Add`:

- `uniqueID`, `displayName` (the id), `description`, `color` (white), `font` (`"marauth.chat.text"`), `spamPoints` (`1.0`).
- `prefixes` is taken from `prefix` when `prefixes` is not a table.
- `CanHear` and `CanSay`, when you do not supply them, plus `bRangedHearing`, described below.

### Prefixes and routing

| Field | Type | Default | Description |
| --- | --- | --- | --- |
| `prefixes` | array of string | none | The words that start a line of this class. Matching ignores case. A prefix matches only when a space follows it, unless `noSpaceAfter` is set. That space is removed from the text. |
| `prefix` | string or array of string | none | Read only when `prefixes` is not a table. Same meaning. |
| `noSpaceAfter` | boolean | `false` | The text may follow the prefix with no space. When the prefix ends in a letter or digit, the next character must not be a letter or digit. So `/ooc` matches `/ooc hi` but not `/oochi`. |

On the client only, each prefix that starts with `/` also registers a command. The command name is the prefix without its slash. The command gets the class `description`, `category` (default `"Chat"`), `bAdminOnly`, and one required `text` argument named `message`. It feeds the chatbox autocomplete and client-side lookups. Typed chat lines do not run through it.

A typed line is routed like this:

1. `marauth.chat:HandleSay` (server) receives the line from `chat.send` or the `PlayerSay` hook. It sanitizes the line: control characters become spaces, the text is trimmed, and it is capped at `MARAUTH_CONFIG_CHAT_MESSAGE_MAX` characters.
2. `marauth.chat:Parse` finds the first class whose prefix matches. A line that matches no prefix belongs to the fallback class, `ic`.
3. If the class is `ic` and the text starts with `/` or `!`, the line goes to the command path. An unknown name prints `Unknown command: <text>`.
4. Otherwise `GetPlayerChatClass` may re-route the line, and `marauth.chat:Send` sends it.

### Audience

| Field | Type | Default | Description |
| --- | --- | --- | --- |
| `bGlobal` | boolean | `false` | Every player hears the line. Also turns off overhearing for the class. |
| `hearDistance` | number | none | Range in Source units, not squared. The default `CanHear` measures from eye position to eye position. It is also the default overhead bubble range and the voice radius. |
| `bRangedHearing` | boolean | set by the framework | `true` when the default `CanHear` is installed. Only classes with this flag can be overheard. Do not set it yourself. |
| `bDeadCanSpeak` | boolean | `false` | Lets a dead speaker pass the default `CanSay`. |
| `bInCharacter` | boolean | none | Overrides `marauth.chat:IsInCharacter` for this class. |
| `bOutOfCharacter` | boolean | `false` | The class is out of character, so `IsInCharacter` is `false`. The moderation addon applies OOC timeouts to these classes. |
| `bAdminOnly` | boolean | `false` | Not a gate. `IsInCharacter` is `false`, moderation mutes and OOC timeouts skip the class, and the auto-registered command is admin only. Pair it with a `CanSay` that checks a privilege, as `ac` and `event` do. |

With no `hearDistance` and no `bGlobal`, the default `CanHear` lets everyone hear the line. Set one of them, or write your own `CanHear`.

### Appearance

| Field | Type | Default | Description |
| --- | --- | --- | --- |
| `color` | Color | `Color(255, 255, 255)` | Tints the server console log. Used as the line color when `ShouldFormatMessage` returns `false`, and as the default overhead color. Your `OnRun` should use it too. |
| `font` | string | `"marauth.chat.text"` | The framework does not apply it. The default classes wrap their markup in it, so your `OnRun` should do the same. |
| `bNoGrammarCheck` | boolean | `false` | Skips capitalization and punctuation in overhead bubbles. Your `OnRun` passes the option to `marauth.chat:Format` itself. |
| `overhead` | `false`, `true` or style table | none | Controls the overhead bubble. See [Overhead](#overhead). |
| `description` | string | `"Sends a <uniqueID> message."` | The description of the auto-registered command. |
| `category` | string | `"Chat"` | The category of the auto-registered command. |

`marauth.chat:Format(text, opts)` runs the chat text pipeline: shortcuts, pronoun `I`, spacing, sentence capitals, grammar and markdown. Its options are `bNoFirstCapital` (for action verbs), `bEmphasized` (end with `!`), `bNoGrammarCheck` and `markdown = false`.

### Spam

| Field | Type | Default | Description |
| --- | --- | --- | --- |
| `spamPoints` | number | `1.0` | Points added to the speaker's bucket for each line. `0` skips the check. Players with `chat.bypassSpam` are never counted. |

The thresholds are config values. The speaker is warned at `MARAUTH_CONFIG_CHAT_SPAM_WARN` (3 points). They are muted at `MARAUTH_CONFIG_CHAT_SPAM_MUTE` (4 points) for `MARAUTH_CONFIG_CHAT_SPAM_MUTE_DURATION` (60 seconds). One point decays every `MARAUTH_CONFIG_CHAT_SPAM_DECAY` (10 seconds).

### Overhead

Overhead bubbles are drawn above the speaker's head on the client. The `overhead` field decides whether a class shows one.

| Value of `overhead` | Result |
| --- | --- |
| `false` | No bubble. |
| `true` | A bubble, using the style registered with `marauth.chat.overhead:SetStyle`, or the default style. |
| nil | A bubble only if a style was registered with `marauth.chat.overhead:SetStyle`. |
| a table | A bubble using that table as the style. |

Style keys:

| Key | Type | Description |
| --- | --- | --- |
| `font` | string | Font of the bubble text. Defaults to `"marauth.chat.text"`. |
| `color` | Color | Bubble color. Defaults to the class `color`. |
| `range` | number | Distance the bubble stays readable. Defaults to `hearDistance`, then the `MARAUTH_CONFIG_CHAT_TYPING_DISTANCE` config, then 512. |
| `bAction` | boolean | Keeps the first letter lowercase, as `/me` does. |
| `bEmphasized` | boolean | Ends the bubble with `!` instead of `.`. |
| `bUppercase` | boolean | Uppercases the bubble text, as `/y` does. |

The `ShouldDrawOverheadChat` hook can hide a single bubble.

### Callbacks

Every callback receives the class table as `this`. The framework calls them as methods, `class:CanSay(...)`, and the client renderers `OnRun` and `OnFormatForListener` the same way.

| Field | Signature | Return | Description |
| --- | --- | --- | --- |
| `CanHear` | `function(this, speaker, listener, data)` | boolean | Whether `listener` gets the line. Called for every player except the speaker. The default returns `true` for `bGlobal`, or when there is no numeric `hearDistance`. Otherwise it compares eye positions against `hearDistance`. When you supply `CanHear`, `bRangedHearing` is not set, so overhearing is off for the class. |
| `CanSay` | `function(this, speaker, text, data)` | boolean | Refuses the line when the return is falsy. Any `nil` or `false` drops the line with no message, so return `true` on the allow path. Runs first, before the hook and the spam gate. Not called when `speaker` is nil. The default refuses dead speakers unless `bDeadCanSpeak` is set. |
| `BeforeSend` | `function(this, speaker, text, data)` | ignored | Runs after `CanSay`, the hook and the spam gate. Write into `data` to pass values to every receiver. |
| `PostSay` | `function(this, speaker, text, data)` | ignored | Server. Runs after the line is sent. |
| `OnRun` | `function(this, speaker, text, data)` | markup string | Client. Renders the line for each listener. `text` arrives with `<` and `>` already escaped. |
| `OnFormatForListener` | `function(this, speaker, listener, text, data)` | markup string | Client. Used instead of `OnRun` for lines from other players. `listener` is the local player. |
| `OnChatAdd` | `function(this, speaker, text, data)` | ignored | Client. Replaces the renderer. Draws the line itself and gets the raw, unescaped text. |

### Default classes

Registered by `src/services/chat/sh_classes.lua`.

| Class | Prefixes | Audience | Other fields |
| --- | --- | --- | --- |
| `ic` | none (the fallback) | `hearDistance` 400 | `spamPoints` 0.5. Quotes the speech and plays the chat sound. |
| `ooc` | `//`, `/ooc` (`noSpaceAfter`) | `bGlobal` | `bOutOfCharacter`, `bDeadCanSpeak`, `bNoGrammarCheck`. `CanSay` runs the OOC gate, see [Notes](#notes). |
| `looc` | `.//`, `[[`, `/looc` (`noSpaceAfter`) | `hearDistance` 600 | `bOutOfCharacter`, `bDeadCanSpeak`, `bNoGrammarCheck`. |
| `me` | `/me` | `hearDistance` 600 | Italic font. `spamPoints` 0.25. |
| `it` | `/it` | `hearDistance` 600 | Italic font. `spamPoints` 0.25. |
| `yell` | `/y`, `/yell`, `/shout` | `hearDistance` 700 | `spamPoints` 1.0. |
| `whisper` | `/w`, `/whisper` | `hearDistance` 200 | Italic font. |
| `event` | `/event` | `bGlobal` | `bAdminOnly`, `bInCharacter`, `bDeadCanSpeak`, `spamPoints` 0. `CanSay` needs `chat.event`. |
| `ac` | `/ac`, `/adminchat` (`noSpaceAfter`) | `CanHear` needs `chat.adminChannel` | `bAdminOnly`, `bNoGrammarCheck`, `bDeadCanSpeak`, `spamPoints` 0. `CanSay` needs `chat.adminChannel`. |
| `roll` | `/roll` | `hearDistance` 400 | `spamPoints` 0. `BeforeSend` rolls a die into `data`, with 2 to 1000000 sides and 100 when the input is not a number of at least 2. |

The `ooc` class uses `CanSay` to call `marauth.chat:CheckOOCAllowed`. That gate reads `MARAUTH_CONFIG_CHAT_OOC_ENABLED`, `MARAUTH_CONFIG_CHAT_OOC_DELAY` (5 seconds) and `MARAUTH_CONFIG_CHAT_OOC_RATE_LIMIT` (6 lines in 10 minutes). Players with `chat.bypassCooldown` skip it.

### Radio class

Registered by `addons/radio/shared/chat.lua`. The radio class is a good model for a class that picks its own audience.

| Field | Value | Description |
| --- | --- | --- |
| `prefixes` | `/radio`, `/r` | Starts a radio line. |
| `spamPoints` | `1.0` | Standard spam cost. |
| `color`, `font` | green, `marauth.chat.text` | Used by `OnRun`. |
| `CanSay` | `marauth.radio:IsLive(speaker)` | Prints a `ChatPrint` reason on the server and refuses when the speaker has no powered radio. |
| `BeforeSend` | stores `data.frequency` | Carries the speaker's frequency to every receiver. |
| `CanHear` | `marauth.radio:CanHearFrequency` | Audibility follows frequency membership, not distance. |
| `hearDistance` | not set | Deliberately absent, so the class is not a ranged class. |

### Sending: marauth.chat:Send(speaker, uniqueID, text, data, receivers)

Registered by `src/services/chat/sh_chat.lua`. Realm: server. Schemas and addons call it to send a line of any class, including a server message.

| Parameter | Type | Description |
| --- | --- | --- |
| `speaker` | Player or nil | The sender. `nil` marks a server message. A `nil` speaker skips `CanSay`, `CanPlayerSendMessage` and the spam gate. |
| `uniqueID` | string | A registered class. An unknown id prints an error and returns. |
| `text` | string | The raw text. A non-string becomes `""`. |
| `data` | table | The payload. Defaults to `{}`. It goes to every receiver and to the hooks, so keep secrets out of it. |
| `receivers` | array of Player | Optional. When given, `CanHear` and `CanPlayerReceiveMessage` are skipped, and the speaker is not added. |

`Send` runs in this order:

1. Looks up the class.
2. With a valid speaker: `class:CanSay(speaker, text, data)`, then `CanPlayerSendMessage`, then the spam gate when `spamPoints` is above 0.
3. `class:BeforeSend(speaker, text, data)`.
4. Builds the receivers. The speaker comes first when valid. Every other player is added when the class is `bGlobal`, or `class:CanHear` is truthy, or `CanOverhear` is true, and `CanPlayerReceiveMessage` is not `false`.
5. Stops when nobody is in the list.
6. `PlayerMessageSend`. A string return replaces the text, which is then sanitized and capped at `MARAUTH_CONFIG_CHAT_MESSAGE_MAX`.
7. Sends the `chat.message` net message to the receivers.
8. `class:PostSay(speaker, text, data)`.
9. Logs the line to the server console.
10. `PostPlayerSay`.

A server message with a `nil` speaker on a class that uses the default `CanHear` and has a `hearDistance` raises an error, because the default reads `speaker:EyePos()`. Set `bGlobal` on that class, or write a `CanHear` that accepts a `nil` speaker.

---

## Full example

A courier notice class and a command that sends a post to another player. Both are generic examples.

```lua
-- gamemode/addons/courier/shared/courier.lua

--- Escapes markup brackets so a name cannot open its own tags.
local function EscapeMarkup(text)
    return ( string.gsub(string.gsub(text, "<", "&lt;"), ">", "&gt;") )
end

marauth.chat:Add("courier", {
    displayName   = "Courier",
    description   = "Shout a delivery notice to nearby players.",
    prefixes      = { "/courier" },
    hearDistance  = 500,
    color         = Color(200, 170, 90),
    font          = "marauth.chat.text",
    spamPoints    = 1.0,
    bDeadCanSpeak = false,
    overhead      = false,
    CanSay = function(this, speaker, text, data)
        if ( !IsValid(speaker) ) then return true end
        if ( !speaker:HasItem("courier_badge") ) then
            speaker:ChatPrint("You need a courier badge to shout a notice.")
            return false
        end

        return speaker:Alive()
    end,
    BeforeSend = function(this, speaker, text, data)
        data.stamp = os.date("%H:%M")
    end,
    OnRun = function(this, speaker, text, data)
        local name = IsValid(speaker) and EscapeMarkup(speaker:GetDisplayName()) or "Dispatch"

        return string.format("<color=%d,%d,%d><font=%s>[%s] %s: \"%s\"</font></color>",
            this.color.r, this.color.g, this.color.b, this.font,
            data.stamp or "--:--", name, marauth.chat:Format(text))
    end,
})

marauth.command:Add("courierpost", {
    displayName   = "Courier Post",
    description   = "Send a short courier note to another character.",
    category      = "Courier",
    aliases       = { "post" },
    bAllowConsole = false,
    arguments     = {
        { name = "target", type = MARAUTH_TYPE.player },
        { name = "count",  type = MARAUTH_TYPE.number, min = 1, max = 20, decimals = 0 },
        { name = "note",   type = MARAUTH_TYPE.text, optional = true },
    },
    CanRun = function(def, caller)
        if ( caller:HasItem("courier_badge") ) then return end

        return false, "You need a courier badge to send a post."
    end,
    OnRun = function(def, caller, target, count, note)
        local line = "Courier post from " .. caller:Nick() .. ": " .. count .. " parcel(s)"
        if ( note ) then
            line = line .. ". " .. note
        end

        target:ChatPrint(line)

        return "Post sent to " .. target:Nick() .. "."
    end,
})
```

---

## Related hooks

### Command hooks

| Hook | Arguments | Return | When it fires |
| --- | --- | --- | --- |
| `OnCommandRegistered` | `name`, `def` | none | After `marauth.command:Add` stores the command. Shared. Source: `src/services/command/sh_command.lua`. |
| `CanPlayerRunCommand` | `caller`, `def` | `false`, with an optional reason, refuses the run | After the privilege and `CanRun` checks. `caller` is nil for console. The moderation addon uses it to block private messages from muted players. Source: `src/services/command/sh_command.lua`. |
| `PostPlayerRunCommand` | `caller`, `def`, `values`, `result`, `activityText` | none | Server, after a handler returns without an error. The admin addon's activity feed and the staff logs listen here. Source: `src/services/command/sh_command.lua`. |
| `OnOOCToggled` | `enabled`, `caller` | none | Server, after `/toggleooc` changes global OOC. `caller` is nil for console. Source: `src/services/chat/sh_commands.lua`. |

### Chat hooks

| Hook | Arguments | Return | When it fires |
| --- | --- | --- | --- |
| `OnChatClassRegistered` | `uniqueID`, `def` | none | After `marauth.chat:Add` stores the class. Shared. Source: `src/services/chat/sh_chat.lua`. |
| `CanPlayerSendMessage` | `speaker`, `uniqueID`, `text`, `data` | `false` drops the line | Server, after `CanSay`, for players only. The moderation addon refuses mutes and OOC timeouts here. Source: `src/services/chat/sh_chat.lua`. |
| `CanPlayerReceiveMessage` | `listener`, `speaker`, `uniqueID`, `text`, `data` | `false` skips the listener | Server, once per listener, while receivers are built. Not run for the speaker or for an explicit receiver list. Source: `src/services/chat/sh_chat.lua`. |
| `PlayerMessageSend` | `speaker`, `uniqueID`, `rawText`, `text`, `receivers`, `data` | a string replaces the text | Server, after receivers are chosen and before the net send. The voices addon uses it. Source: `src/services/chat/sh_chat.lua`. |
| `PostPlayerSay` | `speaker`, `uniqueID`, `text`, `data` | none | Server, after the line is sent and logged. Source: `src/services/chat/sh_chat.lua`. |
| `GetPlayerChatClass` | `client`, `uniqueID`, `remainder` | a class id string and a data table | Server, for typed lines that are not commands. A string naming a registered class re-routes the line. Source: `src/services/chat/sh_chat.lua`. |
| `GetPlayerHearingOrigin` | `listener` | Vector | Server, from `marauth.chat:CanOverhear`. Names a second place the listener hears from. Source: `src/services/chat/sh_chat.lua`. |
| `PlayerTypingStateChanged` | `client`, `bTyping` | none | Server, when a player's typing flag changes. Source: `src/services/chat/sv_net.lua`. |

### Client chat hooks

| Hook | Arguments | Return | When it fires |
| --- | --- | --- | --- |
| `ShouldFormatMessage` | `speaker`, `uniqueID`, `text`, `data` | `false` shows the escaped raw line in the class color | Client, when a `chat.message` arrives. Source: `src/services/chat/cl_net.lua`. |
| `GetChatMessageSource` | `speaker`, `uniqueID`, `text`, `data` | a string | Client. The string is shown in brackets before the line. Source: `src/services/chat/cl_net.lua`. |
| `OnChatMessageAdded` | `speaker`, `uniqueID`, `text`, `data`, `args` | none | Client, before the line reaches the chatbox. `args` is the list the chatbox is about to show. Source: `src/services/chat/cl_net.lua`. |
| `ShouldDrawOverheadChat` | `speaker`, `uniqueID`, `text`, `data` | `false` hides the bubble | Client. Source: `src/services/chat/cl_ui_typing.lua`. |
| `GetChatPreview` | `text` | a result table, or nil | Client, when the chatbox text changes. A table with `prefix`, `query`, `bCommitted`, `argIndex` and `suggestions` replaces the autocomplete list. The voices addon supplies recordings here. Source: `src/services/chat/cl_ui_command_preview.lua`. |
| `StartChat` / `FinishChat` | none | none | Client, when the chatbox opens and closes. Source: `src/services/chat/cl_hook.lua`. |

See the [hooks index](../../hooks/index.md) for the full list.

---

## Notes

- **Load order.** The chat service loads in the default `low` tier. The command service loads in `highest`, so `marauth.command` exists when a chat class registers its client commands.
- **Auto-registered commands are client-only.** Typed lines never run through them. `chat.send` goes straight to `HandleSay`, so the server has no copy of a chat command. The commands exist for the chatbox autocomplete and for client code.
- **`/help` does not list them.** `/help` runs on the server, and the server registry does not have the client-only chat commands. The autocomplete does show them.
- **`//` registers a command named `/`.** The `ooc` class has the prefix `//`, and the auto-registration strips one slash. Pick prefixes that read as words, or accept the stray command.
- **`/help` prints twice.** The bundled `/help` prints its lines with `ChatPrint` and also returns them, so a player sees them twice. Return the text only.
- **`chatClass` is a relay.** It applies only when the command has no `OnRun` and no `OnConsole`. The client auto-registration sets `OnRun = nil`, which is why it is there. No bundled command sets `chatClass` on the server side.
- **Named privileges raise the tier.** A command that names a `privilege` is at least admin tier, so immunity gates its player arguments. Set `bIgnoreImmunity = true` when such a command should reach players whose immunity is higher than the caller's.
- **Optional arguments go last.** The first missing optional argument ends the parse. Required arguments after it are not checked.
- **Choices return what was typed.** A `choices` match ignores case, but the handler receives the input as typed.
- **Raw arguments are capped.** The `command.run` path sanitizes the raw argument tail and caps it at `MARAUTH_CONFIG_CHAT_MESSAGE_MAX`. A muted player's `command.run` is ignored with no reply. The typed path tells the player the time left.
- **Hidden commands stay hidden.** `/help` and the autocomplete use `CanCallerSee`, which runs the privilege check. A caller who cannot run a command does not see it.
- **Escape what you place in markup.** `OnRun` receives escaped text, but names and other values you add are not escaped. Escape them, as the example does.
- **`data` is public to receivers.** It is sent to every listener of the line.
- **A silent `CanSay` refusal is hard to debug.** When `CanSay` returns `false`, no message reaches anyone. Tell the speaker why with `ChatPrint` first, as the radio class does.
- **`bUseQuotes` does nothing.** The default and radio classes set it, but no framework code reads it. Leave it out of new classes.
- **Re-adding replaces.** Both `Add` calls overwrite the registry entry, so a reload is safe. Privileges update in place.
- **OOC is gated on the server.** `CheckOOCAllowed` runs only on the server. Its refusals are `ChatPrint` messages to the speaker.
- **Schema settings.** The `MARAUTH_CONFIG_CHAT_*` values are described in [Options and Config](05-options-and-config.md).
