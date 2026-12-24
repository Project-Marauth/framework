if ( !marauth.language:Wants("de") ) then return end

marauth.language:Register("de", {
    ["view.category.appearance"] = "Erscheinungsbild",
    ["view.option.clearance.name"] = "Eckenfreiheit",
    ["view.option.clearance.description"] = "Neigt und zieht die Waffe von einer Wand weg, bevor sie beim Tragen dagegen geführt würde, und senkt den Lauf, wenn davor kein Platz ist.",
    ["view.option.lens.name"] = "Dynamisches Sichtfeld",
    ["view.option.lens.description"] = "Weitet das Sichtfeld beim Rennen. Klappt zusammen, sobald du über Visier zielst.",
    ["view.option.motion.name"] = "Kamerabewegung",
    ["view.option.motion.description"] = "Bewegt die Kamera mit dem Körper: ein Schritt mit Gewicht auf jedem Fuß, Atmung, die Neigung bei Beschleunigung und das Absacken bei einer Landung.",
    ["view.option.motionstrength.name"] = "Stärke der Kamerabewegung",
    ["view.option.motionstrength.description"] = "Wie stark die Kamera mitgeführt wird. Null lässt sie starr, eins ist der ausgelieferte Look, und zwei wirft den Körper stärker umher. Drehungen klingen schneller ab als Bewegungen.",
    ["view.option.muzzle.name"] = "Waffengesteuerte Kamera",
    ["view.option.muzzle.description"] = "Lässt die Animation der gerade geführten Waffe die Kamera bewegen: ein Schuss lässt sie zucken, ein Nachladen schwingt sie aus und ein Schwung trägt sie weiter.",
    ["view.option.stride.name"] = "Stärke des Schritts",
    ["view.option.stride.description"] = "Wie stark der Gehschritt selbst die Kamera erreicht, unabhängig von der übrigen Bewegung. Null hält die Kamera beim Gehen waagerecht und behält Landung und Neigung bei.",
    ["view.option.weaponmotion.name"] = "Waffenbewegung",
    ["view.option.weaponmotion.description"] = "Bewegt die Waffe gegenüber der Kamera: sie zieht bei einer Drehung nach, federt den Schritt ab, bleibt hinter dem Körper zurück, senkt sich beim Rennen in eine tiefe Bereitschaft und reagiert auf Schuss, Nachladen und Schwung.",
    ["view.option.weaponmotionstrength.name"] = "Stärke der Waffenbewegung",
    ["view.option.weaponmotionstrength.description"] = "Wie weit die Waffe mitgeführt wird. Null lässt sie genau dort, wo die Waffe sie hinsetzt.",
})
