-- tools/test_groups.lua: 1.3.0 item lists grouped by item class (collapsible) and the header link
-- to the Mailer settings (mocked WoW API like test_send_mode.lua; run from the repository root)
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
NUM_REAGENTBAG_SLOTS = 1                                    -- bag 5: the reagent bag (Empty Vial)
-- Identity: WoW Forever has no realms (GetNormalizedRealmName ''), names are "First Surname".
SlashCmdList = {}
local realmName, player, surname, faction = '', 'Ngc', 'Fadheit', 'Horde'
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
local NGC_IGNORED = {5140, 2799, 1707, 2589}           -- like the real file: different lists, same banker
local CHLEBEK_IGNORED = {279981, 1205, 4306}
-- The data 0.8.2 left on WoW Forever: per character, keys "Name-" (no realm).
local function legacy()
    return {frameOpen = true, goldOnly = true, refill = false, sort = 'name',
        history = {{to = 'Ngc Bank', from = 'Ngc-', stacks = 3, items = {}, value = 10, gold = 0, t = 1}},
        finance = {schema = 1, chars = {['Ngc-'] = {since = 1, seq = 5, tx = {}, days = {[20000] = {ah = 500}}, realm = '', faction = 'Horde'},
            ['Chlebek-'] = {since = 2, seq = 1, tx = {}, days = {}, realm = '', faction = 'Horde'}}, ui = {}, names = {}, ahSenders = {}},
        chars = {['Ngc-'] = {banker = 'Ngc Bank', ignored = ids(NGC_IGNORED)},
            ['Chlebek-'] = {banker = 'Ngc Bank', ignored = ids(CHLEBEK_IGNORED)},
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

-- Item classes as the game gives them (WoW Forever: C_Item.GetItemInfoInstant / GetItemClassInfo).
-- Localized class names on purpose: the name shown comes from the game, the group key is the id.
local classOf = {[2589] = 7, [4306] = 7, [2318] = 7, [765] = 15, [3371] = 0, [6948] = 15, [5000] = 12, [2447] = 7}
local classNames = {[0] = 'Konsumpcyjne', [7] = 'Materiały', [12] = 'Zadania', [15] = 'Różne'}
local instantCalls = 0
C_Item.GetItemInfoInstant = function(id)
    instantCalls = instantCalls + 1
    local cid = classOf[id]
    if not cid then return nil end                          -- no data yet for this item
    return id, 'type ' .. id, 'sub', '', 100 + id, cid, 0     -- itemType differs per item: grouping is by class id
end
C_Item.GetItemClassInfo = function(cid) return classNames[cid] end

local function setup()
    return {goldOnly = false, refill = false,
        recipients = {version = 2, nextId = 3, default = 'p1', order = {'p1', 'p2'}, migrated = {},
            profiles = {p1 = {id = 'p1', name = 'Banker', character = 'Ngc Bank', realm = '', mode = 'ignored', ignored = ids({765}), selected = {}},
                p2 = {id = 'p2', name = 'Tailor', character = 'Szczur Jajcaty', realm = '', mode = 'selected', ignored = {}, selected = ids({4306, 2589})}}}}
end
db.mailer = setup(); reload()
-- NgcFarm's navigation: Open builds the module page the first time (like UI:SelectTab).
local page
NgcFarmAPI.Open = function(id)
    opened = id
    if not page then page = CreateFrame('Frame'); registered.Build(page, NgcFarmAPI) end
    page.shown = true
    return true
end
event('MAIL_SHOW')
local f = M.MailboxFrame(); M.ShowFrame()
-- What the list shows, in order: '[Name n]' for a header (+ when folded), the item id otherwise.
local function shown(list)
    local t = {}
    for _, r in ipairs(list.rows) do
        if r.shown and r.group then t[#t + 1] = ('[%s %d%s]'):format(r.group.name, r.group.count, r.group.folded and '+' or '')
        elseif r.shown and r.data then t[#t + 1] = tostring(r.data.id) end
    end
    return table.concat(t, ',')
end
local function header(list, name) for _, r in ipairs(list.rows) do if r.shown and r.group and r.group.name == name then return r end end end
local function rowFor(list, id) for _, r in ipairs(list.rows) do if r.shown and r.data and r.data.id == id then return r end end end
local function runFill() for _ = 1, 30 do if not M.Filling() then break end; event('MAIL_SEND_INFO_UPDATE') end end
local function attachedIds() local t = {}; for _, a in pairs(attached) do t[a.id] = (t[a.id] or 0) + 1 end; return t end
local function lists(p) local s, i = {}, {}; for id in pairs(p.selected) do s[#s + 1] = id end; for id in pairs(p.ignored) do i[#i + 1] = id end
    table.sort(s); table.sort(i); return table.concat(s, ',') .. '|' .. table.concat(i, ',') end
local function reset()
    M.ResetSkips(); clearMail(); M.SelectProfile('p1'); M.SetView('items'); M.message = nil
    db.mailer.groups = nil; M.RefreshFrame()
end

check('Items: groups by item class from the game data, stable order, list sort inside, distinct item counts', function()
    reset()
    assert(shown(f.list) == '[Konsumpcyjne 1],3371,[Materiały 3],4306,2318,2589', shown(f.list))
    local h = header(f.list, 'Materiały')
    assert(h.group.count == 3, 'linen has 2 stacks but counts once')
    assert(h.arrow.shown and h.arrow.texture:find('collapse.tga', 1, true) and not h.icon.shown, 'arrow, no item icon')
    assert(not h.plus.shown and not h.minus.shown and not h.action.shown and not h.iconHit.shown, 'no item controls on a header')
    assert(h.name.text:find('Materiały', 1, true) and h.name.text:find('3', 1, true))
    M.ToggleSort()                                          -- by name inside each group; groups keep their order
    assert(shown(f.list) == '[Konsumpcyjne 1],3371,[Materiały 3],2318,2589,4306', shown(f.list))
    M.ToggleSort()
    assert(M.Category(2589) == 7 and select(2, M.Category(2589)) == 'Materiały', 'key = class id, name localized')
end)

check('Ignored, Selected and the settings list are grouped too; empty groups never shown', function()
    reset()
    M.Ignore({id = 3371, name = 'Empty Vial'}, 'p1')
    f.tabIgnored.scripts.OnClick(f.tabIgnored)
    assert(shown(f.list) == '[Konsumpcyjne 1],3371,[Różne 1],765', shown(f.list))
    M.SetView('items')
    assert(shown(f.list) == '[Materiały 3],4306,2318,2589', 'Konsumpcyjne gone from Items: ' .. shown(f.list))
    M.Unignore(3371, 'p1')
    M.SelectProfile('p2'); f.tabIgnored.scripts.OnClick(f.tabIgnored)
    assert(shown(f.list) == '[Materiały 2],2589,4306', shown(f.list))
    M.OpenSettings()
    M.PageProfile('p1')
    assert(shown(page.profIgnored) == '[Różne 1],765', 'settings rule list: ' .. shown(page.profIgnored))
    M.PageProfile('p2')
    assert(shown(page.profIgnored) == '[Materiały 2],2589,4306', shown(page.profIgnored))
    page:Hide(); M.SelectProfile('p1')
end)

check('no item data yet: Other, data requested; moved to its class when it comes, choices kept', function()
    reset()
    M.Select(5001, 'p2')                                     -- not cached, no class yet
    M.SelectProfile('p2'); f.tabIgnored.scripts.OnClick(f.tabIgnored)
    assert(shown(f.list) == '[Materiały 2],2589,4306,[Other 1],5001', shown(f.list))
    assert(requested[5001], 'item data requested')
    header(f.list, 'Materiały').scripts.OnClick(header(f.list, 'Materiały'))     -- a fold that must survive
    classOf[5001] = 7; cached[5001] = true
    event('GET_ITEM_INFO_RECEIVED')
    assert(shown(f.list) == '[Materiały 3+]', 'moved into its class, fold kept: ' .. shown(f.list))
    assert(M.Profile('p2').selected[5001] and lists(M.Profile('p2')) == '2589,4306,5001|', 'Selected unchanged')
    header(f.list, 'Materiały').scripts.OnClick(header(f.list, 'Materiały'))
    M.Unselect(5001, 'p2'); M.SelectProfile('p1')
end)

check('a header click folds / opens; open by default; per profile and per list; bags and prices keep it', function()
    reset()
    assert(not M.Folded('p1', 'items', 7), 'open by default')
    local h = header(f.list, 'Materiały')
    h.scripts.OnClick(h)
    assert(shown(f.list) == '[Konsumpcyjne 1],3371,[Materiały 3+]', shown(f.list))
    h = header(f.list, 'Materiały')
    assert(h.arrow.texture:find('expand.tga', 1, true), 'arrow shows folded')
    h.scripts.OnEnter(h); assert(GameTooltip.text == 'Materiały (3)')
    -- bag refresh, price change, item data: still folded
    event('BAG_UPDATE'); event('BAG_UPDATE_DELAYED'); M.RefreshAll()
    local old = NgcFarmAPI.ItemValue
    NgcFarmAPI.ItemValue = function(id, n) local v = old(id, n); return v and v * 2 end
    M.RefreshAll()
    assert(shown(f.list) == '[Konsumpcyjne 1],3371,[Materiały 3+]', 'after refreshes: ' .. shown(f.list))
    NgcFarmAPI.ItemValue = old
    -- another profile: its own state; another list of the same profile: its own state
    M.SelectProfile('p2')
    assert(shown(f.list) == '[Materiały 2],4306,2589', 'Tailor open: ' .. shown(f.list))
    M.SelectProfile('p1')
    M.Select(2589, 'p1')
    M.SetMode('p1', 'selected'); f.tabIgnored.scripts.OnClick(f.tabIgnored)
    assert(shown(f.list) == '[Materiały 1],2589', 'Selected list of the same profile open: ' .. shown(f.list))
    M.SetMode('p1', 'ignored'); M.Unselect(2589, 'p1')
    M.SetView('items')
    assert(shown(f.list) == '[Konsumpcyjne 1],3371,[Materiały 3+]')
    -- saved with the account settings; /reload keeps it
    assert(db.mailer.groups.p1.items['7'] == true)
    h = header(f.list, 'Materiały'); h.scripts.OnClick(h)
    assert(shown(f.list) == '[Konsumpcyjne 1],3371,[Materiały 3],4306,2318,2589' and not M.Folded('p1', 'items', 7))
end)

check('folding is only the view: skips, lists, Fill Mail, counts and Total unchanged', function()
    reset()
    local _, _, before = M.Scan('p1')
    local status0, total0 = f.status.text, f.total.text
    M.ToggleSkip(2318, 'p1')
    local status1, total1 = f.status.text, f.total.text
    local h = header(f.list, 'Materiały'); h.scripts.OnClick(h)
    assert(M.Skipped(2318, 'p1') and lists(M.Profile('p1')) == '|765', 'skip and lists kept')
    assert(f.status.text == status1 and f.total.text == total1, 'count / Total unchanged by folding')
    assert(status1 ~= status0 and total1 ~= total0, 'while the skip itself does change them')
    M.Fill(); runFill()
    local got = attachedIds()
    assert(got[4306] == 1 and got[2589] == 2 and got[3371] == 1 and not got[2318], 'folded items still sent, skip still left out')
    M.ToggleSkip(2318, 'p1')
    h = header(f.list, 'Materiały'); h.scripts.OnClick(h)
end)

check('clicks stay apart: header never touches items; rows / + / - / Restore never fold', function()
    reset()
    local p1 = M.Profile('p1')
    local h = header(f.list, 'Konsumpcyjne'); h.scripts.OnClick(h)
    assert(M.SkippedCount('p1') == 0 and lists(p1) == '|765', 'header: no skip, no list change')
    h = header(f.list, 'Konsumpcyjne'); h.scripts.OnClick(h)
    local r = rowFor(f.list, 2318); r.scripts.OnClick(r)
    assert(M.Skipped(2318, 'p1') and not M.Folded('p1', 'items', 7), 'row: skip only')
    r = rowFor(f.list, 2318)
    assert(r.strike.shown and r.name.text == 'Light Leather', 'strike kept inside the group')
    r.plus.scripts.OnClick(r.plus)
    assert(p1.selected[2318] and not M.Folded('p1', 'items', 7))
    r = rowFor(f.list, 2318); r.minus.scripts.OnClick(r.minus)
    assert(p1.ignored[2318] and not p1.selected[2318] and not M.Folded('p1', 'items', 7))
    f.tabIgnored.scripts.OnClick(f.tabIgnored)
    r = rowFor(f.list, 2318); r.action.scripts.OnClick(r.action)          -- Restore
    assert(not p1.ignored[2318] and not M.Folded('p1', 'ignored', 7))
    M.SetView('items')
    r = rowFor(f.list, 4306); r.iconHit.scripts.OnClick(r.iconHit)
    assert(not M.Skipped(4306, 'p1') and not M.Folded('p1', 'items', 7), 'icon: nothing')
    M.ToggleSkip(2318, 'p1')
end)

check('reused rows: header and item looks never leak (fold, scroll, list switch)', function()
    reset()
    M.ToggleSkip(3371, 'p1')
    assert(f.list.rows[2].strike.shown)                       -- 3371 under Konsumpcyjne
    local h = header(f.list, 'Konsumpcyjne'); h.scripts.OnClick(h)
    -- row 2 is now the Materiały header: no strike, no item controls; row 3 an item with its icon
    local r2, r3 = f.list.rows[2], f.list.rows[3]
    assert(r2.group and not r2.strike.shown and not r2.plus.shown and r2.arrow.shown and not r2.icon.shown)
    assert(r3.data and r3.data.id == 4306 and r3.icon.shown and not r3.arrow.shown and r3.plus.shown and not r3.strike.shown)
    h = header(f.list, 'Konsumpcyjne'); h.scripts.OnClick(h)
    f.tabIgnored.scripts.OnClick(f.tabIgnored)
    for _, r in ipairs(f.list.rows) do if r.shown and r.data then assert(r.action.shown and not r.plus.shown and not r.arrow.shown) end end
    M.SetView('items'); M.ToggleSkip(3371, 'p1')
end)

check('folding recalculates the rows and the scroll range', function()
    reset()
    for i = 1, 30 do bags[3][i] = {id = 20000 + i, n = 1}; names[20000 + i] = ('Cloth %02d'):format(i); cached[20000 + i] = true; classOf[20000 + i] = 7 end
    M.RefreshFrame()
    local L = f.list
    assert(#L.display == 2 + 1 + 33 and L.track.shown, 'long list scrolls')
    L.scripts.OnMouseWheel(L, -100)
    assert(L.offset == #L.display - L.visible)
    local h; for _, r in ipairs(L.rows) do if r.shown and r.group and r.group.key == 7 then h = r end end
    if not h then L.scripts.OnMouseWheel(L, 100); h = header(L, 'Materiały') end
    h.scripts.OnClick(h)
    assert(#L.display == 3 and L.offset == 0 and not L.track.shown and not L.thumb.shown, 'folded: fits, no scroll bar')
    assert(shown(L) == '[Konsumpcyjne 1],3371,[Materiały 33+]', shown(L))
    h = header(L, 'Materiały'); h.scripts.OnClick(h)
    assert(#L.display == 36 and L.track.shown)
    resetBags(); M.RefreshFrame()
end)

check('logo and title open the Mailer settings for the picked profile; tooltip; drag is not a click', function()
    reset()
    M.SelectProfile('p2')
    opened = nil
    local head = f.head
    assert(head and head.parent == f and head.w <= f.w - 6 - 34 + 1, 'stops before the close button')
    head.scripts.OnEnter(head)
    assert(GameTooltip.text == 'Open Mailer settings')
    head.scripts.OnMouseDown(head); head.scripts.OnClick(head)
    assert(opened == 'mailer' and page.view == 'main' and page.profileId == 'p2' and page.main.shown, 'settings of Tailor')
    assert(M.frame:IsShown(), 'the Mailer window stays open')
    -- a drag never opens the settings: unlocked (1.4.0) the Mailer window moves, locked the mail window when it can
    opened = nil
    local moved, own = false, false
    f.StartMoving = function() own = true end
    head.scripts.OnMouseDown(head); head.scripts.OnDragStart(head); head.scripts.OnDragStop(head); head.scripts.OnClick(head)
    assert(opened == nil and own, 'unlocked drag: the Mailer window moves, no settings')
    f.StartMoving = nil
    M.SetLocked(true)
    MailFrame.IsMovable = function() return true end
    MailFrame.StartMoving = function() moved = true end
    head.scripts.OnMouseDown(head); head.scripts.OnDragStart(head); head.scripts.OnDragStop(head); head.scripts.OnClick(head)
    assert(opened == nil and moved, 'drag: no settings')
    M.SetLocked(false)
    local cx = 0
    GetCursorPosition = function() return cx, 0 end
    head.scripts.OnMouseDown(head); cx = 30; head.scripts.OnClick(head)
    assert(opened == nil, 'the cursor moved between down and up: not a click')
    cx = 0; head.scripts.OnMouseDown(head); head.scripts.OnClick(head)
    assert(opened == 'mailer', 'a plain click still works after a drag')
    GetCursorPosition = nil; MailFrame.IsMovable = nil; MailFrame.StartMoving = nil
    -- the close button is its own button
    opened = nil
    f.close.scripts.OnClick(f.close)
    assert(not f:IsShown() and opened == nil)
    M.ShowFrame(); M.SelectProfile('p1')
end)

if failed > 0 then error(failed .. ' test(s) failed') end
print('all tests passed')
