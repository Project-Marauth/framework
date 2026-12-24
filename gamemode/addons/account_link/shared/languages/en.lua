if ( !marauth.language:Wants("en") ) then return end

marauth.language:Register("en", {
    ["accountlink.privilege.name"] = "Bypass Unlinked Account Limits",
    ["accountlink.privilege.description"] = "Play without the character and quiz limits held against accounts that have not linked Discord on the platform.",
    ["accountlink.slots.url.one"] = "Your account is not linked to Discord, so you can only have {1} character. Link Discord at {2} to unlock more character slots.",
    ["accountlink.slots.url.other"] = "Your account is not linked to Discord, so you can only have {1} characters. Link Discord at {2} to unlock more character slots.",
    ["accountlink.slots.site.one"] = "Your account is not linked to Discord, so you can only have {1} character. Link Discord on our website to unlock more character slots.",
    ["accountlink.slots.site.other"] = "Your account is not linked to Discord, so you can only have {1} characters. Link Discord on our website to unlock more character slots.",
    ["accountlink.notice.both.url.one"] = "Your account is not linked to Discord yet, so you can only have {1} character and you wait {2} times as long to retake a failed quiz. Link Discord at {3} to lift these limits.",
    ["accountlink.notice.both.url.other"] = "Your account is not linked to Discord yet, so you can only have {1} characters and you wait {2} times as long to retake a failed quiz. Link Discord at {3} to lift these limits.",
    ["accountlink.notice.both.site.one"] = "Your account is not linked to Discord yet, so you can only have {1} character and you wait {2} times as long to retake a failed quiz. Link Discord on our website to lift these limits.",
    ["accountlink.notice.both.site.other"] = "Your account is not linked to Discord yet, so you can only have {1} characters and you wait {2} times as long to retake a failed quiz. Link Discord on our website to lift these limits.",
    ["accountlink.notice.slots.url.one"] = "Your account is not linked to Discord yet, so you can only have {1} character. Link Discord at {2} to lift these limits.",
    ["accountlink.notice.slots.url.other"] = "Your account is not linked to Discord yet, so you can only have {1} characters. Link Discord at {2} to lift these limits.",
    ["accountlink.notice.slots.site.one"] = "Your account is not linked to Discord yet, so you can only have {1} character. Link Discord on our website to lift these limits.",
    ["accountlink.notice.slots.site.other"] = "Your account is not linked to Discord yet, so you can only have {1} characters. Link Discord on our website to lift these limits.",
    ["accountlink.notice.quiz.url"] = "Your account is not linked to Discord yet, so you wait {1} times as long to retake a failed quiz. Link Discord at {2} to lift these limits.",
    ["accountlink.notice.quiz.site"] = "Your account is not linked to Discord yet, so you wait {1} times as long to retake a failed quiz. Link Discord on our website to lift these limits.",
})
