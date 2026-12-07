local _, ns = ...
-- NgcFarm Mailer: My characters and favorite recipients (1.4.0).
--  * My characters: account-wide (NgcFarmDB.modules.mailer.characters), shared by every character
--    of this WoW account. A character is added when you log in to it with NgcFarm Mailer enabled;
--    others can be added by hand (and removed). Identity = name + realm, never the name alone.
--  * Collect from Alts takes mail only from senders that are exactly one of these characters.
--  * Favorite recipients: any character (yours or not) for the favorites button next to "To:" in
--    Send Mail; a click only fills in the recipient.
local Mailer = ns.Mailer
local H = Mailer._H

local CHARS_VERSION = 1
local MAX_CHARS, MAX_FAVORITES = 60, 30

local function trim(s) return type(s) == 'string' and (s:gsub('^%s+', ''):gsub('%s+$', '')) or '' end
-- Realm as the game writes it in "Name-Realm": no spaces, no dashes ("Azjol-Nerub" -> "AzjolNerub").
local function normRealm(r) return (type(r) == 'string' and r or ''):gsub('[%s%-]+', '') end
-- A character's id: name without spaces + "@" + realm, lower case. "Ngc Fadheit" on WoW Forever
-- (no realms) is "ngcfadheit@"; "Farmer" on Living Flame is "farmer@livingflame".
function Mailer.CharId(name, realm)
    name = trim(name)
    if name == '' then return nil end
    return (name:gsub('%s+', ''):lower()) .. '@' .. normRealm(realm):lower()
end

-- What the game shows as a sender (or what you type) as {name, realm}. A name has no dash, so
-- the first dash starts the realm; without one, the character is on your realm. WoW Forever has no
-- realms: "First-Surname" means "First Surname" there (like the profile recipient box).
function Mailer.SplitCharacter(text, hereRealm)
    local s = trim(text)
    if s == '' then return nil end
    hereRealm = hereRealm or Mailer.Realm()
    local n, r = s:match('^([^%-]+)%-(.+)$')
    if n and hereRealm == '' then return {name = trim(n) .. ' ' .. trim(r):gsub('%s+', ' '), realm = ''} end
    if n then return {name = trim(n):gsub('%s+', ' '), realm = normRealm(r)} end
    return {name = s:gsub('%s+', ' '), realm = normRealm(hereRealm)}
end
-- Typed by the player: the same rules as a profile recipient (letters and spaces, optional realm).
function Mailer.ParseCharacter(text)
    local s, err = Mailer.ParseName(text)
    if err then return nil, err end
    if not s then return nil, 'Type a character name.' end
    return Mailer.SplitCharacter(s)
end

