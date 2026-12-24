if ( !marauth.language:Wants("es-es") ) then return end

marauth.language:Register("es-es", {
    ["config.intro.line.welcome"] = "Bienvenido al framework [b]Marauth[/b].",
    ["config.intro.line.story"] = "Comienza una nueva historia...",
    ["config.dossier.subject"] = "SUJETO",
    ["config.dossier.location"] = "UBICACIÓN",
    ["config.dossier.status"] = "ESTADO",
    ["config.dossier.pending"] = "Pendiente",
    ["config.access.not_listed"] = "Bienvenido, y gracias por tu interés en el servidor.\n\nAhora mismo hay una prueba cerrada, así que solo pueden unirse los probadores invitados, y tu cuenta todavía no figura en la lista.\n\nSi quieres participar, puedes solicitarlo en nuestra web o preguntar en nuestro Discord. Allí también anunciamos cuándo se abre el servidor a todo el mundo.\n\n{url}\nDiscord: {discord_url}",
    ["config.access.expired"] = "Bienvenido de nuevo, y gracias por ayudarnos a probar.\n\nTu acceso de prueba caducó el {expiry} (hora del servidor), así que por ahora no puedes jugar. Tus personajes y tu progreso se conservan y te esperarán.\n\nSi quieres seguir probando, pide que renueven tu acceso en nuestra web o en nuestro Discord.\n\n{url}",
    ["config.access.denied"] = "Tu cuenta tiene denegado el acceso a este servidor.\n\nMotivo: {reason}\n\nSi crees que es un error, o quieres hablarlo, ponte en contacto con nuestro equipo de staff en la web o en nuestro Discord.\n\n{url}",
    ["config.access.not_ready"] = "¡Gracias por entrar! El servidor todavía se está iniciando y aún no está listo para dejar pasar a jugadores.\n\nNormalmente tarda menos de un minuto. Espera un momento y vuelve a conectarte.\n\nSi esto sigue pasando, avísanos en nuestra web o en nuestro Discord.\n\n{url}",
    ["config.ban.banned"] = "Estás baneado de este servidor hasta {expiry}. Motivo: {reason} {url}",
    ["config.ban.device"] = "Este equipo está baneado de este servidor. Motivo: {reason} {url}",
    ["config.ban.ip"] = "Tu dirección está baneada de este servidor. Motivo: {reason} {url}",
    ["config.moderation.kick"] = "El staff te ha expulsado. Motivo: {reason}",
    ["config.workshop.kick"] = "Te falta contenido obligatorio del servidor. Suscríbete a la colección del Workshop en %s y vuelve a conectarte.\nSi ya tienes la colección, asegúrate de que todos los addons estén activados.",
})
