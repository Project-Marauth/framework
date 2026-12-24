local ADDON = ADDON

ADDON.name = "NPCs"
ADDON.description = "Generic world NPC registry: class pickers, dialogues, vendors, and custom interactables share one entity, one registry, and one type-plugin surface."
ADDON.author = "riggs9162"

ADDON.InitPostEntity = nil
hook.Remove("InitPostEntity", "marauth_addon_hook_npcs_InitPostEntity")

local toolWeapon = weapons.GetStored("gmod_tool")

for _, id in ipairs({ "npc_place", "npc_inspect", "npc_chain" }) do
    if ( marauth.tool and marauth.tool.stored ) then marauth.tool.stored[id] = nil end
    if ( toolWeapon and toolWeapon.Tool ) then toolWeapon.Tool[id] = nil end
end
