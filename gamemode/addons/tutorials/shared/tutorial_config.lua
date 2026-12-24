---@class marauth.tutorial.config
--- Tunable defaults for the tutorial system, overridable per-server.
---@field bAutoStartEnabled boolean Global kill switch for AutoStart on all definitions.
---@field conditionInterval number Default polling interval (seconds) for condition-mode steps.
---@field bAutoFocusOnStart boolean Whether `:Start` auto-focuses the new tutorial when the player has no current focus.
---@field bCelebrateCompletion boolean Whether to push a notification on tutorial completion.
---@field bOverviewIncludesCompleted boolean Whether the Tutorials tab keeps a Completed page; when false, finished guides are listed under All guides only.
---@field hudExtraRows number How many upcoming steps of the focused tutorial the HUD lists, capped at two.
---@field AdminCheck fun(client: Player): boolean Server-side gate for admin tutorial commands.
marauth.tutorial.config = marauth.tutorial.config or {
    -- Global kill switch for AutoStart on all definitions. Useful when testing manually without hitting auto-start for every fresh char.
    bAutoStartEnabled = true,

    -- Default polling interval (seconds) for steps with `CompletionMode == "condition"`. Per-step overrides via `ConditionInterval` are still respected; this only bounds how often the shared timer fires at minimum.
    conditionInterval = 1,

    -- Whether `:Start` auto-focuses the new tutorial when the player has no current focus. Completing or abandoning the focused tutorial always unfocuses regardless of this flag.
    bAutoFocusOnStart = true,

    -- Push a notification on tutorial completion. The notifications addon handles the actual rendering; this just gates whether we send it.
    bCelebrateCompletion = true,

    -- Whether the Tutorials tab keeps a Completed page for finished guides (true); when false they are listed under All guides only.
    bOverviewIncludesCompleted = true,

    -- How many upcoming steps of the focused tutorial appear below its current objective. 0 hides upcoming steps.
    hudExtraRows = 2,

    -- Server-side gate for admin commands (reset/abandon/etc.). Override in a server-side hook if a non-default permission system is in use.
    AdminCheck = function(client)
        return IsValid(client) and client:IsAdmin()
    end,
}
