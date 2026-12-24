if ( !marauth.language:Wants("zh-cn") ) then return end

marauth.language:Register("zh-cn", {
    ["spawn.title"] = "选择出生点",
    ["spawn.zone.count.one"] = "{1} 个位置",
    ["spawn.zone.count.other"] = "{1} 个位置",
    ["spawn.noZones.faction"] = "你的阵营在 {1} 上没有出生区域。",
    ["spawn.command.noPermission"] = "[marauth.spawn] 你没有权限运行此命令。",
    ["spawn.command.targetMissing"] = "[marauth.spawn] 找不到目标玩家。",
    ["spawn.command.noZones"] = "[marauth.spawn] {1} 在 {2} 上没有出生区域。",
    ["spawn.refuse.expired"] = "你的出生点选择已过期。",
    ["spawn.refuse.noLongerCurrent"] = "该出生点选择已不再有效。",
    ["spawn.refuse.malformed"] = "出生点选择格式错误。",
    ["spawn.refuse.notPlaying"] = "你没有在扮演角色。",
    ["spawn.refuse.notAvailable"] = "该出生点对你不可用。",
    ["spawn.refuse.unresolved"] = "无法确定该出生点。",
    ["spawn.chosen"] = "已为你选择了一个出生点。",
})
