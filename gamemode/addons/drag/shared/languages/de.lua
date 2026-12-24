if ( !marauth.language:Wants("de") ) then return end

marauth.language:Register("de", {
    ["drag.action.release.label"] = "Loslassen",
    ["drag.action.release.description"] = "Hör auf, sie zu ziehen",
    ["drag.action.start.label"] = "Ziehen",
    ["drag.action.start.description"] = "Pack sie und zieh sie mit",
    ["drag.lost.grip"] = "Du hast den Griff an ihnen verloren.",
    ["drag.lost.restraint"] = "Sie sind nicht mehr gefesselt.",
    ["drag.notice.held"] = "Jemand hat dich gepackt.",
    ["drag.notice.holding"] = "Drücke Nachladen, um sie loszulassen.",
    ["drag.refuse.busy"] = "Du ziehst bereits jemanden.",
    ["drag.refuse.default"] = "Du kannst sie nicht ziehen.",
    ["drag.refuse.far"] = "Du bist zu weit entfernt.",
    ["drag.refuse.held"] = "Jemand anderes hält sie bereits.",
    ["drag.refuse.movethem"] = "Du kannst sie gerade nicht bewegen.",
    ["drag.refuse.notrestrained"] = "Sie sind nicht gefesselt.",
    ["drag.refuse.now"] = "Das kannst du gerade nicht tun.",
    ["drag.refuse.restrained"] = "Das kannst du nicht tun, solange du gefesselt bist.",
})
