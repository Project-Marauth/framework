if ( !marauth.language:Wants("de") ) then return end

marauth.language:Register("de", {
    ["config.intro.line.welcome"] = "Willkommen im [b]Marauth[/b]-Framework.",
    ["config.intro.line.story"] = "Eine neue Geschichte beginnt...",
    ["config.dossier.subject"] = "SUBJEKT",
    ["config.dossier.location"] = "ORT",
    ["config.dossier.status"] = "STATUS",
    ["config.dossier.pending"] = "Ausstehend",
    ["config.access.not_listed"] = "Willkommen, und danke für dein Interesse am Server!\n\nWir führen gerade einen geschlossenen Playtest durch, daher können nur eingeladene Tester beitreten, und dein Konto steht noch nicht auf der Liste.\n\nWenn du mitmachen möchtest, kannst du dich auf unserer Website bewerben oder in unserem Discord nachfragen. Dort geben wir auch bekannt, wann der Server für alle geöffnet wird.\n\n{url}\nDiscord: {discord_url}",
    ["config.access.expired"] = "Willkommen zurück, und danke, dass du uns beim Testen hilfst!\n\nDein Playtest-Zugang ist am {expiry} (Serverzeit) abgelaufen, daher kannst du vorerst nicht spielen. Deine Charaktere und dein Fortschritt bleiben erhalten und warten auf dich.\n\nWenn du weiter testen möchtest, bitte auf unserer Website oder in unserem Discord um eine Verlängerung deines Zugangs.\n\n{url}",
    ["config.access.denied"] = "Dein Konto wurde der Zutritt zu diesem Server verweigert.\n\nGrund: {reason}\n\nWenn du glaubst, dass das ein Fehler ist, oder das besprechen möchtest, wende dich bitte an unser Team auf unserer Website oder in unserem Discord.\n\n{url}",
    ["config.access.not_ready"] = "Danke fürs Beitreten! Der Server fährt noch hoch und ist noch nicht ganz bereit, Spieler einzulassen.\n\nDas dauert meist weniger als eine Minute. Bitte warte kurz und verbinde dich dann erneut.\n\nTritt das weiterhin auf, gib uns auf unserer Website oder in unserem Discord Bescheid.\n\n{url}",
    ["config.ban.banned"] = "Du bist bis {expiry} von diesem Server gesperrt. Grund: {reason} {url}",
    ["config.ban.device"] = "Dieser Rechner ist von diesem Server gesperrt. Grund: {reason} {url}",
    ["config.ban.ip"] = "Deine Adresse ist von diesem Server gesperrt. Grund: {reason} {url}",
    ["config.moderation.kick"] = "Du wurdest vom Team gekickt. Grund: {reason}",
    ["config.workshop.kick"] = "Dir fehlen erforderliche Serverinhalte. Abonniere die Workshop-Sammlung unter %s und verbinde dich dann erneut.\nHast du die Sammlung bereits, stelle sicher, dass alle Addons aktiviert sind.",
})
