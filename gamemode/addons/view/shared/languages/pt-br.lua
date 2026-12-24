if ( !marauth.language:Wants("pt-br") ) then return end

marauth.language:Register("pt-br", {
    ["view.category.appearance"] = "Aparência",
    ["view.option.clearance.name"] = "Folga nas esquinas",
    ["view.option.clearance.description"] = "Inclina a arma e a afasta de uma parede em que ela está prestes a ser levada, e abaixa o cano quando não há espaço à frente dela.",
    ["view.option.lens.name"] = "Campo de visão dinâmico",
    ["view.option.lens.description"] = "Amplia o campo de visão ao correr. Recolhe-se quando você mira com uma mira.",
    ["view.option.motion.name"] = "Movimento da câmera",
    ["view.option.motion.description"] = "Move a câmera junto com o corpo: a passada com peso em cada pé, a respiração, a inclinação de uma aceleração e o tranco de uma aterrissagem.",
    ["view.option.motionstrength.name"] = "Intensidade do movimento da câmera",
    ["view.option.motionstrength.description"] = "Quanto a câmera é carregada pelo movimento. Zero a deixa rígida, um é o visual padrão, e dois sacode o corpo com mais força. A rotação diminui mais rápido que o deslocamento.",
    ["view.option.muzzle.name"] = "Câmera guiada pela arma",
    ["view.option.muzzle.description"] = "Permite que a animação que a arma em mãos está tocando balance a câmera: um tiro dá coice, uma recarga oscila e um golpe arrasta.",
    ["view.option.stride.name"] = "Intensidade da passada",
    ["view.option.stride.description"] = "Quanto da própria caminhada chega à câmera, além do restante do movimento. Com zero, a câmera fica nivelada ao se mover e mantém a aterrissagem e a inclinação.",
    ["view.option.weaponmotion.name"] = "Movimento da arma",
    ["view.option.weaponmotion.description"] = "Move a arma em relação à câmera: ela fica para trás numa curva, resiste à passada, pende atrás do corpo, abaixa para uma posição baixa ao correr e reage a um tiro, a uma recarga e a um golpe.",
    ["view.option.weaponmotionstrength.name"] = "Intensidade do movimento da arma",
    ["view.option.weaponmotionstrength.description"] = "Quanto a arma é carregada. Zero a deixa exatamente onde a própria arma a colocou.",
})
