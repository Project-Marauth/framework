if ( !marauth.language:Wants("uk") ) then return end

marauth.language:Register("uk", {
    ["view.category.appearance"] = "Вигляд",
    ["view.option.clearance.name"] = "Відступ біля стіни",
    ["view.option.clearance.description"] = "Нахиляє зброю й відводить її від стіни, в яку її збираються пронести, і опускає ствол, коли перед ним немає місця.",
    ["view.option.lens.name"] = "Динамічне поле зору",
    ["view.option.lens.description"] = "Розширює поле зору на бігу. Згортається, коли ви прицілюєтеся.",
    ["view.option.motion.name"] = "Рух камери",
    ["view.option.motion.description"] = "Рухає камеру разом із тілом: крок із вагою на кожній нозі, дихання, нахил під час прискорення та провал при приземленні.",
    ["view.option.motionstrength.name"] = "Сила руху камери",
    ["view.option.motionstrength.description"] = "Наскільки далеко камеру зсуває. Нуль залишає її жорсткою, один - стандартний вигляд, два сильніше хитають тіло. Обертання згасає швидше за рух.",
    ["view.option.muzzle.name"] = "Камера, керована зброєю",
    ["view.option.muzzle.description"] = "Дозволяє анімації зброї в руках трусити камеру: постріл відкидає, перезарядка хитає, а замах тягне за собою.",
    ["view.option.stride.name"] = "Сила кроку",
    ["view.option.stride.description"] = "Наскільки сам крок передається камері, окремо від решти руху. Нуль залишає камеру рівною під час руху, але зберігає приземлення й нахил.",
    ["view.option.weaponmotion.name"] = "Рух зброї",
    ["view.option.weaponmotion.description"] = "Рухає зброю відносно камери: вона відстає від повороту, опирається кроку, висить позаду тіла, опускається в низьку готовність на бігу й реагує на постріл, перезарядку та замах.",
    ["view.option.weaponmotionstrength.name"] = "Сила руху зброї",
    ["view.option.weaponmotionstrength.description"] = "Наскільки далеко зброю зсуває. Нуль залишає її точно там, де її розмістила сама зброя.",
})
