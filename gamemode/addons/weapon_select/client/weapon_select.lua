---@class marauth.weaponselect
--- Replacement weapon selection HUD: browse state, per-slot weapon buckets, animation state and rendering. Presented in the framework's cinematic-mono treatment - letterspaced names, hairline rules, a ghost slot numeral and a boxed-invert slot indicator - with the column revealing as a staggered cascade and the selection carried between weapons by a travelling highlight. Every element and every animation is individually switchable through the `weaponselect.*` options.
marauth.weaponselect = marauth.weaponselect or {}

-- Slot rows drawn down the left edge. Weapons whose `SWEP.Slot` sits past the last row are folded into it so nothing becomes unreachable.
local SLOT_COUNT = 6

-- Approach rates, per second, before the `animationSpeed` option scales them. The fade carries the whole column, the wipe drives a row opening and closing its weapon strip, the spine wipes the vertical rule down the left, and travel is how hard the highlight chases the selected cell.
local FADE_SPEED = 8
local WIPE_SPEED = 9
local SPINE_SPEED = 4
local TRAVEL_SPEED = 16

-- Ammo readout for weapons that never consume ammo (hands, keys, held props).
local INFINITY = "\xE2\x88\x9E"
-- Caption above the column.
local HEADER_TEXT = "weaponselect.header"

-- Base layout at scale 1, in the units `ScreenScale` expects. `RefreshSettings` resolves these into `self.metrics` each frame so the `scale`, `offsetX`, `offsetY` and `slide` options all land in one place.
local BASE_SLOT = 15
local BASE_ROW_GAP = 2
local BASE_CELL_GAP = 2
local BASE_CELL_MIN = 42
local BASE_PADDING = 4
local BASE_SPINE_GAP = 5
local BASE_HEADER_GAP = 7
local BASE_HEADER_RULE = 60
local BASE_TICK = 0.8
local BASE_COLUMN_SLIDE = 10
local BASE_ROW_SLIDE = 6
local BASE_CELL_SLIDE = 5
local BASE_GHOST_SLIDE = 6

-- Vertical positions inside a row, as fractions of the slot size. Weapon names share one baseline whether or not their cell is highlighted; the ammo readout hangs under the highlighted one.
local ROW_NAME = 0.38
local ROW_AMMO = 0.72

marauth.weaponselect.bOpen = marauth.weaponselect.bOpen or false
marauth.weaponselect.slot = marauth.weaponselect.slot or 1
marauth.weaponselect.index = marauth.weaponselect.index or 1
marauth.weaponselect.lastInput = marauth.weaponselect.lastInput or 0
marauth.weaponselect.alpha = marauth.weaponselect.alpha or 0
marauth.weaponselect.spine = marauth.weaponselect.spine or 0

--- Resolved option values for the current frame.
marauth.weaponselect.settings = marauth.weaponselect.settings or {}
--- Resolved layout metrics for the current frame.
marauth.weaponselect.metrics = marauth.weaponselect.metrics or {}
--- Per-row wipe fractions in the 0-1 range: 1 for the row being browsed, 0 for the rest. Drives the rail sweep, the ghost numeral and the cell cascade.
marauth.weaponselect.wipe = marauth.weaponselect.wipe or {}
--- Per-row reveal stamps consumed by `marauth.typography.GetRevealFrac`, restamped every time the column opens so the cascade replays.
marauth.weaponselect.reveal = marauth.weaponselect.reveal or {}
--- Travelling highlight rect. `arrival` is how far it has settled onto the cell it is chasing, which the ammo readout and the magazine bar fade in behind.
marauth.weaponselect.highlight = marauth.weaponselect.highlight or { x = 0, y = 0, w = 0, h = 0, targetX = 0, arrival = 0, bValid = false }

-- Letterspaced display names, keyed by the resolved print name. Bounded by the number of distinct weapon names the player ever sees, and saves a gsub per cell per frame.
local spacedNames = {}

--- Reads a boolean `weaponselect.*` option.
---@realm client
---@param key string Option key without the `weaponselect.` prefix.
---@param bFallback boolean Value used when the option is unset.
---@return boolean value The option value.
local function optionBool(key, bFallback)
    return marauth.option:Get("weaponselect." .. key, bFallback) == true
end

--- Reads a numeric `weaponselect.*` option, clamped into the bounds the settings tab enforces so a hand-edited ConVar cannot break the layout.
---@realm client
---@param key string Option key without the `weaponselect.` prefix.
---@param fallback number Value used when the option is unset or unparseable.
---@param min number Lower bound.
---@param max number Upper bound.
---@return number value The option value.
local function optionNumber(key, fallback, min, max)
    return math.Clamp(tonumber(marauth.option:Get("weaponselect." .. key, fallback)) or fallback, min, max)
end

--- Fills a flat rectangle, rounding to whole pixels so hairlines and boxes stay crisp.
---@realm client
---@param x number Left edge.
---@param y number Top edge.
---@param w number Width.
---@param h number Height.
---@param color Color Fill colour.
local function drawBox(x, y, w, h, color)
    if ( w <= 0 or h <= 0 or color.a <= 1 ) then return end

    marauth.render.Draw(0, math.Round(x), math.Round(y), math.Round(w), math.Round(h), color)
