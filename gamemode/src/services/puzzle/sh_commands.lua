--- Staff commands for puzzles: `/puzzletest` opens any type at any tier with no device behind it, and `/puzzlesolve` solves the device under the crosshair without playing it.
---@realm shared

marauth.command:Add("puzzletest", {
    displayName = "@puzzle.command.test.name",
    description = "@puzzle.command.test.description",
    category    = "@puzzle.command.category",
    privilege   = MARAUTH_PRIV_EDIT_PUZZLE,
    arguments   = {
        { name = "type", type = MARAUTH_TYPE.string },
        { name = "tier", type = MARAUTH_TYPE.number, optional = true },
        { name = "mode", type = MARAUTH_TYPE.string, optional = true },
    },
    OnRun = function(def, caller, typeID, tier, mode)
        if ( !marauth.puzzle:GetType(typeID) ) then
            return marauth.language:Pack("puzzle.command.unknownType", tostring(typeID), table.concat(table.GetKeys(marauth.puzzle.types), ", "))
        end

        local puzzleMode = ( mode == MARAUTH_PUZZLE_MODE_HACK ) and MARAUTH_PUZZLE_MODE_HACK or MARAUTH_PUZZLE_MODE_FIX

        marauth.puzzle:Start(caller, nil, { type = typeID, tier = tier or 1, mode = puzzleMode })
    end,
})

marauth.command:Add("puzzlesolve", {
    displayName = "@puzzle.command.solve.name",
    description = "@puzzle.command.solve.description",
    category    = "@puzzle.command.category",
    privilege   = MARAUTH_PRIV_EDIT_PUZZLE,
    OnRun = function(def, caller)
        local entity = caller:GetEyeTrace().Entity
        if ( !marauth.puzzle:ForceSolve(caller, entity) ) then
            return "@puzzle.command.notLooking"
        end

        return "@puzzle.command.solved"
    end,
})
