if ( !marauth.language:Wants("fr") ) then return end

marauth.language:Register("fr", {
    ["accountlink.privilege.name"] = "Contourner les limites des comptes non liés",
    ["accountlink.privilege.description"] = "Jouer sans les limites de personnages et de quiz appliquées aux comptes qui n'ont pas lié Discord sur la plateforme.",
    ["accountlink.slots.url.one"] = "Votre compte n'est pas lié à Discord, vous ne pouvez donc avoir que {1} personnage. Liez Discord sur {2} pour débloquer davantage d'emplacements de personnage.",
    ["accountlink.slots.url.other"] = "Votre compte n'est pas lié à Discord, vous ne pouvez donc avoir que {1} personnages. Liez Discord sur {2} pour débloquer davantage d'emplacements de personnage.",
    ["accountlink.slots.site.one"] = "Votre compte n'est pas lié à Discord, vous ne pouvez donc avoir que {1} personnage. Liez Discord sur notre site web pour débloquer davantage d'emplacements de personnage.",
    ["accountlink.slots.site.other"] = "Votre compte n'est pas lié à Discord, vous ne pouvez donc avoir que {1} personnages. Liez Discord sur notre site web pour débloquer davantage d'emplacements de personnage.",
    ["accountlink.notice.both.url.one"] = "Votre compte n'est pas encore lié à Discord, vous ne pouvez donc avoir que {1} personnage et vous devez attendre {2} fois plus longtemps pour repasser un quiz échoué. Liez Discord sur {3} pour lever ces limites.",
    ["accountlink.notice.both.url.other"] = "Votre compte n'est pas encore lié à Discord, vous ne pouvez donc avoir que {1} personnages et vous devez attendre {2} fois plus longtemps pour repasser un quiz échoué. Liez Discord sur {3} pour lever ces limites.",
    ["accountlink.notice.both.site.one"] = "Votre compte n'est pas encore lié à Discord, vous ne pouvez donc avoir que {1} personnage et vous devez attendre {2} fois plus longtemps pour repasser un quiz échoué. Liez Discord sur notre site web pour lever ces limites.",
    ["accountlink.notice.both.site.other"] = "Votre compte n'est pas encore lié à Discord, vous ne pouvez donc avoir que {1} personnages et vous devez attendre {2} fois plus longtemps pour repasser un quiz échoué. Liez Discord sur notre site web pour lever ces limites.",
    ["accountlink.notice.slots.url.one"] = "Votre compte n'est pas encore lié à Discord, vous ne pouvez donc avoir que {1} personnage. Liez Discord sur {2} pour lever ces limites.",
    ["accountlink.notice.slots.url.other"] = "Votre compte n'est pas encore lié à Discord, vous ne pouvez donc avoir que {1} personnages. Liez Discord sur {2} pour lever ces limites.",
    ["accountlink.notice.slots.site.one"] = "Votre compte n'est pas encore lié à Discord, vous ne pouvez donc avoir que {1} personnage. Liez Discord sur notre site web pour lever ces limites.",
    ["accountlink.notice.slots.site.other"] = "Votre compte n'est pas encore lié à Discord, vous ne pouvez donc avoir que {1} personnages. Liez Discord sur notre site web pour lever ces limites.",
    ["accountlink.notice.quiz.url"] = "Votre compte n'est pas encore lié à Discord, vous devez donc attendre {1} fois plus longtemps pour repasser un quiz échoué. Liez Discord sur {2} pour lever ces limites.",
    ["accountlink.notice.quiz.site"] = "Votre compte n'est pas encore lié à Discord, vous devez donc attendre {1} fois plus longtemps pour repasser un quiz échoué. Liez Discord sur notre site web pour lever ces limites.",
})
