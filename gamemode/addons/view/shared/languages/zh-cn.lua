if ( !marauth.language:Wants("zh-cn") ) then return end

marauth.language:Register("zh-cn", {
    ["view.category.appearance"] = "外观",
    ["view.option.clearance.name"] = "转角余隙",
    ["view.option.clearance.description"] = "当武器即将被带入墙壁时，将其倾斜并收回；前方没有空间时，还会压低枪口。",
    ["view.option.lens.name"] = "动态视野",
    ["view.option.lens.description"] = "奔跑时加宽视野。瞄准时视野会自动收回。",
    ["view.option.motion.name"] = "摄像机运动",
    ["view.option.motion.description"] = "让摄像机随身体一同运动：每只脚落地时都有重量起伏、呼吸、加速时的倾斜以及落地时的下沉。",
    ["view.option.motionstrength.name"] = "摄像机运动强度",
    ["view.option.motionstrength.description"] = "摄像机被带动的幅度。设为 0 则完全僵硬，设为 1 为正式版的效果，设为 2 则身体晃动更剧烈。旋转的衰减比位移更快。",
    ["view.option.muzzle.name"] = "武器驱动摄像机",
    ["view.option.muzzle.description"] = "让手中武器正在播放的动画带动摄像机，因此开枪会产生后坐，换弹会有摆动，挥动时也会带动镜头。",
    ["view.option.stride.name"] = "步幅强度",
    ["view.option.stride.description"] = "行走本身的动作在多大程度上传递给摄像机（不含其他运动）。设为 0 时，移动中摄像机保持水平，但仍保留落地和倾斜。",
    ["view.option.weaponmotion.name"] = "武器运动",
    ["view.option.weaponmotion.description"] = "让武器相对摄像机运动：转身时武器会滞后，迈步时会有阻力，会悬在身体后方，奔跑时降到低位待机，并对开枪、换弹和挥动做出反应。",
    ["view.option.weaponmotionstrength.name"] = "武器运动强度",
    ["view.option.weaponmotionstrength.description"] = "武器被带动的幅度。设为 0 则武器停留在武器本身设定的位置。",
})
