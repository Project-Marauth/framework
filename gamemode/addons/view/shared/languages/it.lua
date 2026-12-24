if ( !marauth.language:Wants("it") ) then return end

marauth.language:Register("it", {
    ["view.category.appearance"] = "Aspetto",
    ["view.option.clearance.name"] = "Spazio agli angoli",
    ["view.option.clearance.description"] = "Inclina e ritrae l'arma lontano da una parete in cui sta per essere portata, e abbassa la canna quando non c'è spazio davanti.",
    ["view.option.lens.name"] = "Campo visivo dinamico",
    ["view.option.lens.description"] = "Allarga il campo visivo mentre corri. Si ritrae quando miri con un mirino.",
    ["view.option.motion.name"] = "Movimento della camera",
    ["view.option.motion.description"] = "Muove la camera insieme al corpo: il passo con il peso su ciascun piede, il respiro, l'inclinazione in accelerazione e l'abbassamento all'atterraggio.",
    ["view.option.motionstrength.name"] = "Intensità del movimento della camera",
    ["view.option.motionstrength.description"] = "Quanto la camera viene trascinata dal movimento. Zero la lascia rigida, uno è l'aspetto predefinito, e due scuote il corpo con più forza. La rotazione si attenua più in fretta del movimento.",
    ["view.option.muzzle.name"] = "Camera guidata dall'arma",
    ["view.option.muzzle.description"] = "Lascia che l'animazione dell'arma in mano muova la camera: un colpo fa sobbalzare, una ricarica oscilla e un fendente trascina.",
    ["view.option.stride.name"] = "Intensità del passo",
    ["view.option.stride.description"] = "Quanto del passo stesso arriva alla camera, oltre al resto del movimento. Zero mantiene la camera livellata mentre ti muovi e conserva l'atterraggio e l'inclinazione.",
    ["view.option.weaponmotion.name"] = "Movimento dell'arma",
    ["view.option.weaponmotion.description"] = "Muove l'arma rispetto alla camera: segue con ritardo una svolta, oppone resistenza al passo, resta indietro rispetto al corpo, scende in posizione bassa di pronto mentre corri e reagisce a un colpo, a una ricarica e a un fendente.",
    ["view.option.weaponmotionstrength.name"] = "Intensità del movimento dell'arma",
    ["view.option.weaponmotionstrength.description"] = "Quanto l'arma viene trascinata. Zero la lascia esattamente dove l'ha messa l'arma.",
})
