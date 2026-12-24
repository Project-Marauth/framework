--- Registers one material proxy per name in `MARAUTH_APPEARANCE_PROXIES`, feeding each material the colour resolved for the entity being drawn.
---@realm client

-- Every proxy shares this body: read the entity's resolved colour map and write the entry matching this proxy's name into whatever variable the material asked for. A ragdoll resolves through its owner's copy of the map, which `marauth.ragdoll:CopyAppearance` stamps onto it at death so a corpse keeps the appearance it died with instead of tracking a living inventory.
local function bindProxy(proxyName)
    return function(self, mat, entity)
        if ( !IsValid(entity) ) then return end
        if ( !isstring(self.ResultTo) ) then return end

        local colors = marauth.appearance:GetProxyColors(entity)
        if ( !istable(colors) ) then return end

        local value = colors[proxyName]
        if ( !isvector(value) ) then return end

        mat:SetVector(self.ResultTo, value)
    end
end

-- The material names the variable to write through `resultVar`, which every shipped VMT points at `$color2`. Reading it from the material rather than assuming `$color2` keeps this working if an asset routes the colour somewhere else.
local function initProxy(self, _, values)
    self.ResultTo = values.resultvar
end

for i = 1, #MARAUTH_APPEARANCE_PROXIES do
    local proxyName = MARAUTH_APPEARANCE_PROXIES[i]

    matproxy.Add({
        name = proxyName,
        init = initProxy,
        bind = bindProxy(proxyName),
    })
end
