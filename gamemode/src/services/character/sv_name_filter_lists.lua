-- The framework's default name filter lists. The terms are written out in full because the filter has to know what it is refusing; the file is server-only, so the lists never reach a client. A schema adds its own list with `marauth.character:RegisterNameFilter`, replaces one of these by registering the same id, or drops one with `RemoveNameFilter`.

-- Profanity, sexual terms, slurs, hate references and the stock joke names ("Ben Dover") that exist only to be read aloud.
marauth.character:RegisterNameFilter("offensive", {
    reason = "@character.filter.offensive",
    anywhere = {
        "arsehole", "asshole", "ballsack", "bastard", "biatch", "bitch", "blowjob", "bollock",
        "bullshit", "chingchong", "clitoris", "cocksuck", "cumshot", "cumslut", "cunt", "cvnt",
        "dickhead", "dildo", "dipshit", "dumbass", "fagget", "faggit", "faggot", "fagot",
        "fck", "fuck", "fvck", "goebbels", "golliwog", "handjob", "hentai", "himmler",
        "hitler", "holocaust", "jackass", "jizz", "junglebunny", "masturbat", "mengele", "molest",
        "nigga", "niggah", "nigger", "nigguh", "niggur", "nignog", "niqqa", "niqqer",
        "nutsack", "orgasm", "paedophile", "pedophile", "penis", "phuck", "porchmonkey", "pussy",
        "raghead", "retard", "scrotum", "shemale", "shitface", "shithead", "siegheil", "spearchucker",
        "testicle", "towelhead", "tranny", "twat", "vagina", "wanker", "wetback", "whitepower",
        "whore",
    },
    words = {
        "anal", "anus", "arse", "ass", "asses", "beaner", "boner", "boob",
        "chink", "clit", "cock", "coon", "cuck", "cum", "dago", "dick",
        "dyke", "fag", "fuk", "fuq", "gook", "homo", "honky", "horny",
        "jap", "kike", "kkk", "kyke", "kys", "lesbo", "milf", "nazi",
        "neger", "negro", "nig", "nonce", "paedo", "paki", "pedo", "piss",
        "porn", "prick", "rape", "raped", "rapist", "redskin", "sex", "sexy",
        "shit", "slut", "spic", "spick", "squaw", "tard", "thot", "tit",
        "titties", "titty", "wank", "wop",
        "amanda hugginkiss", "ben dover", "bend over", "bin laden", "deez nuts", "dixie normus",
        "harry balls", "heil hitler", "heywood jablome", "hugh g rection", "hugh jass", "hugh janus",
        "hugh mungus", "ivana tinkle", "jack meoff", "joe mama", "kill urself", "kill yourself",
        "ligma", "mike hunt", "mike litoris", "mike oxlong", "mike rotch", "moe lester",
        "oliver closeoff", "phil mccracken", "seymour butts", "sieg heil", "sugma", "white power",
        "white pride", "willie stroker", "yo mama",
    },
})

-- Characters from the Half-Life and Portal games, which every schema built on the framework is set among, and the best-known leads of other games. The main Half-Life cast is refused by surname alone, since a "John Freeman" reads as the same person; everyone else only in full, so a common first name stays free.
marauth.character:RegisterNameFilter("canon", {
    reason = "@character.filter.canon",
    words = {
        "alyx", "breen", "calhoun", "chell", "cubbage", "freeman", "glados", "gman",
        "g man", "grigori", "kleiner", "lamarr", "mossman", "rattmann", "shephard", "vance",
        "wheatley",
        "adrian shephard", "arne magnusson", "barney calhoun", "cave johnson", "colette green", "doctor magnusson",
        "doctor rosenberg", "doug rattmann", "dr magnusson", "dr rosenberg", "eli vance", "father grigori",
        "gina cross", "gordon freeman", "isaac kleiner", "judith mossman", "odessa cubbage", "richard keller",
        "walter bennet", "wallace breen",
        "albert wesker", "arthur morgan", "big boss", "chris redfield", "cloud strife", "commander shepard",
        "doom slayer", "doomguy", "duke nukem", "dutch van der linde", "ezio auditore", "geralt of rivia",
        "isaac clarke", "jill valentine", "john marston", "kratos", "lara croft", "leon kennedy",
        "liquid snake", "marcus fenix", "master chief", "max payne", "nathan drake", "niko bellic",
        "sam fisher", "samus aran", "sephiroth", "solid snake", "tommy vercetti", "trevor philips",
    },
})