end

--- Draws a one pixel outline as four hairlines, which keeps the mono treatment's rules and boxes on the same renderer.
---@realm client
---@param x number Left edge.
---@param y number Top edge.
---@param w number Width.
---@param h number Height.
---@param color Color Line colour.
local function drawOutline(x, y, w, h, color)
    if ( w <= 0 or h <= 0 or color.a <= 1 ) then return end

    drawBox(x, y, w, 1, color)
    drawBox(x, y + h - 1, w, 1, color)
    drawBox(x, y + 1, 1, h - 2, color)
    drawBox(x + w - 1, y + 1, 1, h - 2, color)
end

--- White at an explicit alpha, the only colour the column paints in. Clamped so the compounded fade/reveal/wipe fractions can never push past the palette.
---@realm client
---@param alpha number Alpha in the 0-255 range.
---@return Color color The colour.
local function white(alpha)
    return ColorAlpha(MARAUTH_COLOR_WHITE, math.Clamp(alpha, 0, 255))
end

--- Whether the engine's fast-switch mode is on. Blocking the selection binds means the engine never gets to honour it, so the column applies it itself by committing immediately instead of staying open.
---@realm client
---@return boolean #True when `hud_fastswitch` is enabled.
local function isFastSwitch()
    local cvar = GetConVar("hud_fastswitch")
    return cvar != nil and cvar:GetInt() > 0
end

--- Resolves a weapon's display name, translating the `#`-prefixed localisation tokens the stock HL2 weapons carry so the column reads "Pistol" rather than "#HL2_Pistol".
---@realm client
---@param weapon Weapon The weapon to name.
---@return string name The display name.
local function resolveName(weapon)
    local name = weapon:GetPrintName() or weapon:GetClass()
    if ( string.StartsWith(name, "#") ) then
        return language.GetPhrase(string.sub(name, 2))
    end

    return name
end

--- Applies the letterspacing treatment unless the player has turned it off. Resolved through `marauth.typography` at call time rather than captured at load, since the framework UI files load after addons are registered.
---@realm client
---@param text string The text to treat.
---@param bLetterspace boolean Whether letterspacing is enabled.
---@return string treated The treated text.
local function letterspace(text, bLetterspace)
    if ( !bLetterspace ) then return text end

    return marauth.typography.LetterSpace(text)
end

--- A weapon's name in the current name treatment, memoised per print name so the letterspacing gsub does not run per cell per frame. Names carrying a high byte are left alone: `LetterSpace` spreads bytes rather than characters, so a localised (non-ASCII) print name would come back as broken glyphs.
---@realm client
---@param weapon Weapon The weapon to name.
---@param bLetterspace boolean Whether letterspacing is enabled.
---@return string name The display name.
local function displayName(weapon, bLetterspace)
    local name = resolveName(weapon)
    if ( !bLetterspace or string.find(name, "[\128-\255]") ) then return name end

    local cached = spacedNames[name]
    if ( !cached ) then
        cached = marauth.typography.LetterSpace(name)
        spacedNames[name] = cached
    end

    return cached
end

--- Orders two weapons within the same slot: by `SWEP.SlotPos` first, then display name, then class, so the row order never shuffles between rebuilds.
---@realm client
---@param a Weapon First weapon.
---@param b Weapon Second weapon.
---@return boolean #True when `a` sorts before `b`.
local function sortBucket(a, b)
    local posA, posB = a:GetSlotPos(), b:GetSlotPos()
    if ( posA != posB ) then return posA < posB end

    local nameA, nameB = resolveName(a), resolveName(b)
    if ( nameA != nameB ) then return nameA < nameB end

    return a:GetClass() < b:GetClass()
end

