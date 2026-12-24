if ( !marauth.language:Wants("zh-cn") ) then return end

marauth.language:Register("zh-cn", {
    ["scoreboard.players"] = "玩家：{1}/{2}",
    ["scoreboard.version"] = "版本：{1}",
    ["scoreboard.unknown"] = "未知",
    ["scoreboard.nav.website"] = "网站",
    ["scoreboard.menu.copy_steam_name"] = "复制 Steam 名称",
    ["scoreboard.menu.copy_character_name"] = "复制角色名",
    ["scoreboard.menu.copy_steamid"] = "复制 SteamID",
    ["scoreboard.menu.copy_steamid64"] = "复制 SteamID64",
    ["scoreboard.menu.open_profile"] = "打开 Steam 个人资料",
    ["scoreboard.menu.cancel"] = "取消",
    ["scoreboard.faction.none"] = "无阵营",
    ["scoreboard.group.user"] = "用户",
    ["scoreboard.bot"] = "机器人",
})
