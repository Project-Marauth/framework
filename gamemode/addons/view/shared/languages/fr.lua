if ( !marauth.language:Wants("fr") ) then return end

marauth.language:Register("fr", {
    ["view.category.appearance"] = "Apparence",
    ["view.option.clearance.name"] = "Dégagement dans les coins",
    ["view.option.clearance.description"] = "Incline l'arme et la rentre loin d'un mur vers lequel elle est sur le point d'être portée, et abaisse le canon lorsqu'il n'y a pas assez de place devant elle.",
    ["view.option.lens.name"] = "Champ de vision dynamique",
    ["view.option.lens.description"] = "Élargit le champ de vision en courant. Se replie lorsque vous visez avec une mire.",
    ["view.option.motion.name"] = "Mouvement de la caméra",
    ["view.option.motion.description"] = "Déplace la caméra avec le corps : une foulée avec le poids sur chaque pied, la respiration, l'inclinaison d'une accélération et le choc d'une réception.",
    ["view.option.motionstrength.name"] = "Intensité du mouvement de la caméra",
    ["view.option.motionstrength.description"] = "Jusqu'où la caméra est entraînée. Zéro la laisse rigide, un correspond au rendu livré, et deux fait davantage balloter le corps. La rotation s'atténue plus vite que le déplacement.",
    ["view.option.muzzle.name"] = "Caméra pilotée par l'arme",
    ["view.option.muzzle.description"] = "Laisse l'animation jouée par l'arme en main secouer la caméra : un tir la fait sursauter, un rechargement la fait basculer et un coup la fait suivre.",
    ["view.option.stride.name"] = "Intensité de la foulée",
    ["view.option.stride.description"] = "Quelle part de la marche elle-même atteint la caméra, en dehors du reste du mouvement. Zéro laisse la caméra à niveau pendant que vous marchez, tout en gardant la réception et l'inclinaison.",
    ["view.option.weaponmotion.name"] = "Mouvement de l'arme",
    ["view.option.weaponmotion.description"] = "Déplace l'arme par rapport à la caméra : elle traîne derrière un virage, résiste à la foulée, reste en retrait du corps, s'abaisse en position basse à la course, et réagit à un tir, un rechargement et un coup.",
    ["view.option.weaponmotionstrength.name"] = "Intensité du mouvement de l'arme",
    ["view.option.weaponmotionstrength.description"] = "Jusqu'où l'arme est entraînée. Zéro la laisse exactement là où l'arme la place.",
})