--- Resolves every `weaponselect.*` option into `self.settings` and the scaled layout into `self.metrics`. Called once at the top of each entry point (input, think, draw) so the rest of the addon reads plain fields instead of hitting the option store per element.
---@realm client
---@return table settings The resolved settings.
function marauth.weaponselect:RefreshSettings()
    local settings = self.settings

    settings.bEnabled = optionBool("enabled", true)
    settings.bSounds = optionBool("sounds", true)
    settings.timeout = optionNumber("timeout", 1.5, 0.25, 5)
    settings.bAutoConfirm = optionBool("autoConfirm", true)
    settings.bWrap = optionBool("wrap", true)
    settings.bHideEmpty = optionBool("hideEmpty", false)

    settings.scale = optionNumber("scale", 1, 0.5, 2)
    settings.opacity = optionNumber("opacity", 1, 0.1, 1)

    settings.bLetterspace = optionBool("letterspacing", true)
    settings.bHeader = optionBool("header", true)
    settings.bSpine = optionBool("spine", true)
    settings.bGhost = optionBool("ghost", true)
    settings.bRail = optionBool("rail", true)
    settings.bAmmo = optionBool("ammo", true)
    settings.bClipBar = optionBool("clipBar", true)
    settings.bInvert = optionBool("invert", true)

    settings.bAnimations = optionBool("animations", true)
    settings.animationSpeed = optionNumber("animationSpeed", 1, 0.25, 3)
    settings.bReveal = settings.bAnimations and optionBool("reveal", true)
    settings.bTravel = settings.bAnimations and optionBool("travel", true)

    local scale = settings.scale
    local slide = settings.bAnimations and optionNumber("slide", 1, 0, 3) or 0
    local metrics = self.metrics

    metrics.marginX = ScreenScale(optionNumber("offsetX", 20, 0, 160))
    metrics.offsetY = ScreenScale(optionNumber("offsetY", -48, -160, 160))
    metrics.slot = ScreenScale(BASE_SLOT * scale)
    metrics.rowGap = ScreenScale(BASE_ROW_GAP * scale)
    metrics.cellGap = ScreenScale(BASE_CELL_GAP * scale)
    metrics.cellMin = ScreenScale(BASE_CELL_MIN * scale)
    metrics.padding = ScreenScale(BASE_PADDING * scale)
    metrics.spineGap = ScreenScale(BASE_SPINE_GAP * scale)
    metrics.headerGap = ScreenScale(BASE_HEADER_GAP * scale)
    metrics.headerRule = ScreenScale(BASE_HEADER_RULE * scale)
    metrics.tick = ScreenScale(BASE_TICK * scale)
    metrics.columnSlide = ScreenScale(BASE_COLUMN_SLIDE * scale * slide)
    metrics.rowSlide = ScreenScale(BASE_ROW_SLIDE * scale * slide)
    metrics.cellSlide = ScreenScale(BASE_CELL_SLIDE * scale * slide)
    metrics.ghostSlide = ScreenScale(BASE_GHOST_SLIDE * scale * slide)

    return settings
end

--- Frame-rate independent approach fraction for a `Lerp`, collapsing to an instant snap when animations are off.
---@realm client
---@param speed number Approach rate per second.
---@return number frac Fraction to lerp by this frame.
function marauth.weaponselect:ApproachFrac(speed)
    if ( !self.settings.bAnimations ) then return 1 end

    return math.Clamp(FrameTime() * speed * self.settings.animationSpeed, 0, 1)
end

--- A row's reveal fraction from the staggered cascade, or a flat 1 when the cascade is off.
---@realm client
---@param stamp table|nil Reveal stamp table.
---@return number frac Reveal fraction in the 0-1 range.
function marauth.weaponselect:RevealFrac(stamp)
    if ( !self.settings.bReveal or !istable(stamp) ) then return 1 end

    return marauth.typography.GetRevealFrac(stamp)
end

--- Seconds without a browse input before the pending selection commits and the column closes.
---@realm client
---@return number timeout The configured timeout in seconds.
function marauth.weaponselect:GetTimeout()
    return self.settings.timeout or 1.5
end

--- Whether the option is enabled. Everything else the column does is gated behind this, including the suppression of the engine's own selection, so turning it off restores stock behaviour.
---@realm client
---@return boolean #True when the replacement selection is enabled.
function marauth.weaponselect:IsEnabled()
    return optionBool("enabled", true)
end

--- Whether the column is currently being browsed. Confirm and cancel binds are only intercepted while this is true.
---@realm client
---@return boolean #True while the column is open.
function marauth.weaponselect:IsOpen()
    return self.bOpen == true
end

--- Plays one of the shared UI sounds, unless the player has muted the selection.
---@realm client
---@param path string Sound path.
function marauth.weaponselect:PlaySound(path)
    if ( !self.settings.bSounds ) then return end

    marauth.client:EmitSound(path, nil, nil, nil, CHAN_STATIC)
end

--- Whether the column may open or keep drawing. Vetoed by the `ShouldDrawWeaponSelect` hook so systems that take over the screen (cutscenes, for one) can suppress it the way they suppress the engine element it replaces.
---@realm client
---@param client Player Local player.
---@return boolean #True when the column is allowed.
function marauth.weaponselect:CanOpen(client)
    if ( !IsValid(client) or !client:Alive() ) then return false end
    if ( !self.settings.bEnabled ) then return false end
    if ( vgui.CursorVisible() ) then return false end
    if ( hook.Run("ShouldDrawWeaponSelect") == false ) then return false end

    return true
end

