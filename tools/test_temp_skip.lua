-- tools/test_temp_skip.lua: 1.2.0 temporary skips on Items (click a row) and the green + / red -
-- (mocked WoW API like test_send_mode.lua; run from the repository root)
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
NgcFarm = {Prices = {Market = function(id) return ({[2589] = 10, [4306] = 50, [2318] = 30, [3371] = 1})[id] end}}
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

-- Banker: All except ignored (Silverleaf ignored). Tailor: Selected items only (silk, linen).
local function setup()
    return {goldOnly = false, refill = false,
        recipients = {version = 2, nextId = 3, default = 'p1', order = {'p1', 'p2'}, migrated = {},
            profiles = {p1 = {id = 'p1', name = 'Banker', character = 'Ngc Bank', realm = '', mode = 'ignored', ignored = ids({765}), selected = {}},
                p2 = {id = 'p2', name = 'Tailor', character = 'Szczur Jajcaty', realm = '', mode = 'selected', ignored = {}, selected = ids({4306, 2589})}}}}
end
db.mailer = setup(); reload()
event('MAIL_SHOW')
local f = M.MailboxFrame(); M.ShowFrame()
local function rowFor(list, id) for _, r in ipairs(list.rows) do if r.shown and r.data and r.data.id == id then return r end end end
local function has(id) return rowFor(f.list, id) ~= nil end
local function click(id) local r = rowFor(f.list, id); assert(r, 'row ' .. id); r.scripts.OnClick(r); return r end
local function runFill() for _ = 1, 30 do if not M.Filling() then break end; event('MAIL_SEND_INFO_UPDATE') end end
local function attachedIds() local t = {}; for _, a in pairs(attached) do t[a.id] = (t[a.id] or 0) + 1 end; return t end
local function stackIds(stacks) local t = {}; for _, q in ipairs(stacks) do t[q.id] = (t[q.id] or 0) + 1 end; return t end
local function lists(p) local s, i = {}, {}; for id in pairs(p.selected) do s[#s + 1] = id end; for id in pairs(p.ignored) do i[#i + 1] = id end
    table.sort(s); table.sort(i); return table.concat(s, ',') .. '|' .. table.concat(i, ',') end
local function lastLine() local l = GameTooltip.lines or {}; return l[#l] end
local function hasKey(t, pat, seen)
    seen = seen or {}
    if type(t) ~= 'table' or seen[t] then return false end
    seen[t] = true
    for k, v in pairs(t) do
        if type(k) == 'string' and k:lower():find(pat) then return true end
        if hasKey(v, pat, seen) then return true end
    end
    return false
end
local function reset() M.ResetSkips(); clearMail(); M.SelectProfile('p1'); M.SetView('items'); M.message = nil; M.RefreshFrame() end

check('a click on the row skips every stack of the item id; struck through, still listed; lists unchanged', function()
    reset()
    local before = lists(M.Profile('p1')) .. lists(M.Profile('p2'))
    local _, stacks0 = M.Scan('p1')
    assert(stackIds(stacks0)[2589] == 2, 'two linen stacks qualify')
    local r = click(2589)
    assert(M.Skipped(2589, 'p1') and has(2589), 'still on Items')
    r = rowFor(f.list, 2589)
    assert(r.skipped and r.strike.shown and r.name.text == 'Linen Cloth', 'grey, plain name, struck through')
    local _, stacks, info = M.Scan('p1')
    assert(stackIds(stacks)[2589] == nil, 'no linen stack queued')
    assert(info.skipped == 1, 'counted as skipped')
    assert(lists(M.Profile('p1')) .. lists(M.Profile('p2')) == before, 'Selected / Ignored untouched')
    r.scripts.OnEnter(r); assert(lastLine() == M.INCLUDE_TIP, tostring(lastLine()))
    local other = rowFor(f.list, 4306); other.scripts.OnEnter(other); assert(lastLine() == M.SKIP_TIP)
    assert(M.SKIP_TIP == 'Click to skip until this window is closed.' and M.INCLUDE_TIP == 'Click to include again.')
    click(2589)
    r = rowFor(f.list, 2589)
    assert(not M.Skipped(2589, 'p1') and not r.skipped and not r.strike.shown, 'second click includes it again')
    assert(stackIds((select(2, M.Scan('p1'))))[2589] == 2)
end)

check('bag refresh, tab switch and Fill Mail keep the choice; nothing saved', function()
    reset()
    click(2318)
    event('BAG_UPDATE'); event('BAG_UPDATE_DELAYED'); M.RefreshAll()
    assert(M.Skipped(2318, 'p1') and rowFor(f.list, 2318).strike.shown, 'after a bag refresh')
    f.tabIgnored.scripts.OnClick(f.tabIgnored); f.tabItems.scripts.OnClick(f.tabItems)
    assert(M.Skipped(2318, 'p1') and rowFor(f.list, 2318).strike.shown, 'after switching tabs')
    M.Fill(); runFill()
    assert(not attachedIds()[2318], 'Fill Mail left it out')
    assert(M.Skipped(2318, 'p1'), 'after Fill Mail')
    assert(not hasKey(db.mailer, 'skip'), 'not in SavedVariables')
    assert(not M.Profile('p1').selected[2318] and not M.Profile('p1').ignored[2318])
end)

check('each recipient profile has its own skips, kept while switching recipients', function()
    reset()
    click(4306)                                            -- Banker skips silk
    M.SelectProfile('p2')
    assert(has(4306) and not rowFor(f.list, 4306).strike.shown and not M.Skipped(4306, 'p2'), 'Tailor still sends silk')
    click(2589)                                            -- Tailor skips linen
    M.SelectProfile('p1')
    assert(M.Skipped(4306, 'p1') and not M.Skipped(2589, 'p1') and rowFor(f.list, 4306).strike.shown and not rowFor(f.list, 2589).strike.shown)
    M.SelectProfile('p2')
    assert(M.Skipped(2589, 'p2') and not M.Skipped(4306, 'p2'))
    M.SelectProfile('p1')
end)

check('closing and opening the window again resets every skip (x, NgcFarm tab, mailbox closed)', function()
    reset()
    click(4306); M.SelectProfile('p2'); click(2589); M.SelectProfile('p1')
    M.HideFrame()                                          -- the x / the NgcFarm tab
    assert(not M.Skipped(4306, 'p1') and not M.Skipped(2589, 'p2') and M.SkippedCount('p1') == 0)
    M.ShowFrame()
    assert(not rowFor(f.list, 4306).strike.shown)
    click(4306)
    f.shown = false; event('MAIL_CLOSED')                  -- the mailbox closes: the frame went with MailFrame
    assert(not M.Skipped(4306, 'p1'), 'reset when the mailbox closes')
    event('MAIL_SHOW'); M.ShowFrame()
    assert(not rowFor(f.list, 4306).strike.shown and M.SkippedCount('p1') == 0)
    -- the Mailer page still open: the session goes on; the last Mailer window closing ends it
    local page = CreateFrame('Frame'); registered.Build(page, NgcFarmAPI)
    click(4306)
    M.HideFrame()
    assert(M.Skipped(4306, 'p1'), 'the page is still open')
    page:Hide(); M.WindowClosed()                          -- page OnHide
    assert(not M.Skipped(4306, 'p1'))
    M.page = nil
    M.ShowFrame()
end)

check('+ and - move the item between the lists: no duplicates, the send mode stays', function()
    reset()
    local p1, p2 = M.Profile('p1'), M.Profile('p2')
    local r = rowFor(f.list, 2318)
    r.plus.scripts.OnClick(r.plus)
    assert(p1.selected[2318] and not p1.ignored[2318] and p1.mode == 'ignored')
    r = rowFor(f.list, 2318)
    assert(not r.plus.active and r.minus.active, 'already on Selected: + inactive')
    r.plus.scripts.OnClick(r.plus); assert(M.AddToSelected(2318, 'p1'))
    assert(count(p1.selected) == 1, 'no duplicate')
    r.minus.scripts.OnClick(r.minus)
    assert(p1.ignored[2318] and not p1.selected[2318] and p1.mode == 'ignored' and not has(2318), 'moved to Ignored, gone from Items')
    assert(M.AddToIgnored(2318, 'p1') and count(p1.ignored) == 2)
    assert(M.AddToSelected(765, 'p1') and p1.selected[765] and not p1.ignored[765], 'from Ignored to Selected')
    M.Unselect(765, 'p1'); M.Unignore(2318, 'p1'); M.Ignore({id = 765, name = 'Silverleaf'}, 'p1')
    -- Selected mode: - takes it off Selected, onto Ignored; mode unchanged
    M.SelectProfile('p2')
    r = rowFor(f.list, 4306)
    assert(not r.plus.active and r.minus.active)
    r.minus.scripts.OnClick(r.minus)
    assert(p2.ignored[4306] and not p2.selected[4306] and p2.mode == 'selected' and not has(4306))
    assert(M.AddToSelected(4306, 'p2') and p2.selected[4306] and not p2.ignored[4306] and has(4306))
    assert(lists(p2) == '2589,4306|')
    -- an inactive pictogram does nothing
    r = rowFor(f.list, 4306); r.plus.scripts.OnClick(r.plus)
    assert(lists(p2) == '2589,4306|')
    M.SelectProfile('p1')
end)

check('clicks stay apart: row = skip only; + / - = list only; icon = no action', function()
    reset()
    local p1 = M.Profile('p1')
    local before = lists(p1)
    click(3371)
    assert(M.Skipped(3371, 'p1') and lists(p1) == before, 'the row click changed no list')
    local r = rowFor(f.list, 4306)
    r.plus.scripts.OnClick(r.plus)
    assert(p1.selected[4306] and not M.Skipped(4306, 'p1'), '+ did not skip')
    r = rowFor(f.list, 4306)
    r.iconHit.scripts.OnClick(r.iconHit)
    assert(not M.Skipped(4306, 'p1') and p1.selected[4306] and not p1.ignored[4306], 'icon: nothing')
    r.iconHit.scripts.OnEnter(r.iconHit)
    assert(lastLine() ~= M.SKIP_TIP and lastLine() ~= M.INCLUDE_TIP, 'icon tooltip: the item, no skip hint')
    M.Unselect(4306, 'p1')
end)

check('adding to Selected keeps a temporary skip (the skip still wins)', function()
    reset()
    click(4306)
    local r = rowFor(f.list, 4306); r.plus.scripts.OnClick(r.plus)
    assert(M.Profile('p1').selected[4306] and M.Skipped(4306, 'p1') and rowFor(f.list, 4306).strike.shown)
    M.Unselect(4306, 'p1')
    -- Selected mode: put on Selected while skipped -> listed struck through, never queued
    M.SelectProfile('p2')
    M.ToggleSkip(2318, 'p2')
    assert(M.AddToSelected(2318, 'p2') and has(2318) and rowFor(f.list, 2318).strike.shown)
    M.Fill(); runFill()
    assert(not attachedIds()[2318] and attachedIds()[4306] == 1 and attachedIds()[2589] == 2)
    M.Unselect(2318, 'p2')
    M.SelectProfile('p1')
end)

check('both send modes: the right list and the skips', function()
    reset()
    click(2589)
    M.Fill(); runFill()
    local got = attachedIds()
    assert(got[4306] == 1 and got[2318] == 1 and got[3371] == 1, 'All except ignored')
    assert(not got[2589] and not got[765] and not got[5000] and not got[6948], 'skipped / ignored / not mailable left out')
    clearMail()
    M.SelectProfile('p2'); click(4306)
    M.Fill(); runFill()
    got = attachedIds()
    assert(got[2589] == 2 and not got[4306] and not got[2318] and not got[3371], 'Selected only, minus the skip')
    M.SelectProfile('p1')
end)

check('item count, stacks and Total = the real queue (skipped items left out)', function()
    reset()
    click(2318); click(3371)
    local list, stacks, info = M.Scan('p1')
    assert(#list == 4 and info.items == 2 and info.skipped == 2 and #stacks == 3, #list .. ' ' .. info.items .. ' ' .. #stacks)
    local value = 0
    for id, n in pairs(stackIds(stacks)) do
        assert(id == 4306 or id == 2589)
        value = value + (id == 4306 and 20 * 50 or 0)
    end
    value = value + 27 * 10
    assert(info.value == value and info.value == 1270, tostring(info.value))
    assert(f.total.text:find('AH: 1270c', 1, true) and not f.total.text:find('partial', 1, true), f.total.text)
    assert(f.status.text:find('2 items, 3 stacks to mail, 2 skipped', 1, true), f.status.text)
    M.Fill(); runFill()
    local got = attachedIds()
    assert(got[4306] == 1 and got[2589] == 2 and not got[2318] and not got[3371], 'the mail = the queue')
    clearMail()
end)

check('changes while Fill Mail runs: the queue follows; nothing goes by old settings', function()
    reset()
    local timers = {}
    C_Timer = {After = function(_, fn) timers[#timers + 1] = fn end}
    local function step() local fn = table.remove(timers, 1); if fn then fn() end; return fn ~= nil end
    M.Fill()
    assert(M.Filling() and attachedCount() == 1 and attachedIds()[4306] == 1, 'silk first (most valuable)')
    M.ToggleSkip(2318, 'p1')                              -- skip during the run
    local queued = stackIds(M._fill.queue)
    assert(not queued[2318] and queued[2589] == 2, 'queue made again without it')
    M.AddToIgnored({id = 3371, name = 'Empty Vial'}, 'p1')  -- ignored during the run
    assert(not stackIds(M._fill.queue)[3371])
    -- a rule changed behind the queue's back is still caught right before attaching
    M.Profile('p1').ignored[2589] = {name = 'Linen Cloth'}
    for _ = 1, 20 do if not step() then break end end
    local got = attachedIds()
    assert(not got[2318] and not got[3371] and not got[2589] and got[4306] == 1, 'nothing by the old settings')
    assert(not M.Filling())
    M.Unignore(2589, 'p1'); M.Unignore(3371, 'p1'); M.ToggleSkip(2318, 'p1')
    -- recipient changed on the draft: stops; another profile cannot be picked while it runs
    clearMail(); timers = {}
    M.Fill()
    assert(not M.SelectProfile('p2'), 'recipient locked while it runs')
    SendMailNameEditBox:SetText('Someone Else')
    for _ = 1, 20 do if not step() then break end end
    assert(attachedCount() == 1 and M.message:find('the recipient was changed', 1, true), M.message)
    -- send mode changed: stops
    clearMail(); timers = {}
    M.Fill(); M.SetMode('p1', 'selected')
    for _ = 1, 20 do if not step() then break end end
    assert(attachedCount() == 1 and M.message:find('the send mode changed', 1, true))
    M.SetMode('p1', 'ignored')
    -- newly allowed during the run: + in Selected mode puts it in the waiting queue
    clearMail(); timers = {}
    M.SelectProfile('p2'); M.Fill()
    M.AddToSelected(2318, 'p2')
    assert(stackIds(M._fill.queue)[2318] == 1, 'the queue took the new item')
    for _ = 1, 20 do if not step() then break end end
    assert(attachedIds()[2318] == 1)
    M.Unselect(2318, 'p2'); M.SelectProfile('p1')
    C_Timer = nil
    clearMail()
end)

check('stacks already in the mail stay there when the item is skipped or ignored afterwards', function()
    reset()
    local timers = {}
    C_Timer = {After = function(_, fn) timers[#timers + 1] = fn end}
    M.Fill()
    local fn = table.remove(timers, 1); fn()              -- silk and leather attached
    assert(attachedIds()[4306] == 1 and attachedIds()[2318] == 1)
    M.ToggleSkip(4306, 'p1'); M.AddToIgnored({id = 2318, name = 'Light Leather'}, 'p1')
    for _ = 1, 20 do fn = table.remove(timers, 1); if not fn then break end; fn() end
    local got = attachedIds()
    assert(got[4306] == 1 and got[2318] == 1, 'attachments untouched')
    assert(got[2589] == 2 and got[3371] == 1, 'the rest went on')
    M.Unignore(2318, 'p1')
    C_Timer = nil
    clearMail()
end)

check('reused rows: no strike or grey carried over to another item (sort, scroll, profile)', function()
    reset()
    assert(f.list.rows[2].data.id == 4306, 'row 1 is the group header')
    click(4306)
    assert(f.list.rows[2].strike.shown)
    M.ToggleSort()                                        -- by name: row 2 shows Empty Vial now
    assert(f.list.rows[2].data.id == 3371 and not f.list.rows[2].strike.shown and not f.list.rows[2].skipped)
    assert(rowFor(f.list, 4306).strike.shown)
    M.ToggleSort()
    M.SelectProfile('p2')
    for _, r in ipairs(f.list.rows) do if r.shown then assert(not r.strike.shown, 'other profile: nothing struck') end end
    M.SelectProfile('p1')
    -- the rule tab reuses the same rows: never struck there
    f.tabIgnored.scripts.OnClick(f.tabIgnored)
    for _, r in ipairs(f.list.rows) do if r.shown and r.data then assert(not r.strike.shown and not r.plus.shown and r.action.shown) end end
    f.tabItems.scripts.OnClick(f.tabItems)
    -- layout: + and - right of the price, never over it; long names cut before the count
    local r = f.list.rows[2]
    local valueRight = r.value.point[2] + r.value.w
    assert(valueRight <= r.w - 44, 'price ends before the pictograms: ' .. valueRight .. ' / ' .. r.w)
    assert(r.name.w + 28 <= r.count.point[2], 'name ends before the count')
end)

check('the module page Items: same skips and + / - for the profile picked there', function()
    reset()
    local page = CreateFrame('Frame'); registered.Build(page, NgcFarmAPI)
    M.PageProfile('p1'); page.tabItems.scripts.OnClick(page.tabItems)
    local r = rowFor(page.itemsList, 2318); r.scripts.OnClick(r)
    assert(M.Skipped(2318, 'p1') and rowFor(f.list, 2318).strike.shown, 'same session state in the mailbox window')
    assert(page.itemsHint.text:find('1 skipped', 1, true), page.itemsHint.text)
    r = rowFor(page.itemsList, 2318); r.minus.scripts.OnClick(r.minus)
    assert(M.Profile('p1').ignored[2318] and M.Skipped(2318, 'p1'))
    M.Unignore(2318, 'p1')
    M.page = nil
end)

if failed > 0 then error(failed .. ' test(s) failed') end
print('all tests passed')
