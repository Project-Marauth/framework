if ( !marauth.language:Wants("es-es") ) then return end

marauth.language:Register("es-es", {
    ["performance.category.interface"] = "Interfaz",
    ["performance.option.offer"] = "Ofrecer modo de rendimiento",
    ["performance.option.offer.description"] = "Sugiere ajustes más ligeros cuando el juego sigue yendo lento.",
    ["performance.list.and"] = "{1} y {2}",
    ["performance.list.comma"] = "{1}, {2}",
    ["performance.offer.title"] = "Tasa de fotogramas baja",
    ["performance.offer.body"] = "Tu juego ha estado funcionando a unos {1} fotogramas por segundo. El modo de rendimiento reduce lo que más penaliza a los equipos más lentos: {2}. Puedes cambiar cualquiera de estos ajustes más adelante en Ajustes del menú F1.",
    ["performance.offer.keep"] = "Mantener mis ajustes",
    ["performance.offer.accept"] = "Usar modo de rendimiento",
    ["performance.notice.later"] = "El modo de rendimiento puede activarse más tarde en Ajustes del menú F1.",
    ["performance.notice.on"] = "El modo de rendimiento está activado. Cambia cualquiera de estos ajustes en Ajustes del menú F1.",
})
