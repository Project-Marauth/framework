if ( !marauth.language:Wants("ru") ) then return end

marauth.language:Register("ru", {
    ["exhaustion.category.audio"] = "Звук",
    ["exhaustion.category.interface"] = "Интерфейс",
    ["exhaustion.choice.eyeshape.one"] = "Один широкий глаз",
    ["exhaustion.choice.eyeshape.two"] = "Два глаза",
    ["exhaustion.choice.lidlook.black"] = "Просто чёрный",
    ["exhaustion.choice.lidlook.glow"] = "Мягкое тёплое свечение",
    ["exhaustion.choice.lidlook.vessels"] = "Свет и кровеносные сосуды",
    ["exhaustion.option.effects"] = "Эффекты экрана при усталости",
    ["exhaustion.option.eyeshape"] = "Форма глаз при усталости",
    ["exhaustion.option.lidlook"] = "Вид век при усталости",
    ["exhaustion.option.music"] = "Громкость музыки при усталости",
    ["exhaustion.reason.passout"] = "Вы теряете сознание от истощения.",
})
