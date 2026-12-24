if ( !marauth.language:Wants("fr") ) then return end

marauth.language:Register("fr", {
    ["config.intro.line.welcome"] = "Bienvenue dans le framework [b]Marauth[/b].",
    ["config.intro.line.story"] = "Une nouvelle histoire commence...",
    ["config.dossier.subject"] = "SUJET",
    ["config.dossier.location"] = "LIEU",
    ["config.dossier.status"] = "STATUT",
    ["config.dossier.pending"] = "En attente",
    ["config.access.not_listed"] = "Bienvenue, et merci de votre intérêt pour le serveur !\n\nNous organisons actuellement un test fermé : seuls les testeurs invités peuvent rejoindre, et votre compte ne figure pas encore sur la liste.\n\nSi vous souhaitez participer, vous pouvez postuler sur notre site ou demander sur notre Discord. C'est aussi là que nous annonçons l'ouverture du serveur à tous.\n\n{url}\nDiscord : {discord_url}",
    ["config.access.expired"] = "Bon retour, et merci de nous aider à tester !\n\nVotre accès au test a expiré le {expiry} (heure du serveur), vous ne pouvez donc pas jouer pour le moment. Vos personnages et votre progression sont conservés et vous attendront.\n\nSi vous souhaitez continuer à tester, demandez le renouvellement de votre accès sur notre site ou sur notre Discord.\n\n{url}",
    ["config.access.denied"] = "L'accès à ce serveur a été refusé à votre compte.\n\nMotif : {reason}\n\nSi vous pensez qu'il s'agit d'une erreur, ou si vous souhaitez en discuter, contactez notre équipe de staff sur notre site ou sur notre Discord.\n\n{url}",
    ["config.access.not_ready"] = "Merci de nous avoir rejoints ! Le serveur est encore en cours de démarrage et n'est pas tout à fait prêt à accueillir des joueurs.\n\nCela prend généralement moins d'une minute. Patientez un instant, puis reconnectez-vous.\n\nSi cela se reproduit, prévenez-nous sur notre site ou sur notre Discord.\n\n{url}",
    ["config.ban.banned"] = "Vous êtes banni de ce serveur jusqu'au {expiry}. Motif : {reason} {url}",
    ["config.ban.device"] = "Cet appareil est banni de ce serveur. Motif : {reason} {url}",
    ["config.ban.ip"] = "Votre adresse est bannie de ce serveur. Motif : {reason} {url}",
    ["config.moderation.kick"] = "Vous avez été expulsé par le staff. Motif : {reason}",
    ["config.workshop.kick"] = "Il vous manque du contenu requis par le serveur. Abonnez-vous à la collection Workshop sur %s, puis reconnectez-vous.\nSi vous avez déjà la collection, vérifiez que tous les addons sont activés.",
})
