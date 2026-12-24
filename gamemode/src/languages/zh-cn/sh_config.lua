if ( !marauth.language:Wants("zh-cn") ) then return end

marauth.language:Register("zh-cn", {
    ["config.intro.line.welcome"] = "欢迎来到 [b]Marauth[/b] 框架。",
    ["config.intro.line.story"] = "一个新的故事开始了……",
    ["config.dossier.subject"] = "对象",
    ["config.dossier.location"] = "位置",
    ["config.dossier.status"] = "状态",
    ["config.dossier.pending"] = "待定",
    ["config.access.not_listed"] = "欢迎，也感谢你对本服务器感兴趣！\n\n我们目前正在进行封闭测试，因此只有受邀的测试者可以加入，而你的账号尚未在名单上。\n\n如果你想参与，可以在我们的网站上申请，或在 Discord 中询问。我们也会在那里宣布服务器何时向所有人开放。\n\n{url}\nDiscord：{discord_url}",
    ["config.access.expired"] = "欢迎回来，也感谢你帮助我们测试！\n\n你的测试资格已于 {expiry}（服务器时间）到期，因此目前无法游玩。你的角色和进度都已保留，并会等待你回来。\n\n如果你想继续测试，请在我们的网站或 Discord 中申请续期。\n\n{url}",
    ["config.access.denied"] = "你的账号已被拒绝进入本服务器。\n\n原因：{reason}\n\n如果你认为这是误会，或者想谈一谈，请通过我们的网站或 Discord 与工作人员团队联系。\n\n{url}",
    ["config.access.not_ready"] = "感谢加入！服务器仍在启动中，还不能让玩家进入。\n\n这通常不到一分钟。请稍候片刻，然后重新连接。\n\n如果此情况持续出现，请通过我们的网站或 Discord 告诉我们。\n\n{url}",
    ["config.ban.banned"] = "你已被禁止进入本服务器，直至 {expiry}。原因：{reason} {url}",
    ["config.ban.device"] = "此设备已被禁止进入本服务器。原因：{reason} {url}",
    ["config.ban.ip"] = "你的地址已被禁止进入本服务器。原因：{reason} {url}",
    ["config.moderation.kick"] = "你已被工作人员踢出。原因：{reason}",
    ["config.workshop.kick"] = "你缺少服务器所需的内容。请在 %s 订阅 Workshop 合集，然后重新连接。\n如果你已经拥有该合集，请确保所有插件都已启用。",
})
