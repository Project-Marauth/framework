marauth.option:Add("tutorial.instructor.enabled", "boolean", true, {
    category = "@tutorials.option.category",
    name = "@tutorials.option.instructor.enabled",
    networked = false,
})

marauth.option:Add("tutorial.instructor.style", "string", "marauth", {
    category = "@tutorials.option.category",
    name = "@tutorials.option.instructor.style",
    networked = false,
    choices = {
        {value = "marauth", label = "Marauth"},
        {value = "source", label = "Source"},
    },
})

if ( SERVER and !GetConVar("sv_gameinstructor_disable") ) then
    CreateConVar("sv_gameinstructor_disable", "0", bit.bor(FCVAR_REPLICATED, FCVAR_ARCHIVE), "Disable contextual instructor hints for this server.")
end

if ( CLIENT and !GetConVar("gameinstructor_enable") ) then
    CreateClientConVar("gameinstructor_enable", "1", true, false, "Enable contextual instructor hints.")
end
