if ( !marauth.language:Wants("uk") ) then return end

marauth.language:Register("uk", {
    ["drag.action.release.label"] = "Відпустити",
    ["drag.action.release.description"] = "Перестати тягти їх",
    ["drag.action.start.label"] = "Тягнути",
    ["drag.action.start.description"] = "Схопити їх і тягти за собою",
    ["drag.lost.grip"] = "Ви втратили хват.",
    ["drag.lost.restraint"] = "Цей гравець більше не скутий.",
    ["drag.notice.held"] = "Хтось схопив вас.",
    ["drag.notice.holding"] = "Натисніть перезарядку, щоб відпустити.",
    ["drag.refuse.busy"] = "Ви вже тягнете когось.",
    ["drag.refuse.default"] = "Ви не можете тягнути цього гравця.",
    ["drag.refuse.far"] = "Ви занадто далеко.",
    ["drag.refuse.held"] = "Цього гравця вже тримає хтось інший.",
    ["drag.refuse.movethem"] = "Зараз ви не можете переміщувати цього гравця.",
    ["drag.refuse.notrestrained"] = "Цей гравець не скутий.",
    ["drag.refuse.now"] = "Зараз ви не можете цього зробити.",
    ["drag.refuse.restrained"] = "Не можна цього робити, коли ви скуті.",
})
