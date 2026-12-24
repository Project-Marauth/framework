if ( !marauth.language:Wants("ru") ) then return end

marauth.language:Register("ru", {
    ["drag.action.release.label"] = "Отпустить",
    ["drag.action.release.description"] = "Перестать тащить человека",
    ["drag.action.start.label"] = "Тащить",
    ["drag.action.start.description"] = "Схватить человека и тащить за собой",
    ["drag.lost.grip"] = "Хватка сорвалась.",
    ["drag.lost.restraint"] = "Связывания больше нет.",
    ["drag.notice.held"] = "Вас кто-то схватил.",
    ["drag.notice.holding"] = "Нажмите перезарядку, чтобы отпустить человека.",
    ["drag.refuse.busy"] = "Вы уже тащите кого-то.",
    ["drag.refuse.default"] = "Вы не можете тащить этого человека.",
    ["drag.refuse.far"] = "Вы слишком далеко.",
    ["drag.refuse.held"] = "Уже занято другим игроком.",
    ["drag.refuse.movethem"] = "Сейчас нельзя двигать этого человека.",
    ["drag.refuse.notrestrained"] = "Связывания нет.",
    ["drag.refuse.now"] = "Сейчас нельзя этого сделать.",
    ["drag.refuse.restrained"] = "Вы не можете этого сделать, пока связаны.",
})
