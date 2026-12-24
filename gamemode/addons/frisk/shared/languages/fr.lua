if ( !marauth.language:Wants("fr") ) then return end

marauth.language:Register("fr", {
    ["frisk.action.search.label"] = "Fouiller",
    ["frisk.action.search.description"] = "Fouillez ce qu'ils transportent",
    ["frisk.error.search"] = "Une erreur est survenue pendant la fouille.",
    ["frisk.interaction.searching"] = "Fouille...",
    ["frisk.notice.searched"] = "Quelqu'un vous fouille.",
    ["frisk.refuse.default"] = "Vous ne pouvez pas les fouiller.",
    ["frisk.refuse.deposit"] = "Vous ne pouvez rien leur mettre.",
    ["frisk.refuse.far"] = "Vous êtes trop loin.",
    ["frisk.refuse.issued"] = "Le matériel fourni ne peut pas être pris.",
    ["frisk.refuse.notrestrained"] = "Ils ne sont pas entravés.",
    ["frisk.refuse.now"] = "Vous ne pouvez pas faire cela pour le moment.",
    ["frisk.refuse.restrained"] = "Vous ne pouvez pas faire cela en étant entravé.",
    ["frisk.refuse.take"] = "Cela ne peut pas leur être pris.",
    ["frisk.storage.name"] = "Effets personnels",
    ["frisk.storage.title"] = "EFFETS PERSONNELS",
    ["frisk.subject.label"] = "Fouille",
    ["frisk.subject.note"] = "Ces objets sont encore sur eux, pas sur vous. Faites glisser un objet dans votre inventaire pour le prendre.",
    ["frisk.subject.unknown"] = "Inconnu",
    ["frisk.uncuff.default"] = "Vous ne pouvez pas les démenotter.",
    ["frisk.uncuff.notcuffed"] = "Ils ne sont pas menottés.",
})
