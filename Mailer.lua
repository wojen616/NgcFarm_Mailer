local _, ns = ...
-- NgcFarm Mailer: an NgcFarm module (sidebar -> Modules -> Mailer) that prepares mail with
-- items for your banker and other characters (recipient profiles).
--  * the NgcFarm tab pinned to the mailbox toggles the Mailer frame (same size as the mailbox)
--  * recipient profiles (account-wide): name, recipient character, own ignored items; one default.
--    The frame's "To:" picks the profile for this mailbox visit (the default when it opens)
--  * Items: the mailable items in your bags (profession / reagent bags too) that the picked profile
--    sends: send mode "All except ignored" or "Selected items only"; a click on a row skips the item
--    until the Mailer is closed (struck through), the green + / red - put it on Selected / Ignored
--  * every item list is grouped by the game's item class (collapsible headers, per profile and list)
--  * the logo / title of the frame open the Mailer settings in NgcFarm's main window
--  * Fill Mail: Send Mail tab, the profile's recipient, stacks attached one at a time; it never sends
--  * Ignored: its own tab here and on the module page (same data); Restore brings an item back
--  * after you send a Mailer mail, the next one is filled (option); Collect All / Collect from Alts on
--    this character's mailbox (Collect.lua; with Gold only just the money), Stop while it runs
--  * the window per character (open, position, lock), My characters + favorites (Characters.lua),
--    the Inbox tab and expiring mail (Panels.lua), send rules (Rules.lua) - 1.4.0
--  * values per item (NgcFarm prices), a history of what went to the recipients
--  * Finances moved to the NgcFinances module (1.0.0): Mailer records no money. The Finances button
--    (frame and page) opens NgcFinances when it is installed; without it the button is hidden.
local Mailer = {VERSION = '1.6.2'}
ns.Mailer = Mailer
_G.NgcFarmMailer = Mailer

local MEDIA = 'Interface\\AddOns\\NgcFarm_Mailer\\Media\\'
local ICON = MEDIA .. 'mailer'              -- NgcFarm logo with a small white envelope
local LOGO = MEDIA .. 'mailer_logo'         -- the same, 128 px, for the frame header
local WHITE = 'Interface\\Buttons\\WHITE8X8'
local API = _G.NgcFarmAPI
local ROW = 22
local GOLD_HEX, GREEN_HEX, DIM_HEX = 'd9a16b', '8bd5ab', '8f8f94'
local ATTACH_TIMEOUT = 2                    -- Take All: seconds without an answer before a retry
local TAKE_CHECK = .15                      -- Take All: re-check the inbox this often while waiting
local DEFAULT_THEME = {bg = {.055, .055, .06, .97}, card = {.11, .11, .12, 1}, line = {.2, .2, .22, 1},
    control = {.13, .13, .14, 1}, controlEdge = {.27, .27, .29, 1}, text = {.92, .92, .92}, dim = {.58, .58, .6},
    accent = {.85, .63, .42}}

local function try(obj, method, ...)
    local fn = obj and obj[method]
    if type(fn) == 'function' then return fn(obj, ...) end
end
local function ui() return API and API.UI or {} end
local function theme() return ui().THEME or DEFAULT_THEME end
local function gold() return ui().GOLD or theme().accent or DEFAULT_THEME.accent end
local function trim(s) return type(s) == 'string' and (s:gsub('^%s+', ''):gsub('%s+$', '')) or '' end
local function plural(n, word) return ('%d %s%s'):format(n, word, n == 1 and '' or 's') end
-- 1.5: details under Shift. A tooltip with hidden details ends with a grey "Hold Shift for details" line
-- and is drawn again when Shift is pressed or released while it is open.
local SHIFT_HINT = 'Hold Shift for details'
local function shiftDown() return type(IsShiftKeyDown) == 'function' and IsShiftKeyDown() and true or false end
Mailer.ShiftDown = shiftDown
-- Remember the live renderer even when the pointer first enters with Shift held.
function Mailer.DetailHover(owner, render)
    local function clear(self)
        if Mailer.tipAgain and Mailer.tipAgain[1] == self then Mailer.tipAgain = nil end
        if GameTooltip and try(GameTooltip, 'IsOwned', self) then GameTooltip:Hide() end
    end
    owner:SetScript('OnEnter', function(self)
        Mailer.tipAgain = {self, render}
        render(self)
    end)
    owner:SetScript('OnLeave', clear)
    owner:SetScript('OnHide', clear)
end
do
    local f = CreateFrame('Frame')
    pcall(f.RegisterEvent, f, 'MODIFIER_STATE_CHANGED')
    f:SetScript('OnEvent', function(_, _, key)
        if type(key) == 'string' and not key:find('SHIFT') then return end
        local t = Mailer.tipAgain
        if t and GameTooltip and type(GameTooltip.IsOwned) == 'function' and GameTooltip:IsOwned(t[1]) then t[2](t[1]) end
    end)
end
-- Short money for list rows: "12g 34s", "5s 20c", "80c".
local function shortMoney(c)
    if type(c) ~= 'number' then return '|cff8f8f94—|r' end
    c = math.floor(c + .5)
    local g, s, cc = math.floor(c / 10000), math.floor(c / 100) % 100, c % 100
    if g > 0 then return ('%d|cffffd700g|r %d|cffc7c7cfs|r'):format(g, s) end
    if s > 0 then return ('%d|cffc7c7cfs|r %d|cffeda55fc|r'):format(s, cc) end
    return ('%d|cffeda55fc|r'):format(cc)
end
Mailer.ShortMoney = shortMoney

local function skin(f, bg, edge)
    if ui().skin then return ui().skin(f, bg, edge) end
    try(f, 'SetBackdrop', {bgFile = WHITE, edgeFile = WHITE, edgeSize = 1})
    try(f, 'SetBackdropColor', bg[1], bg[2], bg[3], bg[4] or 1)
    try(f, 'SetBackdropBorderColor', edge[1], edge[2], edge[3], edge[4] or 1)
end
local function label(parent, text, x, y, width, size)
    if ui().label then return ui().label(parent, text, x, y, width, size) end
    local f = parent:CreateFontString(nil, 'OVERLAY', 'GameFontNormal')
    f:SetPoint('TOPLEFT', x, y); try(f, 'SetWidth', width); try(f, 'SetJustifyH', 'LEFT')
    try(f, 'SetFont', STANDARD_TEXT_FONT or 'Fonts\\FRIZQT__.TTF', size or 14)
    f:SetText(text); return f
end
local function button(parent, text, x, y, w, fn)
    if ui().button then return ui().button(parent, text, x, y, w, fn) end
    local b = CreateFrame('Button', nil, parent, 'UIPanelButtonTemplate')
    b:SetPoint('TOPLEFT', x, y); b:SetSize(w, 25); b:SetText(text); b:SetScript('OnClick', fn)
    return b
end
local function setEnabled(b, on)
    if type(b.SetEnabled) == 'function' then b:SetEnabled(on and true or false)
    elseif on then try(b, 'Enable') else try(b, 'Disable') end
end
local function place(widget, ...) try(widget, 'ClearAllPoints'); widget:SetPoint(...) end
local function after(seconds, fn) if C_Timer and C_Timer.After then C_Timer.After(seconds, fn); return true end end

---------------------------------------------------------------------------------------------
-- Saved data. NgcFarmDB is the account's SavedVariables file (NgcFarm.toc: SavedVariables), so
-- NgcFarmDB.modules.mailer is shared by every character of this WoW account on this computer.
-- The configuration lives there once (0.9.0):
--   recipients = {version, profiles = {[id] = profile}, order = {id...}, default = id, nextId,
--                 migrated = {["Name-Realm"] = version}}   -- old per-character data already merged
--   profile    = {id, name, character, realm, mode, ignored = {[itemID] = {name, link, icon}},
--                 selected = {[itemID] = {name, link, icon}}, origin}
--   noFood / noBuffs = true: never send food and drink / buff consumables (1.6.0), over any list.
--   mode 'ignored' (All except ignored, the default) or 'selected' (Selected items only, 0.10.0).
--   goldOnly, refill, sort, frameOpen, history. (finance, the money records before 1.0.0, is read,
--   imported and then removed by NgcFinances; Mailer no longer touches it.)
-- What happens now (bags, mail, the profile picked at the open mailbox, Fill Mail / Take All) is
-- never saved. Before 0.9.0 the banker and ignored items were kept per character in
-- chars["Name-Realm"]; that data stays where it is and is merged once (MigrateRecipients).
---------------------------------------------------------------------------------------------
local RECIPIENTS_VERSION = 2                -- 2: send mode + Selected list (0.10.0)
local MAX_PROFILES = 40
local function realm()
    local r = GetNormalizedRealmName and GetNormalizedRealmName()
    if type(r) ~= 'string' or r == '' then r = GetRealmName and GetRealmName() end
    return (type(r) == 'string' and r or ''):gsub('%s+', '')
end
local function moduleDB()
    local m = API and API.DB('mailer') or Mailer._db
    if not m then m = {}; Mailer._db = m end
    if type(m.chars) ~= 'table' then m.chars = {} end
    -- 0.6.0 (never released) had Auction House filters; they mean something else than Gold only.
    m.takeAH, m.takeExpired, m.ahSenders = nil, nil, nil
    return m
end
Mailer.ModuleDB = moduleDB
Mailer.Realm = realm

-- Who is logged in. WoW Forever has no realms: a character has a first name and a surname
-- ("Ada Bank"), unique in the region; the old key "Name-<realm>" was "Ada-" there, the same for
-- "Ada Stone" and "Ada Bank". The surname (or the realm on realm servers) comes from
-- UnitFullName / UnitName / the player GUID, whichever the client answers.
local function playerName()
    local name = UnitName and UnitName('player')
    if type(name) ~= 'string' or name == '' or name == UNKNOWNOBJECT then return nil end
    return name
end
function Mailer.Identity()
    local name = playerName()
    if not name then return nil end
    local first, second = name, nil
    if name:find(' ') then first, second = name:match('^(%S+)%s+(.+)$') end
    local function take(s) if not second and type(s) == 'string' and trim(s) ~= '' then second = trim(s) end end
    if UnitFullName then local _, s = UnitFullName('player'); take(s) end
    if UnitName then local _, s = UnitName('player'); take(s) end
    if GetPlayerInfoByGUID and UnitGUID then
        local ok, _, _, _, _, _, _, s = pcall(GetPlayerInfoByGUID, UnitGUID('player'))
        if ok then take(s) end
    end
    local r = realm()
    if second then second = second:gsub('%s+', '') end
    if second == '' or (second and second:lower() == r:lower()) then second = nil end
    -- key: "First-Surname" (WoW Forever) or "Name-Realm"; full: what you type to mail it.
    local key = second and (first .. '-' .. second) or (first .. '-' .. r)
    return {first = first, surname = second, realm = r, key = key, legacyKey = name .. '-' .. r,
        full = second and (first .. ' ' .. second) or first}
end
function Mailer.CharKey() local id = Mailer.Identity(); return id and id.key end
-- "Ada-Bank" -> "Ada Bank" (no realms), "Farmer-LivingFlame" -> "Farmer".
function Mailer.KeyLabel(key)
    if type(key) ~= 'string' then return '?' end
    local first, rest = key:match('^([^%-]+)%-(.*)$')
    if not first then return key end
    if realm() == '' and rest ~= '' then return first .. ' ' .. rest end
    return first
end

-- A character as one comparable string: letters without spaces, lower case, "@realm".
local function nameId(name, r)
    name = trim(name)
    if name == '' then return nil end
    local n, nr = name:match('^([^%-]+)%-(.+)$')
    if n then name, r = n, nr end
    return (name:gsub('[%s%-]+', ''):lower()) .. '@' .. ((r or ''):gsub('%s+', ''):lower())
end
Mailer.NameId = nameId
-- The ids of the logged-in character (with a surname, the first name alone is not enough).
local function myIds()
    local id = Mailer.Identity()
    if not id then return {} end
    if id.surname then return {[nameId(id.first .. id.surname, id.realm)] = true} end
    return {[nameId(id.first, id.realm)] = true}
end

---------------------------------------------------------------------------------------------
-- Recipient profiles (account-wide). A profile has a lasting id ("p1", "p2"... never reused),
-- a display name, a recipient character and its own ignored items. Names are not unique.
---------------------------------------------------------------------------------------------
local function count(t) local n = 0; for _ in pairs(t) do n = n + 1 end; return n end
local function sameKeys(a, b)
    if count(a) ~= count(b) then return false end
    for k in pairs(a) do if b[k] == nil then return false end end
    return true
end
local function copyIgnored(t)
    local out = {}
    for id, v in pairs(type(t) == 'table' and t or {}) do
        local n = tonumber(id)
        if n then out[n] = type(v) == 'table' and {name = v.name, link = v.link, icon = v.icon} or {} end
    end
    return out
