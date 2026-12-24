if ( !marauth.language:Wants("pl") ) then return end

marauth.language:Register("pl", {
    ["config.intro.line.welcome"] = "Witamy w frameworku [b]Marauth[/b].",
    ["config.intro.line.story"] = "Zaczyna się nowa historia...",
    ["config.dossier.subject"] = "PODMIOT",
    ["config.dossier.location"] = "LOKALIZACJA",
    ["config.dossier.status"] = "STATUS",
    ["config.dossier.pending"] = "Oczekuje",
    ["config.access.not_listed"] = "Witaj i dziękujemy za zainteresowanie serwerem!\n\nObecnie trwa zamknięty playtest, więc dołączyć mogą tylko zaproszeni testerzy, a twojego konta nie ma jeszcze na liście.\n\nJeśli chcesz wziąć udział, możesz zgłosić się na naszej stronie lub zapytać na naszym Discordzie. Tam też ogłaszamy, kiedy serwer otworzy się dla wszystkich.\n\n{url}\nDiscord: {discord_url}",
    ["config.access.expired"] = "Witaj ponownie i dziękujemy za pomoc w testach!\n\nTwój dostęp do playtestu wygasł {expiry} (czas serwera), więc na razie nie możesz grać. Twoje postacie i postępy są zachowane i na ciebie czekają.\n\nJeśli chcesz dalej testować, poproś o odnowienie dostępu na naszej stronie lub na Discordzie.\n\n{url}",
    ["config.access.denied"] = "Twojemu kontu odmówiono dostępu do tego serwera.\n\nPowód: {reason}\n\nJeśli uważasz, że to błąd, albo chcesz o tym porozmawiać, skontaktuj się z zespołem personelu na naszej stronie lub na Discordzie.\n\n{url}",
    ["config.access.not_ready"] = "Dziękujemy za dołączenie! Serwer wciąż się uruchamia i nie jest jeszcze gotowy, by wpuszczać graczy.\n\nZwykle trwa to mniej niż minutę. Poczekaj chwilę, a potem połącz się ponownie.\n\nJeśli problem będzie się powtarzał, daj nam znać na naszej stronie lub na Discordzie.\n\n{url}",
    ["config.ban.banned"] = "Dostęp do tego serwera jest zablokowany do {expiry}. Powód: {reason} {url}",
    ["config.ban.device"] = "Ten komputer jest zbanowany na tym serwerze. Powód: {reason} {url}",
    ["config.ban.ip"] = "Twój adres jest zbanowany na tym serwerze. Powód: {reason} {url}",
    ["config.moderation.kick"] = "Wyrzucenie przez personel. Powód: {reason}",
    ["config.workshop.kick"] = "Brakuje wymaganej zawartości serwera. Zasubskrybuj kolekcję z Workshopu pod adresem %s, a następnie połącz się ponownie.\nJeśli kolekcję już masz, upewnij się, że wszystkie dodatki są włączone.",
})
