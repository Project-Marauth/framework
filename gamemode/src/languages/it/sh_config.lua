if ( !marauth.language:Wants("it") ) then return end

marauth.language:Register("it", {
    ["config.intro.line.welcome"] = "Benvenuto nel framework [b]Marauth[/b].",
    ["config.intro.line.story"] = "Una nuova storia comincia...",
    ["config.dossier.subject"] = "SOGGETTO",
    ["config.dossier.location"] = "POSIZIONE",
    ["config.dossier.status"] = "STATO",
    ["config.dossier.pending"] = "In attesa",
    ["config.access.not_listed"] = "Benvenuto, e grazie per l'interesse verso il server!\n\nAl momento è in corso un playtest chiuso, quindi possono entrare solo i tester invitati, e il tuo account non è ancora nell'elenco.\n\nSe vuoi partecipare, puoi candidarti sul nostro sito o chiedere nel nostro Discord. È lì che annunciamo anche l'apertura del server a tutti.\n\n{url}\nDiscord: {discord_url}",
    ["config.access.expired"] = "Bentornato, e grazie per aiutarci a testare!\n\nIl tuo accesso al playtest è scaduto il {expiry} (ora del server), quindi per ora non puoi giocare. I tuoi personaggi e i tuoi progressi sono conservati e ti aspettano.\n\nSe vuoi continuare a testare, chiedi il rinnovo del tuo accesso sul nostro sito o nel nostro Discord.\n\n{url}",
    ["config.access.denied"] = "Al tuo account è stato negato l'accesso a questo server.\n\nMotivo: {reason}\n\nSe ritieni che sia un errore, o vuoi parlarne, contatta il nostro staff sul sito o nel nostro Discord.\n\n{url}",
    ["config.access.not_ready"] = "Grazie per essere entrato! Il server è ancora in avvio e non è ancora pronto a far entrare i giocatori.\n\nDi solito ci vuole meno di un minuto. Attendi un momento, poi riconnettiti.\n\nSe succede di nuovo, facci sapere sul nostro sito o nel nostro Discord.\n\n{url}",
    ["config.ban.banned"] = "Sei bannato da questo server fino al {expiry}. Motivo: {reason} {url}",
    ["config.ban.device"] = "Questo dispositivo è bannato da questo server. Motivo: {reason} {url}",
    ["config.ban.ip"] = "Il tuo indirizzo è bannato da questo server. Motivo: {reason} {url}",
    ["config.moderation.kick"] = "Sei stato espulso dallo staff. Motivo: {reason}",
    ["config.workshop.kick"] = "Ti mancano contenuti richiesti dal server. Iscriviti alla collezione del Workshop su %s, poi riconnettiti.\nSe hai già la collezione, assicurati che tutti gli addon siano attivi.",
})
