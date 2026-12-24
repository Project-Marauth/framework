local ADDON = ADDON

ADDON.name = "Funnels"
ADDON.description = "Measures how long players take to reach milestones, in hours actually played, so a schema can see where its balance is too slow or too fast. Records the first time a character gets each item, levels a skill, joins a faction or group, reaches a balance and more, plus a few account milestones, and shows them as funnels and play time spreads in the Admin tab. Off until a schema turns it on."
ADDON.author = "sodawastaken"

---@class marauth.funnels
--- Balance funnels. A milestone is a named moment in a character's or an account's life (`item:crowbar`, `skill:crafting:70`, `account:character`) recorded once, the first time it happens, with the play time it took to get there and the balance version the schema was on. A funnel is an ordered list of milestones a schema registers, which the Admin tab reports as how many got to each step, how long it took them and how many are still on the way.
---
--- Nothing is recorded, no table is created and no admin section appears until the schema sets `MARAUTH_CONFIG_FUNNELS_ENABLED = true`. The addon only reports: it never changes rates or rewards.
---@field funnels table<string, table> Registered funnels keyed by id.
---@field milestones table<string, table> Registered milestone labels keyed by id.
marauth.funnels = marauth.funnels or {}
marauth.funnels.funnels = marauth.funnels.funnels or {}
marauth.funnels.milestones = marauth.funnels.milestones or {}
