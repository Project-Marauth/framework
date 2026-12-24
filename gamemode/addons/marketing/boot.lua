local ADDON = ADDON

ADDON.name = "Marketing"
ADDON.description = "Sell anything you carry. Pick Market on an item, name a price and set it down in the world, where it stands still until someone looks at it, sees the price and buys it with the money on them. The money goes straight into the seller's pocket, and a stall left unattended can be stolen."
ADDON.author = "riggs9162"

---@class marauth.marketing
--- Selling items from the inventory. **Market** on a backpack item opens a price prompt and then a placement preview; confirming sets the item down in the world as a frozen `marauth_market_listing`. Anyone who looks straight at it sees the asking price, and the entity action menu offers **Purchase**, which moves the price from the money the buyer carries into the money the seller carries. A listing whose seller is not nearby can be stolen. Anything may be listed, contraband included: nothing about a listing is announced, and nothing networked about it names its seller.
marauth.marketing = marauth.marketing or {}
