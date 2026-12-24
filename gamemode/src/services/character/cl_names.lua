--- Strips a text entry down to what a character name may hold (see `marauth.character:IsValidNameText`) and keeps the caret where the player left it. Meant for text that gets past `AllowInput`, such as a paste; an entry that is already clean is left alone.
---@realm client
---@param entry Panel A `DTextEntry`.
---@return string cleaned The entry's text after cleaning.
function marauth.character:CleanNameEntry(entry)
    local value = entry:GetValue() or ""
    local cleaned = self:StripNameCharacters(value)
    if ( cleaned == value ) then return cleaned end

    local caretByte = utf8.offset(value, entry:GetCaretPos() + 1) or ( string.len(value) + 1 )
    local caret = string.len(self:StripNameCharacters(string.sub(value, 1, caretByte - 1)))

    entry:SetText(cleaned)
    entry:SetCaretPos(math.min(caret, string.len(cleaned)))

    return cleaned
end

--- Keeps a text entry to what a character name may hold: keystrokes outside it are refused through `AllowInput`, and anything that arrives another way, such as a paste, is cleaned before the entry's own `OnValueChange` sees it. Call it after assigning `OnValueChange`; the cleaning only runs as the player types when the entry has `SetUpdateOnType(true)`.
---@realm client
---@param entry Panel A `DTextEntry`.
function marauth.character:RestrictNameEntry(entry)
    local onValueChange = entry.OnValueChange

    entry.AllowInput = function(_, typed)
        return !self:IsValidNameText(typed)
    end

    entry.OnValueChange = function(this)
        onValueChange(this, self:CleanNameEntry(this))
    end
end
