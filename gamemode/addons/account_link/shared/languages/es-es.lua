if ( !marauth.language:Wants("es-es") ) then return end

marauth.language:Register("es-es", {
    ["accountlink.privilege.name"] = "Omitir límites de cuentas sin vincular",
    ["accountlink.privilege.description"] = "Jugar sin los límites de personajes y exámenes que se aplican a las cuentas que no han vinculado Discord en la plataforma.",
    ["accountlink.slots.url.one"] = "Tu cuenta no está vinculada a Discord, así que solo puedes tener {1} personaje. Vincula Discord en {2} para desbloquear más ranuras de personaje.",
    ["accountlink.slots.url.other"] = "Tu cuenta no está vinculada a Discord, así que solo puedes tener {1} personajes. Vincula Discord en {2} para desbloquear más ranuras de personaje.",
    ["accountlink.slots.site.one"] = "Tu cuenta no está vinculada a Discord, así que solo puedes tener {1} personaje. Vincula Discord en nuestra web para desbloquear más ranuras de personaje.",
    ["accountlink.slots.site.other"] = "Tu cuenta no está vinculada a Discord, así que solo puedes tener {1} personajes. Vincula Discord en nuestra web para desbloquear más ranuras de personaje.",
    ["accountlink.notice.both.url.one"] = "Tu cuenta aún no está vinculada a Discord, así que solo puedes tener {1} personaje y esperas {2} veces más para repetir un examen suspendido. Vincula Discord en {3} para levantar estos límites.",
    ["accountlink.notice.both.url.other"] = "Tu cuenta aún no está vinculada a Discord, así que solo puedes tener {1} personajes y esperas {2} veces más para repetir un examen suspendido. Vincula Discord en {3} para levantar estos límites.",
    ["accountlink.notice.both.site.one"] = "Tu cuenta aún no está vinculada a Discord, así que solo puedes tener {1} personaje y esperas {2} veces más para repetir un examen suspendido. Vincula Discord en nuestra web para levantar estos límites.",
    ["accountlink.notice.both.site.other"] = "Tu cuenta aún no está vinculada a Discord, así que solo puedes tener {1} personajes y esperas {2} veces más para repetir un examen suspendido. Vincula Discord en nuestra web para levantar estos límites.",
    ["accountlink.notice.slots.url.one"] = "Tu cuenta aún no está vinculada a Discord, así que solo puedes tener {1} personaje. Vincula Discord en {2} para levantar estos límites.",
    ["accountlink.notice.slots.url.other"] = "Tu cuenta aún no está vinculada a Discord, así que solo puedes tener {1} personajes. Vincula Discord en {2} para levantar estos límites.",
    ["accountlink.notice.slots.site.one"] = "Tu cuenta aún no está vinculada a Discord, así que solo puedes tener {1} personaje. Vincula Discord en nuestra web para levantar estos límites.",
    ["accountlink.notice.slots.site.other"] = "Tu cuenta aún no está vinculada a Discord, así que solo puedes tener {1} personajes. Vincula Discord en nuestra web para levantar estos límites.",
    ["accountlink.notice.quiz.url"] = "Tu cuenta aún no está vinculada a Discord, así que esperas {1} veces más para repetir un examen suspendido. Vincula Discord en {2} para levantar estos límites.",
    ["accountlink.notice.quiz.site"] = "Tu cuenta aún no está vinculada a Discord, así que esperas {1} veces más para repetir un examen suspendido. Vincula Discord en nuestra web para levantar estos límites.",
})
