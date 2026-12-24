if ( !marauth.language:Wants("zh-cn") ) then return end

marauth.language:Register("zh-cn", {
    ["drag.action.release.label"] = "松开",
    ["drag.action.release.description"] = "停止拖拽他们",
    ["drag.action.start.label"] = "拖拽",
    ["drag.action.start.description"] = "抓住他们并拉着走",
    ["drag.lost.grip"] = "你松开了对他们的抓握。",
    ["drag.lost.restraint"] = "他们已不再被束缚。",
    ["drag.notice.held"] = "有人抓住了你。",
    ["drag.notice.holding"] = "按装填键即可松开他们。",
    ["drag.refuse.busy"] = "你已经在拖拽某人了。",
    ["drag.refuse.default"] = "你无法拖拽他们。",
    ["drag.refuse.far"] = "你离得太远了。",
    ["drag.refuse.held"] = "已有其他人抓住了他们。",
    ["drag.refuse.movethem"] = "你现在无法移动他们。",
    ["drag.refuse.notrestrained"] = "他们没有被束缚。",
    ["drag.refuse.now"] = "你现在无法这样做。",
    ["drag.refuse.restrained"] = "你被束缚时无法这样做。",
})
