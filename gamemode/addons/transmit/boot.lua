local ADDON = ADDON

ADDON.name = "Transmit Culling"
ADDON.description = "Stops sending props to a player while they sit past the map's far clip plane. The map's own visibility hands a player hundreds of entities the renderer would clip anyway, and they all arrive at once when an area opens up."
ADDON.author = "riggs9162"