local function store()
    local m = Mailer.ModuleDB()
    local c = m.characters
    if type(c) ~= 'table' then c = {}; m.characters = c end
    if type(c.list) ~= 'table' then c.list = {} end
    if type(c.favorites) ~= 'table' then c.favorites = {} end
    c.version = math.max(tonumber(c.version) or 0, CHARS_VERSION)
    -- every entry keyed by its id, with name and realm (data from older or hand-edited files fixed)
    for id, e in pairs(c.list) do
        if type(e) ~= 'table' or type(e.name) ~= 'string' or Mailer.CharId(e.name, e.realm) ~= id then c.list[id] = nil end
    end
    local seen, kept = {}, {}
    for _, f in ipairs(c.favorites) do
        local id = type(f) == 'table' and Mailer.CharId(f.name, f.realm)
        if id and not seen[id] then seen[id] = true; kept[#kept + 1] = {name = f.name, realm = normRealm(f.realm)} end
    end
    c.favorites = kept
    return c
end
Mailer.CharacterStore = store

local function now() return time and time() or 0 end
-- The logged-in character as {name, realm, id}, or nil when the client has not told its full name
-- yet (WoW Forever: a first name without the surname is not an identity).
function Mailer.Me()
    local id = Mailer.Identity()
    if not id then return nil end
    if id.realm == '' and not id.surname then return nil end
    return {name = id.full, realm = id.realm, id = Mailer.CharId(id.full, id.realm)}
end

local function add(c, name, realm, source)
    local id = Mailer.CharId(name, realm)
    if not id then return nil end
    local e = c.list[id]
    if not e then
        e = {name = trim(name):gsub('%s+', ' '), realm = normRealm(realm), source = source, added = now()}
        c.list[id] = e
    elseif source == 'auto' then
        e.source = 'auto'                         -- detected: logged in with the addon at least once
    end
    return e, id
end

-- Characters from the Mailer history (mail sent from them with the addon since 0.9.0): they ran the
-- addon, so they are yours. Done once; keys without a surname / realm ("Ngc-") are left out.
local function seed(c)
    if c.seeded then return end
    c.seeded = true
    local m = Mailer.ModuleDB()
    local here = Mailer.Realm()
    local seen = {}
    for _, e in ipairs(type(m.history) == 'table' and m.history or {}) do
        local key = type(e) == 'table' and e.from
        if type(key) == 'string' and not seen[key] then
            seen[key] = true
            local first, rest = key:match('^([^%-]+)%-(.+)$')
            if first and rest ~= '' then
                if here == '' then add(c, first .. ' ' .. rest, '', 'history')
                elseif #c.list < MAX_CHARS then add(c, first, rest, 'history') end
            end
        end
    end
end

-- On login (and /reload): this character joins the list, its last-seen time is kept.
function Mailer.RegisterMe()
    local c = store()
    seed(c)
    local me = Mailer.Me()
    if not me then return nil end
    local e = add(c, me.name, me.realm, 'auto')
    e.seen = now()
    return e
end

local function sortedList(c)
    local out = {}
    for id, e in pairs(c.list) do out[#out + 1] = {id = id, name = e.name, realm = e.realm or '', source = e.source, seen = e.seen} end
    table.sort(out, function(a, b)
        if a.name:lower() ~= b.name:lower() then return a.name:lower() < b.name:lower() end
        return a.realm:lower() < b.realm:lower()
    end)
    return out
end
-- {id, name, realm, source ('auto' | 'manual' | 'history'), seen, me, favorite, label}, by name.
function Mailer.MyCharacters()
    local c = store()
    seed(c)
    local list = sortedList(c)
    local me = Mailer.Me()
    local fav = {}
    for _, f in ipairs(c.favorites) do fav[Mailer.CharId(f.name, f.realm)] = true end
    local names = {}
    for _, e in ipairs(list) do local k = e.name:lower(); names[k] = (names[k] or 0) + 1 end
    for _, e in ipairs(list) do
        e.me = me ~= nil and e.id == me.id
        e.favorite = fav[e.id] == true
        e.label = Mailer.CharLabel(e, names[e.name:lower()] > 1)
    end
    return list
end
function Mailer.IsMyCharacter(id) return id ~= nil and store().list[id] ~= nil end

-- How a character is written: "Name", or "Name-Realm" when the realm is not yours or (twice the
-- same name) to tell them apart. What you type in "To:" is the same text (Mailer.CharAddress).
function Mailer.CharLabel(e, ambiguous)
    if not e then return '' end
    local here = normRealm(Mailer.Realm()):lower()
    local r = normRealm(e.realm)
    if r ~= '' and (ambiguous or r:lower() ~= here) then return e.name .. '-' .. r end
    return e.name
end
function Mailer.CharAddress(e) return Mailer.CharLabel(e, false) end

function Mailer.AddMyCharacter(text)
    local ch, err = Mailer.ParseCharacter(text)
    if not ch then return false, err end
    local c = store()
    local id = Mailer.CharId(ch.name, ch.realm)
    if c.list[id] then return false, ('%s is already on the list.'):format(Mailer.CharLabel(c.list[id])) end
    local n = 0
    for _ in pairs(c.list) do n = n + 1 end
    if n >= MAX_CHARS then return false, ('Up to %d characters.'):format(MAX_CHARS) end
    add(c, ch.name, ch.realm, 'manual')
    if Mailer.RefreshAll then Mailer.RefreshAll() end
    return true, id
end
-- Removing is for the list only (a character you log in to with the addon comes back by itself).
function Mailer.RemoveMyCharacter(id)
    local c = store()
    if not c.list[id] then return false end
    c.list[id] = nil
    if Mailer.RefreshAll then Mailer.RefreshAll() end
    return true
end

-- Is this sender (as GetInboxHeaderInfo writes it) one of your other characters? Exact name + realm;
-- the logged-in character never counts (mail to yourself does not exist anyway).
function Mailer.SenderAlt(sender)
    if type(sender) ~= 'string' or trim(sender) == '' then return nil end
    local ch = Mailer.SplitCharacter(sender)
    local id = ch and Mailer.CharId(ch.name, ch.realm)
    if not id then return nil end
    local e = store().list[id]
    if not e then return false end
    local me = Mailer.Me()
    if me and me.id == id then return false end
    return true, e, id
end
function Mailer.AltCount()
    local n, me = 0, Mailer.Me()
    for id in pairs(store().list) do if not (me and me.id == id) then n = n + 1 end end
    return n
end

---------------------------------------------------------------------------------------------
-- Favorite recipients (account-wide): an ordered list of {name, realm}; your characters can be on
-- it too (the star on My characters).
---------------------------------------------------------------------------------------------
function Mailer.Favorites()
    local c = store()
    local mine = c.list
    local names = {}
    for _, f in ipairs(c.favorites) do local k = f.name:lower(); names[k] = (names[k] or 0) + 1 end
    local out = {}
    for _, f in ipairs(c.favorites) do
        local id = Mailer.CharId(f.name, f.realm)
        out[#out + 1] = {id = id, name = f.name, realm = f.realm, mine = mine[id] ~= nil,
            label = Mailer.CharLabel(f, (names[f.name:lower()] or 0) > 1)}
    end
    return out
end
function Mailer.IsFavorite(id)
    for _, f in ipairs(store().favorites) do if Mailer.CharId(f.name, f.realm) == id then return true end end
    return false
end
function Mailer.AddFavorite(text)
    local ch, err
    if type(text) == 'table' then ch = {name = text.name, realm = text.realm}
    else ch, err = Mailer.ParseCharacter(text) end
    if not ch then return false, err end
    local c = store()
    local id = Mailer.CharId(ch.name, ch.realm)
    if Mailer.IsFavorite(id) then return true, id end
    if #c.favorites >= MAX_FAVORITES then return false, ('Up to %d favorites.'):format(MAX_FAVORITES) end
    c.favorites[#c.favorites + 1] = {name = trim(ch.name):gsub('%s+', ' '), realm = normRealm(ch.realm)}
    if Mailer.RefreshAll then Mailer.RefreshAll() end
    return true, id
end
function Mailer.RemoveFavorite(id)
    local c = store()
    for i, f in ipairs(c.favorites) do
        if Mailer.CharId(f.name, f.realm) == id then
            table.remove(c.favorites, i)
            if Mailer.RefreshAll then Mailer.RefreshAll() end
            return true
        end
    end
    return false
end
function Mailer.ToggleFavorite(id)
    if Mailer.IsFavorite(id) then return Mailer.RemoveFavorite(id) end
    local e = store().list[id]
    if not e then return false end
    return Mailer.AddFavorite({name = e.name, realm = e.realm})
end

-- The favorites menu next to "To:": favorites first, then your other characters not on it.
-- Each entry: {label, address, id, mine, favorite}. The logged-in character is left out.
function Mailer.RecipientChoices()
    local me = Mailer.Me()
    local out, seen = {}, {}
    for _, f in ipairs(Mailer.Favorites()) do
        if not (me and me.id == f.id) then
            seen[f.id] = true
            out[#out + 1] = {label = f.label, address = Mailer.CharAddress(f), id = f.id, mine = f.mine, favorite = true}
        end
    end
    for _, e in ipairs(Mailer.MyCharacters()) do
        if not e.me and not seen[e.id] then
            out[#out + 1] = {label = e.label, address = Mailer.CharAddress(e), id = e.id, mine = true, favorite = false}
        end
    end
    return out
end
-- A click on a choice: the recipient box gets the name. Nothing is sent, nothing else changes.
function Mailer.FillRecipient(address)
    local box = _G.SendMailNameEditBox
    if not (box and type(address) == 'string' and address ~= '') then return false end
    box:SetText(address)
    if type(box.SetCursorPosition) == 'function' then pcall(box.SetCursorPosition, box, #address) end
    return true
end
