if ( !marauth.language:Wants("zh-cn") ) then return end

marauth.language:Register("zh-cn", {
    ["accountlink.privilege.name"] = "无视未绑定账号限制",
    ["accountlink.privilege.description"] = "无需遵守未在平台绑定 Discord 的账号所受的角色和测验限制即可游玩。",
    ["accountlink.slots.url.one"] = "你的账号未绑定 Discord，因此只能拥有 {1} 个角色。请前往 {2} 绑定 Discord 以解锁更多角色名额。",
    ["accountlink.slots.url.other"] = "你的账号未绑定 Discord，因此只能拥有 {1} 个角色。请前往 {2} 绑定 Discord 以解锁更多角色名额。",
    ["accountlink.slots.site.one"] = "你的账号未绑定 Discord，因此只能拥有 {1} 个角色。请在我们的网站上绑定 Discord 以解锁更多角色名额。",
    ["accountlink.slots.site.other"] = "你的账号未绑定 Discord，因此只能拥有 {1} 个角色。请在我们的网站上绑定 Discord 以解锁更多角色名额。",
    ["accountlink.notice.both.url.one"] = "你的账号尚未绑定 Discord，因此只能拥有 {1} 个角色，且重新参加未通过的测验需要等待 {2} 倍时间。请前往 {3} 绑定 Discord 以解除这些限制。",
    ["accountlink.notice.both.url.other"] = "你的账号尚未绑定 Discord，因此只能拥有 {1} 个角色，且重新参加未通过的测验需要等待 {2} 倍时间。请前往 {3} 绑定 Discord 以解除这些限制。",
    ["accountlink.notice.both.site.one"] = "你的账号尚未绑定 Discord，因此只能拥有 {1} 个角色，且重新参加未通过的测验需要等待 {2} 倍时间。请在我们的网站上绑定 Discord 以解除这些限制。",
    ["accountlink.notice.both.site.other"] = "你的账号尚未绑定 Discord，因此只能拥有 {1} 个角色，且重新参加未通过的测验需要等待 {2} 倍时间。请在我们的网站上绑定 Discord 以解除这些限制。",
    ["accountlink.notice.slots.url.one"] = "你的账号尚未绑定 Discord，因此只能拥有 {1} 个角色。请前往 {2} 绑定 Discord 以解除这些限制。",
    ["accountlink.notice.slots.url.other"] = "你的账号尚未绑定 Discord，因此只能拥有 {1} 个角色。请前往 {2} 绑定 Discord 以解除这些限制。",
    ["accountlink.notice.slots.site.one"] = "你的账号尚未绑定 Discord，因此只能拥有 {1} 个角色。请在我们的网站上绑定 Discord 以解除这些限制。",
    ["accountlink.notice.slots.site.other"] = "你的账号尚未绑定 Discord，因此只能拥有 {1} 个角色。请在我们的网站上绑定 Discord 以解除这些限制。",
    ["accountlink.notice.quiz.url"] = "你的账号尚未绑定 Discord，因此重新参加未通过的测验需要等待 {1} 倍时间。请前往 {2} 绑定 Discord 以解除这些限制。",
    ["accountlink.notice.quiz.site"] = "你的账号尚未绑定 Discord，因此重新参加未通过的测验需要等待 {1} 倍时间。请在我们的网站上绑定 Discord 以解除这些限制。",
})
