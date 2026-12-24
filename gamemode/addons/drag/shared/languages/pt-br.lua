if ( !marauth.language:Wants("pt-br") ) then return end

marauth.language:Register("pt-br", {
    ["drag.action.release.label"] = "Soltar",
    ["drag.action.release.description"] = "Parar de arrastar a pessoa",
    ["drag.action.start.label"] = "Arrastar",
    ["drag.action.start.description"] = "Segure a pessoa e a arraste junto",
    ["drag.lost.grip"] = "Você perdeu o controle da pessoa.",
    ["drag.lost.restraint"] = "A pessoa não está mais contida.",
    ["drag.notice.held"] = "Alguém segurou você.",
    ["drag.notice.holding"] = "Pressione recarregar para soltar a pessoa.",
    ["drag.refuse.busy"] = "Você já está arrastando alguém.",
    ["drag.refuse.default"] = "Você não pode arrastar a pessoa.",
    ["drag.refuse.far"] = "Você está longe demais.",
    ["drag.refuse.held"] = "Outra pessoa já está segurando-a.",
    ["drag.refuse.movethem"] = "Você não pode movê-la agora.",
    ["drag.refuse.notrestrained"] = "A pessoa não está contida.",
    ["drag.refuse.now"] = "Você não pode fazer isso agora.",
    ["drag.refuse.restrained"] = "Você não pode fazer isso sob contenção.",
})
