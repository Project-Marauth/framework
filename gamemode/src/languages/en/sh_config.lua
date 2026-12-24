if ( !marauth.language:Wants("en") ) then return end

marauth.language:Register("en", {
    ["config.intro.line.welcome"] = "Welcome to the [b]Marauth[/b] framework.",
    ["config.intro.line.story"] = "A new story begins...",
    ["config.dossier.subject"] = "SUBJECT",
    ["config.dossier.location"] = "LOCATION",
    ["config.dossier.status"] = "STATUS",
    ["config.dossier.pending"] = "Pending",
    ["config.access.not_listed"] = "Welcome, and thank you for your interest in the server!\n\nWe are running a closed playtest right now, so only invited testers can join, and your account is not on the list yet.\n\nIf you would like to take part, you can apply on our website or ask in our Discord. That is also where we announce when the server opens to everyone.\n\n{url}\nDiscord: {discord_url}",
    ["config.access.expired"] = "Welcome back, and thank you for helping us test!\n\nYour playtest access ran out on {expiry} (server time), so you cannot play for now. Your characters and progress are kept and will be waiting for you.\n\nIf you would like to keep testing, ask for your access to be renewed on our website or in our Discord.\n\n{url}",
    ["config.access.denied"] = "Your account has been denied access to this server.\n\nReason: {reason}\n\nIf you believe this is a mistake, or you would like to talk it through, please reach out to our staff team on our website or in our Discord.\n\n{url}",
    ["config.access.not_ready"] = "Thanks for joining! The server is still starting up and is not quite ready to let players in.\n\nThis usually takes less than a minute. Please wait a moment, then reconnect.\n\nIf this keeps happening, let us know on our website or in our Discord.\n\n{url}",
    ["config.ban.banned"] = "You are banned from this server until {expiry}. Reason: {reason} {url}",
    ["config.ban.device"] = "This machine is banned from this server. Reason: {reason} {url}",
    ["config.ban.ip"] = "Your address is banned from this server. Reason: {reason} {url}",
    ["config.moderation.kick"] = "You were kicked by staff. Reason: {reason}",
    ["config.workshop.kick"] = "You are missing required server content. Subscribe to the workshop collection at %s, then reconnect.\nIf you already have the collection, ensure all addons are enabled.",
})
