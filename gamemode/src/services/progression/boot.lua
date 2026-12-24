-- Loads after `character` (tier "high") because the CHARACTER accessors in `sh_meta.lua` are hung off `marauth.character.meta`, which does not exist until that service has run.
SYSTEM.tier = "low"

---@class marauth.progression
--- Character advancement. Three tracks that do not feed into one another: skills (an exponential experience bar per activity), faction experience (a linear level per faction), and point pools (a clamped balance with optional named tiers, which is what a loyalty or rank currency is). Everything persists in `character.data` under the `MARAUTH_DATA_SKILL_*` / `MARAUTH_DATA_FACTION_XP_PREFIX` / `MARAUTH_DATA_POINTS_PREFIX` keys and replicates to the owning player only.
---@field thresholds table Cumulative skill experience required per level, index = level. Built once at load by `sh_curve.lua`.
marauth.progression = marauth.progression or {}
marauth.progression.thresholds = marauth.progression.thresholds or {}

---@class marauth.progression.skill
--- Skill registry. Open: schemas register whichever skills their content actually rewards, and the framework ships none.
---@field stored table Map of `id -> skill definition`.
---@field sorted table Array of skill definitions in display order, rebuilt on every registration.
---@field milestones table Map of `skillID -> array of milestone definitions`, rebuilt from the item registry on schema load.
marauth.progression.skill = marauth.progression.skill or {}
marauth.progression.skill.stored = marauth.progression.skill.stored or {}
marauth.progression.skill.sorted = marauth.progression.skill.sorted or {}
marauth.progression.skill.milestones = marauth.progression.skill.milestones or {}

---@class marauth.progression.points
--- Point-pool registry. A pool is a clamped integer balance with optional tier bands: loyalty, rank points and augmentation points are all the same shape, so they share one implementation rather than three near-identical ones.
---@field stored table Map of `id -> pool definition`.
---@field sorted table Array of pool definitions in display order, rebuilt on every registration.
marauth.progression.points = marauth.progression.points or {}
marauth.progression.points.stored = marauth.progression.points.stored or {}
marauth.progression.points.sorted = marauth.progression.points.sorted or {}

---@class marauth.progression.faction
--- Faction experience. Not a registry of its own: it reads the faction registry and stores one experience total per faction id on the character, so a faction opts in simply by not setting `FACTION.maxLevel = -1`.
marauth.progression.faction = marauth.progression.faction or {}

-- Client UI namespace, filled in by `cl_ui_shared.lua`, with `views` holding the Progression tab's view definitions by id, one per `cl_ui_<view>.lua` file. Declared here so every file can take a file-scope `local ui = marauth.progression.ui` and register its view regardless of which order the loader walked the folder in.
marauth.progression.ui = marauth.progression.ui or {}
marauth.progression.ui.views = marauth.progression.ui.views or {}