end
local function newProfile(r, name, character, prealm, ignored, origin)
    local id = 'p' .. r.nextId
    r.nextId = r.nextId + 1
    local p = {id = id, name = name, character = character, realm = prealm or '', mode = 'ignored', ignored = ignored or {},
        selected = {}, origin = origin}
    r.profiles[id] = p
    r.order[#r.order + 1] = id
    return p
end
local function nameUsed(r, name)
    for _, p in pairs(r.profiles) do if p.name:lower() == name:lower() then return true end end
    return false
end

-- Broken or missing parts repaired; never drops a valid profile or an ignored item.
local function normalize(r)
    if type(r.profiles) ~= 'table' then r.profiles = {} end
    if type(r.migrated) ~= 'table' then r.migrated = {} end
    local maxN = 0
    for key, p in pairs(r.profiles) do
        if type(key) ~= 'string' or type(p) ~= 'table' then r.profiles[key] = nil
        else
            p.id = key
            p.name = trim(p.name) ~= '' and trim(p.name) or 'Profile'
            if type(p.character) ~= 'string' or trim(p.character) == '' then p.character = nil else p.character = trim(p.character) end
            if type(p.realm) ~= 'string' then p.realm = '' end
            if type(p.ignored) ~= 'table' then p.ignored = {} end
            if type(p.selected) ~= 'table' then p.selected = {} end
            if p.mode ~= 'selected' then p.mode = 'ignored' end      -- profiles from before 0.10.0: unchanged
            p.noFood, p.noBuffs = p.noFood == true or nil, p.noBuffs == true or nil   -- off unless ticked
            local n = tonumber(key:match('^p(%d+)$'))
            if n and n > maxN then maxN = n end
        end
    end
    r.nextId = math.max(tonumber(r.nextId) or 1, maxN + 1)
    local order, seen = {}, {}
    for _, id in ipairs(type(r.order) == 'table' and r.order or {}) do
        if r.profiles[id] and not seen[id] then order[#order + 1] = id; seen[id] = true end
    end
    local rest = {}
    for id in pairs(r.profiles) do if not seen[id] then rest[#rest + 1] = id end end
    table.sort(rest, function(a, b)
        local x, y = tonumber(a:match('%d+')) or 0, tonumber(b:match('%d+')) or 0
        if x ~= y then return x < y end
        return a < b
    end)
    for _, id in ipairs(rest) do order[#order + 1] = id end
    r.order = order
    if not r.profiles[r.default] then r.default = order[1] end
end

-- One old configuration (banker + ignored of a character, or the 0.2.0 account one) into the
-- account's profiles. The same recipient with the same ignored items: already there. Anything
-- else becomes its own profile; ignored lists are never added together.
local function mergeLegacy(r, banker, ignored, legacyRealm, origin)
    local character, prealm
    local parsed = Mailer.ParseName(banker)
    if parsed then
        local n, pr = parsed:match('^([^%-]+)%-(.+)$')
        if n and (legacyRealm or '') == '' then n, pr = n .. ' ' .. pr, '' end
        character, prealm = n or parsed, pr or legacyRealm or ''
    end
    ignored = copyIgnored(ignored)
    if not character and next(ignored) == nil then return nil end
    local want = character and nameId(character, prealm)
    for _, id in ipairs(r.order) do
        local p = r.profiles[id]
        local have = p.character and nameId(p.character, p.realm)
        if have == want and sameKeys(p.ignored, ignored) then return p, 'same' end
    end
    local name = 'Banker'
    if nameUsed(r, name) then
        name = ('Banker (%s)'):format(origin or 'old')
        local base, n = name, 2
        while nameUsed(r, name) do name = ('%s %d'):format(base, n); n = n + 1 end
    end
    local p = newProfile(r, name, character, prealm, ignored, origin)
    if not r.default then r.default = p.id end           -- the account's default comes first
    return p, 'new'
end

-- Versioned and idempotent: every old source is merged once and remembered in r.migrated, so a
-- profile deleted or changed later is never brought back by old data. The old data is not
-- touched. All of it is in this account file already, so every character's old settings are
-- merged on the first load: the logged-in character first (its banker becomes the default when
-- the account has none yet), then the 0.2.0 account settings, then the others by name.
function Mailer.MigrateRecipients(m)
    m = m or moduleDB()
    local r = m.recipients
    if type(r) ~= 'table' then r = {}; m.recipients = r end
    normalize(r)
    local id = Mailer.Identity()
    local sources = {}
    for key, c in pairs(m.chars) do
        if type(key) == 'string' and type(c) == 'table' and not r.migrated[key] then
            sources[#sources + 1] = {key = key, banker = c.banker, ignored = c.ignored}
        end
    end
    local mine = id and id.legacyKey
    table.sort(sources, function(a, b)
        if (a.key == mine) ~= (b.key == mine) then return a.key == mine end
        return a.key < b.key
    end)
    if not r.migrated['@account'] and (m.banker ~= nil or type(m.ignored) == 'table') then
        table.insert(sources, (sources[1] and sources[1].key == mine) and 2 or 1,
            {key = '@account', banker = m.banker, ignored = m.ignored, origin = 'account'})
    end
    for _, s in ipairs(sources) do
        local first, legacyRealm = s.key:match('^([^%-]+)%-(.*)$')
        mergeLegacy(r, type(s.banker) == 'string' and s.banker or '', s.ignored, legacyRealm or realm(), s.origin or first or s.key)
        r.migrated[s.key] = RECIPIENTS_VERSION
    end
    if not next(r.profiles) then
        local p = newProfile(r, 'Banker', nil, '', {}, nil)
        r.default = p.id
    end
    normalize(r)
    r.version = math.max(tonumber(r.version) or 0, RECIPIENTS_VERSION)
    return r
end

local checked                                -- the recipients table already migrated this session
local function recipients()
    local m = moduleDB()
    local r = m.recipients
    if r ~= checked or type(r) ~= 'table' then
        r = Mailer.MigrateRecipients(m)
        checked = r
    end
    return r, m
end
Mailer.Recipients = recipients
-- Kept for code that asks for "this character's settings": now the account's.
function Mailer.DB() return recipients() end

function Mailer.HasValues() return API and type(API.ItemValue) == 'function' or false end
function Mailer.SortMode() return moduleDB().sort == 'name' and 'name' or 'value' end
function Mailer.ToggleSort()
    moduleDB().sort = Mailer.SortMode() == 'value' and 'name' or 'value'
    Mailer.RefreshAll()
end
function Mailer.RefillOn() return moduleDB().refill ~= false end
local function money(c) return API and API.Money and API.Money(c) or (tostring(c) .. 'c') end

-- AH and vendor prices for the Total line (1.4.2). AH: NgcFarm's own price mechanism (the source chosen
-- in its Options, with its AH-to-AH fallback); never a vendor price in its place. Vendor: the item's
-- sell price from item data (NgcFarm's reading of it when NgcFarm is loaded: the tooltip value on
-- Forever, else item info). nil = no price known (never 0); 0 is a real vendor price (cannot be sold).
local function priceLib()
    local ns = _G.NgcFarm
    local P = type(ns) == 'table' and type(ns.Prices) == 'table' and ns.Prices or nil
    return P
end
function Mailer.UnitPrices(id)
    local P = priceLib()
    local ah, ahSource, vendor
    if P and type(P.Market) == 'function' then
        local ok, v, meta = pcall(P.Market, id)
        if ok and type(v) == 'number' and v > 0 then
            ah = v
            ahSource = type(meta) == 'table' and meta.source and tostring(meta.source) or nil
        end
    end
    if P and type(P.Vendor) == 'function' then             -- NgcFarm reads item data (tooltip, then item info)
        local ok, v = pcall(P.Vendor, id)
        if ok and type(v) == 'number' and v >= 0 then vendor = v end
    else
        local info = (C_Item and C_Item.GetItemInfo) or GetItemInfo
        if type(info) == 'function' then
            local ok, name, _, _, _, _, _, _, _, _, _, sell = pcall(info, id)
            if ok and name and type(sell) == 'number' and sell >= 0 then vendor = sell end
        end
    end
    return ah, ahSource, vendor
end
-- The AH source named in tooltips: the one chosen in NgcFarm's Options (+ fallback when it is on).
function Mailer.AHSourceName()
    local P = priceLib()
    if not (P and type(P.Source) == 'function') then return nil end
    local ok, s = pcall(P.Source)
    local name = ok and P.SOURCE_NAMES and P.SOURCE_NAMES[s] or s
    if not name then return nil end
    local fb = type(P.FallbackEnabled) == 'function' and select(2, pcall(P.FallbackEnabled))
    return fb and (tostring(name) .. ', then the other AH sources') or tostring(name)
end
-- AH and Vendor sums of a list (the entries Fill Mail would attach; skipped ones left out):
-- unit price x count; items without a price are counted, never added as 0.
function Mailer.ValueSums(order)
    local r = {ah = 0, vendor = 0, ahMissing = 0, vendorMissing = 0, items = 0, units = 0, stacks = 0, ahSources = {}}
    local seen = {}
    for _, e in ipairs(order or {}) do
        if not e.skipped then
            local n = tonumber(e.count) or 0
            r.items = r.items + 1; r.units = r.units + n; r.stacks = r.stacks + (tonumber(e.stacks) or 0)
            local ah, src, vendor = Mailer.UnitPrices(e.id)
            e.ahUnit, e.vendorUnit = ah, vendor
            if ah then
                r.ah = r.ah + ah * n
                if src and not seen[src] then seen[src] = true; r.ahSources[#r.ahSources + 1] = src end
            else r.ahMissing = r.ahMissing + 1 end
            if vendor then r.vendor = r.vendor + vendor * n else r.vendorMissing = r.vendorMissing + 1 end
        end
    end
    return r
end

-- Character names: "Name" or "Name-Realm". Names may have spaces on WoW Forever ("First
-- Surname"); realm spaces are dropped, like the game does.
function Mailer.ParseName(text)
    local s = trim(text)
    if s == '' then return nil end
    local name, r = s:match('^([^%-]+)%-(.*)$')
    name = trim(name or s)
    name = name:gsub('%s+', ' ')                 -- WoW Forever names have spaces ("Ada Bank")
    if name == '' or name:find('[%d%p]') then return nil, 'A character name has letters and spaces only.' end
    if r then
        r = r:gsub('%s+', '')
        if r == '' then return nil, 'Add the realm after the dash, or remove the dash.' end
        return name .. '-' .. r
    end
    return name
end
local function splitName(s)
    local n, r = s:match('^([^%-]+)%-(.+)$')
    return trim(n or s):gsub('%s+', ' '):lower(), (r or realm()):gsub('%s+', ''):lower()
end
function Mailer.SameCharacter(a, b)
    if trim(a) == '' or trim(b) == '' then return false end
    local an, ar = splitName(trim(a))
    local bn, br = splitName(trim(b))
    return an == bn and ar == br
end

function Mailer.Profiles()
    local r = recipients()
    local out = {}
    for _, id in ipairs(r.order) do out[#out + 1] = r.profiles[id] end
    return out
end
function Mailer.Profile(id) return id and recipients().profiles[id] or nil end
function Mailer.DefaultProfile() local r = recipients(); return r.profiles[r.default] end
function Mailer.DefaultId() return recipients().default end
-- The profile picked at the open mailbox (not saved): the default when the mailbox opens.
function Mailer.ActiveProfile()
    local p = Mailer.Profile(Mailer.activeId)
    if not p then p = Mailer.DefaultProfile(); Mailer.activeId = p.id end
    return p
end
-- What to type as the recipient: "Name" on this realm (or without realms), else "Name-Realm".
function Mailer.Address(p)
    if not (p and p.character) then return nil end
    if p.realm ~= '' and realm() ~= '' and p.realm:lower() ~= realm():lower() then return p.character .. '-' .. p.realm end
    if p.realm ~= '' and realm() == '' then return p.character .. '-' .. p.realm end
    return p.character
end
-- Shown in the edit box and the dropdown: the realm only when it is not this one.
function Mailer.CharacterText(p) return Mailer.Address(p) or '' end
function Mailer.IsMe(p)
    if not (p and p.character) then return false end
    return myIds()[nameId(p.character, p.realm ~= '' and p.realm or realm())] == true
end
function Mailer.ProfileLabel(p)
    if not p then return '' end
    local who = Mailer.Address(p) or 'no character'
    if Mailer.IsMe(p) then who = who .. ' (This character)' end
    return p.name .. ' — ' .. who
end
-- Compatibility: the recipient of the profile picked at the mailbox.
function Mailer.Banker() return Mailer.Address(Mailer.ActiveProfile()) end

local function busyWith(id) return Mailer._fill and Mailer._fill.profileId == id end
local SELECT_HINT = 'Add items to choose what to send.'
local BUSY = 'Fill Mail is using this profile. Try again when it is done.'

function Mailer.SelectProfile(id)
    if Mailer._fill then return false, 'Fill Mail is running: change the recipient when it is done.' end
    if not Mailer.Profile(id) then return false end
    if Mailer.activeId ~= id then
        Mailer.activeId = id
        Mailer.message = nil                      -- a result about the other recipient no longer fits
        Mailer.refillPending = false
    end
    Mailer.RefreshAll()
    return true
end
function Mailer.AddProfile()
    local r = recipients()
    if #r.order >= MAX_PROFILES then return nil, ('Up to %d profiles.'):format(MAX_PROFILES) end
    local n = 1
    while nameUsed(r, 'Alt ' .. n) do n = n + 1 end
    local p = newProfile(r, 'Alt ' .. n, nil, '', {}, nil)
    Mailer.RefreshAll()
    return p
end
function Mailer.RenameProfile(id, text)
    local p = Mailer.Profile(id)
    if not p then return false end
    local name = trim(text):gsub('%s+', ' ')
    if name == '' then return false, 'A profile needs a name.' end
    if #name > 64 then return false, 'That name is too long.' end
    p.name = name                                  -- id, recipient, ignored and default stay
    Mailer.RefreshAll()
    return true
end
function Mailer.SetProfileCharacter(id, text)
    local p = Mailer.Profile(id)
    if not p then return false end
    if busyWith(id) then return false, BUSY end
    local name, err = Mailer.ParseName(text)
    if err then return false, err end
    if not name then p.character, p.realm = nil, ''
    else
        local n, r = name:match('^([^%-]+)%-(.+)$')
        if n and realm() == '' then n, r = n .. ' ' .. r, '' end    -- no realms (WoW Forever): "First-Surname"
        -- A name without a realm belongs to the realm it was entered on; kept, never re-guessed later.
        p.character, p.realm = n or name, r or realm()
    end
    Mailer.RefreshAll()
    return true
end
function Mailer.SetDefaultProfile(id)
    if not Mailer.Profile(id) then return false end
    recipients().default = id
    Mailer.RefreshAll()
    return true
end
function Mailer.DeleteProfile(id)
    local r = recipients()
    if not r.profiles[id] then return false end
    if busyWith(id) then return false, BUSY end
    if #r.order <= 1 then return false, 'Keep at least one profile.' end
    local at
    for i, pid in ipairs(r.order) do if pid == id then at = i end end
    table.remove(r.order, at)
    r.profiles[id] = nil
    if type(moduleDB().groups) == 'table' then moduleDB().groups[id] = nil end
    if r.default == id then r.default = r.order[1] end       -- the first profile: predictable
    if Mailer.activeId == id then Mailer.activeId = r.default; Mailer.message = nil; Mailer.refillPending = false end
    Mailer.RefreshAll()
    return true, r.order[math.min(at, #r.order)]
end
-- Compatibility (0.8): set the recipient of the profile picked at the mailbox.
function Mailer.SetBanker(text)
    local ok, err = Mailer.SetProfileCharacter(Mailer.ActiveProfile().id, text)
    Mailer.bankerError = err
    if err then Mailer.RefreshAll() end
    return ok, err
end

-- Can mail reach this profile's recipient from here? Self, another realm the client does not
-- connect to, and a recipient known to be of the other faction cannot.
function Mailer.CanMail(p)
    if not (p and p.character) then return false, 'No recipient for this profile. Set one in NgcFarm → Mailer.' end
    local addr = Mailer.Address(p)
    if not Mailer.ParseName(addr) then return false, 'The recipient name is not valid. Fix it in NgcFarm → Mailer.' end
    if Mailer.IsMe(p) then return false, 'This character is the recipient. Log in to another one to mail.' end
    local here = realm()
    if p.realm ~= '' and here ~= '' and p.realm:lower() ~= here:lower() then
        local ok = false
        if GetAutoCompleteRealms then
            for _, r in ipairs(GetAutoCompleteRealms() or {}) do
                if type(r) == 'string' and r:gsub('%s+', ''):lower() == p.realm:lower() then ok = true end
            end
        end
        if not ok then return false, ('Mail does not reach %s from this realm.'):format(p.realm) end
    end
    -- Faction: only from NgcFinances (optional), and only for an exact match on one of your characters.
    local FA = _G.NgcFinancesAPI
    local known
    if type(FA) == 'table' and type(FA.FindCharacter) == 'function' then
        local ok, c = pcall(FA.FindCharacter, p.character, p.realm ~= '' and p.realm or here)
        if ok and type(c) == 'table' and c.exact == true then known = c end
    end
    local mine = UnitFactionGroup and UnitFactionGroup('player')
    if known and known.faction and mine and mine ~= 'Neutral' and known.faction ~= mine then
        return false, ('%s is %s: mail stays within your faction.'):format(addr, known.faction)
    end
    return true
end

---------------------------------------------------------------------------------------------
-- Bags: the backpack, the bag slots (profession bags sit there too) and the reagent bag when
-- the client has one. The bank is never read.
---------------------------------------------------------------------------------------------
function Mailer.Bags()
    local list, n = {}, NUM_BAG_SLOTS or 4
    for bag = 0, n do list[#list + 1] = bag end
    for i = 1, NUM_REAGENTBAG_SLOTS or 0 do list[#list + 1] = n + i end
    return list
end
local function numSlots(bag)
    if C_Container and C_Container.GetContainerNumSlots then return C_Container.GetContainerNumSlots(bag) or 0 end
    return GetContainerNumSlots and GetContainerNumSlots(bag) or 0
end
local function slotInfo(bag, slot)
    if C_Container and C_Container.GetContainerItemInfo then
        local i = C_Container.GetContainerItemInfo(bag, slot)
        if not i then return nil end
        return {itemID = i.itemID, count = i.stackCount or 1, link = i.hyperlink, icon = i.iconFileID,
            quality = i.quality, bound = i.isBound, locked = i.isLocked}
    end
    if GetContainerItemInfo then
        local icon, count, locked, quality, _, _, link, _, _, itemID, bound = GetContainerItemInfo(bag, slot)
        if not (icon or link) then return nil end
        if not itemID and link then itemID = tonumber(link:match('item:(%d+)')) end
        return {itemID = itemID, count = count or 1, link = link, icon = icon, quality = quality, bound = bound, locked = locked}
    end
end
local function pickup(bag, slot)
    if C_Container and C_Container.PickupContainerItem then return C_Container.PickupContainerItem(bag, slot) end
    if PickupContainerItem then return PickupContainerItem(bag, slot) end
end
local function requestItem(id)
    if C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, id) end
end
-- Item class of an item id, from the game's item data (WoW Forever: C_Item.GetItemInfoInstant /
-- C_Item.GetItemClassInfo; the old globals elsewhere). Returns the class id (the group key) and its
-- localized name, or nil while the client has no data for the item (then it is requested).
local OTHER, OTHER_KEY = 'Other', 'other'
local classNames, itemClass = {}, {}       -- [classID] = localized name; [itemID] = classID (once known)
local function call(t, name, ...)
    local fn = t and t[name]
    if type(fn) ~= 'function' then return end
    return select(2, pcall(fn, ...))
end
local function pack(ok, ...) if ok then return {...} end end
local function infoInstant(id)
    local fn = C_Item and C_Item.GetItemInfoInstant or _G.GetItemInfoInstant
    if type(fn) ~= 'function' then return end
    return pack(pcall(fn, id))
end
local function infoFull(id)
    local fn = C_Item and C_Item.GetItemInfo or _G.GetItemInfo
    if type(fn) ~= 'function' then return end
    return pack(pcall(fn, id))
end
local function className(classID, fallback)
    if classNames[classID] then return classNames[classID] end
    local n = call(C_Item, 'GetItemClassInfo', classID)
    if type(n) ~= 'string' or n == '' then n = call(_G, 'GetItemClassInfo', classID) end
    if type(n) ~= 'string' or n == '' then n = type(fallback) == 'string' and fallback ~= '' and fallback or nil end
    if n then classNames[classID] = n end
    return n
end
function Mailer.Category(id)
    id = tonumber(id)
    if not id then return OTHER_KEY, OTHER end
    local cid = itemClass[id]
    if cid then return cid, className(cid) or OTHER end
    local typeName
    local r = infoInstant(id)                            -- itemID, itemType, subType, equipLoc, icon, classID
    if r and r[1] and type(r[6]) == 'number' then cid, typeName = r[6], r[2] end
    if not cid then
        r = infoFull(id)                                 -- ..., [6] itemType, ..., [12] classID
        if r and r[1] and type(r[12]) == 'number' then cid, typeName = r[12], r[6] end
    end
    if not cid then
        if C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, id) end
        return OTHER_KEY, OTHER
    end
    local name = className(cid, typeName)
    if not name then return OTHER_KEY, OTHER end
    itemClass[id] = cid
    return cid, name
end
Mailer.OTHER = OTHER

local function itemIcon(id)
    if C_Item and C_Item.GetItemIconByID then return C_Item.GetItemIconByID(id) end
    if GetItemIcon then return GetItemIcon(id) end
end

-- Hidden tooltip: once per item id for things the API does not say (conjured, quest item), and
-- per slot when the client does not report whether the slot is bound.
local scanTip
local function tooltipFlags(bag, slot)
    if not scanTip then
        if not CreateFrame then return {} end
        scanTip = CreateFrame('GameTooltip', 'NgcFarmMailerScanTip', nil, 'GameTooltipTemplate')
    end
    if type(scanTip.SetBagItem) ~= 'function' then return {} end
    try(scanTip, 'SetOwner', WorldFrame or UIParent, 'ANCHOR_NONE')
    try(scanTip, 'ClearLines')
    scanTip:SetBagItem(bag, slot)
    local flags = {}
    for i = 2, math.min(8, try(scanTip, 'NumLines') or 0) do
        local fs = _G['NgcFarmMailerScanTipTextLeft' .. i]
        local t = fs and fs:GetText()
        if t then
            if t == ITEM_SOULBOUND or t == ITEM_ACCOUNTBOUND or t == ITEM_BNETACCOUNTBOUND then flags.bound = true end
            if t == ITEM_BIND_QUEST or t == ITEM_CONJURED then flags.never = true end
        end
    end
    return flags
end

local slotBound = {}                    -- "bag:slot" -> {link, bound}: tooltip read once per slot content
local neverMail = {}                    -- itemID -> true/false, found once per session
-- true: can be mailed; false: cannot; nil: item data not loaded yet (asked for, list refreshes)
local function mailable(bag, slot, it)
    if it.bound then return false end
    if C_Item and C_Item.IsBound and ItemLocation and ItemLocation.CreateFromBagAndSlot then
        local ok, bound = pcall(C_Item.IsBound, ItemLocation:CreateFromBagAndSlot(bag, slot))
        if ok and bound then return false end
    end
    local never = neverMail[it.itemID]
    if never == nil and GetItemInfo then
        local info = {GetItemInfo(it.itemID)}
        if not info[1] then requestItem(it.itemID); return nil end
        -- bindType 1 = bind on pickup (soulbound in bags), 4 = quest item: never mailable.
        if info[14] == 1 or info[14] == 4 then never = true end
    end
    if it.bound == nil and never ~= true then
        -- The client does not say whether this slot is bound: read its tooltip once per content.
        local key, cached = bag .. ':' .. slot, slotBound[bag .. ':' .. slot]
        if not (cached and cached.link == it.link) then
            local flags = tooltipFlags(bag, slot)
            cached = {link = it.link, bound = flags.bound and true or false}
            slotBound[key] = cached
            if never == nil then never = flags.never and true or false; neverMail[it.itemID] = never end
        end
        if cached.bound then return false end
    end
    if never == nil then
        local flags = tooltipFlags(bag, slot)
        never = flags.never and true or false
        neverMail[it.itemID] = never
    end
    return not never
end

local function nameOf(id, link)
    local n = link and link:match('%[(.-)%]')
    if not n and GetItemInfo then n = GetItemInfo(id) end
    if not n then requestItem(id) end
    return n or ('item ' .. tostring(id))
end

-- Mailable items the profile sends (default: the one picked at the mailbox), grouped by item id
-- (by value or name), and the real stacks Fill Mail may attach. Send mode "All except ignored":
-- every mailable item not on Ignored; "Selected items only": only item ids on Selected (an empty
-- Selected list sends nothing). Locked slots (in the mail, being moved) are left out.
local function profileOf(id) return Mailer.Profile(id) or Mailer.ActiveProfile() end
function Mailer.Mode(profileId) return profileOf(profileId).mode == 'selected' and 'selected' or 'ignored' end
-- "No food/drink" and "No buff consumables" (1.6.0): kinds of items a profile never sends, also when
-- they are on Selected. Told by item class / subclass, by id where the game files them as Other, and
-- by the item's text for buff food (Well Fed) and potions.
local held
do
    local function set(...) local t = {}; for _, id in ipairs({...}) do t[id] = true end; return t end
    local CONSUMABLE = Enum and Enum.ItemClass and Enum.ItemClass.Consumable or 0
    local POTION, ELIXIR, FLASK, SCROLL, FOOD = 1, 2, 3, 4, 5      -- Enum.ItemConsumableSubclass
    -- Buffs the game files as Consumable / Other: weapon stones, oils, lures, poisons (the same ids as
    -- NgcFarm_Buff), Juju, Blasted Lands and Zanza buffs, Winterfall Firewater.
    local BUFF_IDS = set(2862, 2863, 2871, 7964, 12404, 18262, 23122, 287978, 287980, 3239, 3240, 3241, 7965, 12643,
        3824, 3829, 20744, 20746, 20750, 20749, 23123, 287979, 20745, 20747, 20748,
        6529, 6530, 6532, 6533, 6811, 7307, 291005,
        6947, 6949, 6950, 8926, 8927, 8928, 2892, 2893, 8984, 8985, 20844, 3775, 3776, 5237, 6951, 9186, 10918, 10920, 10921, 10922,
        12450, 12451, 12455, 12457, 12458, 12459, 12460, 8410, 8411, 8412, 8423, 8424, 20079, 20080, 20081, 12820)
    -- Potions that only give back health, mana or rage: no buff.
    local RESTORE_IDS = set(118, 858, 929, 1710, 3928, 4596, 13446, 18839, 2455, 3385, 3827, 6149, 13443, 13444, 18841,
        2456, 18253, 5631, 5633)
    local WELL_FED = 19705
    -- The item's tooltip lines in lower case; nil while the client has no text for it.
    local function itemText(id)
        local data = call(C_TooltipInfo, 'GetItemByID', id)
        if type(data) ~= 'table' or type(data.lines) ~= 'table' or #data.lines == 0 then return nil end
        local out = {}
        for _, l in ipairs(data.lines) do
            local t = l.leftText
            if type(t) == 'string' and not (issecretvalue and issecretvalue(t)) then out[#out + 1] = t:lower() end
        end
        return out
    end
    local kinds = {}                       -- [itemID] = {food, buff}, once known for sure
    -- food, buff (true / false); both true while the client does not know the item yet.
    function Mailer.ConsumableKind(id)
        local k = kinds[id]
        if k then return k[1], k[2] end
        local r, cls, sub = infoInstant(id), nil, nil
        if r and r[1] and type(r[6]) == 'number' then cls, sub = r[6], r[7] end
        if not cls then
            r = infoFull(id)
            if r and r[1] and type(r[12]) == 'number' then cls, sub = r[12], r[13] end
        end
        if not cls then requestItem(id); return true, true end
        local food = cls == CONSUMABLE and sub == FOOD
        local buff, sure = BUFF_IDS[id] == true, true
        if not buff and cls == CONSUMABLE then
            if sub == ELIXIR or sub == FLASK or sub == SCROLL then buff = true
            elseif sub == FOOD or (sub == POTION and not RESTORE_IDS[id]) then
                local text = itemText(id)
                if not text then
                    -- no text yet: kept back for now (without the tooltip API food counts as plain food)
                    buff = sub == POTION or type(C_TooltipInfo) == 'table'
                    sure = false
                    requestItem(id)
                elseif sub == FOOD then
                    local name = call(C_Spell, 'GetSpellName', WELL_FED)
                    name = type(name) == 'string' and name:lower() or 'well fed'
                    for _, t in ipairs(text) do if t:find(name, 1, true) then buff = true end end
                    sure = buff                              -- a fresh item's text may still be incomplete
                else
                    buff = true
                    for _, t in ipairs(text) do
                        if t:find('^use: restores ') or t:find('^use: instantly restores ') then buff = false end
                    end
                    sure = not buff
                end
            end
        end
        if sure then kinds[id] = {food, buff} end
        return food, buff
    end
    function held(rules, id)
        if not (rules.noFood or rules.noBuffs) then return false end
        local food, buff = Mailer.ConsumableKind(id)
        return (rules.noFood and food or rules.noBuffs and buff) and true or false
    end
end
Mailer.Held = held
-- Do the send mode and its list let this item id go? (rules: a profile or a Fill Mail snapshot)
local function listed(rules, id)
    if rules.mode == 'selected' then return rules.selected[id] ~= nil end
    return rules.ignored[id] == nil
end
-- ... and is it not a kind the profile never sends?
local function allowed(rules, id) return listed(rules, id) and not held(rules, id) end
Mailer.Allowed = allowed

-- Temporary skips: a click on an Items row leaves that item id out of Fill Mail for one profile
-- until the Mailer is closed (the mailbox window and the Mailer page both hidden). Never saved:
-- not in SavedVariables, not on Selected / Ignored. Each profile has its own set.
local skips = {}                          -- [profileId] = {[itemID] = true}
Mailer.rev = 0                            -- bumped by every change of what qualifies (lists, skips)
local function changed() Mailer.rev = Mailer.rev + 1; Mailer.lastScan = nil end
function Mailer.Skipped(id, profileId)
    local t = skips[profileOf(profileId).id]
    return t ~= nil and t[id] == true
end
function Mailer.SkippedCount(profileId)
    local t = skips[profileOf(profileId).id]
    return t and count(t) or 0
end
function Mailer.ResetSkips()
    if next(skips) == nil then return false end
    skips = {}
    changed()
    return true
end
-- Is a Mailer window open? The session of the skips lasts while one is.
local function shownNow(f)
    if not (f and type(f.IsShown) == 'function' and f:IsShown()) then return false end
    if type(f.IsVisible) == 'function' then return f:IsVisible() ~= false end
    return true
end
function Mailer.SessionOpen() return shownNow(Mailer.frame) or shownNow(Mailer.page) end
-- Called when a Mailer window hides: the last one closing ends the session.
function Mailer.WindowClosed()
    if Mailer.SessionOpen() then return false end
    if Mailer.ResetSkips() and Mailer.RefreshAll then Mailer.RefreshAll() end
    return true
end
local function skipKey(profileId) return profileOf(profileId).id end
function Mailer.ToggleSkip(id, profileId)
    id = Mailer.ItemId(id)
    if not id then return nil end
    local key = skipKey(profileId)
    local t = skips[key] or {}
    skips[key] = t
    if t[id] then t[id] = nil else t[id] = true end
    if next(t) == nil then skips[key] = nil end
    changed()
    if Mailer.RequeueFill then Mailer.RequeueFill(key) end
    if Mailer.RefreshAll then Mailer.RefreshAll() end
    return t[id] == true
end

function Mailer.Scan(profileId)
    local p = profileOf(profileId)
    local ignored, selected = p.ignored, p.selected
    local skip = skips[p.id] or {}
    local byId, order, stacks, attached, loading = {}, {}, {}, 0, 0
    local heldIds, heldCount = {}, 0         -- left out only by No food/drink / No buff consumables
    for _, bag in ipairs(Mailer.Bags()) do
        for slot = 1, numSlots(bag) do
            local it = slotInfo(bag, slot)
            if it and it.itemID then
                local ok = mailable(bag, slot, it)
                if ok == nil then
                    loading = loading + 1
                elseif ok and it.locked then
                    attached = attached + 1
                elseif ok and allowed(p, it.itemID) then
                    local e = byId[it.itemID]
                    if not e then
                        e = {id = it.itemID, link = it.link, icon = it.icon, quality = it.quality, count = 0, stacks = 0}
                        byId[it.itemID] = e; order[#order + 1] = e
                    end
                    e.count = e.count + (it.count or 1); e.stacks = e.stacks + 1
                    e.link = e.link or it.link; e.icon = e.icon or it.icon
                    -- skipped for now: still listed (struck through), never queued
                    if skip[it.itemID] then e.skipped = true
                    else stacks[#stacks + 1] = {bag = bag, slot = slot, id = it.itemID} end
                elseif ok and listed(p, it.itemID) and not heldIds[it.itemID] then
                    heldIds[it.itemID] = true; heldCount = heldCount + 1
                end
                local v = ignored[it.itemID] or selected[it.itemID]
                if type(v) == 'table' then                  -- keep the saved name / icon of a rule current
                    v.link = it.link or v.link; v.icon = it.icon or v.icon; v.name = nameOf(it.itemID, it.link)
                end
            end
        end
    end
    -- Count, stacks and Total: only what Fill Mail would really attach (not the skipped items).
    local values, total, unpriced, items, skipped = Mailer.HasValues(), 0, 0, 0, 0
    for _, e in ipairs(order) do
        e.name = nameOf(e.id, e.link)
        if e.skipped then skipped = skipped + 1 else items = items + 1 end
        if values then
            local v = API.ItemValue(e.id, e.count)
            e.value = type(v) == 'number' and v or nil
            if not e.skipped then
                if e.value then total = total + e.value else unpriced = unpriced + 1 end
            end
        end
    end
    local byValue = values and Mailer.SortMode() == 'value'
    table.sort(order, function(a, b)
        if byValue and (a.value or -1) ~= (b.value or -1) then return (a.value or -1) > (b.value or -1) end
        return a.name < b.name
    end)
    -- Fill Mail takes the stacks in list order (most valuable first when sorted by value).
    local rank = {}
    for i, e in ipairs(order) do rank[e.id] = i end
    table.sort(stacks, function(a, b)
        if rank[a.id] ~= rank[b.id] then return rank[a.id] < rank[b.id] end
        if a.bag ~= b.bag then return a.bag < b.bag end
        return a.slot < b.slot
    end)
    return order, stacks, {locked = attached, loading = loading, value = values and total or nil, unpriced = unpriced,
        items = items, skipped = skipped, held = heldCount, stacks = #stacks, mode = p.mode, noneSelected = p.mode == 'selected' and next(selected) == nil,
        sums = Mailer.ValueSums(order)}
end

-- How many of each item id are in the bags (all of it), and how many of those can be mailed.
function Mailer.BagCounts()
    local out = {}
    for _, bag in ipairs(Mailer.Bags()) do
        for slot = 1, numSlots(bag) do
            local it = slotInfo(bag, slot)
            if it and it.itemID then
                local c = out[it.itemID] or {count = 0, mailable = 0}
                out[it.itemID] = c
                c.count = c.count + (it.count or 1)
                if mailable(bag, slot, it) then c.mailable = c.mailable + (it.count or 1) end
            end
        end
    end
    return out
end

local function ruleList(rules, counts)
    local out = {}
    for id, v in pairs(rules) do
        if type(v) ~= 'table' then v = {}; rules[id] = v end
        if not v.name or v.name:find('^item ') then v.name = nameOf(id, v.link) end
        local e = {id = id, name = v.name, link = v.link, icon = v.icon or itemIcon(id)}
        if counts then
            local c = counts[id]
            e.count = c and c.count or 0                     -- 0: not in the bags now, still on the list
            e.blocked = c and c.count > 0 and c.mailable == 0 or false   -- in the bags, but cannot be mailed
        end
        out[#out + 1] = e
    end
    table.sort(out, function(a, b) return a.name < b.name end)
    return out
end
function Mailer.IgnoredList(profileId) return ruleList(profileOf(profileId).ignored) end
function Mailer.SelectedList(profileId) return ruleList(profileOf(profileId).selected, Mailer.BagCounts()) end
-- The rule list of the profile's send mode: Ignored or Selected.
function Mailer.RuleList(profileId)
    if Mailer.Mode(profileId) == 'selected' then return Mailer.SelectedList(profileId), 'selected' end
    return Mailer.IgnoredList(profileId), 'ignored'
end
function Mailer.RuleTabText(profileId)
    local list, mode = Mailer.RuleList(profileId)
    return ('%s (%d)'):format(mode == 'selected' and 'Selected' or 'Ignored', #list), mode
end

-- Changing a profile's send rules (mode or a list) drops a refill planned under the old rules.
-- A running Fill Mail for the profile keeps going: its queue is made again from the new rules, and
-- every slot is checked against the live rules and skips before it is attached.
local function rulesChanged(p)
    if Mailer.refillProfile == p.id then Mailer.refillPending = false end
    changed()
    if Mailer.RequeueFill then Mailer.RequeueFill(p.id) end
end
local function ruleEntry(e, id)
    local link = type(e) == 'string' and e:find('|H') and e or (type(e) == 'table' and e.link) or nil
    return {name = type(e) == 'table' and e.name or nameOf(id, link), link = link,
        icon = type(e) == 'table' and e.icon or itemIcon(id)}
end
-- Ignored per profile, by item id (also when the item is not in the bags).
function Mailer.Ignore(e, profileId)
    if not (e and e.id) then return false end
    local p = profileOf(profileId)
    p.ignored[e.id] = {name = e.name, link = e.link, icon = e.icon}
    rulesChanged(p)
    Mailer.RefreshAll()
    return true
end
function Mailer.Unignore(id, profileId)
    local p = profileOf(profileId)
    p.ignored[id] = nil
    rulesChanged(p)
    Mailer.RefreshAll()
    return true
end
-- Items tab: the green + and the red -. Saved on the profile's lists (the send mode is not
-- changed, a temporary skip stays): + puts the item id on Selected and takes it off Ignored, - the
-- other way round. Already there: nothing changes (no duplicates).
function Mailer.AddToSelected(e, profileId)
    local id = Mailer.ItemId(e)
    if not id then return false, 'Use an item link or an item ID.' end
    local p = profileOf(profileId)
    if p.selected[id] and not p.ignored[id] then return true end
    p.selected[id] = p.selected[id] or ruleEntry(e, id)
    p.ignored[id] = nil
    rulesChanged(p)
    Mailer.RefreshAll()
    return true
end
function Mailer.AddToIgnored(e, profileId)
    local id = Mailer.ItemId(e)
    if not id then return false, 'Use an item link or an item ID.' end
    local p = profileOf(profileId)
    if p.ignored[id] and not p.selected[id] then return true end
    p.ignored[id] = p.ignored[id] or ruleEntry(e, id)
    p.selected[id] = nil
    rulesChanged(p)
    Mailer.RefreshAll()
    return true
end

-- An item for Selected: an item id, an item link ("item:2589:..."), or a table with an id.
function Mailer.ItemId(x)
    if type(x) == 'table' then x = x.id end
    if type(x) == 'number' then return x > 0 and math.floor(x) or nil end
    if type(x) ~= 'string' then return nil end
    local id = tonumber(x:match('item:(%d+)')) or tonumber(trim(x):match('^#?(%d+)$'))
    return id and id > 0 and id or nil
end
function Mailer.Select(item, profileId)
    local id = Mailer.ItemId(item)
    if not id then return false, 'Use an item link or an item ID.' end
    local p = profileOf(profileId)
    if p.selected[id] then return true end                 -- by item id, once
    p.selected[id] = ruleEntry(item, id)
    rulesChanged(p)
    Mailer.RefreshAll()
    return true
end
-- Off the Selected list (it does not go to Ignored).
function Mailer.Unselect(id, profileId)
    local p = profileOf(profileId)
    p.selected[id] = nil
    rulesChanged(p)
    Mailer.RefreshAll()
    return true
end
-- "No food/drink" ('noFood') and "No buff consumables" ('noBuffs') of a profile.
function Mailer.SetHeld(profileId, key, on)
    if key ~= 'noFood' and key ~= 'noBuffs' then return false end
    local p = profileOf(profileId)
    p[key] = on and true or nil
    rulesChanged(p)
    Mailer.RefreshAll()
    return true
end
-- Send mode of a profile. Both lists stay as they are; a Fill Mail running for this profile stops
-- (its queue was made under the old rule) and a planned refill is dropped.
function Mailer.SetMode(profileId, mode)
    local p = profileOf(profileId)
    mode = mode == 'selected' and 'selected' or 'ignored'
    if p.mode == mode then return true end
    p.mode = mode
    rulesChanged(p)
    if busyWith(p.id) and Mailer.FinishFill then Mailer.FinishFill('rules') end
    Mailer.RefreshAll()
    return true
end

---------------------------------------------------------------------------------------------
-- Fill Mail. It checks the draft first (another recipient, gold or COD: stop), then attaches
-- stack after stack into free attachment slots: an attachment counts once the cursor is empty
-- after the click; slots used are remembered, so a slot the client has not listed yet is never
-- clicked twice. A short pause between stacks lets the client update its locks. Closing the
-- mailbox stops it. It never sends.
---------------------------------------------------------------------------------------------
local fill                               -- the running Fill Mail, if any
local function collecting() return Mailer.Collecting ~= nil and Mailer.Collecting() end
local STEP_DELAY = .05                     -- seconds between two attachments / takes
local function freeAttachSlot(used)
    for i = 1, ATTACHMENTS_MAX_SEND or 12 do
        if not (used and used[i]) and not (GetSendMailItem and GetSendMailItem(i)) then return i end
    end
end
local function freeAttachCount()
    local n = 0
    for i = 1, ATTACHMENTS_MAX_SEND or 12 do
        if not (GetSendMailItem and GetSendMailItem(i)) then n = n + 1 end
    end
    return n
end
local function draftMoney()
    if SendMailMoney and MoneyInputFrame_GetCopper then return tonumber(MoneyInputFrame_GetCopper(SendMailMoney)) or 0 end
    if GetSendMailMoney then return tonumber(GetSendMailMoney()) or 0 end
    return 0
end
-- Gold for the Total line: the money in the Send Mail letter, only while the mailbox is open.
function Mailer.DraftGold() return Mailer.mailboxOpen and draftMoney() or 0 end
local function draftCOD()
    if SendMailCODButton and try(SendMailCODButton, 'GetChecked') then return true end
    return GetSendMailCOD and (tonumber(GetSendMailCOD()) or 0) > 0 or false
end
local function cursorBusy() return CursorHasItem and CursorHasItem() and true or false end

-- Subject "NgcFarm <date>", written only when the player has not typed one: the field is empty,
-- holds the name of an attached item (the game fills that in) or an earlier Mailer subject.
local function today()
    local fmt = date or (os and os.date)
    return fmt and fmt('%d.%m.%Y') or ''
end
function Mailer.Subject() return trim('NgcFarm ' .. today()) end
local function autoSubject(text)
    if text == '' or text:find('^NgcFarm %d') then return true end
    for i = 1, ATTACHMENTS_MAX_SEND or 12 do
        local name = GetSendMailItem and GetSendMailItem(i)
        if name and name == text then return true end
    end
    return false
end
function Mailer.SetSubject()
    local box = SendMailSubjectEditBox
    if not box then return false end
    if not autoSubject(trim(box:GetText())) then return false end
    box:SetText(Mailer.Subject())
    return true
end

function Mailer.Filling() return fill ~= nil end

-- Value of everything attached to the mail (also what was there before Fill Mail), priced the way
-- NgcFarm prices items (NgcFarmAPI.ItemValue, API 2+). Returns copper, attachments without a price.
local function attachment(i)
    local r = {GetSendMailItem(i)}
    if not r[1] then return nil end
    local id, count
    if GetSendMailItemLink then
        local link = GetSendMailItemLink(i)
        id = link and tonumber(link:match('item:(%d+)'))
    end
    if type(r[2]) == 'number' and type(r[4]) == 'number' then      -- name, itemID, texture, count, ...
        id, count = id or r[2], r[4]
    else                                                            -- older: name, texture, count, ...
        count = r[3]
    end
    return id, tonumber(count) or 1
end
function Mailer.MailValue()
    if not (API and API.ItemValue and GetSendMailItem) then return nil end
    local total, missing, any = 0, 0, false
    for i = 1, ATTACHMENTS_MAX_SEND or 12 do
        local id, count = attachment(i)
        if count then
            any = true
            local v = id and API.ItemValue(id, count)
            if type(v) == 'number' then total = total + v else missing = missing + 1 end
        end
    end
    if not any then return nil end
    return total, missing
end
local function valueText()
    local total, missing = Mailer.MailValue()
    if not total then return '' end
    local money = API.Money and API.Money(total) or tostring(total)
    if missing > 0 then
        if total == 0 then return ' Mail value: no prices.' end
        return (' Mail value: %s (%s without a price).'):format(money, plural(missing, 'item'))
    end
    return (' Mail value: %s.'):format(money)
end

local function say(msg)
    Mailer.message = msg
    Mailer.RefreshFrame()
end

-- Fill Mail works for the picked profile: its recipient and send mode at the moment of the click.
-- While it runs the profile cannot be switched, and its recipient and the profile itself cannot be
-- changed or deleted; a change of its send mode stops it. Its lists and the temporary skips may
-- change: the waiting queue is made again (RequeueFill) and every stack is checked against the live
-- rules and skips right before it is attached. Stacks already in the mail stay there. Every delayed
-- step carries the run's token: a step of an older run (or for another profile) does nothing.
local fillToken = 0
local function setFill(s) fill = s; Mailer._fill = s end
function Mailer.CheckFillProfile()
    if fill then return nil, 'Fill Mail is still attaching items.' end
    if collecting() then return nil, 'Collecting mail is still running.' end
    local p = Mailer.ActiveProfile()
    local ok, why = Mailer.CanMail(p)
    if not ok then return nil, why end
    if p.mode == 'selected' and next(p.selected) == nil then return nil, SELECT_HINT end
    if not Mailer.mailboxOpen then return nil, 'Open a mailbox first.' end
    if cursorBusy() then return nil, 'Put down the item on your cursor first.' end
    return p
end
function Mailer.DraftBlock(recipient)
    local box = SendMailNameEditBox
    local to = trim(box and box:GetText())
    if to ~= '' and not Mailer.SameCharacter(to, recipient) then
        return ('This mail is for %s, not %s. Send it or clear the recipient first.'):format(to, recipient)
    end
    if draftCOD() then return 'This mail has COD set. Send it or clear COD first.' end
    if draftMoney() > 0 then return 'This mail has gold in it. Send it or clear the gold first.' end
end
function Mailer.Fill()
    local p, why = Mailer.CheckFillProfile()
    if not p then return false, why end
    local recipient = Mailer.Address(p)
    if not (SendMailFrame and try(SendMailFrame, 'IsShown')) then
        if type(MailFrameTab_OnClick) == 'function' then MailFrameTab_OnClick(nil, 2)
        elseif MailFrameTab2 then try(MailFrameTab2, 'Click') end
    end
    local blocked = Mailer.DraftBlock(recipient)
    if blocked then return false, blocked end
    local box = SendMailNameEditBox
    if box and trim(box:GetText()) == '' then box:SetText(recipient) end
    local free = freeAttachCount()
    if free == 0 then return true, 'The mail is full.' .. valueText() .. ' Send it, then press Fill Mail again.', 0 end
    local _, stacks = Mailer.Scan(p.id)
    if #stacks == 0 then return true, 'Nothing to attach.', 0 end
    Mailer.SetSubject()                  -- before attaching, so the game does not put an item name there
    fillToken = fillToken + 1
    setFill({queue = stacks, banker = recipient, recipient = recipient, profileId = p.id, mode = p.mode,
        token = fillToken, added = 0, failed = 0, free = free, total = math.min(free, #stacks), used = {}, done = {}})
    if Mailer.CloseMenu then Mailer.CloseMenu() end
    Mailer.message = ('Attaching 0/%d…'):format(fill.total)
    Mailer.Refresh()                     -- locks the profile on the module page too
    Mailer.Step(fillToken)
    return true, nil, 'started'          -- progress and result go to the status line
end

-- Send rules (1.4.0): the same Fill Mail for one package of the preview, to its recipient. Started by
-- the player's click (the explicit approval); it never sends: each mail goes when you press Send,
-- and the next mail of the package is filled after a send (option "Fill the next mail").
function Mailer.FillPackage(toId)
    if fill then return false, 'Fill Mail is still attaching items.' end
    if collecting() then return false, 'Collecting mail is still running.' end
    if not Mailer.mailboxOpen then return false, 'Open a mailbox first.' end
    local pkg = Mailer.SendPackage and Mailer.SendPackage(toId)
    if not pkg then return false, 'Nothing to send to this character now.' end
    if pkg.blocked then return false, pkg.blocked end
    if cursorBusy() then return false, 'Put down the item on your cursor first.' end
    if not (SendMailFrame and try(SendMailFrame, 'IsShown')) then
        if type(MailFrameTab_OnClick) == 'function' then MailFrameTab_OnClick(nil, 2)
        elseif MailFrameTab2 then try(MailFrameTab2, 'Click') end
    end
    local recipient = pkg.address
    local blocked = Mailer.DraftBlock(recipient)
    if blocked then return false, blocked end
    local box = SendMailNameEditBox
    if box and trim(box:GetText()) == '' then box:SetText(recipient) end
    local free = freeAttachCount()
    if free == 0 then return true, 'The mail is full.' .. valueText() .. ' Send it, then prepare the next one.', 0 end
    if #pkg.stacks == 0 then return true, 'Nothing to attach.', 0 end
    Mailer.SetSubject()
    fillToken = fillToken + 1
    setFill({queue = pkg.stacks, banker = recipient, recipient = recipient, package = toId, token = fillToken,
        added = 0, failed = 0, free = free, total = math.min(free, #pkg.stacks), used = {}, done = {}})
    if Mailer.CloseMenu then Mailer.CloseMenu() end
    Mailer.message = ('Attaching 0/%d…'):format(fill.total)
    Mailer.RefreshAll()
    Mailer.Step(fillToken)
    return true, nil, 'started'
end

-- The lists or skips of the profile Fill Mail works for changed: the stacks still waiting are
-- taken again from a new scan (in list order; slots already in the mail are locked, so never twice).
function Mailer.RequeueFill(profileId)
    local s = fill
    if s and s.package then                          -- send rules: the package as the rules make it now
        if profileId then return false end
        local pkg = Mailer.SendPackage and Mailer.SendPackage(s.package)
        local keep = {}
        for _, q in ipairs(pkg and not pkg.blocked and pkg.stacks or {}) do
            if not s.done[q.bag .. ':' .. q.slot] then keep[#keep + 1] = q end
        end
        s.queue = keep
        s.total = s.added + math.min(math.max(0, s.free - s.added), #keep)
        return true
    end
    if not s or (profileId and s.profileId ~= profileId) or not Mailer.Profile(s.profileId) then return false end
    local _, stacks = Mailer.Scan(s.profileId)
    local keep = {}
    for _, q in ipairs(stacks) do if not s.done[q.bag .. ':' .. q.slot] then keep[#keep + 1] = q end end
    s.queue = keep
    s.total = s.added + math.min(math.max(0, s.free - s.added), #keep)
    return true
end
-- May this stack go now? The live rules and skips of the profile (never a copy of older ones).
local function stillWanted(s, q)
    if s.package then return true end                 -- slot checked below (same item, same stack size)
    local p = Mailer.Profile(s.profileId)
    return p ~= nil and p.mode == s.mode and allowed(p, q.id) and not Mailer.Skipped(q.id, s.profileId)
end
Mailer.StillWanted = stillWanted

local STOPPED = {closed = 'the mailbox was closed', cursor = 'an item is on your cursor',
    recipient = 'the recipient was changed', profile = 'the recipient profile changed',
    rules = 'the send mode changed'}
function Mailer.FinishFill(reason)
    local s = fill
    if not s then return end
    setFill(nil)
    local msg
    if STOPPED[reason] then
        msg = ('Fill Mail stopped: %s (%s attached).'):format(STOPPED[reason], plural(s.added, 'stack'))
    elseif s.added == 0 then
        msg = s.failed > 0 and 'No item could be attached.' or 'Nothing to attach.'
    else
        msg = ('Attached %s for |cff%s%s|r.%s Check the mail and press Send.'):format(plural(s.added, 'stack'), GOLD_HEX, s.recipient, valueText())
    end
    local left = #s.queue
    Mailer.refillPending = not reason and left > 0 and s.added > 0
    Mailer.refillProfile = s.profileId
    Mailer.refillPackage = s.package
    if not reason and left > 0 then
        msg = msg .. (Mailer.RefillOn() and (' %d more go in the next mail after you send this one.'):format(left)
            or (' %d more: send, then Fill Mail again.'):format(left))
    end
    if s.failed > 0 then msg = msg .. (' %s could not be attached.'):format(plural(s.failed, 'stack')) end
    say(msg)
    Mailer.Refresh()
end

function Mailer.Step(token)
    local s = fill
    if not s or (token ~= nil and s.token ~= token) then return end
    if not Mailer.mailboxOpen then return Mailer.FinishFill('closed') end
    if cursorBusy() then return Mailer.FinishFill('cursor') end
    if not s.package then
        if Mailer.activeId ~= s.profileId or not Mailer.Profile(s.profileId) then return Mailer.FinishFill('profile') end
        if Mailer.Profile(s.profileId).mode ~= s.mode then return Mailer.FinishFill('rules') end
    end
    local to = trim(SendMailNameEditBox and SendMailNameEditBox:GetText())
    if to ~= '' and not Mailer.SameCharacter(to, s.recipient) then return Mailer.FinishFill('recipient') end
    local function nextStep() Mailer.Step(s.token) end
    while true do
        local slot = freeAttachSlot(s.used)
        if not slot or #s.queue == 0 then return Mailer.FinishFill() end
        local q = table.remove(s.queue, 1)
        local it = slotInfo(q.bag, q.slot)
        -- The bags, lists or skips may have changed since the scan: only the same, free, mailable
        -- item, still allowed by the live rules and not skipped now.
        if it and it.itemID == q.id and not it.locked and not s.done[q.bag .. ':' .. q.slot] and stillWanted(s, q)
            and (not s.package or (it.count or 1) == q.count) and mailable(q.bag, q.slot, it) then
            pickup(q.bag, q.slot)
            if cursorBusy() then
                if ClickSendMailItemButton then ClickSendMailItemButton(slot) end
                if cursorBusy() then
                    if ClearCursor then ClearCursor() end         -- refused (e.g. not mailable)
                    s.failed = s.failed + 1
                else
                    s.used[slot] = true
                    s.done[q.bag .. ':' .. q.slot] = true      -- its lock may show a moment later
                    s.added = s.added + 1
                    say(('Attaching %d/%d…'):format(s.added, s.total))
                    if after(STEP_DELAY, nextStep) then return end
                end
            end
        end
    end
end

-- Free slots in general bags (profession bags only take their own kind of goods).
local function freeBagSlots()
    local free = C_Container and C_Container.GetContainerNumFreeSlots or GetContainerNumFreeSlots
    if not free then return 99 end
    local n = 0
    for _, bag in ipairs(Mailer.Bags()) do
        local slots, family = free(bag)
        if (family or 0) == 0 then n = n + (slots or 0) end
    end
    return n
end


---------------------------------------------------------------------------------------------
-- History: every mail sent to the recipient of a profile (all characters, account-wide), newest
-- last, the last 1000 kept. Recorded from SendMail and committed on MAIL_SEND_SUCCESS.
---------------------------------------------------------------------------------------------
local HISTORY_MAX = 1000
local sending
function Mailer.SnapshotSend(to)
    sending = nil
    local banker, profile
    local function match(p)
        local a = Mailer.Address(p)
        if a and Mailer.SameCharacter(trim(to), a) then banker, profile = a, p.name; return true end
    end
    if not match(Mailer.ActiveProfile()) then
        for _, p in ipairs(Mailer.Profiles()) do if match(p) then break end end
    end
    if not banker then return end
    local items, stacks = {}, 0
    for i = 1, ATTACHMENTS_MAX_SEND or 12 do
        local id, count = attachment(i)
        if count then
            stacks = stacks + 1
            if id then items[id] = (items[id] or 0) + count end
        end
    end
    local value, missing = Mailer.MailValue()
    sending = {to = banker, profile = profile, stacks = stacks, items = items, value = value or 0, missing = missing or 0, gold = draftMoney()}
end
function Mailer.RecordSent()
    local s = sending
    sending = nil
    if not s then return end
    local m = moduleDB()
    if type(m.history) ~= 'table' then m.history = {} end
    s.t = time and time() or 0
    s.from = Mailer.CharKey()
    m.history[#m.history + 1] = s
    while #m.history > HISTORY_MAX do table.remove(m.history, 1) end
end
local function fmtDate(fmt, t)
    local f = date or (os and os.date)
    return f and f(fmt, t) or ''
end
-- Days with mail, newest first: {key, label, mails, stacks, value, gold}; and today / 7 days / all.
function Mailer.HistorySummary()
    local m, now = moduleDB(), time and time() or 0
    local days, byKey = {}, {}
    local today, week, all = {mails = 0, value = 0}, {mails = 0, value = 0}, {mails = 0, value = 0}
    local todayKey = fmtDate('%Y-%m-%d', now)
    for _, e in ipairs(type(m.history) == 'table' and m.history or {}) do
        local key = fmtDate('%Y-%m-%d', e.t or 0)
        local d = byKey[key]
        if not d then
            d = {key = key, label = fmtDate('%d.%m.%Y', e.t or 0), mails = 0, stacks = 0, value = 0, gold = 0, entries = {}}
            byKey[key] = d; days[#days + 1] = d
        end
        local v = (e.value or 0) + (e.gold or 0)
        d.entries[#d.entries + 1] = e
        d.mails, d.stacks, d.value, d.gold = d.mails + 1, d.stacks + (e.stacks or 0), d.value + (e.value or 0), d.gold + (e.gold or 0)
        all.mails, all.value = all.mails + 1, all.value + v
        if (e.t or 0) >= now - 7 * 86400 then week.mails, week.value = week.mails + 1, week.value + v end
        if key == todayKey then today.mails, today.value = today.mails + 1, today.value + v end
    end
    table.sort(days, function(a, b) return a.key > b.key end)
    for _, d in ipairs(days) do table.sort(d.entries, function(a, b) return (a.t or 0) > (b.t or 0) end) end
    return days, {today = today, week = week, all = all}
end

-- Delete the mails of one day (key "YYYY-MM-DD"), or the whole history. Returns how many went.
function Mailer.DeleteHistoryDay(key)
    local m = moduleDB()
    if type(m.history) ~= 'table' then return 0 end
    local kept, removed = {}, 0
    for _, e in ipairs(m.history) do
        if fmtDate('%Y-%m-%d', e.t or 0) == key then removed = removed + 1 else kept[#kept + 1] = e end
    end
    m.history = kept
    return removed
end
function Mailer.DeleteHistoryEntry(entry)
    local m = moduleDB()
    for i, e in ipairs(type(m.history) == 'table' and m.history or {}) do
        if e == entry then table.remove(m.history, i); return true end
    end
    return false
end
function Mailer.ClearHistory()
    local m = moduleDB()
    local n = type(m.history) == 'table' and #m.history or 0
    m.history = {}
    return n
end

---------------------------------------------------------------------------------------------
-- Groups: every item list is shown by item class, in a stable order (class id; Other last), the
-- list's own sort inside a group. A header (arrow, class name, number of different items) folds
-- its group. Folded groups: NgcFarmDB.modules.mailer.groups[profileId][list][classKey] = true
-- (list = 'items' | 'ignored' | 'selected'); groups are open by default. Only the view changes:
-- skips, Selected / Ignored, Fill Mail, counts and Total do not.
---------------------------------------------------------------------------------------------
local function foldStore(profileId, kind, make)
    local m = moduleDB()
    if type(m.groups) ~= 'table' then if not make then return nil end; m.groups = {} end
    local pid = profileOf(profileId).id
    local byProfile = m.groups[pid]
    if type(byProfile) ~= 'table' then if not make then return nil end; byProfile = {}; m.groups[pid] = byProfile end
    local t = byProfile[kind]
    if type(t) ~= 'table' then if not make then return nil end; t = {}; byProfile[kind] = t end
    return t
end
function Mailer.Folded(profileId, kind, key)
    local t = foldStore(profileId, kind)
    return t ~= nil and t[tostring(key)] == true
end
function Mailer.ToggleGroup(profileId, kind, key)
    local t = foldStore(profileId, kind, true)
    key = tostring(key)
    if t[key] then t[key] = nil else t[key] = true end
    Mailer.RefreshAll()
    return t[key] == true
end
-- The rows a list shows: a header per non-empty group, then (when open) its items in list order.
function Mailer.Group(data, profileId, kind)
    local groups, byKey = {}, {}
    for _, e in ipairs(data or {}) do
        local key, name = Mailer.Category(e.id)
        local g = byKey[key]
        if not g then g = {header = true, key = key, name = name, items = {}}; byKey[key] = g; groups[#groups + 1] = g end
        g.items[#g.items + 1] = e
    end
    table.sort(groups, function(a, b)
        if (a.key == OTHER_KEY) ~= (b.key == OTHER_KEY) then return b.key == OTHER_KEY end
        if a.key == OTHER_KEY then return false end
        return a.key < b.key
    end)
    local out = {}
    for _, g in ipairs(groups) do
        g.count = #g.items                                     -- different items, not stacks or units
        g.folded = Mailer.Folded(profileId, kind, g.key)
        out[#out + 1] = g
        if not g.folded then for _, e in ipairs(g.items) do out[#out + 1] = e end end
    end
    return out, groups
end

---------------------------------------------------------------------------------------------
-- A scrolling list of item rows (manual rows, mouse wheel). mode 'items' (count, value; a click on
-- the name or the row skips / includes the item, green + = Selected, red - = Ignored), 'selected'
-- (red x) or 'ignored' (Restore).
---------------------------------------------------------------------------------------------
local SKIP_TIP, INCLUDE_TIP = 'Click to skip until this window is closed.', 'Click to include again.'
Mailer.SKIP_TIP, Mailer.INCLUDE_TIP = SKIP_TIP, INCLUDE_TIP
local PICTO = 22                                   -- width of the + / - click areas (row height)
-- The tooltip of + / -: what it does, or (inactive) that the item is already there.
function Mailer.ListTip(which, active)
    if which == 'selected' then
        return 'Add to Selected', active and 'For this recipient. Takes it off Ignored.' or 'Already on Selected.'
    end
    return 'Add to Ignored', active and 'For this recipient. Takes it off Selected.' or 'Already on Ignored.'
end
-- A small + or - drawn with two / one bars (no font glyph needed), in a row-high click area.
local function pictogram(r, which, rgb)
    local b = CreateFrame('Button', nil, r)
    b:SetSize(PICTO, ROW)
    try(b, 'SetHighlightTexture', WHITE)
    local h = try(b, 'GetHighlightTexture'); if h then try(h, 'SetVertexColor', rgb[1], rgb[2], rgb[3], .14) end
    b.bars = {}
    local bar = b:CreateTexture(nil, 'ARTWORK'); bar:SetSize(10, 2); place(bar, 'CENTER', b, 'CENTER', 0, 0)
    try(bar, 'SetColorTexture', rgb[1], rgb[2], rgb[3], 1); b.bars[1] = bar
    if which == 'selected' then
        local v = b:CreateTexture(nil, 'ARTWORK'); v:SetSize(2, 10); place(v, 'CENTER', b, 'CENTER', 0, 0)
        try(v, 'SetColorTexture', rgb[1], rgb[2], rgb[3], 1); b.bars[2] = v
    end
    b.which = which
    function b:SetActive(on)
        self.active = on and true or false
        setEnabled(self, self.active)
        for _, t in ipairs(self.bars) do try(t, 'SetAlpha', self.active and 1 or .22) end
    end
    b:SetScript('OnClick', function(self)
        local e = r.data
        if not (e and self.active) then return end        -- only the list change; never the skip
        if GameTooltip then try(GameTooltip, 'Hide') end
        local L = r.list
        local ok, msg
        if which == 'selected' then ok, msg = Mailer.AddToSelected(e, L.profileId)
        else ok, msg = Mailer.AddToIgnored(e, L.profileId) end
        if not ok and msg then Mailer.Notice(msg, L.host) end
    end)
    b:SetScript('OnEnter', function(self)
        if not GameTooltip then return end
        GameTooltip:SetOwner(self, 'ANCHOR_RIGHT')
        local title, line = Mailer.ListTip(which, self.active)
        GameTooltip:SetText(title)
        GameTooltip:AddLine(line, 1, 1, 1, true)
        GameTooltip:Show()
    end)
    b:SetScript('OnLeave', function() if GameTooltip then GameTooltip:Hide() end end)
    return b
end
local function itemTooltip(owner, L, e, withHint)
    GameTooltip:SetOwner(owner, 'ANCHOR_RIGHT')
    GameTooltip:SetHyperlink(e.link or ('item:' .. e.id))
    if L.mode == 'selected' and e.blocked then GameTooltip:AddLine('Cannot be mailed (bound or quest item).', 1, .35, .35, true) end
    if L.mode == 'items' and Mailer.HasValues() then
        GameTooltip:AddLine(('NgcFarm value (x%d): %s'):format(e.count or 1, e.value and money(e.value) or 'no price'), .85, .63, .42)
    end
    if L.mode == 'items' and withHint then
        local off = Mailer.Skipped(e.id, L.profileId)
        GameTooltip:AddLine(off and INCLUDE_TIP or SKIP_TIP, off and .55 or 1, off and .84 or .82, off and .67 or .4, true)
    end
    GameTooltip:Show()
end
local function newRow(L, i)
    local T = theme()
    local r = CreateFrame('Button', nil, L)
    place(r, 'TOPLEFT', 0, -(i - 1) * ROW)
    local bg = r:CreateTexture(nil, 'BACKGROUND'); try(bg, 'SetAllPoints')
    r.bg, r.stripe = bg, i % 2 == 0 and .03 or 0
    try(bg, 'SetColorTexture', 1, 1, 1, r.stripe)
    try(r, 'SetHighlightTexture', WHITE)
    local hl = try(r, 'GetHighlightTexture'); if hl then try(hl, 'SetVertexColor', 1, 1, 1, .06) end
    r.list = L
    -- Group header: an arrow (NgcFarm's own expand / collapse textures) where the icon is.
    r.arrow = r:CreateTexture(nil, 'ARTWORK'); r.arrow:SetSize(12, 12); place(r.arrow, 'LEFT', 7, 0); r.arrow:Hide()
    r.icon = r:CreateTexture(nil, 'ARTWORK'); r.icon:SetSize(18, 18); place(r.icon, 'LEFT', 4, 0)
    try(r.icon, 'SetTexCoord', .07, .93, .07, .93)
    -- The icon keeps what it did before (the item tooltip, no click action): its own mouse area,
    -- so a click on it never skips the item.
    r.iconHit = CreateFrame('Button', nil, r)
    r.iconHit:SetSize(22, ROW); place(r.iconHit, 'LEFT', r, 'LEFT', 2, 0)
    r.iconHit:SetScript('OnClick', function() end)
    r.iconHit:SetScript('OnEnter', function() if r.data and GameTooltip then itemTooltip(r.iconHit, L, r.data, false) end end)
    r.iconHit:SetScript('OnLeave', function() if GameTooltip then GameTooltip:Hide() end end)
    r.name = label(r, '', 28, -5, 100, 12); try(r.name, 'SetWordWrap', false); try(r.name, 'SetHeight', 14)
    -- Strike-through for a skipped item (font strings have none): a thin line over the name.
    r.strike = r:CreateTexture(nil, 'OVERLAY'); r.strike:SetSize(10, 1)
    try(r.strike, 'SetColorTexture', T.dim[1], T.dim[2], T.dim[3], .95)
    place(r.strike, 'LEFT', r.name, 'LEFT', 0, 0); r.strike:Hide()
    r.count = label(r, '', 0, -5, 44, 12); try(r.count, 'SetJustifyH', 'RIGHT')
    try(r.count, 'SetTextColor', T.dim[1], T.dim[2], T.dim[3])
    r.value = label(r, '', 0, -5, 72, 12); try(r.value, 'SetJustifyH', 'RIGHT')
    local act = CreateFrame('Button', nil, r)
    act:SetSize(18, 18); place(act, 'RIGHT', r, 'RIGHT', -2, 0)
    act.text = label(act, '', 0, 0, 18, 12); place(act.text, 'CENTER', act, 'CENTER', 0, 0)
    try(act.text, 'SetJustifyH', 'CENTER')
    try(act, 'SetHighlightTexture', WHITE)
    local ah = try(act, 'GetHighlightTexture'); if ah then try(ah, 'SetVertexColor', 1, 1, 1, .1) end
    act:SetScript('OnClick', function()
        local e = r.data
        if not e or L.mode == 'items' then return end
        if GameTooltip then try(GameTooltip, 'Hide') end
        -- Selected: the x takes it off Selected; Ignored: Restore. (Items has + and - instead.)
        local ok, msg
        if L.mode == 'selected' then ok, msg = Mailer.Unselect(e.id, L.profileId)
        else ok, msg = Mailer.Unignore(e.id, L.profileId) end
        if not ok and msg then Mailer.Notice(msg, L.host) end
    end)
    act:SetScript('OnEnter', function(self)
        if not GameTooltip then return end
        GameTooltip:SetOwner(self, 'ANCHOR_RIGHT')
        local title, line = Mailer.ActionTip(L.mode, Mailer.Mode(L.profileId))
        GameTooltip:SetText(title)
        GameTooltip:AddLine(line, 1, 1, 1, true)
        GameTooltip:Show()
    end)
    act:SetScript('OnLeave', function() if GameTooltip then GameTooltip:Hide() end end)
    r.action = act
    r.plus = pictogram(r, 'selected', {.35, .85, .45})
    r.minus = pictogram(r, 'ignored', {1, .3, .3})
    -- A group header folds / opens its group (nothing else); on Items a click on an item's name or
    -- row only skips / includes it (this window session). Controls on the row have their own clicks.
    r:SetScript('OnClick', function(self)
        local g = self.group
        if g then
            Mailer.ToggleGroup(L.profileId, L.mode, g.key)
            if GameTooltip then try(GameTooltip, 'Hide') end
            return
        end
        local e = self.data
        if not e or L.mode ~= 'items' then return end
        Mailer.ToggleSkip(e.id, L.profileId)
        if GameTooltip and self.data and try(GameTooltip, 'IsOwned', self) ~= false then itemTooltip(self, L, self.data, true) end
    end)
    r:SetScript('OnEnter', function(self)
        if not GameTooltip then return end
        local g = self.group
        if g then
            GameTooltip:SetOwner(self, 'ANCHOR_RIGHT')
            GameTooltip:SetText(('%s (%d)'):format(g.name, g.count))
            GameTooltip:AddLine(g.folded and 'Click to expand.' or 'Click to collapse.', 1, 1, 1, true)
            GameTooltip:Show()
            return
        end
        local e = self.data
        if not e then return end
        itemTooltip(self, L, e, true)
    end)
    r:SetScript('OnLeave', function() if GameTooltip then GameTooltip:Hide() end end)
    r:Hide()
    return r
end

-- The x / Restore tooltip (Selected / Ignored lists; Items has + and - with Mailer.ListTip).
function Mailer.ActionTip(listMode, sendMode)
    if listMode == 'selected' then return 'Remove from Selected', 'It is not added to Ignored.' end
    return 'Restore', 'Back on this recipient\'s list.'
end
local function layoutRow(r, w, mode)
    local items = mode == 'items'
    local cross = items or mode == 'selected'
    local actW = items and PICTO * 2 or (cross and 18 or 60)
    r:SetSize(w - 8, ROW)
    r.headW = math.max(40, w - 8 - 40)
    if items then
        place(r.minus, 'RIGHT', r, 'RIGHT', 0, 0)
        place(r.plus, 'RIGHT', r, 'RIGHT', -PICTO, 0)
    else
        r.action:SetWidth(actW); try(r.action.text, 'SetWidth', actW)
        r.action.text:SetText(cross and '|cffff3b3bx|r' or ('|cff%sRestore|r'):format(GREEN_HEX))
    end
    local right = w - 8 - actW - 6
    local valueW = items and Mailer.HasValues() and 72 or 0
    local countW = cross and 44 or 0
    place(r.value, 'TOPLEFT', right - valueW, -5); try(r.value, 'SetWidth', math.max(1, valueW))
    place(r.count, 'TOPLEFT', right - valueW - countW, -5); try(r.count, 'SetWidth', math.max(1, countW))
    r.nameW = math.max(40, right - valueW - countW - 32)
    try(r.name, 'SetWidth', r.nameW)
end
-- One row's look for its data. Every field is set each time: a reused row never keeps the strike,
-- the grey or the + / - state of the item it showed before.
local MEDIA_NGC = 'Interface\\AddOns\\NgcFarm\\Media\\'
-- A group header row: arrow, class name, number of different items; no item controls.
local function paintHeader(L, r, g)
    local T, gc = theme(), gold()
    r.group, r.data, r.skipped = g, nil, false
    try(r.bg, 'SetColorTexture', 1, 1, 1, .06)
    r.icon:Hide(); r.iconHit:Hide(); r.strike:Hide()
    r.plus:Hide(); r.minus:Hide(); r.action:Hide()
    r.count:SetText(''); r.value:SetText('')
    try(r.arrow, 'SetTexture', MEDIA_NGC .. (g.folded and 'expand.tga' or 'collapse.tga'))
    try(r.arrow, 'SetVertexColor', gc[1], gc[2], gc[3], .9)
    r.arrow:Show()
    try(r.name, 'SetWidth', r.headW or r.nameW)
    r.name:SetText(('%s  |cff%s%d|r'):format(g.name, DIM_HEX, g.count))
    try(r.name, 'SetTextColor', gc[1], gc[2], gc[3])
end
Mailer.PaintHeader = paintHeader
local function paintRow(L, r, e)
    local T = theme()
    local items, values = L.mode == 'items', Mailer.HasValues()
    -- back from a header (or another mode): the item parts and the controls of this list
    r.group = nil
    r.arrow:Hide(); r.icon:Show(); r.iconHit:Show()
    try(r.bg, 'SetColorTexture', 1, 1, 1, r.stripe or 0)
    try(r.name, 'SetWidth', r.nameW)
    if items then r.action:Hide(); r.plus:Show(); r.minus:Show()
    else r.plus:Hide(); r.minus:Hide(); r.action:Show() end
    try(r.icon, 'SetTexture', e.icon or itemIcon(e.id) or 'Interface\\Icons\\INV_Misc_QuestionMark')
    local off = items and Mailer.Skipped(e.id, L.profileId)
    r.skipped = off or false
    local plain = e.name or (e.link and e.link:match('%[(.-)%]')) or ('item ' .. tostring(e.id))
    if off then
        r.name:SetText(plain)
        try(r.name, 'SetTextColor', T.dim[1], T.dim[2], T.dim[3])
        try(r.icon, 'SetDesaturated', true); try(r.icon, 'SetAlpha', .5)
        local sw = try(r.name, 'GetStringWidth')
        if type(sw) ~= 'number' or sw <= 0 then sw = #plain * 6 end
        r.strike:SetWidth(math.max(4, math.min(sw, r.nameW or sw)))
        r.strike:Show()
    else
        r.name:SetText(e.link and e.link:gsub('[%[%]]', '') or e.name)
        try(r.name, 'SetTextColor', T.text[1], T.text[2], T.text[3])
        try(r.icon, 'SetDesaturated', false); try(r.icon, 'SetAlpha', 1)
        r.strike:Hide()
    end
    if items then
        r.count:SetText(off and ('|cff%sx%d|r'):format(DIM_HEX, e.count or 1) or ('x' .. (e.count or 1)))
        local v = values and shortMoney(e.value) or ''
        r.value:SetText(off and v ~= '' and ('|cff%s%s|r'):format(DIM_HEX, (v:gsub('|c%x%x%x%x%x%x%x%x', ''):gsub('|r', ''))) or v)
        local p = profileOf(L.profileId)
        r.plus:SetActive(not p.selected[e.id])
        r.minus:SetActive(not p.ignored[e.id])
    elseif L.mode == 'selected' then                  -- in the bags now (0 = none); red: cannot be mailed
        r.count:SetText(e.blocked and ('|cffff5555x%d|r'):format(e.count or 0) or ('x' .. (e.count or 0)))
        r.value:SetText('')
    else
        r.count:SetText(''); r.value:SetText('')
    end
end
Mailer.PaintRow = paintRow

local function makeList(parent, x, y, w, h)
    local L = CreateFrame('Frame', nil, parent)
    place(L, 'TOPLEFT', x, y)
    L.rows, L.offset, L.data, L.mode = {}, 0, {}, 'items'
    L.empty = label(L, '', 6, -8, w - 12, 12)
    local T, g = theme(), gold()
    try(L.empty, 'SetTextColor', T.dim[1], T.dim[2], T.dim[3])
    L.track = L:CreateTexture(nil, 'BACKGROUND'); place(L.track, 'TOPRIGHT', 0, 0)
    try(L.track, 'SetColorTexture', 1, 1, 1, .06)
    L.thumb = L:CreateTexture(nil, 'ARTWORK')
    try(L.thumb, 'SetColorTexture', g[1], g[2], g[3], .8)
    try(L, 'EnableMouseWheel', true)
    L:SetScript('OnMouseWheel', function(self, delta) self.offset = self.offset - (delta or 0) * 3; self:Paint() end)
    function L:Resize(width, height)
        self.w, self.h = width, height
        self:SetSize(width, height)
        self.visible = math.max(1, math.floor(height / ROW))
        for i = 1, self.visible do self.rows[i] = self.rows[i] or newRow(self, i) end
        for i = self.visible + 1, #self.rows do self.rows[i]:Hide() end
        self.track:SetSize(3, height); self.thumb:SetWidth(3)
        try(self.empty, 'SetWidth', width - 12)
        self.layoutMode = nil
        self:Paint()
    end
    function L:SetData(data, mode, emptyText)
        self.data, self.mode, self.emptyText = data or {}, mode or self.mode, emptyText
        self:Paint()
    end
    -- What the rows show: headers and the items of open groups (folding never touches self.data).
    function L:Display()
        self.display, self.groups = Mailer.Group(self.data, self.profileId, self.mode)
        return self.display
    end
    function L:Paint()
        if not self.visible then return end
        local layout = self.mode .. tostring(Mailer.HasValues())
        if self.layoutMode ~= layout then
            for i = 1, self.visible do layoutRow(self.rows[i], self.w, self.mode) end
            self.layoutMode = layout
        end
        local display = self:Display()
        local total = #display
        self.offset = math.max(0, math.min(self.offset, total - self.visible))
        for i = 1, self.visible do
            local r, e = self.rows[i], display[self.offset + i]
            if e and e.header then
                paintHeader(self, r, e)
                r:Show()
            elseif e then
                r.data = e
                paintRow(self, r, e)
                r:Show()
            else
                r.data, r.group, r.skipped = nil, nil, false; r.strike:Hide()
                r:Hide()
            end
        end
        self.empty:SetText(#self.data == 0 and (self.emptyText or '') or '')
        if total > self.visible then
            local th = math.max(16, self.h * self.visible / total)
            self.thumb:SetHeight(th)
            place(self.thumb, 'TOPRIGHT', 0, -(self.h - th) * self.offset / (total - self.visible))
            self.thumb:Show(); self.track:Show()
        else
            self.thumb:Hide(); self.track:Hide()
        end
    end
    L:Resize(w, h)
    return L
end
Mailer.MakeList = makeList

local function paintTab(b, active)
    local T, g = theme(), gold()
    skin(b, active and T.card or T.control, active and {g[1], g[2], g[3], 1} or T.controlEdge)
    local fs = try(b, 'GetFontString')
    if fs then try(fs, 'SetTextColor', active and g[1] or T.text[1], active and g[2] or T.text[2], active and g[3] or T.text[3]) end
end

-- Small text button (Sort: value / name).
local function textButton(parent, w, fn)
    local b = CreateFrame('Button', nil, parent)
    b:SetSize(w, 16)
    b.text = label(b, '', 0, -2, w, 11); try(b.text, 'SetJustifyH', 'RIGHT')
    try(b, 'SetHighlightTexture', WHITE)
    local hl = try(b, 'GetHighlightTexture'); if hl then try(hl, 'SetVertexColor', 1, 1, 1, .06) end
    b:SetScript('OnClick', fn)
    b:SetScript('OnEnter', function(self)
        if not GameTooltip then return end
        GameTooltip:SetOwner(self, 'ANCHOR_RIGHT'); GameTooltip:SetText('Sort the list')
        GameTooltip:AddLine('By value (Fill Mail order) or by name.', 1, 1, 1, true)
        GameTooltip:Show()
    end)
    b:SetScript('OnLeave', function() if GameTooltip then GameTooltip:Hide() end end)
    return b
end
-- The Total line (1.4.2): "AH: x    Vendor: y    Gold: z" for the items Fill Mail would attach.
-- A sum with items that have no price is marked partial (never counted as 0); no price at all
-- says so. Gold = the money typed into Send Mail (attached to the letter), never added to AH / Vendor.
local function totalParts(info, goldCopper)
    local parts, s = {}, info and info.sums
    if s and s.items > 0 then
        local function part(name, sum, missing)
            if missing >= s.items then return ('%s: |cff%sno price|r'):format(name, DIM_HEX) end
            local t = ('%s: %s'):format(name, money(sum))
            if missing > 0 then t = t .. (' |cff%s(partial)|r'):format(DIM_HEX) end
            return t
        end
        parts[#parts + 1] = part('AH', s.ah, s.ahMissing)
        parts[#parts + 1] = part('Vendor', s.vendor, s.vendorMissing)
    end
    if (tonumber(goldCopper) or 0) > 0 then parts[#parts + 1] = ('Gold: %s'):format(money(goldCopper)) end
    return parts
end
Mailer.TotalParts = totalParts
local TOTAL_SEP = '    '
local function totalText(info, goldCopper) return table.concat(totalParts(info, goldCopper), TOTAL_SEP) end
Mailer.TotalText = totalText
-- Tooltip of the Total line: both sums, what is missing and where the AH prices come from.
-- 1.5: the sums at once; where the prices come from under Shift.
function Mailer.TotalTooltip(owner, info, goldCopper)
    if not GameTooltip then return end
    local s = info and info.sums
    local more = shiftDown()
    GameTooltip:SetOwner(owner, 'ANCHOR_TOP'); GameTooltip:SetText('Total')
    local gold = (tonumber(goldCopper) or 0) > 0
    if not s or s.items == 0 then
        GameTooltip:AddLine('No items to mail.', 1, 1, 1, true)
    else
        GameTooltip:AddLine(('Eligible: %s, %s, %s'):format(plural(s.items, 'item type'), plural(s.units, 'unit'), plural(s.stacks, 'stack')), 1, 1, 1, true)
        if Mailer.mailboxOpen then
            local fits = math.min(s.stacks, freeAttachCount())
            if fits < s.stacks then
                GameTooltip:AddLine(('Free attachment slots: %d. Values cover all eligible stacks.'):format(fits), 1, .77, .44, true)
            end
        end
        GameTooltip:AddLine('AH: ' .. (s.ahMissing >= s.items and 'no price' or money(s.ah)), 1, .82, 0)
        if s.ahMissing > 0 then GameTooltip:AddLine(('%s without AH price: not counted.'):format(plural(s.ahMissing, 'item type')), 1, .5, .3, true) end
        GameTooltip:AddLine('Vendor: ' .. (s.vendorMissing >= s.items and 'no price' or money(s.vendor)), 1, .82, 0)
        if s.vendorMissing > 0 then GameTooltip:AddLine(('%s without vendor price: not counted.'):format(plural(s.vendorMissing, 'item type')), 1, .5, .3, true) end
    end
    if gold then GameTooltip:AddLine('Gold: ' .. money(goldCopper), 1, .82, 0) end
    if more then
        if s and s.items > 0 then
            GameTooltip:AddLine('Value = unit price × quantity.', .7, .7, .7, true)
            local src = Mailer.AHSourceName()
            GameTooltip:AddLine('AH: ' .. (src or 'NgcFarm price data not available') .. (#s.ahSources > 0 and (' (' .. table.concat(s.ahSources, ', ') .. ')') or '')
                .. ', before the AH cut.', .7, .7, .7, true)
            GameTooltip:AddLine('Vendor: the item\'s sell price.', .7, .7, .7, true)
        end
        if gold then GameTooltip:AddLine('Gold: money on the letter, not part of AH or Vendor.', .7, .7, .7, true) end
    elseif (s and s.items > 0) or gold then
        GameTooltip:AddLine(SHIFT_HINT, .7, .7, .72)
    end
    GameTooltip:Show()
end
local function paintSort(b)
    if Mailer.HasValues() then
        b.text:SetText(('|cff%sSort: %s|r'):format(DIM_HEX, Mailer.SortMode())); b:Show()
    else
        b:Hide()
    end
end

-- The Gold only switch (Take All), on the mailbox frame and the module page: same saved data.
local GOLD_TIP = 'Collect gold. Leave items in the mailbox.'
local function goldTooltip(self)
    if not GameTooltip then return end
    GameTooltip:SetOwner(self, 'ANCHOR_RIGHT'); GameTooltip:SetText('Gold only')
    GameTooltip:AddLine(GOLD_TIP, 1, 1, 1, true)
    if collecting() then GameTooltip:AddLine('Locked while collecting runs.', 1, .35, .35, true) end
    GameTooltip:Show()
end
local function goldToggle(parent, x, y)
    local U = ui()
    local c
    if U.toggle then c = U.toggle(parent, x, y) else
        c = CreateFrame('CheckButton', nil, parent, 'UICheckButtonTemplate'); c:SetPoint('TOPLEFT', x, y - 2); c:SetSize(22, 22)
    end
    c.isGoldToggle = true
    c:SetScript('OnClick', function(self)
        if not Mailer.SetGoldOnly(self:GetChecked()) then self:SetChecked(Mailer.GoldOnly()) end   -- locked: undo the click
        try(self, 'Paint')
    end)
    c:SetScript('OnEnter', goldTooltip)
    c:SetScript('OnLeave', function() if GameTooltip then GameTooltip:Hide() end end)
    return c
end
-- {switch, its label}: state from the saved setting, locked (dimmed) while Take All runs.
local function paintGold(list)
    for _, c in ipairs(list) do
        if c.isGoldToggle then
            c:SetChecked(Mailer.GoldOnly()); try(c, 'Paint')
            setEnabled(c, not collecting())
        end
        try(c, 'SetAlpha', collecting() and .45 or 1)
    end
end
local function goldSummary()
    if not Mailer.GoldOnly() then return '' end
    return Mailer.SummaryLine(Mailer.InboxSummary('all', true))
end
Mailer.GoldSummary = goldSummary

-- Collect All / Collect from Alts (1.4.0). Idle: both, from the mailbox. Any collection running:
-- Collect All is Stop ("Stopping…", not clickable, while the request already sent is answered),
-- Collect from Alts waits; the progress and the mode are on the status line.
function Mailer.CollectButtonState()
    if collecting() then
        local stopping = Mailer.CollectStopping()
        return {allText = stopping and 'Stopping…' or 'Stop', allOn = not stopping, altsText = 'Collect from Alts', altsOn = false,
            progress = Mailer.CollectProgress()}
    end
    local open = Mailer.mailboxOpen and not fill
    local s = open and Mailer.InboxSummary('all') or nil
    return {allText = 'Collect All', allOn = open and (s.loading or s.mails > 0) or false,
        altsText = 'Collect from Alts', altsOn = open and Mailer.AltCount() > 0 or false}
end
function Mailer.CollectTip(self, mode)
    if not GameTooltip then return end
    GameTooltip:SetOwner(self, 'ANCHOR_RIGHT')
    if collecting() then
        if mode == 'all' then
            GameTooltip:SetText(Mailer.CollectStopping() and 'Stopping…' or 'Stop')
            GameTooltip:AddLine('Finishes the current request, then stops.', 1, 1, 1, true)
        else
            GameTooltip:SetText('Collect from Alts')
            GameTooltip:AddLine('Waits until the current collection is done.', 1, 1, 1, true)
        end
        local pr = Mailer.CollectProgress()
        if pr then GameTooltip:AddLine(pr, 1, .82, .4, true) end
        GameTooltip:Show()
        return
    end
    GameTooltip:SetText(mode == 'alts' and 'Collect from Alts' or 'Collect All')
    local lines, sum, notes = Mailer.CollectTooltip(mode)
    for _, l in ipairs(lines) do GameTooltip:AddLine(l, 1, 1, 1, true) end
    for i, l in ipairs(sum) do
        if i == 1 then GameTooltip:AddLine(l, 1, .82, .4, true) else GameTooltip:AddLine(l, .85, .85, .85, true) end
    end
    if shiftDown() then
        for _, l in ipairs(notes) do GameTooltip:AddLine(l, .58, .58, .6, true) end
        GameTooltip:AddLine('COD mail is never paid; no mail is deleted.', .58, .58, .6, true)
    else
        GameTooltip:AddLine(SHIFT_HINT, .7, .7, .72)
    end
    GameTooltip:Show()
end

-- NgcFinances (optional module): the Finances button opens its window; hidden when it is missing.
function Mailer.FinancesAvailable()
    local FA = _G.NgcFinancesAPI
    return type(FA) == 'table' and type(FA.Open) == 'function'
end
function Mailer.OpenFinances()
    if not Mailer.FinancesAvailable() then return false end
    local ok, res = pcall(_G.NgcFinancesAPI.Open, 'overview')
    return ok and res ~= false
end
local function finTip(b)
    if not (b and b.SetScript) then return end
    b:SetScript('OnEnter', function(self)
        if not GameTooltip then return end
        GameTooltip:SetOwner(self, 'ANCHOR_TOP'); GameTooltip:ClearLines()
        GameTooltip:AddLine('NgcFarm Finances', 1, .82, .4)
        GameTooltip:AddLine('Opens account gold, income and expenses.', .85, .85, .85, true)
        GameTooltip:Show()
    end)
    b:SetScript('OnLeave', function() if GameTooltip then GameTooltip:Hide() end end)
end
local function showFinances(b)
    if not b then return end
    if Mailer.FinancesAvailable() then b:Show() else b:Hide() end
end

-- Send mode and "add to Selected": the same controls in the mailbox frame (for the profile picked at
-- "To:") and on the settings page (for the profile selected there). Made once per place.
local MODE_TIP = {ignored = 'Send everything that can be mailed, except Ignored.', selected = 'Send only the items on Selected.'}
local ADD_HINT = 'Drop an item, or paste a link / ID'
local ruleEdits = {}                           -- edit boxes that take shift-clicked item links
local function ruleControls(parent, host, getProfile)
    local U, T, g = ui(), theme(), gold()
    local R = {host = host, getProfile = getProfile}
    local function notice(ok, msg) if not ok and msg then Mailer.Notice(msg, host) end end
    R.all = button(parent, 'All except Ignored', 0, 0, 150, function() notice(Mailer.SetMode(R.getProfile(), 'ignored')) end)
    R.sel = button(parent, 'Selected items only', 0, 0, 150, function() notice(Mailer.SetMode(R.getProfile(), 'selected')) end)
    for mode, b in pairs({ignored = R.all, selected = R.sel}) do
        b:SetScript('OnEnter', function(self)
            if not GameTooltip then return end
            GameTooltip:SetOwner(self, 'ANCHOR_RIGHT'); GameTooltip:SetText('Send mode')
            GameTooltip:AddLine(MODE_TIP[mode], 1, 1, 1, true)
            GameTooltip:AddLine('For ' .. Mailer.ProfileLabel(Mailer.Profile(R.getProfile())), .58, .58, .6, true)
            GameTooltip:Show()
        end)
        b:SetScript('OnLeave', hideTip)
    end
    -- Drop target: an item dragged from the bags (or held on the cursor and clicked here).
    local d = CreateFrame('Button', nil, parent, 'BackdropTemplate')
    d:SetSize(24, 24)
    skin(d, T.control, T.controlEdge)
    d.text = label(d, '+', 0, -4, 24, 14); try(d.text, 'SetJustifyH', 'CENTER'); try(d.text, 'SetTextColor', g[1], g[2], g[3])
    local function fromCursor()
        local kind, id, link = nil, nil, nil
        if GetCursorInfo then kind, id, link = GetCursorInfo() end
        if kind ~= 'item' then return false end
        local ok, msg = Mailer.Select(link or id, R.getProfile())
        if ClearCursor then ClearCursor() end
        notice(ok, msg)
        return true
    end
    R.FromCursor = fromCursor
    d:SetScript('OnReceiveDrag', fromCursor)
    d:SetScript('OnClick', function() if not fromCursor() then try(R.edit, 'SetFocus') end end)
    d:SetScript('OnEnter', function(self)
        if not GameTooltip then return end
        GameTooltip:SetOwner(self, 'ANCHOR_RIGHT'); GameTooltip:SetText('Add to Selected')
        GameTooltip:AddLine('Drag an item from your bags here.', 1, 1, 1, true)
        GameTooltip:Show()
    end)
    d:SetScript('OnLeave', hideTip)
    R.drop = d
    local e
    if U.edit then e = U.edit(parent, 0, 0, 200) else
        e = CreateFrame('EditBox', nil, parent, 'InputBoxTemplate'); e:SetSize(200, 23); try(e, 'SetAutoFocus', false)
    end
    try(e, 'SetMaxLetters', 0)
    R.hint = label(e, ADD_HINT, 8, -6, 190, 11); try(R.hint, 'SetTextColor', T.dim[1], T.dim[2], T.dim[3])
    try(R.hint, 'SetWordWrap', false)
    local function hint() if trim(e:GetText()) == '' and not try(e, 'HasFocus') then R.hint:Show() else R.hint:Hide() end end
    e:SetScript('OnEnterPressed', function(self)
        local text = self:GetText()
        if trim(text) ~= '' then
            local ok, msg = Mailer.Select(text, R.getProfile())
            if ok then self:SetText('') end
            notice(ok, msg)
        end
        try(self, 'ClearFocus'); hint()
    end)
    e:SetScript('OnEscapePressed', function(self) self:SetText(''); try(self, 'ClearFocus'); hint() end)
    e:SetScript('OnEditFocusGained', function() R.hint:Hide() end)
    e:SetScript('OnEditFocusLost', hint)
    e:SetScript('OnTextChanged', hint)
    e:SetScript('OnReceiveDrag', fromCursor)
    try(e, 'SetScript', 'OnMouseUp', function() fromCursor() end)
    R.edit = e
    ruleEdits[#ruleEdits + 1] = e
    -- The mode row at (x, y), the add row under it in Selected mode. Returns the height used.
    function R:Place(x, y, w, add)
        local half = math.floor((w - 6) / 2)
        place(self.all, 'TOPLEFT', x, y); self.all:SetWidth(half)
        place(self.sel, 'TOPLEFT', x + half + 6, y); self.sel:SetWidth(w - half - 6)
        self.all:Show(); self.sel:Show()
        if add then
            place(self.drop, 'TOPLEFT', x, y - 30); self.drop:Show()
            place(self.edit, 'TOPLEFT', x + 30, y - 30); self.edit:SetWidth(w - 30); self.edit:Show()
            try(self.hint, 'SetWidth', w - 46); hint()
            return 58
        end
        self.drop:Hide(); self.edit:Hide()
        return 28
    end
    function R:Hide() self.all:Hide(); self.sel:Hide(); self.drop:Hide(); self.edit:Hide() end
    function R:Paint(p)
        paintTab(self.all, p.mode ~= 'selected'); paintTab(self.sel, p.mode == 'selected')
    end
    return R
end
Mailer.RuleControls = ruleControls
-- Shift-click on an item while an "add" box has focus puts its link there (like the chat box).
if type(hooksecurefunc) == 'function' and type(_G.ChatEdit_InsertLink) == 'function' then
    pcall(hooksecurefunc, 'ChatEdit_InsertLink', function(link)
        for _, e in ipairs(ruleEdits) do
            if try(e, 'HasFocus') and type(link) == 'string' then try(e, 'Insert', link) end
        end
    end)
end

-- The recipient dropdown ("To:"): one button; the full "Profile — Character" is in its tooltip,
-- the button cuts it to its width. The list opens above it (it sits at the bottom of the frame).
local MENU_ROWS, MENU_ROW = 8, 20
local function hideTip() if GameTooltip then GameTooltip:Hide() end end
local function profileDropdown(parent)
    local T, g = theme(), gold()
    local d = CreateFrame('Button', nil, parent, 'BackdropTemplate')
    d:SetSize(200, 22)
    skin(d, T.control, T.controlEdge)
    d.text = label(d, '', 8, -5, 170, 12); try(d.text, 'SetWordWrap', false); try(d.text, 'SetHeight', 14)
    d.arrow = d:CreateTexture(nil, 'ARTWORK'); d.arrow:SetSize(12, 12); place(d.arrow, 'RIGHT', d, 'RIGHT', -7, 0)
    try(d.arrow, 'SetTexture', 'Interface\\Buttons\\Arrow-Down-Up'); try(d.arrow, 'SetVertexColor', g[1], g[2], g[3])
    d:SetScript('OnClick', function(self) Mailer.ToggleMenu(self) end)
    d:SetScript('OnEnter', function(self)
        if not GameTooltip then return end
        GameTooltip:SetOwner(self, 'ANCHOR_RIGHT')
        GameTooltip:SetText(self.full or '')
        GameTooltip:AddLine('Choose a recipient profile.', 1, 1, 1, true)
        if fill then GameTooltip:AddLine('Locked while Fill Mail runs.', 1, .35, .35, true) end
        GameTooltip:Show()
    end)
    d:SetScript('OnLeave', hideTip)
    function d:Fit(w) self:SetWidth(w); try(self.text, 'SetWidth', w - 30) end
    function d:SetValue(full, dim)
        self.full = full
        self.text:SetText(full)
        local c = dim and T.dim or T.text
        try(self.text, 'SetTextColor', c[1], c[2], c[3])
    end
    return d
end

-- The open list: rows made as needed (never more than MENU_ROWS), reused; mouse wheel scrolls.
function Mailer.ProfileMenu(owner)
    local m = Mailer.menu
    if m then return m end
    local T = theme()
    m = CreateFrame('Frame', 'NgcFarmMailerProfileMenu', Mailer.frame, 'BackdropTemplate')
    skin(m, T.bg, T.controlEdge)
    try(m, 'SetFrameStrata', 'FULLSCREEN_DIALOG'); try(m, 'SetClampedToScreen', true)
    try(m, 'EnableMouse', true); try(m, 'EnableMouseWheel', true)
    m.rows, m.offset = {}, 0
    m:SetScript('OnMouseWheel', function(self, delta) self.offset = self.offset - (delta or 0); Mailer.PaintMenu() end)
    m:Hide()
    Mailer.menu = m
    return m
end
local function menuRow(m, i)
    local r = m.rows[i]
    if r then return r end
    r = CreateFrame('Button', nil, m)
    r.text = label(r, '', 8, -4, 100, 12); try(r.text, 'SetWordWrap', false); try(r.text, 'SetHeight', 14)
    try(r, 'SetHighlightTexture', WHITE)
    local hl = try(r, 'GetHighlightTexture'); if hl then try(hl, 'SetVertexColor', 1, 1, 1, .08) end
    r:SetScript('OnClick', function(self)
        Mailer.CloseMenu()
        local ok, msg = Mailer.SelectProfile(self.id)
        if not ok and msg then say(msg) end
    end)
    r:SetScript('OnEnter', function(self)
        if not GameTooltip then return end
        GameTooltip:SetOwner(self, 'ANCHOR_RIGHT'); GameTooltip:SetText(self.full or '')
        if self.id == Mailer.DefaultId() then GameTooltip:AddLine('Default when the mailbox opens.', 1, 1, 1, true) end
        GameTooltip:Show()
    end)
    r:SetScript('OnLeave', hideTip)
    m.rows[i] = r
    return r
end
function Mailer.PaintMenu()
    local m, d = Mailer.menu, Mailer.frame and Mailer.frame.profile
    if not (m and d and m:IsShown()) then return end
    local list, active = Mailer.Profiles(), Mailer.ActiveProfile().id
    local n = math.min(#list, MENU_ROWS)
    m.offset = math.max(0, math.min(m.offset, #list - n))
    local w = d:GetWidth() or 200
    m:SetSize(w, n * MENU_ROW + 6)
    place(m, 'BOTTOMLEFT', d, 'TOPLEFT', 0, 2)
    local T, g = theme(), gold()
    for i = 1, math.max(n, #m.rows) do
        local p = i <= n and list[m.offset + i]
        local r = p and menuRow(m, i) or m.rows[i]
        if p then
            r:SetSize(w - 6, MENU_ROW); place(r, 'TOPLEFT', m, 'TOPLEFT', 3, -3 - (i - 1) * MENU_ROW)
            try(r.text, 'SetWidth', w - 22)
            r.id, r.full = p.id, Mailer.ProfileLabel(p)
            r.text:SetText(r.full)
            local c = p.id == active and g or T.text
            try(r.text, 'SetTextColor', c[1], c[2], c[3])
            r:Show()
        elseif r then
            r:Hide()
        end
    end
end
function Mailer.CloseMenu() if Mailer.menu then Mailer.menu:Hide() end end
function Mailer.ToggleMenu(owner)
    if fill then say('Fill Mail is running: change the recipient when it is done.'); return end
    local m = Mailer.ProfileMenu(owner)
    if m:IsShown() then m:Hide(); return end
    m.offset = 0
    local list, active = Mailer.Profiles(), Mailer.ActiveProfile().id
    for i, p in ipairs(list) do if p.id == active then m.offset = math.max(0, i - MENU_ROWS) end end
    m:Show()
    Mailer.PaintMenu()
end

---------------------------------------------------------------------------------------------
-- The Mailer frame next to the mailbox: the mail window's current size, NgcFarm look.
-- Header, tabs (Items / Ignored; Finances opens NgcFinances), the tab's content, and a fixed panel at the bottom:
-- the list summary, Total and Sort (Items only), Take All + Gold only, "To:" + the recipient
-- profile, Fill Mail. The bottom panel never scrolls; the content ends above it.
---------------------------------------------------------------------------------------------
-- Bottom panel height: 152 with the list summary, Total and Sort.
local TAB_Y, CONTENT_Y, BOTTOM_H = -48, -80, 152
Mailer.BOTTOM_H, Mailer.CONTENT_Y = BOTTOM_H, CONTENT_Y
-- The frame's size: the mail window's size, within sane bounds, so a mail window
-- that reports an odd size can never make the compact frame big.
local function mailSize()
    local MF = _G.MailFrame
    local w = tonumber(try(MF, 'GetWidth')) or 0
    local h = tonumber(try(MF, 'GetHeight')) or 0
    if w < 250 or w > 480 then w = 338 end
    if h < 300 or h > 640 then h = 424 end
    return w, h
end

---------------------------------------------------------------------------------------------
-- The window per character (1.4.0): open / closed, position and lock, in
-- NgcFarmDB.modules.mailer.windows[characterKey] = {open, x, y, locked, lastCollect}.
-- Only the x and the NgcFarm tab are remembered as closed; Escape (1.6.1), the mailbox closing,
-- logging out or /reload only hide it. The frame needs the mailbox, so it comes back when a mailbox
-- opens. x, y: its top-left corner in UIParent units; none = beside the mail window (default).
---------------------------------------------------------------------------------------------
function Mailer.WinState()
    local m = moduleDB()
    if type(m.windows) ~= 'table' then m.windows = {} end
    local key = Mailer.CharKey() or '?'
    local w = m.windows[key]
    if type(w) ~= 'table' then w = {open = m.frameOpen == true}; m.windows[key] = w end   -- 1.3: one switch for all
    return w
end
function Mailer.Locked() return Mailer.WinState().locked == true end
function Mailer.SetLocked(on)
    Mailer.WinState().locked = on and true or false
    Mailer.RefreshAll()
    return true
end
function Mailer.ResetPosition()
    local w = Mailer.WinState()
    w.x, w.y = nil, nil
    if Mailer.frame then Mailer.Layout() end
    Mailer.RefreshAll()
    return true
end
-- A top-left corner kept on the screen (all in UIParent units): after a resolution or UI scale
-- change the frame is moved in, never lost. The saved value itself is kept.
function Mailer.ClampPosition(x, y, w, h, sw, sh)
    x, y, sw, sh = tonumber(x), tonumber(y), tonumber(sw), tonumber(sh)
    if not (x and y and sw and sh and sw > 0 and sh > 0) then return nil end
    w, h = tonumber(w) or 0, tonumber(h) or 0
    x = math.max(0, math.min(x, sw - w))
    y = math.min(sh, math.max(y, h))
    return x, y
end
local function scaleRatio(f)
    local fs = tonumber((try(f, 'GetEffectiveScale'))) or 1
    local us = UIParent and tonumber((try(UIParent, 'GetEffectiveScale'))) or 1
    if fs <= 0 or us <= 0 then return 1 end
    return fs / us
end
-- After a drag: remember where the frame is (UIParent units).
function Mailer.SavePosition()
    local f = Mailer.frame
    if not f then return false end
    local left, top = tonumber((try(f, 'GetLeft'))), tonumber((try(f, 'GetTop')))
    if not (left and top) then return false end
    local r = scaleRatio(f)
    local w = Mailer.WinState()
    w.x, w.y = left * r, top * r
    return true
end
-- Escape closes the Mailer frame first (a second Escape closes the mailbox). Out of combat only:
-- keyboard propagation cannot be changed in combat, so there Escape works as before.
-- Escape is how you leave the mailbox, so it never saves "closed": the window is back next time.
local function inCombat() return InCombatLockdown and InCombatLockdown() and true or false end
local function propagateKeys(f)
    if f.keysBlocked and not inCombat() then try(f, 'SetPropagateKeyboardInput', true); f.keysBlocked = false end
end
function Mailer.OnFrameKey(f, key)
    if key ~= 'ESCAPE' or inCombat() then return false end
    try(f, 'SetPropagateKeyboardInput', false)          -- this Escape stops here
    f.keysBlocked = true
    Mailer.HideFrame('escape')
    if not after(0, function() propagateKeys(f) end) then propagateKeys(f) end
    return true
end

local FILL_TIP = 'Fills free attachment slots for the selected recipient. You press Send.'
local IGNORED_TIP = 'Items ignored for this recipient.'
local SELECTED_TIP = 'Only these items go to this recipient.'
function Mailer.MailboxFrame()
    if Mailer.frame then return Mailer.frame end
    local MF = _G.MailFrame
    if not MF then return nil end
    local T, g = theme(), gold()
    local f = CreateFrame('Frame', 'NgcFarmMailerFrame', MF, 'BackdropTemplate')
    Mailer.frame = f
    skin(f, T.bg, T.line)
    try(f, 'EnableMouse', true)
    try(f, 'SetClampedToScreen', true)
    if not inCombat() then
        try(f, 'EnableKeyboard', true); try(f, 'SetPropagateKeyboardInput', true)
        f:SetScript('OnKeyDown', function(self, key) Mailer.OnFrameKey(self, key) end)
    end
    f.logo = f:CreateTexture(nil, 'ARTWORK'); f.logo:SetSize(26, 26); place(f.logo, 'TOPLEFT', 10, -8)
    try(f.logo, 'SetTexture', LOGO)
    f.title = label(f, 'NgcFarm Mailer', 44, -14, 200, 14); try(f.title, 'SetTextColor', g[1], g[2], g[3])
    -- Logo and title: one button that opens the Mailer settings. A drag is passed on to the mail
    -- window when it can be moved (the Mailer frame follows it); a drag never counts as a click.
    local head = CreateFrame('Button', nil, f)
    f.head = head
    head:SetSize(200, 32); place(head, 'TOPLEFT', f, 'TOPLEFT', 6, -5)
    try(head, 'SetHighlightTexture', WHITE)
    local hh = try(head, 'GetHighlightTexture'); if hh then try(hh, 'SetVertexColor', 1, 1, 1, .05) end
    try(head, 'RegisterForClicks', 'LeftButtonUp')
    try(head, 'RegisterForDrag', 'LeftButton')
    local function cursor()
        local x, y = 0, 0
        if GetCursorPosition then x, y = GetCursorPosition() end
        return tonumber(x) or 0, tonumber(y) or 0
    end
    head:SetScript('OnMouseDown', function(self)
        self.downX, self.downY = cursor(); self.dragged = false
    end)
    head:SetScript('OnDragStart', function(self)
        self.dragged = true
        if GameTooltip then try(GameTooltip, 'Hide') end
        if not Mailer.Locked() then                   -- unlocked: the Mailer frame moves (1.4.0)
            try(f, 'SetMovable', true); try(f, 'SetDontSavePosition', true)
            self.moving = f; try(f, 'StartMoving'); return
        end
        local MF = _G.MailFrame                       -- locked: like before, the mail window may move
        if MF and try(MF, 'IsMovable') then self.moving = MF; try(MF, 'StartMoving') end
    end)
    head:SetScript('OnDragStop', function(self)
        local moved = self.moving
        if moved then
            try(moved, 'StopMovingOrSizing'); self.moving = nil
            if moved == f then try(f, 'SetUserPlaced', false); Mailer.SavePosition() end
            Mailer.Layout()
        end
        self.dragged = true                           -- the button-up after a drag is not a click
    end)
    head:SetScript('OnClick', function(self)
        local x, y = cursor()
        local moved = self.downX and (math.abs(x - self.downX) > 4 or math.abs(y - self.downY) > 4)
        local dragged = self.dragged or moved
        self.dragged, self.downX, self.downY = false, nil, nil
        if dragged then return end
        if GameTooltip then try(GameTooltip, 'Hide') end
        Mailer.OpenSettings()
    end)
    head:SetScript('OnEnter', function(self)
        if not GameTooltip then return end
        GameTooltip:SetOwner(self, 'ANCHOR_RIGHT'); GameTooltip:SetText('Open Mailer settings')
        GameTooltip:AddLine(Mailer.Locked() and 'Window locked (Mailer settings → Options).' or 'Drag to move the window.', .58, .58, .6, true)
        GameTooltip:Show()
    end)
    head:SetScript('OnLeave', hideTip)
    f.close = CreateFrame('Button', nil, f)
    f.close:SetSize(22, 22); place(f.close, 'TOPRIGHT', -6, -8)
    f.close.text = label(f.close, 'x', 6, -2, 14, 16); try(f.close.text, 'SetTextColor', T.dim[1], T.dim[2], T.dim[3])
    try(f.close, 'SetHighlightTexture', WHITE)
    local ch = try(f.close, 'GetHighlightTexture'); if ch then try(ch, 'SetVertexColor', 1, 1, 1, .08) end
    f.close:SetScript('OnClick', function() Mailer.HideFrame('user') end)
    f.accent = f:CreateTexture(nil, 'ARTWORK'); place(f.accent, 'TOPLEFT', 1, -40)
    try(f.accent, 'SetColorTexture', g[1], g[2], g[3], .9)
    f.tabItems = button(f, 'Items', 12, TAB_Y, 96, function() Mailer.SetView('items') end)
    f.tabIgnored = button(f, 'Ignored', 112, TAB_Y, 120, function() Mailer.SetView('ignored') end)
    f.tabInbox = button(f, 'Inbox', 236, TAB_Y, 70, function() Mailer.SetView('inbox') end)
    f.tabInbox:SetScript('OnEnter', function(self)
        if not GameTooltip then return end
        GameTooltip:SetOwner(self, 'ANCHOR_RIGHT'); GameTooltip:SetText('Inbox')
        GameTooltip:AddLine('What can be collected, the last collection and mail that expires soon.', 1, 1, 1, true)
        GameTooltip:Show()
    end)
    f.tabInbox:SetScript('OnLeave', hideTip)
    f.tabFinance = button(f, 'Finances', 236, TAB_Y, 90, function() Mailer.OpenFinances() end)
    finTip(f.tabFinance); showFinances(f.tabFinance)
    f.list = makeList(f, 10, CONTENT_Y, 300, 200)
    if Mailer.BuildInboxView then Mailer.BuildInboxView(f) end
    f.list.host = 'frame'
    f.rules = ruleControls(f, 'frame', function() return Mailer.ActiveProfile().id end)
    f.rules:Hide()
    -- The bottom panel: its own frame, anchored to the bottom edge.
    local b = CreateFrame('Frame', nil, f)
    f.bottom = b
    f.status = label(b, '', 12, -4, 200, 12); try(f.status, 'SetTextColor', T.dim[1], T.dim[2], T.dim[3])
    try(f.status, 'SetHeight', 28); try(f.status, 'SetWordWrap', true)
    f.total = label(b, '', 12, -34, 200, 12); try(f.total, 'SetWordWrap', false)
    f.totalLines = {f.total}
    for i = 2, 3 do
        local l = label(b, '', 12, -34, 200, 12); try(l, 'SetWordWrap', false); l:Hide()
        f.totalLines[i] = l
    end
    f.totalHit = CreateFrame('Frame', nil, b)                  -- hover: what the sums contain
    try(f.totalHit, 'EnableMouse', true)
    Mailer.DetailHover(f.totalHit, function(self) Mailer.TotalTooltip(self, f.totalInfo, Mailer.DraftGold()) end)
    f.sort = textButton(b, 90, function() Mailer.ToggleSort() end)
    f.sep = b:CreateTexture(nil, 'ARTWORK'); try(f.sep, 'SetColorTexture', T.line[1], T.line[2], T.line[3], 1)
    f.collectAll = button(b, 'Collect All', 0, 0, 90, function() Mailer.CollectAllClicked(); Mailer.RefreshFrame() end)
    f.collectAlts = button(b, 'Collect from Alts', 0, 0, 122, function() Mailer.CollectAltsClicked(); Mailer.RefreshFrame() end)
    f.take = f.collectAll                                        -- 1.3 name
    Mailer.DetailHover(f.collectAll, function(self) Mailer.CollectTip(self, 'all') end)
    Mailer.DetailHover(f.collectAlts, function(self) Mailer.CollectTip(self, 'alts') end)
    f.gold = goldToggle(b, 0, 0)
    f.goldLabel = label(b, 'Gold only', 0, 0, 64, 12); try(f.goldLabel, 'SetWordWrap', false)
    try(f.goldLabel, 'SetJustifyV', 'MIDDLE')
    f.goldSwitch = {f.gold, f.goldLabel}
    f.toLabel = label(b, 'To:', 0, 0, 26, 13); try(f.toLabel, 'SetWordWrap', false)
    f.profile = profileDropdown(b)
    f.fill = button(b, 'Fill Mail', 0, 0, 130, function()
        local _, msg = Mailer.Fill()
        if msg then say(msg) else Mailer.RefreshFrame() end
    end)
    f.fill:SetScript('OnEnter', function(self)
        if not GameTooltip then return end
        GameTooltip:SetOwner(self, 'ANCHOR_RIGHT'); GameTooltip:SetText('Fill Mail')
        GameTooltip:AddLine(FILL_TIP, 1, 1, 1, true)
        local profile, why = Mailer.CheckFillProfile()
        if profile then
            why = Mailer.DraftBlock(Mailer.Address(profile))
            if not why and freeAttachCount() == 0 then why = 'This letter is full.' end
        end
        if why then GameTooltip:AddLine(why, 1, .35, .35, true) end
        GameTooltip:Show()
    end)
    f.fill:SetScript('OnLeave', hideTip)
    f.view = 'items'
    f:Hide()
    -- Closing the window (x, the NgcFarm tab, or the mailbox closing: the frame sits in MailFrame)
    -- ends the temporary skips, unless the Mailer page is still open.
    if type(f.HookScript) == 'function' then pcall(f.HookScript, f, 'OnHide', function() Mailer.WindowClosed() end)
    else f:SetScript('OnHide', function() Mailer.WindowClosed() end) end
    return f
end

-- Size and side: the mail window's size; to its right (past the tab) or, without room on the
-- screen there, to its left. Clamped to the screen either way.
-- Geometry has one owner: Mailer.Layout; nothing of it is saved.
-- Text width as the client draws it (font, size and UI font replacements included); nil when
-- the client cannot tell (then the fixed widths below are used).
local SWITCH_ROW_H = 28
local function measure(fs)
    if not fs then return nil end
    local v = tonumber((try(fs, 'GetUnboundedStringWidth'))) or tonumber((try(fs, 'GetStringWidth')))
    if v and v > 0 then return math.ceil(v) end
end
-- The Total line(s): segments (AH, Vendor, Gold) packed left of "Sort: value"; a segment that does
-- not fit goes to the next line (up to 3). Returns the extra height over the one-line panel.
local TOTAL_LINE_H = 14
function Mailer.PlaceTotals(f, w)
    local parts = f.view == 'items' and f.totalParts or {}
    local sortW = 0
    if f.sort and f.sort:IsShown() then
        sortW = (measure(f.sort.text) or 62)
    end
    local avail = math.max(60, (w - 12) - (sortW > 0 and sortW + 10 or 0) - 12)
    local function width(text)
        local fs = f.totalLines[1]
        local keep = try(fs, 'GetText')
        try(fs, 'SetText', text)
        local m = measure(fs)
        try(fs, 'SetText', keep)
        if m then return m end
        local plain = text:gsub('|c%x%x%x%x%x%x%x%x', ''):gsub('|r', ''):gsub('|T.-|t', '  ')
        return #plain * 6
    end
    local lines, cur = {}, nil
    for _, part in ipairs(parts) do
        local cand = cur and (cur .. TOTAL_SEP .. part) or part
        if cur and width(cand) > avail and #lines < 2 then
            lines[#lines + 1] = cur; cur = part
        else cur = cand end
    end
    if cur then lines[#lines + 1] = cur end
    local widest = 0
    for i, l in ipairs(f.totalLines) do
        place(l, 'TOPLEFT', 12, -34 - (i - 1) * TOTAL_LINE_H)
        try(l, 'SetWidth', avail)
        if lines[i] and f.view == 'items' then
            l:SetText(lines[i]); l:Show()
            widest = math.max(widest, math.min(avail, width(lines[i])))
        else l:SetText(''); l:Hide() end
    end
    local n = math.max(1, #lines)
    f.totalRows = n
    if f.totalHit then
        place(f.totalHit, 'TOPLEFT', 10, -32)
        f.totalHit:SetSize(math.max(1, widest + 4), n * TOTAL_LINE_H + 2)
        if #lines > 0 and f.view == 'items' then f.totalHit:Show() else f.totalHit:Hide() end
    end
    return (n - 1) * TOTAL_LINE_H
end
-- Widths of the Collect buttons (wide enough for every text they show: Collect All, Stop,
-- Stopping...) and of the Gold only switch and its label (one line, never cut).
local function bottomWidths(f)
    local function buttonW(b, base, texts)
        local fs, w = try(b, 'GetFontString'), base
        if fs then
            local keep = try(fs, 'GetText')
            for _, t in ipairs(texts) do
                try(fs, 'SetText', t)
                local m = measure(fs)
                if m then w = math.max(w, m + 20) end
            end
            try(fs, 'SetText', keep)
        end
        return w
    end
    local allW = buttonW(f.collectAll, 90, {'Collect All', 'Stop', 'Stopping\226\128\166'})
    local altsW = buttonW(f.collectAlts, 122, {'Collect from Alts'})
    local tw = math.max(20, tonumber((try(f.gold, 'GetWidth'))) or 38)
    local lw = (measure(f.goldLabel) or 54) + 4
    return allW, altsW, tw, lw
end
-- The bottom panel at width w: Take All + Gold only and "To:" + dropdown as centred groups.
local function layoutBottom(f, w)
    local b = f.bottom
    local bh = BOTTOM_H
    local y = 0
    place(b, 'BOTTOMLEFT', f, 'BOTTOMLEFT', 0, 0)
    try(f.status, 'SetWidth', w - 24); try(f.status, 'SetHeight', 28)
    place(f.sort, 'TOPLEFT', w - 102, -32)
    -- Total: AH / Vendor / Gold, left of "Sort: value"; as many lines as the text needs (never cut)
    local extra = Mailer.PlaceTotals(f, w)
    place(f.sep, 'TOPLEFT', 12, -52 - extra); f.sep:SetSize(w - 24, 1)
    -- Collect All | Collect from Alts | [switch] Gold only: one centred row. Widths come from the
    -- client's own text measure (fonts and UI scale differ); the switch and its label are one unit
    -- that never shrinks: without room it moves, whole, to a row of its own below the buttons.
    local allW, altsW, tw, lw = bottomWidths(f)
    local GAP, SW_GAP, LBL_GAP = 4, 8, 6
    local switchW = tw + LBL_GAP + lw
    local buttons = allW + GAP + altsW
    local wrap = buttons + SW_GAP + switchW > w - 12
    local x = math.max(6, math.floor((w - (wrap and buttons or buttons + SW_GAP + switchW)) / 2))
    place(f.collectAll, 'TOPLEFT', x, -60 - extra); f.collectAll:SetWidth(allW)
    place(f.collectAlts, 'TOPLEFT', x + allW + GAP, -60 - extra); f.collectAlts:SetWidth(altsW)
    local sx, sy = x + buttons + SW_GAP, -62 - extra
    y = extra
    if wrap then
        sx, sy = math.max(6, math.floor((w - switchW) / 2)), -90 - extra
        y = extra + SWITCH_ROW_H
    end
    bh = bh + y
    f.goldWrapped = wrap
    place(f.gold, 'TOPLEFT', sx, sy)
    place(f.goldLabel, 'LEFT', f.gold, 'RIGHT', LBL_GAP, 0); try(f.goldLabel, 'SetWidth', lw)
    b:SetSize(w, bh)
    local toW = math.max(26, (measure(f.toLabel) or 0) + 4)
    try(f.toLabel, 'SetWidth', toW)
    local ddW = math.min(w - 28 - toW, 300)
    x = math.floor((w - (toW + 4 + ddW)) / 2)
    place(f.toLabel, 'TOPLEFT', x, -99 - y)
    place(f.profile, 'TOPLEFT', x + toW + 4, -94 - y); f.profile:Fit(ddW)
    place(f.fill, 'TOPLEFT', math.floor((w - 130) / 2), -122 - y)
    return bh
end
-- New Total segments: placed again; when the number of lines changes the panel height changes,
-- so the whole frame is laid out again (rare: a new price, Gold typed in, the window resized).
function Mailer.SetTotals(f, parts)
    f.totalParts = parts
    local rows = f.totalRows
    local w = f.contentW or f.w or 300
    local extra = Mailer.PlaceTotals(f, w)
    if rows ~= nil and f.totalRows ~= rows then Mailer.Layout() end
    return extra
end
function Mailer.Layout()
    local f, MF = Mailer.frame, _G.MailFrame
    if not (f and MF) then return end
    local w, h = mailSize()
    f:SetSize(w, h)
    local side = 'right'
    local scale = tonumber(try(MF, 'GetEffectiveScale')) or 1
    local right, left = tonumber(try(MF, 'GetRight')), tonumber(try(MF, 'GetLeft'))
    local screen = UIParent and (tonumber(try(UIParent, 'GetRight')) or 0) * (tonumber(try(UIParent, 'GetEffectiveScale')) or 1) or 0
    local noRight = right and screen > 0 and (right + 36 + w) * scale > screen
    local noLeft = not left or (left - 4 - w) * scale < 0
    if noRight and not noLeft then side = 'left' end
    local win = Mailer.WinState()
    local sw = UIParent and tonumber((try(UIParent, 'GetWidth'))) or nil
    local sh = UIParent and tonumber((try(UIParent, 'GetHeight'))) or nil
    local r = scaleRatio(f)
    local x, y = Mailer.ClampPosition(win.x, win.y, w * r, h * r, sw, sh)
    if x then
        place(f, 'TOPLEFT', UIParent, 'BOTTOMLEFT', x / r, y / r)       -- moved by the player (kept on screen)
        side = 'free'
    elseif side == 'right' then place(f, 'TOPLEFT', MF, 'TOPRIGHT', 36, 0)
    else place(f, 'TOPRIGHT', MF, 'TOPLEFT', -4, 0) end
    f.side = side
    Mailer.LayoutTabs(f, w)
    f.accent:SetSize(w - 2, 2)
    try(f.title, 'SetWidth', w - 90)
    f.head:SetSize(math.max(60, w - 6 - 34), 32)          -- up to the close button, never over it
    local bh = layoutBottom(f, w)
    local contentH = h + CONTENT_Y - bh - 4                       -- the content ends above the bottom panel
    f.contentH = contentH
    f.contentW = w
    Mailer.PlaceList(f)
end
-- Tabs across the frame width: Items, Ignored / Selected, Inbox, Finances (when installed).
function Mailer.LayoutTabs(f, w)
    local tabs = {{f.tabItems, 64}, {f.tabIgnored, 100}, {f.tabInbox, 64}}
    if Mailer.FinancesAvailable() then tabs[#tabs + 1] = {f.tabFinance, 78} end
    local want, gap = 0, 4
    for _, t in ipairs(tabs) do want = want + t[2] end
    local avail = w - 24 - gap * (#tabs - 1)
    local k = math.min(1.25, avail / want)
    local x = 12
    for _, t in ipairs(tabs) do
        local tw = math.floor(t[2] * k)
        place(t[1], 'TOPLEFT', x, TAB_Y); t[1]:SetWidth(tw)
        x = x + tw + gap
    end
end
-- The list under the tabs; on the rule tab (Ignored / Selected) under the send mode row and, in
-- Selected mode, the add row. Resized only when that changes.
function Mailer.PlaceList(f)
    if not (f and f.contentW) then return end
    if f.view == 'inbox' then
        f.rules:Hide(); f.list:Hide()
        if f.inboxView then
            place(f.inboxView, 'TOPLEFT', 10, CONTENT_Y)
            f.inboxView:SetSize(f.contentW - 20, f.contentH); f.inboxView:Show()
            if Mailer.LayoutInboxView then Mailer.LayoutInboxView(f) end
        end
        return
    end
    f.list:Show()
    if f.inboxView then f.inboxView:Hide() end
    local top = 0
    if f.view == 'ignored' then
        local p = Mailer.ActiveProfile()
        top = f.rules:Place(12, CONTENT_Y, f.contentW - 24, p.mode == 'selected') + 4
    else
        f.rules:Hide()
    end
    if f.listTop ~= top or f.listW ~= f.contentW or f.listH ~= f.contentH then
        place(f.list, 'TOPLEFT', 10, CONTENT_Y - top)
        f.list:Resize(f.contentW - 20, f.contentH - top)
        f.listTop, f.listW, f.listH = top, f.contentW, f.contentH
    end
end

function Mailer.SetView(view)
    local f = Mailer.frame
    if not f then return end
    f.view = (view == 'ignored' or view == 'inbox') and view or 'items'
    f.list.offset = 0
    Mailer.CloseMenu()
    if GameTooltip then try(GameTooltip, 'Hide') end
    Mailer.Layout()                                  -- every switch: size and place from the view alone
    Mailer.RefreshFrame()
end

-- The NgcFarm main window on the Mailer settings (Recipients), for the profile picked at the
-- mailbox (the settings depend on the profile). NgcFarm's own navigation: NgcFarmAPI.Open.
function Mailer.OpenSettings()
    local id = Mailer.ActiveProfile().id
    if not (API and API.Open and API.Open('mailer')) then return false end
    if not Mailer.page then return false end
    Mailer.page.view = 'main'
    Mailer.PageView('main')
    Mailer.PageProfile(id)
    return true
end

-- reason 'restore': the mailbox opened and the window was open last time (nothing is saved);
-- anything else is the player opening it (remembered for this character).
function Mailer.ShowFrame(reason)
    local f = Mailer.MailboxFrame()
    if not f then return end
    if not collecting() then Mailer.message = nil end
    Mailer.Layout()
    f:Show()
    propagateKeys(f)
    if reason ~= 'restore' then Mailer.WinState().open = true end
    if Mailer.tab then try(Mailer.tab, 'SetChecked', true) end
    Mailer.RefreshFrame()
end
-- reason 'escape' / 'system': only hidden for this visit (nothing saved); default: the player
-- closed it (x, the NgcFarm tab), remembered as closed for this character.
function Mailer.HideFrame(reason)
    Mailer.CloseMenu()
    if Mailer.frame then Mailer.frame:Hide() end
    if reason ~= 'system' and reason ~= 'escape' then Mailer.WinState().open = false end
    if Mailer.tab then try(Mailer.tab, 'SetChecked', false) end
    Mailer.WindowClosed()
end
function Mailer.ToggleFrame()
    if Mailer.frame and Mailer.frame:IsShown() then Mailer.HideFrame('user') else Mailer.ShowFrame('user') end
end

function Mailer.RefreshFrame()
    local f = Mailer.frame
    if not (f and f:IsShown()) then return end
    local p = Mailer.ActiveProfile()
    f.profile:SetValue(Mailer.ProfileLabel(p), not p.character)
    setEnabled(f.profile, not fill); try(f.profile, 'SetAlpha', fill and .45 or 1)
    local canMail = Mailer.CanMail(p)
    setEnabled(f.fill, canMail and Mailer.mailboxOpen and not fill and not collecting())
    f.fill:SetText(fill and 'Filling…' or 'Fill Mail')
    local cs = Mailer.CollectButtonState()
    f.collectAll:SetText(cs.allText); setEnabled(f.collectAll, cs.allOn)
    f.collectAlts:SetText(cs.altsText); setEnabled(f.collectAlts, cs.altsOn)
    paintGold(f.goldSwitch)
    Mailer.PaintMenu()
    paintTab(f.tabFinance, false); showFinances(f.tabFinance)
    local items = f.view == 'items'
    if not items then
        f.sort:Hide()
        Mailer.SetTotals(f, {})                                   -- no Total here: one-line panel
    end
    paintTab(f.tabInbox, f.view == 'inbox')
    if f.view == 'inbox' then
        paintTab(f.tabItems, false); paintTab(f.tabIgnored, false)
        local rules, mode = Mailer.RuleList(p.id)
        f.tabIgnored:SetText(('%s (%d)'):format(mode == 'selected' and 'Selected' or 'Ignored', #rules))
        Mailer.PlaceList(f)
        if Mailer.PaintInboxView then Mailer.PaintInboxView(f) end
        f.status:SetText(cs.progress or Mailer.message or 'Collect from this character\'s mailbox. COD mail is never paid.')
        return
    end
    local list, stacks, info
    local cache = Mailer.lastScan
    if (fill or collecting()) and cache and cache.id == p.id and cache.rev == Mailer.rev then
        list, stacks, info = cache[1], cache[2], cache[3]          -- busy: no bag rescan on every event
    else
        list, stacks, info = Mailer.Scan(p.id)
        Mailer.lastScan = {list, stacks, info, id = p.id, rev = Mailer.rev}
    end
    local rules, mode = Mailer.RuleList(p.id)
    f.tabIgnored:SetText(('%s (%d)'):format(mode == 'selected' and 'Selected' or 'Ignored', #rules))
    paintTab(f.tabItems, items); paintTab(f.tabIgnored, f.view == 'ignored')
    f.list.profileId = nil                           -- the frame's lists follow the picked profile
    Mailer.PlaceList(f)
    if items then
        f.list:SetData(list, 'items', info.noneSelected and SELECT_HINT or 'No mailable items in your bags.')
        local summary = ('%s, %s to mail'):format(plural(info.items, 'item'), plural(#stacks, 'stack'))
        if info.skipped > 0 then summary = summary .. (', %d skipped'):format(info.skipped) end
        if info.held > 0 then summary = summary .. (', %d kept (food / buffs)'):format(info.held) end
        if info.locked > 0 then summary = summary .. (', %d in the mail'):format(info.locked) end
        if info.loading > 0 then summary = summary .. ', loading item data…' end
        if info.noneSelected then summary = SELECT_HINT end
        f.status:SetText(cs.progress or Mailer.message or summary)
        paintSort(f.sort)
        f.totalInfo = info
        Mailer.SetTotals(f, totalParts(info, Mailer.DraftGold()))
    else
        f.rules:Paint(p)
        if mode == 'selected' then
            f.list:SetData(rules, 'selected', SELECT_HINT)
            f.status:SetText(cs.progress or Mailer.message or SELECTED_TIP)
        else
            f.list:SetData(rules, 'ignored', 'No ignored items. The red - on the Items tab adds one.')
            f.status:SetText(cs.progress or Mailer.message or IGNORED_TIP)
        end
    end
end

---------------------------------------------------------------------------------------------
-- Module page in the NgcFarm main window: Mailer (settings), Items, Ignored and History.
-- Items works anywhere (no mailbox needed): the same list, values, skips and + / - as at the mailbox.
---------------------------------------------------------------------------------------------
local PAGE_VIEWS = {main = true, items = true, ignored = true, history = true, characters = true, rules = true}
local HISTORY_ROWS = 16
local HISTORY_NOTE = 'Mail sent from all your characters. Value: NgcFarm prices when sent, plus gold. Click a day for its mails; the red x deletes a day or a mail (click twice).'
local SHARED_NOTE = 'Settings are shared across characters on this account.'
local PROFILE_TABS, PROFILE_TAB_W = 6, 118

function Mailer.Build(page, api)
    local U = api.UI or {}
    local T, g = theme(), gold()
    local title = label(page, 'MAILER', 22, -20, 600, 14); title:SetTextColor(g[1], g[2], g[3])
    page.tabMain = button(page, 'Mailer', 22, -48, 110, function() Mailer.PageView('main') end)
    page.tabItems = button(page, 'Items', 138, -48, 110, function() Mailer.PageView('items') end)
    page.tabIgnored = button(page, 'Ignored', 254, -48, 130, function() Mailer.PageView('ignored') end)
    page.tabHistory = button(page, 'History', 390, -48, 110, function() Mailer.PageView('history') end)
    page.tabChars = button(page, 'My characters', 506, -48, 130, function() Mailer.PageView('characters') end)
    page.tabRules = button(page, 'Send rules', 642, -48, 110, function() Mailer.PageView('rules') end)
    page.tabFinance = button(page, 'Finances', 758, -48, 110, function() Mailer.OpenFinances() end)
    finTip(page.tabFinance); showFinances(page.tabFinance)

    -- Mailer: recipient profiles (account-wide) and options.
    local main = CreateFrame('Frame', nil, page)
    main:SetPoint('TOPLEFT', 0, -84); main:SetSize(980, 520)
    page.main = main
    local head = label(main, 'RECIPIENTS', 22, -8, 200, 12); head:SetTextColor(g[1], g[2], g[3])
    page.shared = label(main, SHARED_NOTE, 130, -8, 600, 12); page.shared:SetTextColor(T.dim[1], T.dim[2], T.dim[3])
    -- Profile tabs: a fixed set of buttons, paged with < > (and the mouse wheel) when there are more.
    page.profPrev = button(main, '<', 22, -28, 26, function() page.profOffset = (page.profOffset or 0) - 1; Mailer.Refresh() end)
    page.profNext = button(main, '>', 22, -28, 26, function() page.profOffset = (page.profOffset or 0) + 1; Mailer.Refresh() end)
    page.profTabs = {}
    for i = 1, PROFILE_TABS do
        local t = button(main, '', 22, -28, PROFILE_TAB_W, function(self) Mailer.PageProfile(self.profileId) end)
        local fs = try(t, 'GetFontString'); if fs then try(fs, 'SetWidth', PROFILE_TAB_W - 12); try(fs, 'SetWordWrap', false) end
        t:SetScript('OnEnter', function(self)
            local p = Mailer.Profile(self.profileId)
            if not (p and GameTooltip) then return end
            GameTooltip:SetOwner(self, 'ANCHOR_RIGHT'); GameTooltip:SetText(Mailer.ProfileLabel(p))
            if p.id == Mailer.DefaultId() then GameTooltip:AddLine('Default when the mailbox opens.', 1, 1, 1, true) end
            GameTooltip:Show()
        end)
        t:SetScript('OnLeave', function() if GameTooltip then GameTooltip:Hide() end end)
        page.profTabs[i] = t
    end
    page.profAdd = button(main, '+', 22, -28, 30, function() Mailer.PageAddProfile() end)
    page.profAdd:SetScript('OnEnter', function(self)
        if not GameTooltip then return end
        GameTooltip:SetOwner(self, 'ANCHOR_RIGHT'); GameTooltip:SetText('Add a profile'); GameTooltip:Show()
    end)
    page.profAdd:SetScript('OnLeave', function() if GameTooltip then GameTooltip:Hide() end end)
    try(main, 'EnableMouseWheel', true)
    main:SetScript('OnMouseWheel', function(_, delta) page.profOffset = (page.profOffset or 0) - (delta or 0); Mailer.Refresh() end)
    -- The selected profile.
    local function edit(x, y, w)
        local e
        if U.edit then e = U.edit(main, x, y, w) else
            e = CreateFrame('EditBox', nil, main, 'InputBoxTemplate'); e:SetSize(w, 23); e:SetPoint('TOPLEFT', x, y)
            try(e, 'SetAutoFocus', false)
        end
        return e
    end
    local nl = label(main, 'Profile name', 22, -66, 220, 12); nl:SetTextColor(T.dim[1], T.dim[2], T.dim[3])
    page.profName = edit(22, -84, 220); try(page.profName, 'SetMaxLetters', 32)
    local cl = label(main, 'Character', 258, -66, 220, 12); cl:SetTextColor(T.dim[1], T.dim[2], T.dim[3])
    page.profChar = edit(258, -84, 220); try(page.profChar, 'SetMaxLetters', 48)
    page.banker = page.profChar                                    -- 0.8 name
    -- Each box saves to the profile it was opened for (bound when it gets focus), on Enter or when
    -- it loses focus; Escape puts the saved value back.
    local function bind(e, field)
        e:SetScript('OnEditFocusGained', function(self) self.boundId = page.profileId end)
        local function save(self)
            if self.cancel then return end
            Mailer.PageSave(field, self.boundId or page.profileId, self:GetText())
        end
        e:SetScript('OnEnterPressed', function(self) save(self); try(self, 'ClearFocus') end)
        e:SetScript('OnEditFocusLost', function(self) save(self); self.boundId = nil end)
        e:SetScript('OnEscapePressed', function(self)
            self.cancel = true; try(self, 'ClearFocus'); self.cancel, self.boundId = nil, nil
            page.error = nil
            Mailer.Refresh(true)
        end)
    end
    bind(page.profName, 'name'); bind(page.profChar, 'character')
    page.profHint = label(main, 'Name, or Name-Realm. Enter saves.', 22, -114, 460, 11)
    page.profHint:SetTextColor(T.dim[1], T.dim[2], T.dim[3])
    page.profDefault = button(main, 'Set as default', 22, -136, 150, function()
        Mailer.SetDefaultProfile(page.profileId)
    end)
    page.profDelete = button(main, 'Delete profile', 180, -136, 160, function()
        local id = page.profileId
        if page.deleteConfirm ~= id then page.deleteConfirm = id; Mailer.Refresh(); return end
        page.deleteConfirm = nil
        local ok, nextId = Mailer.DeleteProfile(id)
        if ok then page.profileId = nextId; page.error = nil
        else page.error = {id = id, text = nextId} end
        Mailer.Refresh(true)
    end)
    page.profDelete:SetScript('OnEnter', function(self)
        if not GameTooltip then return end
        GameTooltip:SetOwner(self, 'ANCHOR_RIGHT'); GameTooltip:SetText('Delete profile')
        GameTooltip:AddLine('Removes its settings for all characters. Items in your bags stay. Click twice.', 1, 1, 1, true)
        GameTooltip:Show()
    end)
    page.profDelete:SetScript('OnLeave', function() if GameTooltip then GameTooltip:Hide() end end)
    page.status = label(main, '', 22, -170, 470, 12)
    -- Right column: the send mode of the selected profile and its rule list (Ignored or Selected).
    page.rulesHead = label(main, 'Ignored items for this recipient', 516, -66, 440, 12); page.rulesHead:SetTextColor(g[1], g[2], g[3])
    page.rules = ruleControls(main, 'page', function() return page.profileId end)
    page.profIgnored = makeList(main, 512, -114, 448, ROW * 6)
    page.profIgnored.host = 'page'
    -- Kinds this profile never sends, over its send mode and lists (1.6.0).
    local function heldToggle(key, y, text, tip)
        local c
        if U.toggle then c = U.toggle(main, 22, y) else
            c = CreateFrame('CheckButton', nil, main, 'UICheckButtonTemplate'); c:SetPoint('TOPLEFT', 22, y + 4)
        end
        c:SetScript('OnClick', function(self) Mailer.SetHeld(page.profileId, key, self:GetChecked()); try(self, 'Paint') end)
        c:SetScript('OnEnter', function(self)
            if not GameTooltip then return end
            GameTooltip:SetOwner(self, 'ANCHOR_RIGHT'); GameTooltip:SetText(text)
            GameTooltip:AddLine(tip, 1, 1, 1, true)
            GameTooltip:AddLine('For this recipient, whatever the send mode; also items on Selected.', .58, .58, .6, true)
            GameTooltip:Show()
        end)
        c:SetScript('OnLeave', hideTip)
        label(main, text, 72, y - 2, 380, 13)
        return c
    end
    page.noFood = heldToggle('noFood', -208, 'No food/drink', 'Fill Mail never attaches food or drinks.')
    page.noBuffs = heldToggle('noBuffs', -238, 'No buff consumables',
        'Fill Mail never attaches elixirs, flasks, scrolls, buff potions, buff food, poisons, weapon stones and oils. Healing and mana potions still go.')
    local opt = label(main, 'OPTIONS', 22, -282, 400, 12); opt:SetTextColor(g[1], g[2], g[3])
    if U.toggle then
        page.refill = U.toggle(main, 22, -304)
        page.refill:SetScript('OnClick', function(self)
            try(self, 'Paint')
            moduleDB().refill = self:GetChecked() and true or false
        end)
    else
        page.refill = CreateFrame('CheckButton', nil, main, 'UICheckButtonTemplate'); page.refill:SetPoint('TOPLEFT', 22, -300)
        page.refill:SetScript('OnClick', function(self) moduleDB().refill = self:GetChecked() and true or false end)
    end
    label(main, 'Fill the next mail after you send one', 72, -306, 320, 13)
    local refillNote = label(main, 'When stacks are left, Fill Mail runs again after a send. You still press Send.', 400, -307, 560, 12)
    refillNote:SetTextColor(T.dim[1], T.dim[2], T.dim[3])
    page.gold = goldToggle(main, 22, -334)
    page.goldLabel = label(main, 'Gold only', 72, -336, 320, 13)
    local goldNote = label(main, GOLD_TIP .. ' COD is never paid.', 400, -337, 560, 12)
    goldNote:SetTextColor(T.dim[1], T.dim[2], T.dim[3])
    page.goldSwitch = {page.gold, page.goldLabel}
    -- The window at the mailbox: per character (1.4.0).
    local function toggle(y, onClick)
        local c
        if U.toggle then c = U.toggle(main, 22, y) else
            c = CreateFrame('CheckButton', nil, main, 'UICheckButtonTemplate'); c:SetPoint('TOPLEFT', 22, y - 4)
        end
        c:SetScript('OnClick', function(self) try(self, 'Paint'); onClick(self:GetChecked() and true or false) end)
        return c
    end
    page.lock = toggle(-364, function(on) Mailer.SetLocked(on) end)
    label(main, 'Lock window', 72, -366, 200, 13)
    page.resetPos = button(main, 'Reset position', 230, -362, 140, function() Mailer.ResetPosition() end)
    local lockNote = label(main, 'Per character. Keeps the Mailer window at the mailbox in place; unlocked, drag its title.', 400, -367, 560, 12)
    lockNote:SetTextColor(T.dim[1], T.dim[2], T.dim[3])
    page.expiry = toggle(-394, function(on) Mailer.SetExpiryOn(on) end)
    label(main, 'Mark expiring mail', 72, -396, 320, 13)
    local expNote = label(main, 'Less than 3 days left: marked in the inbox and listed under Inbox in the Mailer window.', 400, -397, 560, 12)
    expNote:SetTextColor(T.dim[1], T.dim[2], T.dim[3])
    page.help = label(main, table.concat({
        'At a mailbox, the NgcFarm tab of the mail window opens the Mailer window (per character, where you left it):',
        '  • Items: what in your bags can go to "To:". A click skips an item until the Mailer closes; green + / red - add it to Selected / Ignored.',
        '  • Fill Mail prepares the mail; it never sends. Send rules (tab above) prepare mail for your alts by item or category.',
        '  • Collect All takes items and gold from your mail, Collect from Alts only mail from My characters. While it runs, the button is Stop.',
        '  • Inbox: what can be collected, the last result and mail that expires soon. COD mail is never paid.'}, '\n'), 22, -428, 960, 12)
    page.help:SetTextColor(T.dim[1], T.dim[2], T.dim[3])

    -- Items: the bag list, also away from a mailbox (for the profile selected under Recipients).
    local items = CreateFrame('Frame', nil, page)
    items:SetPoint('TOPLEFT', 0, -84); items:SetSize(980, 520)
    page.itemsView = items
    page.itemsHint = label(items, '', 22, -8, 900, 12)
    page.itemsHint:SetTextColor(T.dim[1], T.dim[2], T.dim[3])
    page.itemsList = makeList(items, 16, -32, 620, ROW * 16)
    page.itemsList.host = 'page'
    page.itemsTotal = label(items, '', 22, -(40 + ROW * 16), 480, 13)
    page.itemsSort = textButton(items, 90, function() Mailer.ToggleSort() end)
    try(page.itemsTotal, 'SetWordWrap', false)
    page.itemsTotalHit = CreateFrame('Frame', nil, items)
    try(page.itemsTotalHit, 'EnableMouse', true)
    page.itemsTotalHit:SetPoint('TOPLEFT', 20, -(38 + ROW * 16)); page.itemsTotalHit:SetSize(480, 18)
    Mailer.DetailHover(page.itemsTotalHit, function(self) Mailer.TotalTooltip(self, page.itemsInfo, Mailer.DraftGold()) end)
    place(page.itemsSort, 'TOPLEFT', 538, -(40 + ROW * 16))
    items:Hide()

    -- Ignored (the profile selected under Recipients; the same data as the list there).
    local ign = CreateFrame('Frame', nil, page)
    ign:SetPoint('TOPLEFT', 0, -84); ign:SetSize(980, 520)
    page.ignoredView = ign
    page.ignoredHint = label(ign, '', 22, -8, 900, 12)
    page.ignoredHint:SetTextColor(T.dim[1], T.dim[2], T.dim[3])
    page.ignoredList = makeList(ign, 16, -32, 620, ROW * 16)
    page.ignoredList.host = 'page'
    ign:Hide()

    -- History: totals, one row per day; a click on a day lists its mails under it.
    local hist = CreateFrame('Frame', nil, page)
    hist:SetPoint('TOPLEFT', 0, -84); hist:SetSize(980, 520)
    page.historyView = hist
    page.historyTotals = label(hist, '', 22, -8, 940, 13)
    local cols = {{'DAY', 22}, {'MAILS', 170}, {'STACKS', 250}, {'VALUE', 340}}
    for _, c in ipairs(cols) do local l = label(hist, c[1], c[2], -40, 140, 11); l:SetTextColor(g[1], g[2], g[3]) end
    page.historyRows = {}
    for i = 1, HISTORY_ROWS do
        local y = -40 - i * 20
        local row = {day = label(hist, '', 22, y, 140, 12), mails = label(hist, '', 170, y, 70, 12),
            stacks = label(hist, '', 250, y, 80, 12), value = label(hist, '', 340, y, 400, 12)}
        local hit = CreateFrame('Button', nil, hist)
        hit:SetSize(720, 18); place(hit, 'TOPLEFT', 16, y + 3)
        try(hit, 'SetHighlightTexture', WHITE)
        local hh = try(hit, 'GetHighlightTexture'); if hh then try(hh, 'SetVertexColor', 1, 1, 1, .04) end
        hit:SetScript('OnClick', function(self)
            local entry = self.entry
            if not (entry and entry.kind == 'day') then return end
            page.historyOpen = page.historyOpen ~= entry.day.key and entry.day.key or nil
            page.historyConfirm = nil
            Mailer.Refresh()
        end)
        hit:SetScript('OnEnter', function(self)
            local entry = self.entry
            if not (entry and GameTooltip) then return end
            GameTooltip:SetOwner(self, 'ANCHOR_RIGHT')
            if entry.kind == 'day' then
                GameTooltip:SetText(entry.day.label)
                GameTooltip:AddLine(page.historyOpen == entry.day.key and 'Click to hide its mails.' or 'Click to show its mails.', 1, 1, 1, true)
            else
                local e = entry.mail
                GameTooltip:SetText(('%s  %s → %s'):format(fmtDate('%H:%M', e.t or 0), e.from and Mailer.KeyLabel(e.from) or '?', e.to or '?'))
                local ids = {}
                for id in pairs(type(e.items) == 'table' and e.items or {}) do ids[#ids + 1] = id end
                table.sort(ids)
                for n, id in ipairs(ids) do
                    if n > 12 then GameTooltip:AddLine(('… %d more'):format(#ids - 12), .58, .58, .6); break end
                    GameTooltip:AddLine(('%s x%d'):format(nameOf(id), e.items[id]), 1, 1, 1)
                end
                if (e.gold or 0) > 0 then GameTooltip:AddLine('Gold: ' .. money(e.gold), 1, 1, 1) end
                if (e.missing or 0) > 0 then GameTooltip:AddLine(plural(e.missing, 'item') .. ' without a price', .58, .58, .6) end
            end
            GameTooltip:Show()
        end)
        hit:SetScript('OnLeave', function() if GameTooltip then GameTooltip:Hide() end end)
        row.hit = hit
        -- Delete a day or a mail: the red x asks once more ("Click again to delete"), the second click deletes.
        local del = CreateFrame('Button', nil, hist)
        del:SetSize(150, 18); place(del, 'TOPLEFT', 760, y + 3)
        del.text = label(del, '', 0, -3, 150, 12); try(del.text, 'SetJustifyH', 'RIGHT')
        try(del, 'SetHighlightTexture', WHITE)
        local hl = try(del, 'GetHighlightTexture'); if hl then try(hl, 'SetVertexColor', 1, .2, .2, .12) end
        del:SetScript('OnClick', function(self)
            local entry = self.entry
            if not entry then return end
            if page.historyConfirm == self.confirmKey then
                page.historyConfirm = nil
                if entry.kind == 'day' then Mailer.DeleteHistoryDay(entry.day.key) else Mailer.DeleteHistoryEntry(entry.mail) end
            else
                page.historyConfirm = self.confirmKey
            end
            Mailer.Refresh()
        end)
        del:SetScript('OnEnter', function(self)
            local entry = self.entry
            if not (GameTooltip and entry) then return end
            GameTooltip:SetOwner(self, 'ANCHOR_RIGHT')
            if entry.kind == 'day' then
                GameTooltip:SetText('Delete this day')
                GameTooltip:AddLine(('Removes the %s from %s from the history. Click twice.'):format(plural(entry.day.mails, 'mail'), entry.day.label), 1, 1, 1, true)
            else
                GameTooltip:SetText('Delete this mail')
                GameTooltip:AddLine('Removes this mail from the history. Click twice.', 1, 1, 1, true)
            end
            GameTooltip:Show()
        end)
        del:SetScript('OnLeave', function() if GameTooltip then GameTooltip:Hide() end end)
        row.del = del
        page.historyRows[i] = row
    end
    page.historyClear = button(hist, 'Clear history', 780, -32, 130, function()
        if page.historyConfirm == 'all' then
            page.historyConfirm = nil
            Mailer.ClearHistory()
        else
            page.historyConfirm = 'all'
        end
        Mailer.Refresh()
    end)
    page.historyOffset = 0
    try(hist, 'EnableMouseWheel', true)
    hist:SetScript('OnMouseWheel', function(_, delta)
        page.historyOffset = math.max(0, (page.historyOffset or 0) - (delta or 0) * 3)
        Mailer.Refresh()
    end)
    page.historyEmpty = label(hist, '', 22, -62, 900, 12); page.historyEmpty:SetTextColor(T.dim[1], T.dim[2], T.dim[3])
    page.historyNote = label(hist, HISTORY_NOTE,
        22, -40 - (HISTORY_ROWS + 1) * 20 - 6, 900, 11)
    page.historyNote:SetTextColor(T.dim[1], T.dim[2], T.dim[3])
    hist:Hide()

    if Mailer.BuildCharactersView then Mailer.BuildCharactersView(page) end
    if Mailer.BuildRulesView then Mailer.BuildRulesView(page) end
    page.view = 'main'
    page.profOffset = 0
    Mailer.page = page
    -- Bag changes are not followed while the page is hidden: catch up when it shows
    -- again (also when NgcFarm's main window reopens on this page).
    if type(page.HookScript) == 'function' then
        pcall(page.HookScript, page, 'OnShow', function() Mailer.Refresh() end)
        -- The page (or NgcFarm's window) closing ends the temporary skips when the mailbox window is closed too.
        pcall(page.HookScript, page, 'OnHide', function() Mailer.WindowClosed() end)
    end
    Mailer.Refresh()
end

function Mailer.PageView(view)
    local page = Mailer.page
    if not page then return end
    page.error = nil
    page.view = PAGE_VIEWS[view] and view or 'main'
    page.ignoredList.offset, page.itemsList.offset, page.historyOffset, page.historyConfirm = 0, 0, 0, nil
    Mailer.Refresh()
end

-- Rows: every day, and under the open day its mails (newest first).
local function historyRows(page, days)
    local rows = {}
    for _, d in ipairs(days) do
        rows[#rows + 1] = {kind = 'day', day = d}
        if page.historyOpen == d.key then
            for _, e in ipairs(d.entries) do rows[#rows + 1] = {kind = 'mail', day = d, mail = e} end
        end
    end
    return rows
end

local function paintHistory(page)
    local days, totals = Mailer.HistorySummary()
    page.historyTotals:SetText(('Today: %s (%s)     Last 7 days: %s (%s)     All: %s (%s)'):format(
        money(totals.today.value), plural(totals.today.mails, 'mail'), money(totals.week.value), plural(totals.week.mails, 'mail'),
        money(totals.all.value), plural(totals.all.mails, 'mail')))
    local open = false
    for _, d in ipairs(days) do if d.key == page.historyOpen then open = true end end
    if not open then page.historyOpen = nil end
    local rows = historyRows(page, days)
    page.historyOffset = math.max(0, math.min(page.historyOffset or 0, #rows - #page.historyRows))
    for i, row in ipairs(page.historyRows) do
        local entry = rows[page.historyOffset + i]
        row.hit.entry, row.del.entry = entry, entry
        if not entry then
            row.day:SetText(''); row.mails:SetText(''); row.stacks:SetText(''); row.value:SetText('')
            row.hit:Hide(); row.del:Hide()
        elseif entry.kind == 'day' then
            local d = entry.day
            try(row.day, 'SetWidth', 140)
            row.day:SetText(('|cff%s%s|r %s'):format(GOLD_HEX, page.historyOpen == d.key and '–' or '+', d.label))
            row.mails:SetText(tostring(d.mails)); row.stacks:SetText(tostring(d.stacks))
            row.value:SetText(money(d.value + d.gold) .. (d.gold > 0 and (' |cff%s(%s gold)|r'):format(DIM_HEX, money(d.gold)) or ''))
            row.del.confirmKey = 'day:' .. d.key
        else
            local e = entry.mail
            local from = type(e.from) == 'string' and Mailer.KeyLabel(e.from) or '?'
            try(row.day, 'SetWidth', 225)
            row.day:SetText(('      %s  |cff%s%s|r'):format(fmtDate('%H:%M', e.t or 0), DIM_HEX, from))
            row.mails:SetText(''); row.stacks:SetText(tostring(e.stacks or 0))
            row.value:SetText(money((e.value or 0) + (e.gold or 0)) .. ((e.gold or 0) > 0 and (' |cff%s(%s gold)|r'):format(DIM_HEX, money(e.gold)) or ''))
            row.del.confirmKey = 'mail:' .. tostring(e)
        end
        if entry then
            row.del.text:SetText(page.historyConfirm == row.del.confirmKey and '|cffff3b3bClick again to delete|r' or '|cffff3b3bx|r')
            row.hit:Show(); row.del:Show()
        end
    end
    page.historyEmpty:SetText(#days == 0 and 'Nothing sent yet.' or '')
    page.historyClear:SetText(page.historyConfirm == 'all' and 'Click again to clear' or 'Clear history')
    setEnabled(page.historyClear, #days > 0)
    if #rows > #page.historyRows then
        page.historyNote:SetText(('Rows %d-%d of %d (mouse wheel to scroll). '):format(page.historyOffset + 1,
            math.min(#rows, page.historyOffset + #page.historyRows), #rows) .. HISTORY_NOTE)
    else
        page.historyNote:SetText(HISTORY_NOTE)
    end
end

-- The profile the page shows (Recipients, Items, Ignored): picked there, apart from the one picked
-- at the mailbox. At first the one in use at the open mailbox, else the default.
local function pageProfile(page)
    local p = Mailer.Profile(page.profileId)
    if not p then
        p = Mailer.mailboxOpen and Mailer.ActiveProfile() or Mailer.DefaultProfile()
        page.profileId = p.id
    end
    return p
end
function Mailer.PageProfile(id)
    local page = Mailer.page
    if not (page and Mailer.Profile(id)) then return end
    try(page.profName, 'ClearFocus'); try(page.profChar, 'ClearFocus')     -- a box being edited saves first
    page.profileId, page.deleteConfirm, page.error = id, nil, nil
    page.ignoredList.offset, page.itemsList.offset, page.profIgnored.offset = 0, 0, 0
    Mailer.Refresh(true)
end
function Mailer.PageAddProfile()
    local page = Mailer.page
    local p, err = Mailer.AddProfile()
    if not page then return p end
    if not p then page.error = {text = err}; Mailer.Refresh(); return nil end
    Mailer.PageProfile(p.id)
    try(page.profName, 'SetFocus'); try(page.profName, 'HighlightText')
    return p
end
function Mailer.PageSave(field, id, text)
    local page = Mailer.page
    local p = Mailer.Profile(id)
    if not p then return end
    local now = field == 'name' and p.name or Mailer.CharacterText(p)
    if trim(text) == now then
        if page and page.error and page.error.field == field and page.error.id == id then page.error = nil; Mailer.Refresh(true) end
        return
    end
    local ok, err
    if field == 'name' then ok, err = Mailer.RenameProfile(id, text) else ok, err = Mailer.SetProfileCharacter(id, text) end
    if page then
        page.error = not ok and err and {id = id, field = field, text = err} or nil
        Mailer.Refresh(ok)
    end
end
-- A message for the place it came from: the mailbox frame's status line or the page's.
function Mailer.Notice(msg, host)
    if host == 'page' and Mailer.page then Mailer.page.error = {text = msg}; Mailer.Refresh()
    else say(msg) end
end

local function paintProfileTabs(page, list, sel)
    local n = #list
    local over = n > PROFILE_TABS
    local at
    for i, p in ipairs(list) do if p.id == sel.id then at = i end end
    local off = math.max(0, math.min(page.profOffset or 0, n - PROFILE_TABS))
    if page.profileSeen ~= sel.id then                       -- a newly selected profile is scrolled into view
        page.profileSeen = sel.id
        if at and at <= off then off = at - 1 elseif at and at > off + PROFILE_TABS then off = at - PROFILE_TABS end
    end
    page.profOffset = off
    local x = 22
    if over then place(page.profPrev, 'TOPLEFT', x, -28); page.profPrev:Show(); x = x + 30
        setEnabled(page.profPrev, off > 0)
    else page.profPrev:Hide() end
    for i, t in ipairs(page.profTabs) do
        local p = list[off + i]
        if p then
            place(t, 'TOPLEFT', x, -28); x = x + PROFILE_TAB_W + 4
            t.profileId = p.id
            t:SetText((p.id == Mailer.DefaultId() and '* ' or '') .. p.name)
            paintTab(t, p.id == sel.id)
            t:Show()
        else
            t.profileId = nil; t:Hide()
        end
    end
    if over then place(page.profNext, 'TOPLEFT', x, -28); page.profNext:Show(); x = x + 30
        setEnabled(page.profNext, off + PROFILE_TABS < n)
    else page.profNext:Hide() end
    place(page.profAdd, 'TOPLEFT', x, -28)
    setEnabled(page.profAdd, n < MAX_PROFILES)
end

function Mailer.Refresh(force)
    local page = Mailer.page
    if not page then return end
    local p = pageProfile(page)
    local list = Mailer.Profiles()
    paintProfileTabs(page, list, p)
    local err = page.error
    if err and err.id and err.id ~= p.id then err, page.error = nil, nil end
    local function fillBox(box, field, value)
        if try(box, 'HasFocus') then return end
        if err and err.field == field and not force then return end      -- keep what was typed, with the reason
        box:SetText(value)
    end
    fillBox(page.profName, 'name', p.name)
    fillBox(page.profChar, 'character', Mailer.CharacterText(p))
    local isDefault = p.id == Mailer.DefaultId()
    page.profDefault:SetText(isDefault and 'Default' or 'Set as default')
    setEnabled(page.profDefault, not isDefault)
    page.profDelete:SetText(page.deleteConfirm == p.id and 'Click again to delete' or 'Delete profile')
    setEnabled(page.profDelete, #list > 1 and not busyWith(p.id))
    local hint = realm() == '' and 'First name and surname. Enter saves.' or 'Name, or Name-Realm. Enter saves.'
    if Mailer.IsMe(p) then hint = '|cffffd100This character|r: it cannot mail itself. ' .. hint end
    page.profHint:SetText(hint)
    local line = 'Mailbox: ' .. (Mailer.mailboxOpen and ('|cff%sopen|r'):format(GREEN_HEX) or ('|cff%sclosed|r'):format(DIM_HEX))
    if Mailer.mailboxOpen then line = line .. ('     To: |cff%s%s|r'):format(GOLD_HEX, Mailer.ProfileLabel(Mailer.ActiveProfile())) end
    if busyWith(p.id) then line = line .. '     |cffff5555' .. BUSY .. '|r' end
    local errText = (err and err.text) or Mailer.bankerError
    if errText then line = line .. '     |cffff5555' .. errText .. '|r' end
    page.status:SetText(line)
    page.noFood:SetChecked(p.noFood == true); try(page.noFood, 'Paint')
    page.noBuffs:SetChecked(p.noBuffs == true); try(page.noBuffs, 'Paint')
    page.refill:SetChecked(Mailer.RefillOn())
    paintGold(page.goldSwitch)
    local ignored = Mailer.IgnoredList(p.id)
    local view = page.view
    paintTab(page.tabMain, view == 'main'); paintTab(page.tabItems, view == 'items')
    paintTab(page.tabIgnored, view == 'ignored'); paintTab(page.tabHistory, view == 'history')
    paintTab(page.tabChars, view == 'characters'); paintTab(page.tabRules, view == 'rules')
    paintTab(page.tabFinance, false); showFinances(page.tabFinance)
    page.lock:SetChecked(Mailer.Locked()); try(page.lock, 'Paint')
    page.expiry:SetChecked(Mailer.ExpiryOn()); try(page.expiry, 'Paint')
    local frames = {main = page.main, items = page.itemsView, ignored = page.ignoredView, history = page.historyView,
        characters = page.charsView, rules = page.rulesView}
    for key, frame in pairs(frames) do if key == view then frame:Show() else frame:Hide() end end
    page.profIgnored.profileId, page.itemsList.profileId, page.ignoredList.profileId = p.id, p.id, p.id
    local rules, mode = Mailer.RuleList(p.id)
    page.tabIgnored:SetText(('%s (%d)'):format(mode == 'selected' and 'Selected' or 'Ignored', #rules))
    if view == 'main' then
        page.rulesHead:SetText(mode == 'selected' and 'Selected items for this recipient' or 'Ignored items for this recipient')
        local top = page.rules:Place(516, -84, 440, mode == 'selected') + 4
        if page.rulesTop ~= top then                      -- the list sits under the rows above; resized only on change
            place(page.profIgnored, 'TOPLEFT', 512, -84 - top)
            page.profIgnored:Resize(448, 176 - top)
            page.rulesTop = top
        end
        page.rules:Paint(p)
        if mode == 'selected' then page.profIgnored:SetData(rules, 'selected', SELECT_HINT)
        else page.profIgnored:SetData(rules, 'ignored', 'No ignored items for this recipient.') end
    end
    if try(page, 'IsVisible') == false then return end         -- NgcFarm window closed: skip the bag scan
    local label_ = Mailer.ProfileLabel(p)
    if view == 'items' then
        local items, _, info = Mailer.Scan(p.id)
        local skipped = info.skipped > 0 and (' %d skipped until the Mailer is closed.'):format(info.skipped) or ''
        if info.held > 0 then skipped = skipped .. (' %d kept (food / buffs).'):format(info.held) end
        page.itemsHint:SetText(('What Fill Mail would send to %s (%s). Click an item to skip it for now.%s'):format(label_,
            mode == 'selected' and 'Selected items only' or 'All except Ignored', skipped))
        page.itemsList:SetData(items, 'items', info.noneSelected and SELECT_HINT or 'No mailable items in your bags.')
        page.itemsInfo = info
        page.itemsTotal:SetText(totalText(info, Mailer.DraftGold()))
        paintSort(page.itemsSort)
    elseif view == 'ignored' then
        if mode == 'selected' then
            page.ignoredHint:SetText(SELECTED_TIP .. ' ' .. label_ .. '. Add items under Mailer or at the mailbox.')
            page.ignoredList:SetData(rules, 'selected', SELECT_HINT)
        else
            page.ignoredHint:SetText(IGNORED_TIP .. ' ' .. label_)
            page.ignoredList:SetData(ignored, 'ignored', 'No ignored items.')
        end
    elseif view == 'history' then
        paintHistory(page)
    elseif view == 'characters' and Mailer.PaintCharactersView then
        Mailer.PaintCharactersView(page)
    elseif view == 'rules' and Mailer.PaintRulesView then
        Mailer.PaintRulesView(page)
    end
end

function Mailer.RefreshAll()
    Mailer.Refresh()
    Mailer.RefreshFrame()
end

---------------------------------------------------------------------------------------------
-- The NgcFarm tab pinned to the right edge of the mailbox (like the spellbook side tabs).
-- Left-click: the Mailer frame; right-click: the module page. Created once.
---------------------------------------------------------------------------------------------
function Mailer.MailboxTab()
    if Mailer.tab or not _G.MailFrame then return Mailer.tab end
    local b = CreateFrame('CheckButton', 'NgcFarmMailerTab', _G.MailFrame)
    b:SetSize(32, 32)
    b:SetPoint('TOPLEFT', _G.MailFrame, 'TOPRIGHT', 0, -48)
    local bg = b:CreateTexture(nil, 'BACKGROUND')
    try(bg, 'SetTexture', 'Interface\\SpellBook\\SpellBook-SkillLineTab')
    bg:SetSize(64, 64); bg:SetPoint('TOPLEFT', -3, 11)
    b.bg = bg
    try(b, 'SetNormalTexture', ICON)
    try(b, 'SetHighlightTexture', 'Interface\\Buttons\\ButtonHilight-Square', 'ADD')
    -- SetCheckedTexture has no blend-mode argument: without ADD the glow's black centre hides the icon.
    try(b, 'SetCheckedTexture', 'Interface\\Buttons\\CheckButtonHilight')
    local checked = try(b, 'GetCheckedTexture')
    if checked then try(checked, 'SetBlendMode', 'ADD'); try(checked, 'SetDrawLayer', 'OVERLAY') end
    local normal = try(b, 'GetNormalTexture')
    if normal then try(normal, 'SetDrawLayer', 'ARTWORK') end
    try(b, 'RegisterForClicks', 'LeftButtonUp', 'RightButtonUp')
    b:SetScript('OnClick', function(self, mouse)
        if mouse == 'RightButton' then
            try(self, 'SetChecked', Mailer.frame and Mailer.frame:IsShown() or false)
            if API then API.Open('mailer') end
            return
        end
        Mailer.ToggleFrame()
    end)
    b:SetScript('OnEnter', function(self)
        GameTooltip:SetOwner(self, 'ANCHOR_RIGHT'); GameTooltip:SetText('NgcFarm Mailer')
        GameTooltip:AddLine('Click: items to mail to your recipients.', 1, 1, 1, true)
        GameTooltip:AddLine('Right-click: Mailer settings in NgcFarm.', 1, 1, 1, true)
        GameTooltip:Show()
    end)
    b:SetScript('OnLeave', function() GameTooltip:Hide() end)
    Mailer.tab = b
    return b
end

if API and API.RegisterModule then
    API.RegisterModule({id = 'mailer', name = 'Mailer', icon = ICON,
        description = 'Prepare mail with your farmed items for your banker and other characters.',
        Build = Mailer.Build, OnShow = function() Mailer.Refresh() end,
        -- NgcFarm 3.4: the icon in the session window. Only opens: at a mailbox the Mailer window
        -- beside it, elsewhere the Mailer page (recipients, items, history); never fills or sends.
        shortcut = {label = 'Mailer', action = 'Open mailer',
            Open = function()
                if Mailer.mailboxOpen and _G.MailFrame then Mailer.ShowFrame(); return true end
                return API.Open('mailer')
            end,
            Hint = function()
                if Mailer.mailboxOpen then return 'Opens the Mailer window beside the mailbox.' end
                return 'Mailbox closed: opens recipients and settings.'
            end}})
end

-- Every send, whatever started it: the history keeps those addressed to the banker.
if type(hooksecurefunc) == 'function' then
    pcall(hooksecurefunc, 'SendMail', function(to) Mailer.SnapshotSend(to) end)
end

-- After a Mailer mail with stacks left is sent, prepare the next one (option, on by default).
local function refill()
    -- Only for the profile the last Fill Mail was for: a recipient picked since then is not mailed silently.
    if Mailer.refillPending and Mailer.refillPackage and Mailer.RefillOn() and Mailer.mailboxOpen then
        Mailer.refillPending = false
        local pkg = Mailer.refillPackage
        local function again()
            if not Mailer.mailboxOpen or fill or collecting() then return end
            local _, msg = Mailer.FillPackage(pkg)
            if msg then say(msg) else Mailer.RefreshAll() end
        end
        if not after(.5, again) then again() end
        return
    end
    if not (Mailer.refillPending and Mailer.RefillOn() and Mailer.mailboxOpen and not Mailer.refillPackage
        and Mailer.refillProfile == Mailer.ActiveProfile().id) then
        Mailer.refillPending = false; return
    end
    Mailer.refillPending = false
    local profile = Mailer.refillProfile
    local function go()
        if not Mailer.mailboxOpen or fill or collecting() or Mailer.ActiveProfile().id ~= profile then return end
        local _, msg = Mailer.Fill()
        if msg then say(msg) else Mailer.RefreshFrame() end
    end
    if not after(.5, go) then go() end                          -- bags and the send form settle first
end

-- Bag and item-data events come in bursts: refresh once, a moment later.
local pending
-- Only while the Mailer window or the module page is on screen: bags change with every
-- loot while farming, and a hidden page is refreshed when it is shown (OnShow).
local function visible(f)
    if not (f and type(f.IsShown) == 'function' and f:IsShown()) then return false end
    -- IsVisible: shown and every parent shown (the page sits in NgcFarm's main window).
    if type(f.IsVisible) == 'function' then return f:IsVisible() ~= false end
    return true
end
local function soon()
    if not visible(Mailer.frame) and not visible(Mailer.page) then return end
    if pending then return end
    pending = true
    if not after(.15, function() pending = nil; Mailer.RefreshAll() end) then pending = nil; Mailer.RefreshAll() end
end

local events = CreateFrame('Frame')
for _, e in ipairs({'MAIL_SHOW', 'MAIL_CLOSED', 'BAG_UPDATE', 'BAG_UPDATE_DELAYED', 'ITEM_LOCK_CHANGED',
    'MAIL_SEND_INFO_UPDATE', 'MAIL_SEND_SUCCESS', 'MAIL_FAILED', 'MAIL_INBOX_UPDATE', 'MAIL_SUCCESS', 'PLAYER_MONEY',
    'GET_ITEM_INFO_RECEIVED', 'ITEM_DATA_LOAD_RESULT', 'UI_ERROR_MESSAGE', 'PLAYER_LOGIN', 'PLAYER_ENTERING_WORLD',
    'DISPLAY_SIZE_CHANGED', 'UI_SCALE_CHANGED'}) do
    pcall(events.RegisterEvent, events, e)       -- an event this client does not have is skipped
end
events:SetScript('OnEvent', function(_, event, ...)
    if event == 'MAIL_SHOW' then
        Mailer.mailboxOpen = true
        Mailer.inboxReady = false                 -- until the inbox has been read (MAIL_INBOX_UPDATE)
        local tab = Mailer.MailboxTab()
        if tab then tab:Show() end
        if Mailer.InstallMailHooks then Mailer.InstallMailHooks() end
        Mailer.activeId = Mailer.DefaultId()      -- every opened mailbox starts with the default profile
        Mailer.message = nil
        if Mailer.WinState().open then Mailer.ShowFrame('restore') end   -- this character's choice
        Mailer.Refresh()
    elseif event == 'MAIL_CLOSED' then
        Mailer.mailboxOpen = false
        Mailer.inboxReady = false
        Mailer.refillPending = false
        sending = nil
        Mailer.CloseMenu()
        if fill then Mailer.FinishFill('closed') end
        if collecting() then Mailer.FinishCollect('closed') end
        Mailer.WindowClosed()                     -- the mailbox window went with the mailbox
        Mailer.Refresh()
    elseif event == 'PLAYER_LOGIN' or event == 'PLAYER_ENTERING_WORLD' then
        if Mailer.RegisterMe then pcall(Mailer.RegisterMe) end      -- My characters: this one is yours
    elseif event == 'DISPLAY_SIZE_CHANGED' or event == 'UI_SCALE_CHANGED' then
        if Mailer.frame and Mailer.frame:IsShown() then Mailer.Layout() end     -- kept on the screen
    else
        if event == 'MAIL_INBOX_UPDATE' and Mailer.mailboxOpen then Mailer.inboxReady = true end
        if collecting() and Mailer.CollectEvent then Mailer.CollectEvent(event, ...) end
        if event == 'UI_ERROR_MESSAGE' then return end
        if event == 'MAIL_SEND_SUCCESS' then
            Mailer.message = nil
            Mailer.RecordSent()
            refill()
        elseif event == 'MAIL_FAILED' then
            sending = nil
        end
        soon()
    end
end)
Mailer._events = events

-- /ngcmailer: who Mailer thinks is logged in (the key of the history).
local function chat(msg) if DEFAULT_CHAT_FRAME then DEFAULT_CHAT_FRAME:AddMessage(msg) elseif print then print(msg) end end
function Mailer.Diag()
    local id = Mailer.Identity()
    local function both(fn) if not fn then return 'n/a' end; local a, b = fn('player'); return tostring(a) .. ', ' .. tostring(b) end
    chat(('|cff%sNgcFarm Mailer %s|r: %s, key %s (before 0.9.0: %s)'):format(GOLD_HEX, Mailer.VERSION, id and id.full or '?',
        id and id.key or '?', id and id.legacyKey or '?'))
    chat(('  UnitName: %s; UnitFullName: %s; realm: "%s"; %d recipient profiles (account-wide)'):format(both(UnitName),
        both(UnitFullName), realm(), #Mailer.Profiles()))
    local me = Mailer.Me and Mailer.Me()
    chat(('  My characters: %s as "%s"; %d other character(s) for Collect from Alts. /ngcmailer senders: the senders in your mailbox.'):format(
        me and 'this character' or 'not yet (full name unknown)', me and me.id or '?', Mailer.AltCount and Mailer.AltCount() or 0))
end
-- /ngcmailer senders: each sender as the game writes it, and whether Collect from Alts takes it.
function Mailer.DiagSenders()
    if not (Mailer.mailboxOpen and GetInboxNumItems) then chat('Mailer: open a mailbox first.'); return end
    local n = GetInboxNumItems() or 0
    chat(('Mailer: %d mail(s) in the mailbox.'):format(n))
    for i = 1, math.min(n, 50) do
        local _, _, sender, subject = GetInboxHeaderInfo(i)
        local alt = Mailer.SenderAlt and Mailer.SenderAlt(sender)
        chat(('  %d. "%s" — %s: %s'):format(i, tostring(sender), tostring(subject),
            alt and '|cff8bd5abmy character|r' or (sender and 'not on My characters' or 'not loaded yet')))
    end
end
-- Helpers for the other files of the addon (Characters, Collect, Rules, Panels).
Mailer._H = {try = try, ui = ui, theme = theme, gold = gold, trim = trim, plural = plural, shortMoney = shortMoney,
    skin = skin, label = label, button = button, setEnabled = setEnabled, place = place, after = after, money = money,
    say = say, chat = chat, hideTip = hideTip, paintTab = paintTab, textButton = textButton, makeList = makeList,
    freeBagSlots = freeBagSlots, slotInfo = slotInfo, numSlots = numSlots, mailable = mailable, itemIcon = itemIcon,
    nameOf = nameOf, requestItem = requestItem, infoInstant = infoInstant, infoFull = infoFull, className = className,
    goldToggle = goldToggle, WHITE = WHITE, ICON = ICON, ROW = ROW, GOLD_HEX = GOLD_HEX, GREEN_HEX = GREEN_HEX,
    DIM_HEX = DIM_HEX, MEDIA_NGC = MEDIA_NGC}

if SlashCmdList then
    SLASH_NGCMAILER1 = '/ngcmailer'
    SlashCmdList.NGCMAILER = function(msg)
        if trim(msg):lower() == 'senders' then Mailer.DiagSenders() else Mailer.Diag() end
    end
end
