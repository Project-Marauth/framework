if ( !marauth.language:Wants("ru") ) then return end

marauth.language:Register("ru", {
    ["view.category.appearance"] = "Внешний вид",
    ["view.option.clearance.name"] = "Зазор у стены",
    ["view.option.clearance.description"] = "Наклоняет и отводит оружие от стены, в которую оно вот-вот упрётся, и опускает ствол, если перед ним нет места.",
    ["view.option.lens.name"] = "Динамическое поле зрения",
    ["view.option.lens.description"] = "Расширяет поле зрения при беге. Убирается, когда вы прицеливаетесь.",
    ["view.option.motion.name"] = "Движение камеры",
    ["view.option.motion.description"] = "Двигает камеру вместе с телом: шаг с весом на каждой ноге, дыхание, наклон при ускорении и провал при приземлении.",
    ["view.option.motionstrength.name"] = "Сила движения камеры",
    ["view.option.motionstrength.description"] = "Насколько сильно камеру уносит движением. 0: камера неподвижна, 1: стандартный вид, 2: тело трясёт сильнее. Поворот затихает быстрее, чем движение.",
    ["view.option.muzzle.name"] = "Камера от оружия",
    ["view.option.muzzle.description"] = "Позволяет анимации оружия в руках трясти камеру: выстрел отдаёт, перезарядка раскачивает, замах тянет за собой.",
    ["view.option.stride.name"] = "Сила шага",
    ["view.option.stride.description"] = "Насколько сам шаг передаётся камере, помимо остального движения. 0: камера ровная при ходьбе, но приземление и наклон сохраняются.",
    ["view.option.weaponmotion.name"] = "Движение оружия",
    ["view.option.weaponmotion.description"] = "Двигает оружие относительно камеры: оно отстаёт при повороте, сопротивляется шагу, отстаёт за телом, опускается в низкую готовность при беге и реагирует на выстрел, перезарядку и замах.",
    ["view.option.weaponmotionstrength.name"] = "Сила движения оружия",
    ["view.option.weaponmotionstrength.description"] = "Насколько далеко оружие уносит движением. 0: оружие остаётся ровно там, где его поставила анимация.",
})
