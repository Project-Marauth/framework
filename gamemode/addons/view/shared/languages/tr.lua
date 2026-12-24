if ( !marauth.language:Wants("tr") ) then return end

marauth.language:Register("tr", {
    ["view.category.appearance"] = "Görünüm",
    ["view.option.clearance.name"] = "Köşe boşluğu",
    ["view.option.clearance.description"] = "Silahı taşınacağı bir duvardan uzaklaştırıp yana yatırır ve önünde yer yoksa namlusunu indirir.",
    ["view.option.lens.name"] = "Dinamik görüş alanı",
    ["view.option.lens.description"] = "Koşarken görüş alanını genişletir. Bir nişangaha bakıp nişan aldığınızda geri çekilir.",
    ["view.option.motion.name"] = "Kamera hareketi",
    ["view.option.motion.description"] = "Kamerayı gövdeyle birlikte hareket ettirir: her ayağa ağırlık veren bir adım, nefes, ivmelenmenin eğilimi ve bir iniş sarsıntısı.",
    ["view.option.motionstrength.name"] = "Kamera hareketi gücü",
    ["view.option.motionstrength.description"] = "Kameranın ne kadar taşındığı. Sıfır kamerayı sabit bırakır, bir standart görünümdür ve iki gövdeyi daha sert sallar. Dönüş, harekete göre daha hızlı söner.",
    ["view.option.muzzle.name"] = "Silahla yönlendirilen kamera",
    ["view.option.muzzle.description"] = "Elinizdeki silahın oynattığı animasyonun kamerayı yönlendirmesine izin verir; bir atış kamerayı sarsar, şarjör değiştirme kamerayı savurur ve bir hamle onu taşır.",
    ["view.option.stride.name"] = "Adım gücü",
    ["view.option.stride.description"] = "Yürüyüşün, hareketin geri kalanından bağımsız olarak kameraya ne kadar yansıdığı. Sıfır olduğunda hareket ederken kamera düz kalır; iniş ve eğilme korunur.",
    ["view.option.weaponmotion.name"] = "Silah hareketi",
    ["view.option.weaponmotion.description"] = "Silahı kameraya karşı hareket ettirir: bir dönüşte geride kalır, adıma direnir, gövdenin gerisinde sarkar, koşarken alçak hazır duruşa iner ve bir atışa, şarjör değiştirmeye ve savurmaya tepki verir.",
    ["view.option.weaponmotionstrength.name"] = "Silah hareketi gücü",
    ["view.option.weaponmotionstrength.description"] = "Silahın ne kadar taşındığı. Sıfır olduğunda silah, silahın kendisini yerleştirdiği konumda kalır.",
})
