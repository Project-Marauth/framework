if ( !marauth.language:Wants("pl") ) then return end

marauth.language:Register("pl", {
    ["view.category.appearance"] = "Wygląd",
    ["view.option.clearance.name"] = "Odstęp od narożnika",
    ["view.option.clearance.description"] = "Przechyla i chowa broń od ściany, w którą zaraz wejdzie, i opuszcza lufę, gdy przed nią nie ma miejsca.",
    ["view.option.lens.name"] = "Dynamiczne pole widzenia",
    ["view.option.lens.description"] = "Poszerza pole widzenia podczas biegu. Zwija się, gdy celujesz przez celownik.",
    ["view.option.motion.name"] = "Ruch kamery",
    ["view.option.motion.description"] = "Porusza kamerą razem z ciałem: krok z obciążeniem na każdą stopę, oddech, przechył przy przyspieszaniu i opadnięcie przy lądowaniu.",
    ["view.option.motionstrength.name"] = "Siła ruchu kamery",
    ["view.option.motionstrength.description"] = "Jak daleko kamera jest niesiona. Zero zostawia ją sztywną, jeden to domyślny wygląd, a dwa mocniej szarpie ciałem. Obrót wygasa szybciej niż ruch.",
    ["view.option.muzzle.name"] = "Kamera sterowana bronią",
    ["view.option.muzzle.description"] = "Pozwala animacji odtwarzanej przez trzymaną broń poruszać kamerą: strzał kopie, przeładowanie kołysze, a zamach niesie.",
    ["view.option.stride.name"] = "Siła kroku",
    ["view.option.stride.description"] = "Ile samego chodu dociera do kamery, oddzielnie od reszty ruchu. Zero zostawia kamerę poziomo podczas ruchu i zachowuje lądowanie oraz przechył.",
    ["view.option.weaponmotion.name"] = "Ruch broni",
    ["view.option.weaponmotion.description"] = "Porusza bronią względem kamery: podąża za skrętem, stawia opór krokowi, zwisa za ciałem, opada do niskiej gotowości przy biegu i reaguje na strzał, przeładowanie i zamach.",
    ["view.option.weaponmotionstrength.name"] = "Siła ruchu broni",
    ["view.option.weaponmotionstrength.description"] = "Jak daleko broń jest niesiona. Zero zostawia ją dokładnie w pozycji, którą nadała jej broń.",
})