--- Groups the player's weapons into per-slot buckets. Slots past the last row fold into it rather than being dropped, so a weapon with an out-of-range `SWEP.Slot` stays reachable.
---@realm client
---@param client Player Local player.
---@return table buckets `SLOT_COUNT` weapon lists, indexed 1 to `SLOT_COUNT`.
function marauth.weaponselect:BuildBuckets(client)
    local buckets = {}
    for i = 1, SLOT_COUNT do
        buckets[i] = {}
    end

    local weapons = client:GetWeapons()
    for i = 1, #weapons do
        local weapon = weapons[i]
        if ( !IsValid(weapon) ) then continue end

        local slot = math.Clamp(( tonumber(weapon:GetSlot()) or 0 ) + 1, 1, SLOT_COUNT)
        local bucket = buckets[slot]
        bucket[#bucket + 1] = weapon
    end

    for i = 1, SLOT_COUNT do
        table.sort(buckets[i], sortBucket)
    end

    return buckets
end

--- Locates a weapon inside the current buckets.
---@realm client
---@param weapon Weapon|nil The weapon to locate.
---@return number|nil slot Slot row holding it, or nil when it is not present.
---@return number|nil index Position inside that row's bucket.
function marauth.weaponselect:FindWeapon(weapon)
    if ( !IsValid(weapon) or !istable(self.buckets) ) then return end

    for slot = 1, SLOT_COUNT do
        local bucket = self.buckets[slot]
        for index = 1, #bucket do
            if ( bucket[index] == weapon ) then return slot, index end
        end
    end
end

--- The weapon the column is currently highlighting.
---@realm client
---@return Weapon|nil weapon Highlighted weapon, or nil when the highlight points at nothing.
function marauth.weaponselect:GetSelectedWeapon()
    if ( !istable(self.buckets) ) then return end

    local bucket = self.buckets[self.slot]
    if ( !istable(bucket) ) then return end

    local weapon = bucket[self.index]
    if ( !IsValid(weapon) ) then return end

    return weapon
end

--- Restamps the staggered reveal cascade so every row fades and slides in again from the top down, and invalidates the travelling highlight so it snaps onto its cell rather than flying across the screen from wherever the last selection left it.
---@realm client
function marauth.weaponselect:StampReveal()
    for slot = 1, SLOT_COUNT do
        self.reveal[slot] = self.reveal[slot] or {}
        marauth.typography.SetRevealIndex(self.reveal[slot], slot)
    end

    self.headerReveal = self.headerReveal or {}
    marauth.typography.SetRevealIndex(self.headerReveal, 0)

    self.highlight.bValid = false
end

--- Marks the column as opened, replaying the entrance animation on the closed-to-open edge only so mid-browse input does not restart the cascade.
---@realm client
function marauth.weaponselect:MarkOpened()
    if ( self.bOpen ) then return end

    self.bOpen = true
    self:StampReveal()
end

--- Stamps the input time, which both defers the commit timeout and marks the selection as still in flight for the next reopen.
---@realm client
function marauth.weaponselect:Touch()
    self.lastInput = CurTime()
end

--- Whether the player is still mid-switch, i.e. the last browse input is recent enough that a reopen should resume from the pending selection rather than snapping back to the weapon they are holding.
---@realm client
---@return boolean #True while the previous selection is still in flight.
function marauth.weaponselect:IsPending()
    return CurTime() - self.lastInput < self:GetTimeout()
end

--- Seeds `slot`/`index` for a column that was closed. Resuming from `retained` matters when the player is still mid-switch: the server has not handed the weapon over yet, so anchoring on the active weapon would walk them back to where they started, which is what fast switch and fast scrolling both hit.
---@realm client
---@param client Player Local player.
---@param delta number Step direction the seed is about to be walked in.
---@param retained Weapon|nil Weapon the column was highlighting when it last closed.
function marauth.weaponselect:Seed(client, delta, retained)
    if ( self:IsPending() ) then
        local slot, index = self:FindWeapon(retained)
        if ( slot ) then
            self.slot, self.index = slot, index
            return
        end
    end

    local slot, index = self:FindWeapon(client:GetActiveWeapon())
    if ( slot ) then
        self.slot, self.index = slot, index
        return
    end

    self.slot = 1
    self.index = delta > 0 and 0 or #self.buckets[1] + 1
end

--- Moves the highlight one weapon in `delta`, walking into neighbouring slots. Wraps around the column unless the player has turned wrapping off, in which case the ends of the list are hard stops.
---@realm client
---@param delta number `1` to step forwards, `-1` to step backwards.
---@return boolean bMoved True when a weapon was found to highlight.
function marauth.weaponselect:Step(delta)
    local slot = self.slot
    local index = self.index + delta

    for _ = 1, SLOT_COUNT + 1 do
        local bucket = self.buckets[slot]

        if ( index >= 1 and index <= #bucket ) then
            self.slot, self.index = slot, index
            return true
        end

        slot = slot + delta

        if ( slot < 1 or slot > SLOT_COUNT ) then
            if ( !self.settings.bWrap ) then return false end

            slot = slot < 1 and SLOT_COUNT or 1
        end

        index = delta > 0 and 1 or #self.buckets[slot]
    end

    return false
end

--- Handles a mouse-wheel style step through every weapon the player carries, opening the column if it was closed.
---@realm client
---@param delta number `1` for the next weapon, `-1` for the previous one.
---@return boolean bHandled True when the highlight moved.
function marauth.weaponselect:HandleCycle(delta)
    self:RefreshSettings()

    local client = marauth.client
    if ( !self:CanOpen(client) ) then return false end

    local retained = self:GetSelectedWeapon()
    local bWasOpen = self.bOpen
    self.buckets = self:BuildBuckets(client)

    if ( !bWasOpen ) then
        self:Seed(client, delta, retained)
    end

    if ( !self:Step(delta) ) then return false end

    self:MarkOpened()
    self:Touch()

    if ( isFastSwitch() ) then
        self:Close(true)
        return true
    end

    self:PlaySound(MARAUTH_SOUNDS_BUTTON_HOVER)

    return true
end

--- Handles a `slotN` press: jumps to that row, or steps through it when it is already the row being browsed (or holds the active weapon), so repeated presses walk the slot.
---@realm client
---@param slotIndex number 1-based slot row.
---@return boolean bHandled True when the highlight moved.
function marauth.weaponselect:HandleSlot(slotIndex)
    self:RefreshSettings()

    local client = marauth.client
    if ( !self:CanOpen(client) ) then return false end
    if ( slotIndex < 1 or slotIndex > SLOT_COUNT ) then return false end

    local bWasBrowsing = ( self.bOpen or self:IsPending() ) and self.slot == slotIndex
    self.buckets = self:BuildBuckets(client)

    local bucket = self.buckets[slotIndex]
    if ( #bucket < 1 ) then return false end

    if ( bWasBrowsing ) then
        self.index = self.index % #bucket + 1
    else
        self.slot = slotIndex
        self.index = 1

        local activeSlot, activeIndex = self:FindWeapon(client:GetActiveWeapon())
        if ( activeSlot == slotIndex ) then
            self.index = activeIndex % #bucket + 1
        end
    end

    self:MarkOpened()
    self:Touch()

    if ( isFastSwitch() ) then
        self:Close(true)
        return true
    end

    self:PlaySound(MARAUTH_SOUNDS_BUTTON_HOVER)

    return true
end

--- Closes the column, optionally switching to the highlighted weapon on the way out. Fires `CanPlayerSelectWeapon(client, weapon)` before switching, return false to keep the current weapon.
---@realm client
---@param bConfirm boolean True to switch to the highlighted weapon, false to drop the selection.
function marauth.weaponselect:Close(bConfirm)
    if ( bConfirm ) then
        local client = marauth.client
        local weapon = self:GetSelectedWeapon()

        if ( weapon and IsValid(client) and weapon != client:GetActiveWeapon() and hook.Run("CanPlayerSelectWeapon", client, weapon) != false ) then
            input.SelectWeapon(weapon)
            self:PlaySound(MARAUTH_SOUNDS_BUTTON_CLICK)
        end
    end

    self.bOpen = false
end

--- Commits the highlighted weapon.
---@realm client
function marauth.weaponselect:Confirm()
    self:Close(true)
end

--- Abandons the selection without switching.
---@realm client
function marauth.weaponselect:Cancel()
    self:Close(false)
end

--- Whether the cached buckets have stopped describing what the player is carrying, either because an entry died or because the weapon count moved. Cheaper than rebuilding every frame while the column sits open.
---@realm client
---@param client Player Local player.
---@return boolean #True when the buckets need rebuilding.
function marauth.weaponselect:IsCacheStale(client)
    if ( !istable(self.buckets) ) then return true end

    local cached = 0
    for slot = 1, SLOT_COUNT do
        local bucket = self.buckets[slot]
        for index = 1, #bucket do
            if ( !IsValid(bucket[index]) ) then return true end

            cached = cached + 1
        end
    end

    return cached != #client:GetWeapons()
end

--- Advances every animation that does not need layout: the column fade, the spine wipe and the per-row wipe. The browsed row stays wiped open through the close so the committed weapon reads until the last frame of the fade.
---@realm client
function marauth.weaponselect:Animate()
    local speed = self.settings.bAnimations and FrameTime() * self.settings.animationSpeed or 1

    self.alpha = math.Approach(self.alpha, self.bOpen and 1 or 0, speed * FADE_SPEED)
    self.spine = math.Approach(self.spine, self.bOpen and 1 or 0, speed * SPINE_SPEED)

    for slot = 1, SLOT_COUNT do
        self.wipe[slot] = math.Approach(self.wipe[slot] or 0, slot == self.slot and 1 or 0, speed * WIPE_SPEED)
    end
end

--- Advances the column each frame: re-anchors the highlight onto the weapon it was pointing at (so a pickup or drop mid-browse does not shift it onto a different gun), commits once the input times out, and drives the animation state. Settings are only re-read while the column is open or still fading; opening it re-reads them first anyway, and a hidden column has nothing to lay out.
---@realm client
function marauth.weaponselect:Think()
    if ( self.bOpen or self.alpha > 0 or self.spine > 0 ) then
        self:RefreshSettings()
    end

    if ( self.bOpen ) then
        local client = marauth.client

        if ( !self:CanOpen(client) ) then
            self:Close(false)
        elseif ( self:IsCacheStale(client) ) then
            local retained = self:GetSelectedWeapon()
            self.buckets = self:BuildBuckets(client)

            local slot, index = self:FindWeapon(retained)
            if ( slot ) then
                self.slot, self.index = slot, index
            else
                self:Close(false)
            end
        end
    end

    if ( self.bOpen and !self:IsPending() ) then
        self:Close(self.settings.bAutoConfirm)
    end

    self:Animate()
end

--- Builds the ammo readout for a weapon: clip and reserve where both exist, whichever one does otherwise, and the infinity glyph for weapons that consume neither.
---@realm client
---@param client Player Local player, queried for the reserve count.
---@param weapon Weapon The weapon being described.
---@return string text The readout.
function marauth.weaponselect:GetAmmoText(client, weapon)
    local clip = weapon:Clip1()
    local ammoType = weapon:GetPrimaryAmmoType()
    local bHasReserve = isnumber(ammoType) and ammoType > 0

    if ( clip >= 0 and bHasReserve ) then return clip .. " / " .. client:GetAmmoCount(ammoType) end
    if ( clip >= 0 ) then return tostring(clip) end
    if ( bHasReserve ) then return tostring(client:GetAmmoCount(ammoType)) end

    return INFINITY
end

--- How full a weapon's magazine is, for the hairline bar under the highlighted cell. Weapons that draw straight from reserve report nothing, so the bar is skipped for them rather than drawn empty.
---@realm client
---@param weapon Weapon The weapon being described.
---@return number|nil fraction Magazine fill in the 0-1 range, or nil when the weapon has no magazine.
function marauth.weaponselect:GetClipFraction(weapon)
    local clip = weapon:Clip1()
    if ( clip < 0 ) then return end

    local size = weapon:GetMaxClip1()
    if ( !isnumber(size) or size <= 0 ) then return end

    return math.Clamp(clip / size, 0, 1)
end

--- Computes the column's geometry for this frame: the row origins and, per row, the rect of every weapon cell in it. Rebuilt each frame so the travelling highlight, the rails and the cells all read from one source; empty rows collapse out of the stack when `hideEmpty` is on.
---@realm client
---@return table geometry `{ x, top, height, rows = { { y, width, bVisible, cells = { { weapon, text, x, w, index } } } } }`.
function marauth.weaponselect:BuildGeometry()
    local metrics = self.metrics
    local bLetterspace = self.settings.bLetterspace
    local rows = {}
    local visible = 0

    surface.SetFont("marauth.weaponselect.name")

    for slot = 1, SLOT_COUNT do
        local bucket = istable(self.buckets) and self.buckets[slot] or {}
        local row = { cells = {}, width = metrics.slot }

        local cellX = metrics.slot + metrics.cellGap
        for i = 1, #bucket do
            local weapon = bucket[i]
            if ( !IsValid(weapon) ) then continue end

            local text = displayName(weapon, bLetterspace)
            local width = math.max(metrics.cellMin, surface.GetTextSize(text) + metrics.padding * 2)

            row.cells[#row.cells + 1] = { weapon = weapon, text = text, offset = cellX, w = width, index = i }
            cellX = cellX + width + metrics.cellGap
        end

        if ( #row.cells > 0 ) then
            row.width = cellX - metrics.cellGap
        end

        row.bVisible = #row.cells > 0 or !self.settings.bHideEmpty
        if ( row.bVisible ) then
            row.order = visible
            visible = visible + 1
        end

        rows[slot] = row
    end

    local height = visible > 0 and visible * metrics.slot + ( visible - 1 ) * metrics.rowGap or 0
    local geometry = {
        x = metrics.marginX,
        top = ScrH() * 0.5 - height * 0.5 + metrics.offsetY,
        height = height,
        rows = rows
    }

    for slot = 1, SLOT_COUNT do
        local row = rows[slot]
        row.y = geometry.top + ( row.order or 0 ) * ( metrics.slot + metrics.rowGap )

        for i = 1, #row.cells do
            local cell = row.cells[i]
            cell.x = geometry.x + cell.offset
        end
    end

    return geometry
end

--- Chases the highlight rect toward the selected cell and reports how far it has settled. The rect lerps rather than snapping so a jump between rows reads as one box travelling across the column, and `arrival` lets everything that belongs to the destination (the ammo readout, the magazine bar) hold off until it lands.
---@realm client
---@param geometry table Geometry from `BuildGeometry`.
---@return table|nil cell The selected cell, or nil when the highlight points at nothing.
function marauth.weaponselect:UpdateHighlight(geometry)
    local row = geometry.rows[self.slot]
    local target

    if ( istable(row) and row.bVisible ) then
        for i = 1, #row.cells do
            if ( row.cells[i].index == self.index ) then
                target = row.cells[i]
                break
            end
        end
    end

    local highlight = self.highlight
    if ( !target ) then
        highlight.bValid = false
        return
    end

    highlight.targetX = target.x

    if ( !highlight.bValid or !self.settings.bTravel ) then
        highlight.x, highlight.y, highlight.w, highlight.h = target.x, row.y, target.w, self.metrics.slot
        highlight.arrival = 1
        highlight.bValid = true

        return target
    end

    local frac = self:ApproachFrac(TRAVEL_SPEED)
    highlight.x = Lerp(frac, highlight.x, target.x)
    highlight.y = Lerp(frac, highlight.y, row.y)
    highlight.w = Lerp(frac, highlight.w, target.w)
    highlight.h = self.metrics.slot
    highlight.arrival = 1 - math.Clamp(math.abs(target.x - highlight.x) / math.max(target.w, 1), 0, 1)

    return target
end

--- Draws the vertical hairline spine that wipes down the left of the column as it opens and retracts as it closes.
---@realm client
---@param geometry table Geometry from `BuildGeometry`.
---@param x number Column left edge for this frame, slide included.
---@param alpha number Column fade in the 0-1 range.
function marauth.weaponselect:DrawSpine(geometry, x, alpha)
    if ( !self.settings.bSpine or self.spine <= 0.01 ) then return end

    drawBox(x - self.metrics.spineGap, geometry.top, 1, geometry.height * self.spine, white(38 * alpha))
end

--- Draws the caption above the column: the letterspaced header with a hairline rule sweeping out to the right, sized to the row being browsed so the rule grows and shrinks with it.
---@realm client
---@param geometry table Geometry from `BuildGeometry`.
---@param x number Column left edge for this frame, slide included.
---@param alpha number Column fade in the 0-1 range.
function marauth.weaponselect:DrawHeader(geometry, x, alpha)
    if ( !self.settings.bHeader ) then return end

    local reveal = self:RevealFrac(self.headerReveal)
    if ( reveal <= 0 ) then return end

    local metrics = self.metrics
    local a = alpha * reveal
    local y = geometry.top - metrics.headerGap
    local text = letterspace(marauth.language:Get(HEADER_TEXT), self.settings.bLetterspace)

    surface.SetFont("marauth.weaponselect.header")
    local textWidth = surface.GetTextSize(text)

    draw.SimpleText(text, "marauth.weaponselect.header", math.Round(x), math.Round(y), white(120 * a), TEXT_ALIGN_LEFT, TEXT_ALIGN_BOTTOM)

    local row = geometry.rows[self.slot]
    local ruleWidth = math.max(metrics.headerRule, istable(row) and row.width or 0) - textWidth - metrics.padding
    drawBox(x + textWidth + metrics.padding, y - 1, ruleWidth * reveal, 1, white(30 * a))
end

--- Draws the oversized ghost slot numeral. It trails the browsed row past its last cell rather than sitting behind the strip, where it washed out the weapon names it was supposed to sit under, and drifts in from the left as the row wipes open.
---@realm client
---@param x number Row left edge for this frame, slide included.
---@param y number Row top edge.
---@param slot number 1-based slot row.
---@param row table The row's geometry, for the width the numeral trails.
---@param wipe number Row wipe fraction in the 0-1 range.
---@param alpha number Row alpha in the 0-1 range.
function marauth.weaponselect:DrawGhost(x, y, slot, row, wipe, alpha)
    if ( !self.settings.bGhost or wipe <= 0.01 ) then return end

    local metrics = self.metrics
    local ghostX = x + row.width + metrics.padding - ( 1 - wipe ) * metrics.ghostSlide
    draw.SimpleText(string.format("%02d", slot), "marauth.weaponselect.ghost", math.Round(ghostX), math.Round(y + metrics.slot * 0.5), white(20 * wipe * alpha), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
end

--- Draws the slot indicator: a hairline box that fills white as the row takes focus, with its numeral crossfading to black over the fill. This is the boxed-invert treatment, kept on the indicator rather than the travelling highlight so weapon names never have to invert mid-travel. With `invert` off the box brightens its outline and numeral instead of filling.
---@realm client
---@param x number Row left edge for this frame, slide included.
---@param y number Row top edge.
---@param slot number 1-based slot row.
---@param wipe number Row wipe fraction in the 0-1 range.
---@param alpha number Row alpha in the 0-1 range.
---@param bEmpty boolean True when the slot holds no weapons, which dims it.
function marauth.weaponselect:DrawIndicator(x, y, slot, wipe, alpha, bEmpty)
    local size = self.metrics.slot
    local rest = bEmpty and 18 or 45
    local text = letterspace(string.format("%02d", slot), self.settings.bLetterspace)
    local centerX = math.Round(x + size * 0.5)
    local centerY = math.Round(y + size * 0.5)

    if ( !self.settings.bInvert ) then
        drawOutline(x, y, size, size, white(Lerp(wipe, rest, 200) * alpha))
        draw.SimpleText(text, "marauth.weaponselect.slot", centerX, centerY, white(Lerp(wipe, bEmpty and 60 or 130, 255) * alpha), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)

        return
    end

    drawBox(x, y, size, size, white(215 * wipe * alpha))
    drawOutline(x, y, size, size, white(Lerp(wipe, rest, 0) * alpha))

    draw.SimpleText(text, "marauth.weaponselect.slot", centerX, centerY, white(( bEmpty and 60 or 130 ) * ( 1 - wipe ) * alpha), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)

    if ( wipe > 0.01 ) then
        draw.SimpleText(text, "marauth.weaponselect.slot", centerX, centerY, ColorAlpha(MARAUTH_COLOR_BLACK, 235 * wipe * alpha), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
    end
end

--- Draws one slot row: ghost numeral, indicator, the hairline rail sweeping out under the weapon strip, and every unhighlighted weapon name. The highlighted name is left to `DrawSelection` so the travelling box can be painted between the two.
---@realm client
---@param geometry table Geometry from `BuildGeometry`.
---@param slot number 1-based slot row.
---@param slide number Column slide offset for this frame.
---@param alpha number Column fade in the 0-1 range.
function marauth.weaponselect:DrawRow(geometry, slot, slide, alpha)
    local row = geometry.rows[slot]
    if ( !istable(row) or !row.bVisible ) then return end

    local reveal = self:RevealFrac(self.reveal[slot])
    if ( reveal <= 0 ) then return end

    local metrics = self.metrics
    local a = alpha * reveal
    local wipe = self.wipe[slot] or 0
    local x = geometry.x - slide - ( 1 - reveal ) * metrics.rowSlide
    local y = row.y

    self:DrawGhost(x, y, slot, row, wipe, a)
    self:DrawIndicator(x, y, slot, wipe, a, #row.cells < 1)

    if ( wipe <= 0.01 ) then return end

    if ( self.settings.bRail ) then
        local railX = x + metrics.slot + metrics.cellGap
        drawBox(railX, y + metrics.slot - 1, ( row.width - metrics.slot - metrics.cellGap ) * wipe, 1, white(45 * wipe * a))
    end

    local count = #row.cells
    for i = 1, count do
        local cell = row.cells[i]
        local frac = math.Clamp(wipe * ( 1 + count * 0.18 ) - ( i - 1 ) * 0.18, 0, 1)
        if ( frac <= 0 ) then continue end

        cell.drawX = x + cell.offset - ( 1 - frac ) * metrics.cellSlide
        cell.frac = frac

        if ( cell.index == self.index ) then continue end

        draw.SimpleText(cell.text, "marauth.weaponselect.name", math.Round(cell.drawX + metrics.padding), math.Round(y + metrics.slot * ROW_NAME), white(95 * frac * a), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
    end
end

--- Draws the travelling highlight: a hairline box with a faint fill and a solid tick down its leading edge, stretched in the direction of travel so a jump between weapons reads as motion rather than a teleport.
---@realm client
---@param slide number Column slide offset for this frame.
---@param alpha number Column fade in the 0-1 range.
function marauth.weaponselect:DrawHighlight(slide, alpha)
    local highlight = self.highlight
    if ( !highlight.bValid ) then return end

    local wipe = self.wipe[self.slot] or 0
    if ( wipe <= 0.01 ) then return end

    local reveal = self:RevealFrac(self.reveal[self.slot])
    if ( reveal <= 0 ) then return end

    local a = alpha * wipe * reveal
    local x = highlight.x - slide - ( 1 - reveal ) * self.metrics.rowSlide
    local stretch = math.min(math.abs(highlight.targetX - highlight.x) * 0.35, self.metrics.slot)
    if ( highlight.targetX < highlight.x ) then
        x = x - stretch
    end

    local w = highlight.w + stretch

    drawBox(x, highlight.y, w, highlight.h, white(28 * a))
    drawOutline(x, highlight.y, w, highlight.h, white(150 * a))
    drawBox(x, highlight.y, self.metrics.tick, highlight.h, white(235 * a))
end

--- Draws the highlighted weapon's name, ammo readout and magazine bar over the travelling box. The ammo lines fade in behind `arrival` so they settle only once the box has caught up with the cell.
---@realm client
---@param client Player Local player.
---@param cell table|nil The selected cell from `UpdateHighlight`.
---@param geometry table Geometry from `BuildGeometry`.
---@param alpha number Column fade in the 0-1 range.
function marauth.weaponselect:DrawSelection(client, cell, geometry, alpha)
    if ( !istable(cell) or !IsValid(cell.weapon) ) then return end

    local row = geometry.rows[self.slot]
    if ( !istable(row) ) then return end

    local a = alpha * ( self.wipe[self.slot] or 0 ) * ( cell.frac or 1 )
    if ( a <= 0.01 ) then return end

    local metrics = self.metrics
    local textX = math.Round(( cell.drawX or cell.x ) + metrics.padding)

    draw.SimpleText(cell.text, "marauth.weaponselect.name", textX, math.Round(row.y + metrics.slot * ROW_NAME), white(255 * a), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)

    local settled = self.highlight.arrival
    if ( settled <= 0.01 ) then return end

    if ( self.settings.bAmmo ) then
        local ammo = self:GetAmmoText(client, cell.weapon)
        draw.SimpleText(ammo, "marauth.weaponselect.ammo", textX, math.Round(row.y + metrics.slot * ROW_AMMO), white(150 * settled * a), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
    end

    if ( !self.settings.bClipBar ) then return end

    local clip = self:GetClipFraction(cell.weapon)
    if ( !clip ) then return end

    local barY = row.y + metrics.slot - 1
    local barWidth = cell.w - metrics.padding * 2
    drawBox(textX, barY, barWidth, 1, white(45 * settled * a))
    drawBox(textX, barY, barWidth * clip * settled, 1, white(200 * settled * a))
end

--- Draws the column. Kept alive by the fade after a close so the selection does not pop off the screen the instant it commits.
---@realm client
function marauth.weaponselect:Draw()
    if ( self.alpha <= 0.01 ) then return end

    local client = marauth.client
    if ( !IsValid(client) ) then return end
    if ( vgui.CursorVisible() ) then return end
    if ( !istable(self.buckets) ) then return end

    self:RefreshSettings()

    local alpha = self.alpha * self.settings.opacity
    local geometry = self:BuildGeometry()
    local cell = self:UpdateHighlight(geometry)

    local slide = ( 1 - self.alpha ) * self.metrics.columnSlide

    self:DrawSpine(geometry, geometry.x - slide, alpha)
    self:DrawHeader(geometry, geometry.x - slide, alpha)

    for slot = 1, SLOT_COUNT do
        self:DrawRow(geometry, slot, slide, alpha)
    end

    self:DrawHighlight(slide, alpha)
    self:DrawSelection(client, cell, geometry, alpha)
end
