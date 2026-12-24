if ( !marauth.language:Wants("zh-cn") ) then return end

marauth.language:Register("zh-cn", {
    ["needs.hunger"] = "饥饿",
    ["needs.hunger.fine"] = "饱足",
    ["needs.hunger.low"] = "饥饿",
    ["needs.hunger.critical"] = "饥肠辘辘",
    ["needs.hunger.empty"] = "挨饿",
    ["needs.thirst"] = "口渴",
    ["needs.thirst.fine"] = "水分充足",
    ["needs.thirst.low"] = "口渴",
    ["needs.thirst.critical"] = "口干舌燥",
    ["needs.thirst.empty"] = "脱水",
    ["needs.rest"] = "休息",
    ["needs.rest.fine"] = "精力充沛",
    ["needs.rest.low"] = "疲倦",
    ["needs.rest.critical"] = "筋疲力尽",
    ["needs.rest.empty"] = "极度缺觉",
})
