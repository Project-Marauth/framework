if ( !marauth.language:Wants("tr") ) then return end

marauth.language:Register("tr", {
    ["drag.action.release.label"] = "Bırak",
    ["drag.action.release.description"] = "Onları sürüklemeyi bırakın",
    ["drag.action.start.label"] = "Sürükle",
    ["drag.action.start.description"] = "Onlara tutunun ve çekin",
    ["drag.lost.grip"] = "Onları tutuşunuzu kaybettiniz.",
    ["drag.lost.restraint"] = "Artık kısıtlı değiller.",
    ["drag.notice.held"] = "Birisi sizi tuttu.",
    ["drag.notice.holding"] = "Bırakmak için şarjör değiştirme tuşuna basın.",
    ["drag.refuse.busy"] = "Zaten birini sürüklüyorsunuz.",
    ["drag.refuse.default"] = "Onları sürükleyemezsiniz.",
    ["drag.refuse.far"] = "Çok uzaktasınız.",
    ["drag.refuse.held"] = "Onları başka biri tutuyor.",
    ["drag.refuse.movethem"] = "Şu anda onları hareket ettiremezsiniz.",
    ["drag.refuse.notrestrained"] = "Kısıtlı değiller.",
    ["drag.refuse.now"] = "Şu anda bunu yapamazsınız.",
    ["drag.refuse.restrained"] = "Kısıtlıyken bunu yapamazsınız.",
})
