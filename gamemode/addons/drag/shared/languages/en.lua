if ( !marauth.language:Wants("en") ) then return end

marauth.language:Register("en", {
    ["drag.action.release.label"] = "Let go",
    ["drag.action.release.description"] = "Stop dragging them",
    ["drag.action.start.label"] = "Drag",
    ["drag.action.start.description"] = "Take hold of them and pull them along",
    ["drag.lost.grip"] = "You lost your grip on them.",
    ["drag.lost.restraint"] = "They are no longer restrained.",
    ["drag.notice.held"] = "Someone has taken hold of you.",
    ["drag.notice.holding"] = "Press reload to let go of them.",
    ["drag.refuse.busy"] = "You are already dragging someone.",
    ["drag.refuse.default"] = "You can't drag them.",
    ["drag.refuse.far"] = "You are too far away.",
    ["drag.refuse.held"] = "Someone else has hold of them.",
    ["drag.refuse.movethem"] = "You can't move them right now.",
    ["drag.refuse.notrestrained"] = "They aren't restrained.",
    ["drag.refuse.now"] = "You can't do that right now.",
    ["drag.refuse.restrained"] = "You can't do that while restrained.",
})
