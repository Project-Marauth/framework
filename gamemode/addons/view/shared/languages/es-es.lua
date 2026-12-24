if ( !marauth.language:Wants("es-es") ) then return end

marauth.language:Register("es-es", {
    ["view.category.appearance"] = "Apariencia",
    ["view.option.clearance.name"] = "Holgura en esquinas",
    ["view.option.clearance.description"] = "Inclina el arma y la pliega para apartarla de una pared contra la que va a chocar, y baja el cañón cuando no hay espacio delante de ella.",
    ["view.option.lens.name"] = "Campo de visión dinámico",
    ["view.option.lens.description"] = "Amplía el campo de visión al correr. Se repliega al apuntar con una mira.",
    ["view.option.motion.name"] = "Movimiento de cámara",
    ["view.option.motion.description"] = "Mueve la cámara con el cuerpo: el paso con el peso en cada pie, la respiración, la inclinación de una aceleración y la caída de un aterrizaje.",
    ["view.option.motionstrength.name"] = "Intensidad del movimiento de cámara",
    ["view.option.motionstrength.description"] = "Cuánto se desplaza la cámara. Con cero queda rígida, con uno tiene el aspecto de serie y con dos el cuerpo se mueve con más fuerza. La rotación se reduce más rápido que el desplazamiento.",
    ["view.option.muzzle.name"] = "Cámara impulsada por el arma",
    ["view.option.muzzle.description"] = "Permite que la animación que reproduce el arma en la mano mueva la cámara: un disparo la sacude, una recarga la balancea y un golpe la arrastra.",
    ["view.option.stride.name"] = "Intensidad de la zancada",
    ["view.option.stride.description"] = "Cuánto de la propia caminata llega a la cámara, aparte del resto del movimiento. Con cero, la cámara se mantiene nivelada mientras te mueves y conserva el aterrizaje y la inclinación.",
    ["view.option.weaponmotion.name"] = "Movimiento del arma",
    ["view.option.weaponmotion.description"] = "Mueve el arma con respecto a la cámara: se queda atrás al girar, resiste la zancada, cuelga por detrás del cuerpo, baja a una posición de reposo al correr y responde a un disparo, una recarga y un golpe.",
    ["view.option.weaponmotionstrength.name"] = "Intensidad del movimiento del arma",
    ["view.option.weaponmotionstrength.description"] = "Cuánto se desplaza el arma. Con cero, queda exactamente donde la colocó el arma.",
})
