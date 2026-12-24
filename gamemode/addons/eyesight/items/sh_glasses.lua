ITEM.name        = "@eyesight.item.glasses.name"
ITEM.description  = "@eyesight.item.glasses.description"

ITEM.category = MARAUTH_ITEM_APPAREL
ITEM.apparelSlot = MARAUTH_APPAREL_EYES

-- Marks this item as vision-correcting: while worn in the EYES slot it clears the eyesight addon's blur. Decorative eyewear (sunglasses, etc.) can omit this flag to look the part without restoring sight.
ITEM.correctsVision = true

ITEM.iconCamData = {
    pos    = Vector(-50, 0.45, 0),
    ang    = Angle(0, 0, 0),
    entAng = Angle(-10.51, -162.95, -23.99),
    fov    = 10
}
ITEM.model = "models/willardnetworks/clothingitems/glasses.mdl"

-- Bodygroups shown while worn, keyed by bodygroup name so the entry resolves against whatever model the wearer is on and is simply skipped on models that have no `glasses` bodygroup. Override per schema if the glasses submodel sits elsewhere, or remove to leave the model untouched.
ITEM.playerBodygroups = {
    glasses = 1,
}

ITEM.stackable   = false
ITEM.dropOnDeath = false
