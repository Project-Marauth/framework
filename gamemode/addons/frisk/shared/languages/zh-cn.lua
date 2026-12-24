if ( !marauth.language:Wants("zh-cn") ) then return end

marauth.language:Register("zh-cn", {
    ["frisk.action.search.label"] = "搜身",
    ["frisk.action.search.description"] = "翻查他们携带的东西",
    ["frisk.error.search"] = "搜身时出了点问题。",
    ["frisk.interaction.searching"] = "正在搜身……",
    ["frisk.notice.searched"] = "有人正在搜你的身。",
    ["frisk.refuse.default"] = "你无法搜他们的身。",
    ["frisk.refuse.deposit"] = "你无法把任何东西放到他们身上。",
    ["frisk.refuse.far"] = "你离得太远了。",
    ["frisk.refuse.issued"] = "配发的装备无法被拿走。",
    ["frisk.refuse.notrestrained"] = "他们没有被束缚。",
    ["frisk.refuse.now"] = "你现在无法这样做。",
    ["frisk.refuse.restrained"] = "你被束缚时无法这样做。",
    ["frisk.refuse.take"] = "无法从他们身上拿走这个。",
    ["frisk.storage.name"] = "随身物品",
    ["frisk.storage.title"] = "随身物品",
    ["frisk.subject.label"] = "搜身中",
    ["frisk.subject.note"] = "这些物品仍在他们身上，而不在你身上。将其拖入你的物品栏即可取走。",
    ["frisk.subject.unknown"] = "未知",
    ["frisk.uncuff.default"] = "你无法为他们解开手铐。",
    ["frisk.uncuff.notcuffed"] = "他们没有戴手铐。",
})
