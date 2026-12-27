-- tools/test_profiles.lua: recipient profiles, account-wide settings, migration, identity
-- (mocked WoW API like test_mailer.lua; run from the repository root)
local noop = function() end
local F = {}
local FM = {__index = function(_, k) return F[k] or (type(k) == 'string' and k:match('^%u') and noop) or nil end}
function F:SetScript(k, v) self.scripts[k] = v end
function F:RegisterEvent(e) self.events[e] = true end
function F:SetSize(w, h) self.w, self.h = w, h end
function F:SetWidth(w) self.w = w end
function F:GetWidth() return self.w end
function F:GetHeight() return self.h end
function F:SetPoint(...) self.point = {...} end
function F:Show() self.shown = true end
function F:Hide() self.shown = false end
function F:IsShown() return self.shown end
function F:SetText(t) self.text = t end
function F:GetText() return self.text end
function F:SetTexture(t) self.texture = t end
function F:SetNormalTexture(t) self.normal = t end
function F:SetCheckedTexture(t) self.checkedTex = CreateFrame('Texture', nil, self); self.checkedTex.texture = t end
function F:GetCheckedTexture() return self.checkedTex end
function F:SetBlendMode(m) self.blend = m end
function F:SetChecked(v) self.checked = v end
function F:GetChecked() return self.checked end
function F:SetEnabled(v) self.enabledFlag = v end
function F:CreateTexture() return CreateFrame('Texture', nil, self) end
function F:CreateFontString() return CreateFrame('FontString', nil, self) end
function F:AddLine(t) self.lines = self.lines or {}; self.lines[#self.lines + 1] = t end
function F:GetEffectiveScale() return 1 end
function F:GetLeft() return self.left end
function F:GetRight() return self.right end
function CreateFrame(kind, name, parent)
    local f = setmetatable({kind = kind, parent = parent, scripts = {}, events = {}, shown = true}, FM)
    if name then _G[name] = f end
    return f
end
GameTooltip = CreateFrame('GameTooltip')
UIParent = CreateFrame('Frame', 'UIParent'); UIParent.right = 1920
NUM_BAG_SLOTS = 4
ATTACHMENTS_MAX_SEND = 12
-- Identity: WoW Forever has no realms (GetNormalizedRealmName ''), names are "First Surname".
SlashCmdList = {}
local realmName, player, surname, faction = '', 'Nix', 'Farmer', 'Horde'
function GetRealmName() return realmName end
function GetNormalizedRealmName() return (realmName:gsub('%s+', '')) end
function UnitName() return player end
function UnitFullName() return player, surname end
function UnitFactionGroup() return faction end
local function login(name, sur, r) player, surname, realmName = name, sur, r or realmName end

-- Bags: bag 4 is a profession bag (herbs); bag 5 is the reagent bag when the client has one.
local bags
local function resetBags()
    bags = {
        [0] = {{id = 2589, n = 20}, {id = 6948, n = 1, bound = true}, {id = 2589, n = 7}, {id = 4306, n = 20}},
        [1] = {{id = 2318, n = 15}, {id = 5000, n = 1}},
        [2] = {}, [3] = {},
        [4] = {{id = 765, n = 18}, {id = 2447, n = 5, locked = true}},
        [5] = {{id = 3371, n = 10}},
        [-1] = {{id = 9999, n = 1}},                         -- the bank: never read
    }
end
resetBags()
local names = {[2589] = 'Linen Cloth', [6948] = 'Hearthstone', [4306] = 'Silk Cloth', [2318] = 'Light Leather',
    [5000] = 'Quest Thing', [5001] = 'Uncached Thing', [765] = 'Silverleaf', [2447] = 'Peacebloom', [3371] = 'Empty Vial',
    [9999] = 'Bank Thing'}
local bindTypes = {[5000] = 4, [6948] = 1}
local cached = {}
for id in pairs(names) do cached[id] = id ~= 5001 end
local requested = {}
function GetItemInfo(id)
    if not cached[id] then return nil end
    return names[id], nil, 1, 1, 1, 'Trade Goods', 'Cloth', 20, '', 100 + id, 1, 7, 0, bindTypes[id] or 0
end
C_Item = {RequestLoadItemDataByID = function(id) requested[id] = true end}
C_Container = {
    GetContainerNumSlots = function(bag) return bags[bag] and #bags[bag] or 0 end,
    GetContainerItemInfo = function(bag, slot)
        local s = bags[bag] and bags[bag][slot]
        if not s then return nil end
        return {itemID = s.id, stackCount = s.n, hyperlink = '|cffffffff|Hitem:' .. s.id .. '|h[' .. names[s.id] .. ']|h|r',
            iconFileID = 100 + s.id, quality = 1, isBound = s.bound or false, isLocked = s.locked or false}
    end,
    PickupContainerItem = function(bag, slot) Cursor = {bag = bag, slot = slot} end,
    GetContainerNumFreeSlots = function(bag) return bag == 0 and freeSlots or 0, 0 end,
}
local attached = {}
local refuse = {}                                            -- item ids the mail refuses
lost = false
function GetSendMailItem(i) local a = attached[i]; if not a then return nil end; return names[a.id], a.id, 100 + a.id, bags[a.bag][a.slot].n, 1, true end
function ClickSendMailItemButton(i)
    assert(Cursor, 'an item on the cursor')
    local s = bags[Cursor.bag][Cursor.slot]
    if refuse[s.id] then return end                         -- stays on the cursor
    if lost then Cursor = nil; return end                   -- taken, never confirmed
    assert(not attached[i], 'slot ' .. i .. ' is free')
    Cursor.id = s.id; attached[i] = Cursor; s.locked = true; Cursor = nil
end
function CursorHasItem() return Cursor ~= nil end
function ClearCursor() Cursor = nil end
local tabClicked
function MailFrameTab_OnClick(_, id) tabClicked = id; SendMailFrame.shown = true end
SendMailFrame = CreateFrame('Frame', 'SendMailFrame'); SendMailFrame.shown = false
SendMailNameEditBox = CreateFrame('EditBox', 'SendMailNameEditBox')
SendMailSubjectEditBox = CreateFrame('EditBox', 'SendMailSubjectEditBox'); SendMailSubjectEditBox.text = ''
local now = os.time({year = 2026, month = 11, day = 25, hour = 12})
function time() return now end
function date(fmt, t) return os.date(fmt, t or now) end
local hooks = {}
local originals = {}                                         -- like the game: the hook runs after the original
function hooksecurefunc(name, fn)
    hooks[name] = fn
    local orig = _G[name]
    if type(orig) ~= 'function' then return end
    originals[name] = originals[name] or orig
    _G[name] = function(...) local r = {orig(...)}; fn(...); return (table.unpack or unpack)(r) end
end
local function unhook() for name, f in pairs(originals) do _G[name] = f end end
-- Inbox: {sender, subject, money, cod, items = {[attachment] = itemID}}
local inbox = {}
freeSlots = 20
function GetInboxNumItems() return #inbox end
function GetInboxHeaderInfo(i)
    local m = inbox[i]; local n = 0
    if not m then return nil end
    for _ in pairs(m.items) do n = n + 1 end
    return nil, nil, m.sender, m.subject, m.money or 0, m.cod or 0, 30, n, false, m.returned or false, false,
        m.canReply ~= false, m.gm or false
end

function GetInboxItem(i, a) local id = inbox[i] and inbox[i].items[a]; return id and names[id] or nil end
local takeWorks = true
local function dropEmpty(i) local m = inbox[i]; if (m.money or 0) == 0 and next(m.items) == nil then table.remove(inbox, i) end end
function TakeInboxMoney(i) if takeWorks then inbox[i].money = 0; dropEmpty(i) end end
function TakeInboxItem(i, a) if takeWorks then inbox[i].items[a] = nil; freeSlots = freeSlots - 1; dropEmpty(i) end end
SendMailMoney = CreateFrame('Frame', 'SendMailMoney'); SendMailMoney.copper = 0
function MoneyInputFrame_GetCopper(f) return f.copper end
SendMailCODButton = CreateFrame('CheckButton', 'SendMailCODButton')

local db, opened, registered = {}, nil, nil
NgcFarmAPI = {
    RegisterModule = function(info) registered = info end,
    DB = function(id) db[id] = db[id] or {}; return db[id] end,
    Open = function(id) opened = id; return true end,
    UI = {GOLD = {1, 1, 1}, THEME = {dim = {.5, .5, .5}, text = {1, 1, 1}, bg = {0, 0, 0, 1}, line = {0, 0, 0, 1},
            card = {0, 0, 0, 1}, control = {0, 0, 0, 1}, controlEdge = {0, 0, 0, 1}},
        label = function(parent, text) local l = CreateFrame('FontString', nil, parent); l.text = text; return l end,
        button = function(parent, text, x, y, w, fn) local b = CreateFrame('Button', nil, parent); b.text = text; b.w = w; b:SetScript('OnClick', fn); return b end,
        edit = function(parent) return CreateFrame('EditBox', nil, parent) end,
        skin = noop},
    Money = function(c) return c .. 'c' end,
    ItemValue = function(id, count) local unit = ({[2589] = 10, [4306] = 50, [2318] = 30, [3371] = 1})[id]; return unit and unit * count end,
}
local function ids(t) local out = {}; for _, id in ipairs(t) do out[id] = {name = 'item ' .. id} end; return out end
local NIX_IGNORED = {5140, 2799, 1707, 2589}           -- like the real file: different lists, same banker
local CRUMB_IGNORED = {279981, 1205, 4306}
-- The data 0.8.2 left on WoW Forever: per character, keys "Name-" (no realm).
local function legacy()
    return {frameOpen = true, goldOnly = true, refill = false, sort = 'name',
        history = {{to = 'Nix Bank', from = 'Nix-', stacks = 3, items = {}, value = 10, gold = 0, t = 1}},
        finance = {schema = 1, chars = {['Nix-'] = {since = 1, seq = 5, tx = {}, days = {[20000] = {ah = 500}}, realm = '', faction = 'Horde'},
            ['Crumb-'] = {since = 2, seq = 1, tx = {}, days = {}, realm = '', faction = 'Horde'}}, ui = {}, names = {}, ahSenders = {}},
        chars = {['Nix-'] = {banker = 'Nix Bank', ignored = ids(NIX_IGNORED)},
            ['Crumb-'] = {banker = 'Nix Bank', ignored = ids(CRUMB_IGNORED)},
            ['Krzysiek-'] = {ignored = {}}}}
end
db.mailer = legacy()

local ns, M
local function loadAddon()                                  -- the files of the TOC, in order (also: /reload)
    ns = {}
    for _, file in ipairs({'Mailer.lua', 'Characters.lua', 'Collect.lua', 'Rules.lua', 'Panels.lua'}) do assert(loadfile(file))('NgcFarm_Mailer', ns) end
    M = ns.Mailer
end
loadAddon()
local failed = 0
local function check(name, fn)
    local ok, err = pcall(fn)
    print((ok and 'ok   ' or 'FAIL ') .. name .. (ok and '' or ('\n     ' .. tostring(err))))
    if not ok then failed = failed + 1 end
end
local function plain(t) return (tostring(t):gsub('|c%x%x%x%x%x%x%x%x', ''):gsub('|r', '')) end
local function visibleRows(list) local t = {}; for _, r in ipairs(list.rows) do if r.shown and r.data then t[#t + 1] = r.data.id end end; return table.concat(t, ',') end
local function event(name) M._events.scripts.OnEvent(M._events, name) end
local function attachedCount() local n = 0; for _ in pairs(attached) do n = n + 1 end; return n end
local function clearMail() for k in pairs(attached) do attached[k] = nil end; resetBags(); SendMailNameEditBox:SetText(''); SendMailSubjectEditBox:SetText('') end
local function names_() local t = {}; for _, p in ipairs(M.Profiles()) do t[#t + 1] = p.name end; return table.concat(t, ',') end
local function byName(n) for _, p in ipairs(M.Profiles()) do if p.name == n then return p end end end
local function count(t) local n = 0; for _ in pairs(t) do n = n + 1 end; return n end
local function reload() M._events.scripts.OnEvent = function() end; loadAddon() end

MailFrame = CreateFrame('Frame', 'MailFrame'); MailFrame:SetSize(338, 424); MailFrame.left, MailFrame.right = 20, 358

-- Migration ----------------------------------------------------------------------------------
check('migration: every old character merged once into account profiles; the logged-in one first', function()
    local r = M.Recipients()
    assert(r.version == 2 and names_() == 'Banker,Banker (Crumb)', names_())
    local a, b = byName('Banker'), byName('Banker (Crumb)')
    assert(a.character == 'Nix Bank' and b.character == 'Nix Bank', 'same recipient in both')
    assert(count(a.ignored) == #NIX_IGNORED and count(b.ignored) == #CRUMB_IGNORED, 'ignored lists kept apart, never added together')
    assert(r.default == a.id, 'the logged-in character (Nix-) came first: its banker is the default')
    assert(r.migrated['Nix-'] and r.migrated['Crumb-'] and r.migrated['Krzysiek-'], 'every source remembered')
    assert(a.id ~= b.id and a.id:match('^p%d+$') and b.id:match('^p%d+$'), 'lasting ids')
    local m = db.mailer
    assert(m.chars['Nix-'].banker == 'Nix Bank' and count(m.chars['Crumb-'].ignored) == 3, 'old data left untouched')
    assert(m.goldOnly == true and m.refill == false and m.sort == 'name' and m.frameOpen == true and #m.history == 1, 'other settings kept')
end)

check('migration is idempotent: again, after /reload, on another character', function()
    local before = names_()
    M.MigrateRecipients()
    reload()
    assert(names_() == before and #M.Profiles() == 2, names_())
    login('Crumb', 'Bell')
    reload()
    assert(names_() == before, 'the second character does not add its old data again')
    assert(M.DefaultProfile().name == 'Banker', 'the account default wins over the later character')
    login('Nix', 'Farmer')
end)

check('a deleted or renamed profile never comes back from old data', function()
    local b = byName('Banker (Crumb)')
    assert(M.DeleteProfile(b.id))
    M.RenameProfile(byName('Banker').id, 'Main bank')
    reload()
    assert(names_() == 'Main bank', names_())
    login('Crumb', 'Bell'); reload()
    assert(names_() == 'Main bank', 'not on another character either: ' .. names_())
    login('Nix', 'Farmer'); reload()
end)

check('migration conflicts: identical configs merge; same recipient, other ignored = own profile; names kept apart', function()
    db.mailer = {chars = {
        ['Anna-'] = {banker = 'Nix Bank', ignored = ids({1, 2})},
        ['Bert-'] = {banker = 'nix  bank', ignored = ids({2, 1})},          -- same recipient, same items: merged
        ['Carl-'] = {banker = 'Nix Bank', ignored = ids({1})},              -- same recipient, other items: kept apart
        ['Dora-'] = {banker = 'Tailor Alt', ignored = {}},
        ['Nix-'] = {banker = 'Alchemy Alt', ignored = ids({9})},
    }, banker = 'Old Bank', ignored = ids({7})}
    reload()
    -- logged-in (Nix-) first, then the 0.2.0 account settings, then the others by key
    assert(names_() == 'Banker,Banker (account),Banker (Anna),Banker (Carl),Banker (Dora)', names_())
    assert(M.DefaultProfile().character == 'Alchemy Alt', 'the first migrated (logged-in) is the default')
    assert(count(byName('Banker (Anna)').ignored) == 2 and count(byName('Banker (Carl)').ignored) == 1)
    local r = M.Recipients()
    assert(r.migrated['Bert-'] and r.migrated['@account'])
    -- an old version wrote data for a character later (downgrade): merged once on the next load
    db.mailer.chars['Eve-'] = {banker = 'Nix Bank', ignored = ids({1})}
    db.mailer.chars['Finn-'] = {banker = 'Nix Bank', ignored = ids({5})}
    reload()
    assert(#M.Profiles() == 6 and byName('Banker (Finn)'), 'Eve = Carl (merged), Finn new: ' .. names_())
    assert(M.DefaultProfile().character == 'Alchemy Alt', 'default unchanged')
end)

check('migration is robust: broken fields, missing tables, nothing to migrate', function()
    db.mailer = {chars = {['X-'] = 'junk', ['Y-'] = {banker = 5, ignored = 'junk'}}, recipients = {profiles = {p3 = {name = '  '}, bad = 'x'}, order = {'p9', 'p3', 'p3'}, default = 'nope'}}
    reload()
    local list = M.Profiles()
    assert(#list == 1 and list[1].id == 'p3' and list[1].name == 'Profile' and type(list[1].ignored) == 'table')
    assert(M.DefaultId() == 'p3' and M.Recipients().nextId == 4)
    local p = M.AddProfile()
    assert(p.id == 'p4' and p.name == 'Alt 1')
    db.mailer = {}
    reload()
    assert(names_() == 'Banker' and M.DefaultProfile().character == nil, 'a fresh install: one empty Banker profile')
    reload()
    assert(#M.Profiles() == 1, 'not created again on /reload')
end)

-- Shared across characters -------------------------------------------------------------------
check('account-wide: set up on character A, the same on character B (recipient, ignored, delete)', function()
    db.mailer = legacy(); reload()
    local bank = M.DefaultProfile()
    local tailor = M.AddProfile()
    M.RenameProfile(tailor.id, 'Tailor'); M.SetProfileCharacter(tailor.id, 'Szczur Jajcaty')
    M.Ignore({id = 4306, name = 'Silk Cloth'}, tailor.id)
    login('Crumb', 'Bell')
    local t = M.Profile(tailor.id)
    assert(t and t.name == 'Tailor' and M.Address(t) == 'Szczur Jajcaty' and t.ignored[4306], 'B sees what A set')
    M.SetProfileCharacter(tailor.id, 'Nadia Farmer'); M.Unignore(4306, tailor.id)
    login('Nix', 'Farmer')
    assert(M.Address(M.Profile(tailor.id)) == 'Nadia Farmer' and not M.Profile(tailor.id).ignored[4306], 'A sees what B changed')
    login('Crumb', 'Bell'); M.DeleteProfile(tailor.id)
    login('Nix', 'Farmer')
    assert(M.Profile(tailor.id) == nil and #M.Profiles() == 2, 'deleted for the whole account')
    assert(db.mailer.recipients.profiles[bank.id] == bank, 'one table in NgcFarmDB (account SavedVariables), no copies per character')
    for key, c in pairs(db.mailer.chars) do assert(c.profiles == nil, 'no profiles under chars[' .. key .. ']') end
end)

check('nothing of the current moment is saved: picked profile, Fill Mail, Take All', function()
    event('MAIL_SHOW')
    local other = byName('Banker (Crumb)')
    M.SelectProfile(other.id)
    local function scan(t, path, seen)
        seen = seen or {}
        if seen[t] then return end
        seen[t] = true
        for k, v in pairs(t) do
            assert(k ~= 'activeId' and k ~= 'fill' and k ~= 'take' and k ~= 'queue' and k ~= 'lastScan', 'saved: ' .. path .. '.' .. tostring(k))
            if type(v) == 'table' then scan(v, path .. '.' .. tostring(k), seen) end
        end
    end
    scan(db.mailer, 'mailer')
    reload(); event('MAIL_SHOW')
    assert(M.ActiveProfile().id == M.DefaultId(), 'after /reload the mailbox opens with the default')
    event('MAIL_CLOSED')
end)

-- Identity and recipients ---------------------------------------------------------------------
check('identity: WoW Forever "First-Surname" key; "Nix Farmer" and "Nix Bank" are two characters', function()
    login('Nix', 'Farmer')
    local id = M.Identity()
    assert(id.key == 'Nix-Farmer' and id.full == 'Nix Farmer' and id.legacyKey == 'Nix-', id.key)
    login('Nix', 'Bank')
    assert(M.CharKey() == 'Nix-Bank' and M.KeyLabel('Nix-Bank') == 'Nix Bank')
    local oldFull = UnitFullName; UnitFullName = nil
    login('Nix', nil)
    assert(M.CharKey() == 'Nix-', 'no surname from the client: the old key, nothing breaks')
    UnitFullName = oldFull
    login('Farmer', nil, 'Living Flame')
    assert(M.CharKey() == 'Farmer-LivingFlame' and M.KeyLabel('Farmer-LivingFlame') == 'Farmer', 'realm servers: as before')
    login('Nix', 'Farmer', '')
end)

check('this character: the profile stays, is marked, Fill Mail is refused, the default stays', function()
    event('MAIL_SHOW')
    local bank = M.DefaultProfile()
    login('Nix', 'Bank')
    assert(M.IsMe(bank) and M.ProfileLabel(bank):find('(This character)', 1, true), M.ProfileLabel(bank))
    local ok, msg = M.Fill()
    assert(not ok and msg:find('This character is the recipient', 1, true) and attachedCount() == 0)
    assert(M.DefaultId() == bank.id and #M.Profiles() == 2, 'kept, still the default')
    login('Nix', 'Farmer')
    assert(not M.IsMe(bank), '"Nix Farmer" is not "Nix Bank" (same first name)')
    event('MAIL_CLOSED')
end)

check('recipients without a realm keep the realm they were entered on; other realms checked before Fill Mail', function()
    login('Farmer', nil, 'Living Flame')
    db.mailer = {}; reload()
    local p = M.DefaultProfile()
    M.SetProfileCharacter(p.id, 'Bankalt')
    assert(p.character == 'Bankalt' and p.realm == 'LivingFlame' and M.Address(p) == 'Bankalt')
    login('Twink', nil, 'Other Realm')
    assert(M.Address(p) == 'Bankalt-LivingFlame', 'never the realm of whoever is logged in: ' .. M.Address(p))
    local ok, msg = M.CanMail(p)
    assert(not ok and msg:find('does not reach LivingFlame', 1, true), msg)
    GetAutoCompleteRealms = function() return {'OtherRealm', 'Living Flame'} end
    assert(M.CanMail(p), 'connected realms are fine')
    GetAutoCompleteRealms = nil
    M.SetProfileCharacter(p.id, 'Bankalt-Living Flame')
    assert(p.realm == 'LivingFlame' and M.CharacterText(p) == 'Bankalt-LivingFlame')
    login('Farmer', nil, 'Living Flame')
    assert(M.CharacterText(p) == 'Bankalt')
end)

check('a recipient known to be of the other faction: Fill Mail explains instead of trying', function()
    db.mailer = {}; reload()
    local p = M.DefaultProfile()
    login('Farmer', nil, 'Living Flame'); faction = 'Alliance'
    M.SetProfileCharacter(p.id, 'Hordie')
    assert(M.CanMail(p), 'without NgcFinances nobody knows the faction: the game decides')
    local asked
    NgcFinancesAPI = {FindCharacter = function(name, r)            -- NgcFinances knows your characters
        asked = r
        if name == 'Hordie' then return {name = 'Hordie', faction = 'Horde', exact = true} end
        if name == 'Hor' then return {name = 'Hordie', faction = 'Horde', exact = false} end
    end}
    local ok, msg = M.CanMail(p)
    assert(not ok and msg:find('Hordie is Horde', 1, true), tostring(msg))
    assert(asked == 'LivingFlame', 'the realm is passed: same names on other realms are other characters')
    faction = 'Horde'
    assert(M.CanMail(p))
    faction = 'Alliance'
    M.SetProfileCharacter(p.id, 'Hor')
    assert(M.CanMail(p), 'a first-name guess never refuses')
    M.SetProfileCharacter(p.id, 'Stranger')
    assert(M.CanMail(p), 'unknown characters: the game decides')
    NgcFinancesAPI = {FindCharacter = function() error('broken module') end}
    M.SetProfileCharacter(p.id, 'Hordie')
    assert(M.CanMail(p), 'an error in NgcFinances never breaks Mailer')
    NgcFinancesAPI = nil
    faction = 'Horde'
end)

-- Profiles --------------------------------------------------------------------------------------
check('profiles: add (Alt 1, Alt 2), rename without losing anything, default, delete (never the last)', function()
    login('Nix', 'Farmer', '')
    db.mailer = legacy(); reload()
    local a1, a2 = M.AddProfile(), M.AddProfile()
    assert(a1.name == 'Alt 1' and a2.name == 'Alt 2')
    M.Ignore({id = 2589, name = 'Linen Cloth'}, a2.id); M.SetProfileCharacter(a2.id, 'Milo Farmer'); M.SetDefaultProfile(a2.id)
    assert(M.RenameProfile(a2.id, '  Enchanting   alt ') and a2.name == 'Enchanting alt')
    assert(M.Profile(a2.id) == a2 and a2.ignored[2589] and M.Address(a2) == 'Milo Farmer' and M.DefaultId() == a2.id, 'all kept')
    assert(select(2, M.RenameProfile(a2.id, '   ')) == 'A profile needs a name.')
    local a3 = M.AddProfile(); assert(a3.name == 'Alt 2', 'a free working name again: ' .. a3.name)
    assert(M.DeleteProfile(a2.id))
    assert(M.DefaultId() == M.Profiles()[1].id, 'the default deleted: the first profile is the default')
    for _, p in ipairs(M.Profiles()) do if p.id ~= M.Profiles()[1].id then M.DeleteProfile(p.id) end end
    local ok, msg = M.DeleteProfile(M.Profiles()[1].id)
    assert(not ok and msg == 'Keep at least one profile.' and #M.Profiles() == 1)
    assert(a3.id ~= a1.id and a3.id ~= a2.id, 'ids never reused')
end)

check('two profiles, same recipient, own ignored lists: Items, Ignored, sums follow the pick at once', function()
    db.mailer = legacy(); reload()
    event('MAIL_SHOW')
    local f = M.MailboxFrame(); M.ShowFrame()
    local bank, alch = M.DefaultProfile(), byName('Banker (Crumb)')
    -- Banker ignores linen (2589); Crumb's ignores silk (4306)
    assert(M.ActiveProfile() == bank)
    local function has(id) return visibleRows(f.list):find(tostring(id), 1, true) ~= nil end
    assert(not has(2589) and has(4306), visibleRows(f.list))
    assert(f.tabIgnored.text == 'Ignored (4)')
    local total1 = f.total.text
    f.profile.scripts.OnClick(f.profile)                        -- open the list, pick the second row
    local menu = M.menu
    assert(menu and menu:IsShown() and menu.rows[2].id == alch.id and plain(menu.rows[2].full) == 'Banker (Crumb) — Nix Bank')
    menu.rows[2].scripts.OnClick(menu.rows[2])
    assert(not menu:IsShown() and M.ActiveProfile() == alch)
    assert(has(2589) and not has(4306), 'Items for the new pick: ' .. visibleRows(f.list))
    assert(f.tabIgnored.text == 'Ignored (3)' and f.total.text ~= total1, f.total.text)
    assert(plain(f.profile.full) == 'Banker (Crumb) — Nix Bank')
    -- the red - ignores for the picked profile only
    local row; for _, r in ipairs(f.list.rows) do if r.data and r.data.id == 2589 then row = r end end
    row.minus.scripts.OnClick(row.minus)
    assert(alch.ignored[2589] and bank.ignored[2589] and not bank.ignored[2318])
    for _, r in ipairs(f.list.rows) do if r.data and r.data.id == 2318 then row = r end end
    row.minus.scripts.OnClick(row.minus)
    assert(alch.ignored[2318] and not bank.ignored[2318], 'Light Leather ignored for this recipient only')
    M.SelectProfile(bank.id)
    assert(has(2318), 'still on the list for the other profile')
    -- Ignored tab and the module page show the same data; Restore only there
    M.SelectProfile(alch.id)
    f.tabIgnored.scripts.OnClick(f.tabIgnored)
    assert(visibleRows(f.list):find('2318', 1, true))
    local page = CreateFrame('Frame'); registered.Build(page, NgcFarmAPI)
    M.PageProfile(alch.id)
    assert(visibleRows(page.profIgnored):find('2318', 1, true), 'settings list = the same profile data')
    local r1; for _, r in ipairs(page.profIgnored.rows) do if r.data and r.data.id == 2318 then r1 = r end end
    r1.action.scripts.OnClick(r1.action)
    assert(not alch.ignored[2318] and not visibleRows(f.list):find('2318', 1, true), 'restored, frame refreshed')
    f.tabItems.scripts.OnClick(f.tabItems)
    M.Ignore({id = 777, name = 'Gone Thing'}, alch.id)
    assert(M.IgnoredList(alch.id)[1] and alch.ignored[777], 'by item id, also when not in the bags')
    M.Unignore(777, alch.id)
end)

check('mailbox visit: the default when it opens; the pick stays while it is open; the settings page does not change it', function()
    event('MAIL_CLOSED'); event('MAIL_SHOW')
    local bank, alch = M.DefaultProfile(), byName('Banker (Crumb)')
    assert(M.ActiveProfile() == bank)
    M.SelectProfile(alch.id)
    M.HideFrame(); M.ShowFrame()
    assert(M.ActiveProfile() == alch, 'hiding and showing the frame keeps it')
    M.PageProfile(bank.id); M.Refresh()
    assert(M.ActiveProfile() == alch, 'looking at profiles in the settings changes nothing at the mailbox')
    M.SetDefaultProfile(bank.id)
    assert(M.ActiveProfile() == alch, 'nor does a new default during the visit')
    event('MAIL_CLOSED'); event('MAIL_SHOW')
    assert(M.ActiveProfile() == bank, 'the next visit starts with the default')
end)

check('long names never widen the frame; the dropdown cuts them and the tooltip has it all', function()
    local f = M.frame
    local p = M.AddProfile()
    M.RenameProfile(p.id, 'An extremely long profile name for enchanting')
    login('Nix', 'Farmer', 'Shortrealm')                   -- a realm server: Character-Realm
    M.SetProfileCharacter(p.id, 'Verylongname-Averyveryverylongrealm')
    login('Nix', 'Farmer', '')
    M.SelectProfile(p.id)
    M.Layout()
    assert(f.w == 338 and f.h == 424, 'compact size kept')
    assert(f.profile.w <= f.w - 54 and f.profile.text.w == f.profile.w - 30, 'fixed width: ' .. tostring(f.profile.w))
    f.profile.scripts.OnEnter(f.profile)
    assert(plain(GameTooltip.text) == 'An extremely long profile name for enchanting — Verylongname-Averyveryverylongrealm', plain(GameTooltip.text))
    M.DeleteProfile(p.id)
    assert(M.ActiveProfile() == M.DefaultProfile(), 'the picked profile deleted: back to the default')
end)

-- Fill Mail -----------------------------------------------------------------------------------
check('Fill Mail: no recipient = short message, nothing attached; prepares only, keeps attachments, gold and COD', function()
    clearMail()
    local p = M.AddProfile()
    M.SelectProfile(p.id)
    local ok, msg = M.Fill()
    assert(not ok and msg:find('No recipient for this profile', 1, true) and attachedCount() == 0 and SendMailNameEditBox.text == '')
    M.frame.fill.scripts.OnClick(M.frame.fill)
    assert(M.frame.status.text:find('No recipient', 1, true))
    assert(M.frame.fill.enabledFlag == false, 'Fill Mail disabled for a profile without recipient')
    M.SetProfileCharacter(p.id, 'Szczur Jajcaty')
    SendMailNameEditBox:SetText('Nix Bank')                     -- a mail started for someone else
    ok, msg = M.Fill()
    assert(not ok and msg:find('This mail is for Nix Bank, not Szczur Jajcaty', 1, true) and SendMailNameEditBox.text == 'Nix Bank' and attachedCount() == 0)
    SendMailNameEditBox:SetText('')
    ok = M.Fill()
    for _ = 1, 20 do if not M.Filling() then break end; event('MAIL_SEND_INFO_UPDATE') end
    assert(ok and SendMailNameEditBox.text == 'Szczur Jajcaty' and attachedCount() == 5, attachedCount())
    M.DeleteProfile(p.id)
    clearMail()
end)

check('during Fill Mail: no profile switch, its recipient / the profile itself locked (lists may change); closing stops it', function()
    clearMail()
    local bank, alch = M.DefaultProfile(), byName('Banker (Crumb)')
    M.SelectProfile(bank.id)
    local timers = {}
    C_Timer = {After = function(_, fn) timers[#timers + 1] = fn end}
    M.Fill()
    assert(M.Filling() and attachedCount() == 1)
    local ok, msg = M.SelectProfile(alch.id)
    assert(not ok and msg:find('Fill Mail is running', 1, true) and M.ActiveProfile() == bank)
    assert(M.frame.profile.enabledFlag == false)
    M.frame.profile.scripts.OnClick(M.frame.profile)
    assert(not (M.menu and M.menu:IsShown()), 'the list does not open')
    assert(select(2, M.DeleteProfile(bank.id)):find('Fill Mail is using this profile', 1, true))
    assert(not M.SetProfileCharacter(bank.id, 'Someone') and M.Address(bank) == 'Nix Bank')
    -- 1.2.0: its lists may change while it runs (the queue follows them); nothing else of the profile
    assert(M.Ignore({id = 4306, name = 'Silk'}, bank.id) and bank.ignored[4306])
    M.Unignore(4306, bank.id)
    assert(M.Ignore({id = 4306, name = 'Silk'}, alch.id), 'another profile can still be edited')
    event('MAIL_CLOSED')
    assert(not M.Filling() and M.message:find('mailbox was closed', 1, true))
    for _, fn in ipairs(timers) do fn() end
    assert(attachedCount() == 1, 'a delayed step after closing does nothing')
    timers = {}
    event('MAIL_SHOW')
    -- a delayed step of an older run never works on the next run's profile
    clearMail()
    M.Fill()                                                  -- run 1 (Banker), its next step waits
    local stale = timers[#timers]
    event('MAIL_CLOSED'); event('MAIL_SHOW')
    M.SelectProfile(alch.id)
    clearMail()
    M.Fill()                                                  -- run 2 (Crumb's profile)
    local n = attachedCount()
    stale()
    assert(attachedCount() == n, 'the old step did not attach for the new profile')
    C_Timer = nil
    event('MAIL_CLOSED'); event('MAIL_SHOW')
    clearMail()
end)

check('refill after a send only for the same profile: a new pick is never mailed silently', function()
    clearMail()
    local bank, alch = M.DefaultProfile(), byName('Banker (Crumb)')
    M.SelectProfile(bank.id)
    bags[2] = {}; for i = 1, 16 do bags[2][i] = {id = 4306, n = 20} end
    db.mailer.refill = true
    M.Fill(); for _ = 1, 30 do if not M.Filling() then break end; event('MAIL_SEND_INFO_UPDATE') end
    assert(M.refillPending)
    M.SelectProfile(alch.id)
    assert(not M.refillPending, 'switching drops the pending refill')
    for k, a in pairs(attached) do bags[a.bag][a.slot] = false; attached[k] = nil end
    event('MAIL_SEND_SUCCESS')
    assert(attachedCount() == 0, 'nothing prepared for the other recipient')
    resetBags(); clearMail()
end)

-- Take All, Finances button -----------------------------------------------------------------------------
check('Take All and Gold only: this character\'s mailbox, whatever profile is picked', function()
    local inboxes = {}
    local bank, alch = M.DefaultProfile(), byName('Banker (Crumb)')
    inbox = {{sender = 'Nix Farmer', subject = 'NgcFarm 25.11.2026', money = 100, items = {[1] = 765}},
        {sender = 'X', subject = 'Hi', money = 50, items = {}}}
    M.SetGoldOnly(false)
    M.SelectProfile(bank.id); inboxes[1] = M.InboxCount()
    M.SelectProfile(alch.id); inboxes[2] = M.InboxCount()
    assert(inboxes[1] == 2 and inboxes[2] == 2)
    M.SetGoldOnly(true)
    event('MAIL_INBOX_UPDATE')
    assert(M.InboxCount() == 2)
    M.TakeAll()
    for _ = 1, 30 do if not M.Taking() then break end; event('MAIL_INBOX_UPDATE') end
    assert(#inbox == 1 and inbox[1].items[1] == 765 and inbox[1].money == 0, 'gold only: money taken, item stays')
    assert(db.mailer.goldOnly == true and db.mailer.recipients.profiles[alch.id].goldOnly == nil, 'one setting, not per profile')
    M.SetGoldOnly(false); inbox = {}
end)

check('Finances moved to NgcFinances: the button only opens it; no money is recorded; old data is not touched', function()
    db.mailer = legacy(); reload()
    login('Nix', 'Bank')
    event('MAIL_SHOW'); M.ShowFrame()
    local f = M.frame
    assert(f.tabFinance.shown == false, 'without NgcFinances the button is hidden')
    assert(M.OpenFinances() == false)
    local opened
    NgcFinancesAPI = {Open = function(tab) opened = tab; return true end}
    M.RefreshFrame()
    assert(f.tabFinance.shown == true, 'with NgcFinances the button shows')
    f.tabFinance.scripts.OnClick(f.tabFinance)
    assert(opened == 'overview', 'a click opens the NgcFinances window')
    M.SetView('finance')
    assert(f.view == 'items' and f.w == 338, 'no Finances view in Mailer any more')
    NgcFinancesAPI = {Open = function() error('broken module') end}
    assert(M.OpenFinances() == false, 'an error in NgcFinances never breaks Mailer')
    NgcFinancesAPI = nil
    M.RefreshFrame()
    assert(f.tabFinance.shown == false)
    assert(ns.Finance == nil and M.KnownCharacter == nil and M.Kit == nil, 'no finance code left')
    inbox = {{sender = 'X', subject = 'Hi', money = 50, items = {}}}
    M.SetGoldOnly(true); M.TakeAll()
    for _ = 1, 30 do if not M.Taking() then break end; event('MAIL_INBOX_UPDATE') end
    assert(db.mailer.finance.chars['Nix-'].seq == 5, 'Mailer never writes the old finance records (NgcFinances imports them)')
    M.SetGoldOnly(false); inbox = {}
    event('MAIL_CLOSED')
end)

-- Layout ---------------------------------------------------------------------------------------
check('layout: tabs do not change the size; the bottom panel is fixed; the last row is not hidden', function()
    event('MAIL_SHOW')
    local f = M.frame
    M.ShowFrame()
    for _, v in ipairs({'items', 'ignored', 'items', 'ignored', 'items'}) do
        M.SetView(v)
        assert(f.w == 338 and f.h == 424, v .. ': ' .. f.w .. 'x' .. f.h)
    end
    local listBottom = -M.CONTENT_Y + f.list.h
    assert(listBottom <= f.h - M.BOTTOM_H, ('list %d ends above the panel at %d'):format(listBottom, f.h - M.BOTTOM_H))
    assert(f.list.visible * 22 <= f.list.h, 'only whole rows')
    for i = 1, 40 do bags[3][i] = {id = 10000 + i, n = 1}; names[10000 + i] = ('Item %02d'):format(i); cached[10000 + i] = true end
    M.RefreshFrame()
    local total = #f.list.data
    for _ = 1, 30 do f.list.scripts.OnMouseWheel(f.list, -1) end
    assert(f.list.rows[f.list.visible].data == f.list.data[total], 'scrolled to the end: the last item is on the last row')
    assert(f.bottom.point[1] == 'BOTTOMLEFT' and f.bottom.h == M.BOTTOM_H, 'panel anchored to the bottom edge')
    local made = #f.list.rows
    local menuRows = M.menu and #M.menu.rows or 0
    for _ = 1, 5 do
        M.SelectProfile(M.Profiles()[2].id); M.SelectProfile(M.Profiles()[1].id)
        M.SetView('ignored'); M.SetView('items')
    end
    assert(#f.list.rows == made and (M.menu and #M.menu.rows or 0) == menuRows, 'no new controls on switching')
    bags[3] = {}
    event('MAIL_CLOSED')
end)

-- Settings page --------------------------------------------------------------------------------
check('settings: Recipients tabs (with < > past 6), +, name, character, default, delete with confirmation', function()
    db.mailer = legacy(); reload()
    local page = CreateFrame('Frame'); registered.Build(page, NgcFarmAPI)
    assert(page.shared.text == 'Settings are shared across characters on this account.')
    assert(page.profTabs[1].text == '* Banker' and page.profTabs[2].text == 'Banker (Crumb)' and not page.profPrev.shown)
    page.profAdd.scripts.OnClick(page.profAdd)
    local p = M.Profile(page.profileId)
    assert(p.name == 'Alt 1' and page.profName.text == 'Alt 1', 'new profile selected')
    page.profName:SetText('Tailor'); page.profName.scripts.OnEnterPressed(page.profName)
    page.profChar:SetText('Szczur Jajcaty'); page.profChar.scripts.OnEnterPressed(page.profChar)
    assert(p.name == 'Tailor' and M.Address(p) == 'Szczur Jajcaty')
    page.profChar:SetText('Bad 1'); page.profChar.scripts.OnEnterPressed(page.profChar)
    assert(M.Address(p) == 'Szczur Jajcaty' and page.status.text:find('letters and spaces only', 1, true) and page.profChar.text == 'Bad 1')
    page.profChar.scripts.OnEscapePressed(page.profChar)
    assert(page.profChar.text == 'Szczur Jajcaty', 'Escape puts the saved value back')
    -- a box keeps saving to the profile it was opened for
    page.profName.scripts.OnEditFocusGained(page.profName)
    page.profName:SetText('Tailoring')
    page.profileId = M.DefaultId()
    page.profName.scripts.OnEditFocusLost(page.profName)
    assert(p.name == 'Tailoring' and M.DefaultProfile().name == 'Banker')
    M.PageProfile(p.id)
    page.profDefault.scripts.OnClick(page.profDefault)
    assert(M.DefaultId() == p.id and page.profDefault.text == 'Default' and page.profDefault.enabledFlag == false)
    for _ = 1, 6 do page.profAdd.scripts.OnClick(page.profAdd) end
    assert(page.profPrev.shown and page.profNext.shown, 'overflow: paged tabs, the window does not grow')
    local shown = 0; for _, t in ipairs(page.profTabs) do if t.shown then shown = shown + 1 end end
    assert(shown == 6 and #page.profTabs == 6, 'six tab buttons, reused')
    assert(page.profTabs[6].profileId == page.profileId, 'the new one is scrolled into view')
    page.profPrev.scripts.OnClick(page.profPrev)
    assert(page.profTabs[6].profileId ~= page.profileId)
    M.PageProfile(p.id)
    page.profDelete.scripts.OnClick(page.profDelete)
    assert(M.Profile(p.id) and page.profDelete.text == 'Click again to delete', 'first click only asks')
    page.profDelete.scripts.OnClick(page.profDelete)
    assert(not M.Profile(p.id) and M.DefaultId() == M.Profiles()[1].id and page.profileId ~= p.id, 'deleted; first profile is the default')
    page.tabIgnored.scripts.OnClick(page.tabIgnored)
    assert(page.ignoredHint.text:find('Items ignored for this recipient.', 1, true))
end)

check('/reload and reopening the mailbox: profiles, ignored, default and Gold only as they were', function()
    local snap = {}
    for _, p in ipairs(M.Profiles()) do snap[#snap + 1] = p.id .. p.name .. tostring(p.character) .. count(p.ignored) end
    local def, gold = M.DefaultId(), M.GoldOnly()
    reload()
    local again = {}
    for _, p in ipairs(M.Profiles()) do again[#again + 1] = p.id .. p.name .. tostring(p.character) .. count(p.ignored) end
    assert(table.concat(snap, '|') == table.concat(again, '|') and M.DefaultId() == def and M.GoldOnly() == gold)
    event('MAIL_SHOW')
    assert(M.ActiveProfile().id == def)
    event('MAIL_CLOSED')
end)

check('WoW Forever: "First-Surname" typed with a dash is the same as "First Surname"; /ngcmailer prints who', function()
    login('Nix', 'Farmer', '')
    local p = M.AddProfile()
    M.SetProfileCharacter(p.id, 'Nix-Bank')
    assert(p.character == 'Nix Bank' and p.realm == '' and M.Address(p) == 'Nix Bank')
    M.DeleteProfile(p.id)
    local lines = {}
    DEFAULT_CHAT_FRAME = {AddMessage = function(_, t) lines[#lines + 1] = plain(t) end}
    assert(SlashCmdList and SlashCmdList.NGCMAILER and SLASH_NGCMAILER1 == '/ngcmailer')
    SlashCmdList.NGCMAILER('')
    assert(lines[1]:find('Nix Farmer, key Nix-Farmer (before 0.9.0: Nix-)', 1, true), lines[1])
    DEFAULT_CHAT_FRAME = nil
end)

check('No food/drink and No buff consumables: over mode and lists, per profile, live, kept after /reload', function()
    login('Nix', 'Farmer', '')
    clearMail()
    local class = {[4540] = {0, 5}, [21023] = {0, 5}, [2454] = {0, 2}, [118] = {0, 1}, [2459] = {0, 1}, [2862] = {0, 8}, [1251] = {0, 7},
        [3372] = {0, 1}, [2589] = {7, 5}}
    local text = {[4540] = 'Use: Restores 61 health over 18 sec.', [21023] = 'Use: ... you will become well fed ...',
        [2459] = 'Use: Increases run speed by 50% for 15 sec.', [3372] = 'Use: Restores 5 health.'}
    for id in pairs(class) do names[id] = names[id] or ('Thing ' .. id); cached[id] = true end
    C_Item.GetItemInfoInstant = function(id) local c = class[id]; if c then return id, 'T', 'S', '', 1, c[1], c[2] end end
    C_TooltipInfo = {GetItemByID = function(id) return {lines = text[id] and {{leftText = 'Name'}, {leftText = text[id]}} or {}} end}
    bags = {[0] = {}, [1] = {}, [2] = {}, [3] = {}, [4] = {}, [5] = {}}
    for _, id in ipairs({4540, 21023, 2454, 118, 2459, 2862, 1251, 3372, 2589}) do table.insert(bags[0], {id = id, n = 5}) end
    local p, q = M.AddProfile(), M.AddProfile()
    M.SetProfileCharacter(p.id, 'Ada Bank')
    local function ids(id)
        local t = {}
        local order, _, info = M.Scan(id)
        for _, e in ipairs(order) do t[#t + 1] = e.id end
        table.sort(t)
        return table.concat(t, ','), info
    end
    local all = '118,1251,2454,2459,2589,2862,3372,4540,21023'
    assert(ids(p.id) == all, 'off by default')
    local page = CreateFrame('Frame'); registered.Build(page, NgcFarmAPI)
    M.PageProfile(p.id)
    page.noFood.checked = true; page.noFood.scripts.OnClick(page.noFood)
    local got, info = ids(p.id)
    assert(p.noFood and got == '118,1251,2454,2459,2589,2862,3372' and info.held == 2, got)
    M.SetHeld(p.id, 'noFood', false); M.SetHeld(p.id, 'noBuffs', true)
    got, info = ids(p.id)
    assert(got == '118,1251,2589,3372,4540' and info.held == 4, got)
    assert(page.noBuffs.checked == true and page.noFood.checked == false)
    assert(ids(q.id) == all, 'another profile is not changed')
    M.SetHeld(p.id, 'noFood', true)
    M.SetMode(p.id, 'selected')
    for _, id in ipairs({4540, 2454, 2589}) do M.Select(id, p.id) end
    assert(ids(p.id) == '2589' and p.selected[4540], 'also over Selected; the list stays')
    event('MAIL_SHOW'); M.SelectProfile(p.id)
    M.Fill()
    assert(attachedCount() == 1 and attached[1].id == 2589, 'Fill Mail attaches only the cloth')
    event('MAIL_CLOSED'); clearMail()
    reload()
    assert(M.Profile(p.id).noFood == true and M.Profile(p.id).noBuffs == true and not M.Profile(q.id).noFood)
    M.DeleteProfile(p.id); M.DeleteProfile(q.id)
    C_Item.GetItemInfoInstant, C_TooltipInfo = nil, nil
end)

if failed > 0 then error(failed .. ' test(s) failed') end
print('all tests passed')
