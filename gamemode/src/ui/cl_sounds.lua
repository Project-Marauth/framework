--- Sound played when a UI button is hovered.
---@type string
MARAUTH_SOUNDS_BUTTON_HOVER = Sound("marauth/ui/pano_scroll_click_01.ogg")
--- Sound played when a UI button is clicked.
---@type string
MARAUTH_SOUNDS_BUTTON_CLICK = Sound("marauth/ui/pano_select_01.ogg")

--- Played when a UI panel drills into a sub-view.
---@type string
MARAUTH_SOUNDS_UI_ENTER = Sound("marauth/ui/pano_sub_menu_01.ogg")
--- Played when a UI panel returns from a sub-view to the list it came from.
---@type string
MARAUTH_SOUNDS_UI_BACK = Sound("marauth/ui/pano_menu_return_01.ogg")

--- Played when a skill or faction level is gained. The heavier of the two affirmatives, because a level is rare enough to earn the weight.
---@type string
MARAUTH_SOUNDS_PROGRESSION_LEVEL = Sound("marauth/ui/pano_affirm_lg_01.ogg")
--- Played when a milestone is reached, which supersedes the level chime in the same instant. Lighter, so the two landing together read as one event with a tail rather than as two.
---@type string
MARAUTH_SOUNDS_PROGRESSION_MILESTONE = Sound("marauth/ui/pano_appear_01.ogg")

--- Played when a quiz result lands as a pass.
---@type string
MARAUTH_SOUNDS_QUIZ_PASS = Sound("marauth/ui/pano_affirm_lg_01.ogg")
--- Played when a quiz result lands as a fail or a forfeit.
---@type string
MARAUTH_SOUNDS_QUIZ_FAIL = Sound("marauth/ui/dossier_mission_failure_text_line.ogg")
--- Played on every quiz answer pick, lighter than a button click so thirty of them in a row stay unobtrusive.
---@type string
MARAUTH_SOUNDS_QUIZ_PICK = Sound("marauth/ui/pano_toggle_01.ogg")

--- Pouch foley played when the inventory tab opens.
---@type string
MARAUTH_SOUNDS_INVENTORY_OPEN = Sound("riggs9162/hlvr/player/inventory/inv_pouch_open_01.ogg")
--- Pouch foley played when the inventory tab closes.
---@type string
MARAUTH_SOUNDS_INVENTORY_CLOSE = Sound("riggs9162/hlvr/player/inventory/inv_pouch_close_01.ogg")

--- Foley variants played when an inventory item is picked up by a drag and again when it lands in its new home. Picked at random so repeated shuffling doesn't sound looped.
---@type string[]
MARAUTH_SOUNDS_INVENTORY_GRAB = {
    Sound("riggs9162/hlvr/player/inventory/grab_item_01.ogg"),
    Sound("riggs9162/hlvr/player/inventory/grab_item_02.ogg"),
}

--- Per-character typing sounds used by the dossier text reveal effect.
---@type string[]
MARAUTH_SOUNDS_DOSSIER_TEXT = {
    Sound("marauth/ui/dossier_text_singular_01.ogg"),
    Sound("marauth/ui/dossier_text_singular_02.ogg"),
    Sound("marauth/ui/dossier_text_singular_03.ogg"),
    Sound("marauth/ui/dossier_text_singular_04.ogg"),
    Sound("marauth/ui/dossier_text_singular_05.ogg"),
    Sound("marauth/ui/dossier_text_singular_06.ogg"),
    Sound("marauth/ui/dossier_text_singular_07.ogg"),
    Sound("marauth/ui/dossier_text_singular_08.ogg"),
}
