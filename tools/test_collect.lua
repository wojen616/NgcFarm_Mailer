-- tools/test_collect.lua: 1.4.0 window memory, Collect All / from Alts + Stop, My characters, summaries,
-- expiring mail, favorites and send rules (mocked WoW API like test_groups.lua; run from the repository root)
local noop = function() end
local F = {}
local FM = {__index = function(_, k) return F[k] or (type(k) == 'string' and k:match('^%u') and noop) or nil end}
function F:SetScript(k, v) self.scripts[k] = v end
local shiftFrame
function F:RegisterEvent(e)
    self.events[e] = true
    if e == 'MODIFIER_STATE_CHANGED' then shiftFrame = self end
end
function F:SetSize(w, h) self.w, self.h = w, h end
function F:SetWidth(w) self.w = w end
function F:GetWidth() return self.w end
function F:GetHeight() return self.h end
function F:SetPoint(...) self.point = {...} end
function F:Show() self.shown = true end
function F:Hide() self.shown = false end
function F:IsShown() return self.shown end
function F:SetText(t) self.text = t end
function F:SetWordWrap(v) self.wordWrap = v end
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
function GameTooltip:SetOwner(owner) self.owner, self.lines = owner, {} end
function GameTooltip:IsOwned(owner) return self.owner == owner end
UIParent = CreateFrame('Frame', 'UIParent'); UIParent.right = 1920
NUM_BAG_SLOTS = 4
ATTACHMENTS_MAX_SEND = 12
NUM_REAGENTBAG_SLOTS = 1                                    -- bag 5: the reagent bag (Empty Vial)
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

-- Inbox 1.4.0: like the game (WoW Forever MailFrame.lua): GetInboxItem gives name, itemID, texture, count;
-- days left; GM flag; more mail on the server. deferred: the server answers later (serve()), and
-- C_Mail.IsCommandPending is true meanwhile.
local serverMore, deferred, queue, takeLog = 0, false, {}, {}
function GetInboxNumItems() return #inbox, #inbox + serverMore end
function GetInboxHeaderInfo(i)
    local m = inbox[i]
    if not m then return nil end
    local n = 0
    for _ in pairs(m.items) do n = n + 1 end
    return nil, nil, m.sender, m.subject, m.money or 0, m.cod or 0, m.days or 30, n, false, false, false, true, m.gm or false
end
local function itemAt(m, a) local it = m and m.items[a]; if not it then return nil end; if type(it) == 'table' then return it.id, it.n end; return it, 1 end
function GetInboxItem(i, a) local id, n = itemAt(inbox[i], a); if not id then return nil end; return names[id], id, 100 + id, n, 1, true end
function InboxItemCanDelete(i) return inbox[i] and inbox[i].deletes or false end
local function apply(op)
    local idx
    for i, m in ipairs(inbox) do if m == op.mail then idx = i end end
    if not idx then return end
    local m = op.mail
    if op.kind == 'money' then m.money = 0 else m.items[op.a] = nil; freeSlots = freeSlots - 1 end
    if (m.money or 0) == 0 and next(m.items) == nil then table.remove(inbox, idx) end
end
function TakeInboxMoney(i)
    local m = inbox[i]
    takeLog[#takeLog + 1] = 'money:' .. tostring(m and m.sender)
    if not takeWorks then return end
    local op = {kind = 'money', mail = m}
    if deferred then queue[#queue + 1] = op else apply(op) end
end
function TakeInboxItem(i, a)
    local m = inbox[i]
    takeLog[#takeLog + 1] = 'item:' .. tostring(m and m.sender) .. ':' .. a
    if not takeWorks then return end
    local op = {kind = 'item', mail = m, a = a}
    if deferred then queue[#queue + 1] = op else apply(op) end
end
C_Mail = {IsCommandPending = function() return #queue > 0 end}
local function serve() local op = table.remove(queue, 1); if op then apply(op) end end
local function evt(name, ...) M._events.scripts.OnEvent(M._events, name, ...) end
local chatLines = {}
DEFAULT_CHAT_FRAME = {AddMessage = function(_, msg) chatLines[#chatLines + 1] = msg end}
ERR_INV_FULL, ERR_ITEM_MAX_COUNT = 'Inventory is full.', 'You can\'t carry any more of those items.'
UIParent.w, UIParent.h = 1920, 1080
function UIParent:GetTop() return self.h end

local function setup()
    return {goldOnly = false, refill = false,
        history = {{to = 'Nix Bank', from = 'Crumb-Bell', stacks = 1, items = {}, value = 1, gold = 0, t = 1},
            {to = 'Nix Bank', from = 'Krzysiek-', stacks = 1, items = {}, value = 1, gold = 0, t = 2}},
        recipients = {version = 2, nextId = 3, default = 'p1', order = {'p1', 'p2'}, migrated = {},
            profiles = {p1 = {id = 'p1', name = 'Banker', character = 'Nix Bank', realm = '', mode = 'ignored', ignored = {}, selected = {}},
                p2 = {id = 'p2', name = 'Tailor', character = 'Szczur Jajcaty', realm = '', mode = 'selected', ignored = {}, selected = ids({4306})}}}}
end
db.mailer = setup(); db.mailer.frameOpen = true; reload()
local page
NgcFarmAPI.Open = function(id)
    opened = id
    if not page then page = CreateFrame('Frame'); registered.Build(page, NgcFarmAPI) end
    page.shown = true
    return true
end
login('Nix', 'Farmer', '')
evt('PLAYER_LOGIN')
evt('MAIL_SHOW'); evt('MAIL_INBOX_UPDATE')
local f = M.frame
local function idle() return not M.Collecting() end
local function runAll(name) for _ = 1, 80 do if idle() then break end; evt(name or 'MAIL_INBOX_UPDATE') end; assert(idle(), 'collection finished') end

-- 1. Window memory ------------------------------------------------------------------------------
check('window: open state per character from the 1.3 switch; restored when a mailbox opens', function()
    assert(f and f:IsShown(), 'frameOpen = true in 1.3: open for this character')
    assert(db.mailer.windows['Nix-Farmer'].open == true)
    evt('MAIL_CLOSED')
    assert(db.mailer.windows['Nix-Farmer'].open == true, 'the mailbox closing never saves "closed"')
    f:Hide()                                                     -- the game hides it with the mailbox
    reload(); login('Nix', 'Farmer', ''); evt('MAIL_SHOW')
    f = M.frame
    assert(f and f:IsShown(), 'after /reload: back at the next mailbox')
end)

check('window: x and the NgcFarm tab close it for next time, Escape does not; another character has its own state', function()
    f.close.scripts.OnClick(f.close)
    assert(not f:IsShown() and M.WinState().open == false)
    evt('MAIL_CLOSED'); evt('MAIL_SHOW')
    assert(not f:IsShown(), 'closed by x: stays closed')
    M.tab.scripts.OnClick(M.tab, 'LeftButton')
    assert(f:IsShown() and M.WinState().open == true, 'the tab opens it (remembered)')
    f.scripts.OnKeyDown(f, 'A')
    assert(f:IsShown(), 'other keys do nothing')
    f.scripts.OnKeyDown(f, 'ESCAPE')
    assert(not f:IsShown() and M.WinState().open == true, 'Escape closes the Mailer window first, not remembered')
    evt('MAIL_CLOSED'); evt('MAIL_SHOW')
    assert(f:IsShown(), 'left with Escape: back at the next mailbox')
    M.tab.scripts.OnClick(M.tab, 'LeftButton')
    assert(not f:IsShown() and M.WinState().open == false, 'the tab closes it (remembered)')
    M.tab.scripts.OnClick(M.tab, 'LeftButton'); M.tab.scripts.OnClick(M.tab, 'LeftButton')
    assert(not f:IsShown() and M.WinState().open == false, 'the tab toggles it')
    evt('MAIL_CLOSED'); login('Nix', 'Bank'); evt('MAIL_SHOW')
    assert(f:IsShown() and db.mailer.windows['Nix-Bank'].open == true, 'Nix Bank: its own state (from 1.3: open)')
    assert(db.mailer.windows['Nix-Farmer'].open == false)
    evt('MAIL_CLOSED'); login('Nix', 'Farmer'); evt('MAIL_SHOW')
    M.ShowFrame('user'); evt('MAIL_INBOX_UPDATE')
end)

check('window: drag moves it (unlocked), position saved per character, kept on screen, Reset position', function()
    local head = f.head
    f.GetLeft = function() return 600 end
    f.GetTop = function() return 700 end
    f.StartMoving = function() f.moving = true end
    head.scripts.OnMouseDown(head); head.scripts.OnDragStart(head); head.scripts.OnDragStop(head)
    local w = M.WinState()
    assert(f.moving and w.x == 600 and w.y == 700, ('saved %s %s'):format(tostring(w.x), tostring(w.y)))
    M.Layout()
    assert(f.point[1] == 'TOPLEFT' and f.point[2] == UIParent and f.point[4] == 600 and f.point[5] == 700, 'restored there')
    -- a smaller screen (resolution change): moved in, the saved value kept
    UIParent.w, UIParent.h = 800, 600
    M.Layout()
    assert(f.point[4] == 800 - 338 and f.point[5] == 600, ('clamped %s %s'):format(f.point[4], f.point[5]))
    assert(w.x == 600 and w.y == 700, 'saved position unchanged')
    UIParent.w, UIParent.h = 1920, 1080
    assert(M.ClampPosition(-50, 2000, 300, 400, 1000, 800) == 0 and select(2, M.ClampPosition(-50, 2000, 300, 400, 1000, 800)) == 800)
    assert(select(2, M.ClampPosition(10, 100, 300, 400, 1000, 800)) == 400, 'the bottom edge stays on screen')
    -- locked: the drag does not move the Mailer window
    f.moving = nil
    page = page or (NgcFarmAPI.Open('mailer') and page)
    M.Refresh()
    page.lock:SetChecked(true); page.lock.scripts.OnClick(page.lock)
    assert(M.Locked() and w.locked == true)
    head.scripts.OnMouseDown(head); head.scripts.OnDragStart(head); head.scripts.OnDragStop(head)
    assert(not f.moving, 'locked')
    page.lock:SetChecked(false); page.lock.scripts.OnClick(page.lock)
    page.resetPos.scripts.OnClick(page.resetPos)
    assert(w.x == nil and f.point[2] == MailFrame, 'back beside the mail window')
    f.GetLeft, f.GetTop, f.StartMoving = nil, nil, nil
end)

-- 2. Collect All / Stop -----------------------------------------------------------------------
local function mails()
    return {
        {sender = 'Nix Bank', subject = 'NgcFarm 1', money = 1000, items = {[1] = {id = 2589, n = 20}, [3] = {id = 4306, n = 5}}},
        {sender = 'Guildie', subject = 'Hi', money = 250, items = {}},
        {sender = 'Crumb Bell', subject = 'NgcFarm 2', items = {[1] = {id = 765, n = 7}}},
        {sender = 'Scammer', subject = 'Pay', cod = 500, items = {[1] = 2589}},
        {sender = 'Blizzard', subject = 'Restored', gm = true, items = {[1] = 2318}},
    }
end

check('summary before collecting: messages, units (and stacks), gold; COD / GM apart; loading instead of zero', function()
    inbox = mails(); freeSlots = 40
    local s = M.InboxSummary('all')
    assert(s.mails == 3 and s.units == 32 and s.stacks == 3 and s.gold == 1250 and s.skipped.cod == 1 and s.skipped.gm == 1)
    assert(M.SummaryLine(s) == '3 messages · 32 items · 12s 50c', M.SummaryLine(s))
    local lines, sum, notes = M.CollectTooltip('all')
    assert(#sum == 1, '1.5: the summary line only (it already counts the items)')
    assert(table.concat(notes, '|'):find('1 COD message, 1 GM message', 1, true))
    M.inboxReady = false
    local saved = inbox; inbox = {}
    assert(M.SummaryLine(M.InboxSummary('all')) == 'Loading the mailbox…', 'not "Nothing" while the inbox is not read')
    inbox = saved; evt('MAIL_INBOX_UPDATE')
    -- alts: an unknown sender (not loaded yet) means loading, not zero
    inbox[3].sender = nil
    assert(M.InboxSummary('alts').loading == true)
    inbox[3].sender = 'Crumb Bell'
end)

check('Collect All: one request at a time; repeated events count once; result = what the game confirmed', function()
    inbox = mails(); freeSlots = 40; takeLog = {}; deferred = true; chatLines = {}
    local timers = {}
    C_Timer = {After = function(_, fn) timers[#timers + 1] = fn end}
    M.SetView('items')
    f.collectAll.scripts.OnClick(f.collectAll)
    assert(M.Collecting() and f.collectAll.text == 'Stop' and f.collectAlts.enabledFlag == false)
    assert(f.view == 'inbox', 'the Inbox tab shows the progress and the result')
    assert(#takeLog == 1 and #queue == 1, 'one request on its way')
    for _ = 1, 5 do evt('MAIL_INBOX_UPDATE') end
    assert(#takeLog == 1, 'nothing confirmed while the server has not answered')
    serve()
    for _ = 1, 5 do evt('MAIL_INBOX_UPDATE'); evt('BAG_UPDATE'); evt('PLAYER_MONEY') end   -- a burst of events
    local r = M._collect
    assert(r.units == 7 and r.stacks == 1 and r.full == 1, 'the first mail from the bottom (Crumb, 7 Silverleaf), counted once: ' .. r.units)
    for _ = 1, 200 do
        if idle() then break end
        local fn = table.remove(timers, 1)
        if #queue > 0 then serve(); evt('MAIL_INBOX_UPDATE') elseif fn then fn() else break end
    end
    assert(idle(), 'done')
    local res = M.LastCollect()
    assert(res.gold == 1250 and res.units == 32 and res.stacks == 3 and res.full == 3 and res.partial == 0, 'confirmed totals')
    assert(#inbox == 2 and inbox[1].cod == 500 and inbox[2].gm, 'COD and GM mail stay')
    assert(chatLines[#chatLines] == 'Mailer: collected 12s 50c, 32 items from 3 messages.', chatLines[#chatLines])
    local lines = table.concat(M.CollectLines(res), '|')
    assert(lines == 'Collected from all mail|Gold received: 12s 50c|Items received: 32 units across 3 stacks|Messages fully collected: 3|Skipped: 1 COD message, 1 GM message', lines)
    assert(f.collectAll.text == 'Collect All', 'idle again')
    deferred, C_Timer = false, nil
end)

check('Stop: no new request; the one on its way finishes ("Stopping…", not clickable); partial result, both buttons idle', function()
    inbox = mails(); freeSlots = 40; takeLog = {}; deferred = true; chatLines = {}
    M.Collect('all')
    assert(#takeLog == 1)
    f.collectAll.scripts.OnClick(f.collectAll)                  -- Stop
    assert(M.Collecting() and M.CollectStopping() and f.collectAll.text == 'Stopping…' and f.collectAll.enabledFlag == false)
    assert(f.collectAlts.enabledFlag == false and f.status.text:find('Stopping', 1, true), f.status.text)
    f.collectAll.scripts.OnClick(f.collectAll)                  -- a second click does nothing
    serve(); evt('MAIL_INBOX_UPDATE')
    assert(idle() and #takeLog == 1, 'no request after Stop: ' .. #takeLog)
    local res = M.LastCollect()
    assert(res.reason == 'stopped' and res.units == 7 and res.full == 1)
    local lines = table.concat(M.CollectLines(res), '|')
    assert(lines:find('Collect All: interrupted|Stopped early: you pressed Stop. Partial result below.|Items received: 7 units across 1 stack|Messages fully collected: 1', 1, true), lines)
    assert(chatLines[#chatLines]:find('Collect All stopped: you pressed Stop.', 1, true), chatLines[#chatLines])
    assert(f.collectAll.text == 'Collect All' and f.collectAll.enabledFlag == true and f.collectAlts.enabledFlag == true)
    -- Stop between two requests: at once
    deferred = false
    local timers = {}
    C_Timer = {After = function(_, fn) timers[#timers + 1] = fn end}
    M.Collect('all')                                             -- the first take is applied at once
    evt('MAIL_INBOX_UPDATE')                                     -- confirmed; the next step waits for its timer
    assert(M.Collecting() and M._collect.wait == nil)
    M.StopCollect()
    assert(idle() and M.LastCollect().reason == 'stopped')
    C_Timer = nil
end)

check('Collect from Alts: the same queue; Collect All becomes Stop, Alts waits; progress with the mode', function()
    inbox = mails(); freeSlots = 40; takeLog = {}; deferred = true
    assert(M.AltCount() >= 1, 'Crumb Bell from the history')
    M.AddMyCharacter('Nix Bank')
    f.collectAlts.scripts.OnClick(f.collectAlts)
    assert(M.CollectMode() == 'alts' and f.collectAll.text == 'Stop' and f.collectAlts.enabledFlag == false)
    assert(f.status.text == 'Collecting from alts: 0/2', f.status.text)
    f.collectAlts.scripts.OnClick(f.collectAlts)                 -- ignored while running
    assert(M.CollectMode() == 'alts' and #takeLog == 1)
    for _ = 1, 50 do if idle() then break end; serve(); evt('MAIL_INBOX_UPDATE') end
    assert(idle())
    for _, l in ipairs(takeLog) do assert(l:find('Nix Bank', 1, true) or l:find('Crumb Bell', 1, true), 'only alts: ' .. l) end
    assert(#inbox == 3 and inbox[1].sender == 'Guildie', 'Guildie, COD, GM stay')
    local res = M.LastCollect()
    assert(res.mode == 'alts' and res.full == 2 and res.units == 32 and res.gold == 1000)
    assert(M.CollectLines(res)[1] == 'Collected from alts')
    deferred = false
end)

check('indexes move: new mail on top, an emptied mail gone; every take is for the right mail', function()
    inbox = {{sender = 'A', subject = 'a', money = 100, items = {}}, {sender = 'B', subject = 'b', items = {[1] = 2589, [2] = 4306}},
        {sender = 'C', subject = 'c', money = 300, items = {[2] = {id = 2318, n = 3}}}}
    freeSlots = 40; takeLog = {}; deferred = true
    M.Collect('all')
    local n = 0
    for _ = 1, 50 do
        if idle() then break end
        serve(); n = n + 1
        if n == 2 then table.insert(inbox, 1, {sender = 'New', subject = 'n', money = 50, items = {}, days = 29}) end
        evt('MAIL_INBOX_UPDATE')
    end
    assert(idle() and #inbox == 0, #inbox .. ' left')
    assert(table.concat(takeLog, ',') == 'money:C,item:C:2,item:B:1,item:B:2,money:A,money:New', table.concat(takeLog, ','))
    local res = M.LastCollect()
    assert(res.full == 4 and res.gold == 450 and res.units == 5 and res.stacks == 3, 'progress grew with the new mail')
    deferred = false
end)

check('full bags (event or no free slot), unique item, refused take, closed mailbox: clear reason, no loop', function()
    inbox = {{sender = 'A', subject = 'a', items = {[1] = 2589, [2] = 4306}}}
    freeSlots = 40; takeLog = {}; deferred = true
    M.Collect('all')
    evt('UI_ERROR_MESSAGE', 3, ERR_INV_FULL)
    assert(idle() and M.LastCollect().reason == 'full' and #takeLog == 1)
    queue = {}
    -- no free slot before the take: no request at all
    freeSlots = 0; takeLog = {}
    inbox = {{sender = 'A', subject = 'a', items = {[1] = {id = 4306, n = 20}}}}         -- no stack it fits on either
    local ok, msg = M.Collect('all')
    assert(idle() and #takeLog == 0 and M.LastCollect().reason == 'full' and M.message:find('your bags are full', 1, true), M.message)
    -- unique item: that mail is left (skipped), the rest goes on
    freeSlots = 40; takeLog = {}
    inbox = {{sender = 'A', subject = 'a', money = 10, items = {}}, {sender = 'B', subject = 'b', items = {[1] = 6948}}}
    M.Collect('all')
    table.remove(queue, 1)                                       -- the server refuses it
    evt('UI_ERROR_MESSAGE', 5, ERR_ITEM_MAX_COUNT)
    for _ = 1, 20 do if idle() then break end; serve(); evt('MAIL_INBOX_UPDATE') end
    local res = M.LastCollect()
    assert(idle() and res.reason == nil and res.skipped.unique == 1 and res.gold == 10 and #inbox == 1, 'unique skipped, rest collected')
    assert(table.concat(M.CollectLines(res), '|'):find('Skipped: 1 message with a unique item you already carry', 1, true))
    -- MAIL_FAILED: that mail is skipped
    inbox = {{sender = 'B', subject = 'b', items = {[1] = 2589}}}; takeLog = {}
    M.Collect('all'); queue = {}
    evt('MAIL_FAILED', 2589)
    assert(idle() and M.LastCollect().skipped.failed == 1 and #takeLog == 1, 'no retry loop')
    -- closed mailbox
    inbox = {{sender = 'A', subject = 'a', money = 10, items = {}}}
    M.Collect('all')
    evt('MAIL_CLOSED')
    assert(idle() and M.LastCollect().reason == 'closed')
    assert(table.concat(M.CollectLines(M.LastCollect()), '|'):find('Stopped early: the mailbox was closed.', 1, true))
    queue = {}; deferred = false
    evt('MAIL_SHOW'); evt('MAIL_INBOX_UPDATE')
end)

check('the last result stays after the window closes and after /reload (per character); Inbox tab lists it', function()
    local res = M.LastCollect()
    f.close.scripts.OnClick(f.close); M.ShowFrame('user')
    assert(M.LastCollect() == res)
    reload(); login('Nix', 'Farmer', ''); evt('MAIL_SHOW'); evt('MAIL_INBOX_UPDATE')
    f, page = M.frame, nil                                       -- the page is built again by the new load
    assert(M.LastCollect() and M.LastCollect().reason == 'closed', 'saved for this character')
    M.SetView('inbox')
    local text = {}
    for _, l in ipairs(f.inboxView.lines) do if l.text and l.text ~= '' then text[#text + 1] = plain(l.text) end end
    text = table.concat(text, '|')
    assert(text:find('COLLECT|Collect All:', 1, true) and text:find('LAST COLLECTION', 1, true), text)
end)

-- 3. My characters -------------------------------------------------------------------------------
check('My characters: this character on login, history seeds yours, add / remove by hand; name + realm', function()
    local list = M.MyCharacters()
    local byLabel = {}
    for _, e in ipairs(list) do byLabel[e.label] = e end
    assert(byLabel['Nix Farmer'] and byLabel['Nix Farmer'].me and byLabel['Nix Farmer'].source == 'auto')
    assert(byLabel['Crumb Bell'] and byLabel['Crumb Bell'].source == 'history', 'from the history ("Crumb-Bell")')
    assert(not byLabel['Krzysiek'], '"Krzysiek-" (no surname) is not an identity')
    local ok, err = M.AddMyCharacter('Nix Bank')
    assert(not ok and err:find('already', 1, true), 'no duplicates')
    assert(M.AddMyCharacter('Ivy Farmer'))
    assert(M.SenderAlt('Ivy Farmer') == true and M.SenderAlt('Ivy') == false, 'the first name alone is not enough')
    assert(M.SenderAlt('Nix Farmer') == false, 'never yourself')
    local id = M.CharId('Ivy Farmer', '')
    assert(M.RemoveMyCharacter(id) and M.SenderAlt('Ivy Farmer') == false)
    assert(db.mailer.characters.list['nixfarmer@'], 'account-wide data')
end)

check('realms: the same name on another realm is another character', function()
    local saved = db.mailer.characters
    db.mailer.characters = nil
    login('Farmer', 'LivingFlame', 'Living Flame')
    assert(M.RegisterMe() and M.Me().id == 'farmer@livingflame')
    assert(M.AddMyCharacter('Banker') and M.AddMyCharacter('Banker-Firemaw'))
    assert(M.SenderAlt('Banker') == true and M.SenderAlt('Banker-Firemaw') == true)
    assert(M.SenderAlt('Banker-Gehennas') == false and M.SenderAlt('Bank') == false)
    local labels = {}
    for _, e in ipairs(M.MyCharacters()) do labels[#labels + 1] = e.label end
    assert(table.concat(labels, ',') == 'Banker-Firemaw,Banker-LivingFlame,Crumb-Bell,Farmer', table.concat(labels, ','))
    db.mailer.characters = saved
    login('Nix', 'Farmer', '')
end)

check('module page: My characters list, add, star = favorite, remove', function()
    NgcFarmAPI.Open('mailer')
    page.tabChars.scripts.OnClick(page.tabChars)
    assert(page.view == 'characters' and page.charsView:IsShown())
    local v = page.charsView
    v.mineEdit:SetText('Milo Farmer'); v.mineAdd.scripts.OnClick(v.mineAdd)
    local row
    for _, r in ipairs(v.mine) do if r.entry and r.entry.name == 'Milo Farmer' then row = r end end
    assert(row and row.info.text == 'Added by hand')
    row.star.scripts.OnClick(row.star)
    assert(M.IsFavorite(M.CharId('Milo Farmer', '')))
    v.favEdit:SetText('Kumpel Zgildii'); v.favAdd.scripts.OnClick(v.favAdd)
    assert(#M.Favorites() == 2 and M.Favorites()[2].name == 'Kumpel Zgildii')
    v.mineEdit:SetText('Bad1'); v.mineAdd.scripts.OnClick(v.mineAdd)
    assert(v.status.text:find('letters and spaces', 1, true), v.status.text)
    row.del.scripts.OnClick(row.del)
    assert(not M.IsMyCharacter(M.CharId('Milo Farmer', '')))
end)

-- 4. Favorites by "To:" ---------------------------------------------------------------------------
check('favorites button next to "To:": fills in the recipient only, never sends', function()
    local b = M.favButton
    assert(b and b.point[2] == SendMailNameEditBox, 'right of the recipient box')
    local sent = 0
    SendMail = function() sent = sent + 1 end
    SendMailNameEditBox:SetText('')
    b.scripts.OnClick(b)
    local menu = M.popup
    assert(menu and menu:IsShown())
    local texts = {}
    for _, r in ipairs(menu.rows) do if r.shown and r.entry then texts[#texts + 1] = r.entry.text end end
    assert(table.concat(texts, ',') == 'Favorites,Milo Farmer,Kumpel Zgildii,My characters,Crumb Bell,Nix Bank', table.concat(texts, ','))
    menu.rows[3].scripts.OnClick(menu.rows[3])
    assert(SendMailNameEditBox:GetText() == 'Kumpel Zgildii' and sent == 0 and not menu:IsShown())
    SendMail = nil; SendMailNameEditBox:SetText('')
end)

-- 5. Expiring mail -------------------------------------------------------------------------------
check('expiring mail: < 3 days, soonest first, time left; marked in the inbox list (option), no popup', function()
    inbox = {{sender = 'A', subject = 'old', money = 5, items = {}, days = 2.5, deletes = true},
        {sender = 'B', subject = 'new', items = {}, days = 20}, {sender = 'C', subject = 'soon', cod = 10, items = {[1] = 2589}, days = 0.25}}
    local exp = M.ExpiringMail()
    assert(#exp == 2 and exp[1].sender == 'C' and exp[2].sender == 'A')
    assert(M.TimeLeft(2.5) == '2d 12h' and M.TimeLeft(0.25) == '6h 0m' and M.TimeLeft(0.001) == '1m' and M.TimeLeft(0) == '<1m')
    INBOXITEMS_TO_DISPLAY = 3
    for i = 1, 3 do
        local row = CreateFrame('Frame', 'MailItem' .. i)
        local btn = CreateFrame('Button', 'MailItem' .. i .. 'Button'); btn.index = i
        CreateFrame('FontString', 'MailItem' .. i .. 'ExpireTime'):SetText('x')
    end
    M.PaintInboxHighlight()
    assert(MailItem1.ngcExpire.shown and not (MailItem2.ngcExpire and MailItem2.ngcExpire.shown) and MailItem3.ngcExpire.shown)
    assert(plain(MailItem1ExpireTime.text) == '2d 12h')
    M.SetView('inbox')
    local text = {}
    for _, l in ipairs(f.inboxView.lines) do if l.text and l.text ~= '' then text[#text + 1] = plain(l.text) end end
    text = table.concat(text, '|')
    assert(text:find('EXPIRING SOON: 2 messages under 3 days|6h 0m  C — soon, 1 item, COD (returned then)|2d 12h  A — old, 5c (deleted then)', 1, true), text)
    f.inboxView.expiry:SetChecked(false); f.inboxView.expiry.scripts.OnClick(f.inboxView.expiry)
    assert(M.ExpiryOn() == false and db.mailer.expiryHighlight == false and not MailItem1.ngcExpire.shown)
    M.SetExpiryOn(true)
end)

-- 6. Send rules ----------------------------------------------------------------------------------
local classOf = {[2589] = 7, [4306] = 7, [2318] = 7, [765] = 15, [3371] = 0, [6948] = 15, [5000] = 12, [2447] = 7}
C_Item.GetItemClassInfo = function(cid) return ({[0] = 'Konsumpcyjne', [7] = 'Materiały', [12] = 'Zadania', [15] = 'Różne'})[cid] end
local subOf = {[2589] = 5, [4306] = 5, [2318] = 6, [765] = 9, [2447] = 9}
C_Item.GetItemInfoInstant = function(id)
    local cid = classOf[id]
    if not cid then return nil end
    return id, 'type', 'sub', '', 100 + id, cid, subOf[id] or 0
end
classOf[765] = 7
C_Item.GetItemSubClassInfo = function(cid, sub) return cid == 7 and ({[5] = 'Cloth', [6] = 'Leather', [9] = 'Herb'})[sub] or nil end

check('send rules: most specific rule wins, one package per stack, keep = whole stacks, postage and mails', function()
    resetBags(); evt('MAIL_SHOW'); evt('MAIL_INBOX_UPDATE')
    assert(M.AddSendRule({classID = 7, subclassID = 5}, 'Nix Bank', 0))            -- cloth -> Nix Bank
    assert(M.AddSendRule(2589, 'Szczur Jajcaty', 10))                               -- linen (item) -> Szczur, keep 10
    assert(M.AddSendRule({classID = 7}, 'Crumb Bell', 0))                         -- all trade goods -> Crumb
    local ok, err = M.AddSendRule({classID = 7, subclassID = 5}, 'Crumb Bell', 0)
    assert(not ok and err:find('already', 1, true), 'one rule per condition')
    local plan = M.SendPlan()
    local byLabel = {}
    for _, p in ipairs(plan.packages) do byLabel[p.label] = p end
    local sz, bank, chl = byLabel['Szczur Jajcaty'], byLabel['Nix Bank'], byLabel['Crumb Bell']
    assert(plan.packages[1] == sz and plan.packages[2] == bank and plan.packages[3] == chl, 'item rule first, then subcategory, then category')
    assert(sz.units == 7 and #sz.stacks == 1 and sz.items[1].kept == 20, 'linen 27, keep 10: the 7-stack goes, 20 stay')
    assert(bank.units == 20 and #bank.stacks == 1 and bank.items[1].id == 4306, 'silk to Nix Bank (linen taken by the item rule)')
    assert(chl.units == 33 and #chl.stacks == 2, 'leather 15 + silverleaf 18; locked Peacebloom left out: ' .. chl.units)
    local seen = {}
    for _, p in ipairs(plan.packages) do for _, st in ipairs(p.stacks) do
        local k = st.bag .. ':' .. st.slot
        assert(not seen[k], 'a stack in two packages: ' .. k); seen[k] = true
    end end
    assert(chl.postage == 60 and chl.mails == 1 and M.PackageLine(chl):find('33 units in 2 stacks (2 items) · 1 mail · postage 60c', 1, true), M.PackageLine(chl))
    -- turned off: linen falls to the cloth rule
    local linen = M.SendRules()[2]
    M.ToggleSendRule(linen.id, false)
    bank = nil
    for _, p in ipairs(M.SendPlan().packages) do if p.label == 'Nix Bank' then bank = p end end
    assert(bank.units == 47 and #bank.stacks == 3, 'all cloth to Nix Bank: ' .. bank.units)
    M.ToggleSendRule(linen.id, true)
end)

check('send rules: recipient checks (yourself), Prepare mail fills Send Mail for the package, never sends', function()
    assert(M.AddSendRule(765, 'Nix Farmer', 0))                                      -- yourself: blocked
    local me
    for _, p in ipairs(M.SendPlan().packages) do if p.label == 'Nix Farmer' then me = p end end
    assert(me and me.blocked and me.blocked:find('This character is the recipient', 1, true))
    local ok, msg = M.FillPackage(me.id)
    assert(not ok and msg == me.blocked)
    M.RemoveSendRule(M.SendRules()[4].id)
    clearMail()
    local sent = 0
    SendMail = function() sent = sent + 1 end
    NgcFarmAPI.Open('mailer'); page.tabRules.scripts.OnClick(page.tabRules)
    local v = page.rulesView
    assert(v.rows[1].shown and v.pkgs[1].shown and v.pkgs[2].text.text:find('Nix Bank', 1, true), v.pkgs[2].text.text)
    v.pkgs[2].go.scripts.OnClick(v.pkgs[2].go)                                         -- Prepare mail: Nix Bank
    for _ = 1, 20 do if not M.Filling() then break end; evt('MAIL_SEND_INFO_UPDATE') end
    assert(not M.Filling() and SendMailNameEditBox:GetText() == 'Nix Bank' and attachedCount() == 1 and sent == 0)
    local a = attached[1]
    assert(bags[a.bag][a.slot].id == 4306, 'the silk stack')
    assert(M.message:find('Check the mail and press Send', 1, true), M.message)
    SendMail = nil; clearMail()
end)

check('send rules page: add a rule from a category and a recipient; keep; order; delete twice', function()
    local v = page.rulesView
    v.newCond = {classID = 7, subclassID = 9}
    v.toEdit:SetText('Nix Bank'); v.keepEdit:SetText('5')
    v.add.scripts.OnClick(v.add)
    local rules = M.SendRules()
    local herb = rules[#rules]
    assert(herb.kind == 'class' and herb.subclassID == 9 and herb.keep == 5 and herb.to.name == 'Nix Bank', page.rulesError)
    assert(M.RuleCondLabel(herb):find(': Herb$'), M.RuleCondLabel(herb))
    assert(M.MoveSendRule(herb.id, -1) and M.SendRules()[#rules - 1] == herb)
    M.Refresh()
    local row
    for _, r in ipairs(v.rows) do if r.rule == herb then row = r end end
    row.del.scripts.OnClick(row.del)
    assert(M.SendRule(herb.id), 'first click asks')
    row.del.scripts.OnClick(row.del)
    assert(not M.SendRule(herb.id), 'second click deletes')
end)

check('bottom row: Gold only switch and label on one line, never overlapped; wraps whole when too narrow', function()
    M.SetLocked(false); M.ResetPosition()
    local function px(w) return w.point end
    local function row()                                          -- left edge and right edge of each control
        local all, alts, sw = f.collectAll, f.collectAlts, f.gold
        return all.point[2], all.point[2] + all.w, alts.point[2], alts.point[2] + alts.w, sw.point[2], sw.point[2] + (sw.w or 38)
    end
    MailFrame:SetSize(338, 424); M.Layout()
    assert(not f.goldWrapped and f.bottom.h == M.BOTTOM_H, 'default width: one row, panel unchanged')
    local a0, a1, b0, b1, s0, s1 = row()
    assert(a1 < b0 and b1 < s0, 'buttons and switch do not overlap')
    local lp = px(f.goldLabel)
    assert(lp[1] == 'LEFT' and lp[2] == f.gold and lp[3] == 'RIGHT' and lp[4] >= 4, 'label right of the switch with a gap')
    assert(f.goldLabel.w >= 54, 'label wide enough for one line: ' .. tostring(f.goldLabel.w))
    assert(s1 + lp[4] + f.goldLabel.w <= f.w - 4, 'label inside the frame')
    assert(f.goldLabel.wordWrap == false, 'label never wraps')
    -- a wider font (another UI font or a bigger size): measured by the client, so the label grows
    f.goldLabel.GetUnboundedStringWidth = function() return 80 end
    M.Layout()
    assert(f.goldLabel.w >= 84 and f.goldWrapped, 'wider text: the whole switch moves to its own row')
    assert(f.gold.point[3] < f.collectAll.point[3] - 25, 'the switch row is below the buttons')
    assert(f.bottom.h > M.BOTTOM_H, 'the bottom panel grows')
    assert(f.toLabel.point[3] < f.gold.point[3] - 20 and f.fill.point[3] < f.toLabel.point[3], 'To: and Fill Mail move down')
    f.goldLabel.GetUnboundedStringWidth = nil
    -- the narrowest mail window
    MailFrame:SetSize(250, 424); M.Layout()
    assert(f.goldWrapped, 'minimum width: own row')
    a0, a1, b0, b1, s0, s1 = row()
    assert(a0 >= 6 and b1 <= f.w - 6, 'buttons inside the frame at the minimum width')
    assert(s0 >= 6 and s1 + f.goldLabel.w <= f.w, 'switch and label inside the frame')
    assert(f.list.h > 0 and f.contentH > 0, 'content keeps room')
    -- a Collect button text wider than its default width: the button grows (Stopping...)
    local fs = CreateFrame('FontString'); f.collectAll.GetFontString = function() return fs end
    fs.GetUnboundedStringWidth = function(self) return self.text == 'Stopping\226\128\166' and 84 or 50 end
    MailFrame:SetSize(338, 424); M.Layout()
    assert(f.collectAll.w >= 104, 'Collect All wide enough for Stopping...: ' .. f.collectAll.w)
    f.collectAll.GetFontString = nil
    M.SetGoldOnly(true); assert(M.GoldOnly(), 'the filter itself is unchanged'); M.SetGoldOnly(false)
    MailFrame:SetSize(338, 424); M.Layout()
    assert(f.bottom.h == M.BOTTOM_H)
end)

check('Total: AH and Vendor sums (unit price x count, many stacks), missing AH never filled with vendor, Gold apart', function()
    local market = {[2589] = 10, [4306] = 50, [2318] = 30}        -- Silverleaf, Empty Vial: no AH price
    NgcFarm = {Prices = {
        Market = function(id) local u = market[id]; return u, u and {source = 'Auctionator'} or 'no-market-price' end,
        Vendor = function(id) if id == 3371 then return nil end return 5 end,     -- Empty Vial: item data not loaded
        Source = function() return 'auctionator' end, SOURCE_NAMES = {auctionator = 'Auctionator'},
        FallbackEnabled = function() return true end}}
    -- many stacks: Linen 20 + 7 = 27 units -> 270c AH, 135c vendor
    local sums = M.ValueSums({{id = 2589, count = 27, stacks = 2}, {id = 4306, count = 20, stacks = 1}})
    assert(sums.ah == 270 + 1000 and sums.vendor == 135 + 100 and sums.ahMissing == 0 and sums.vendorMissing == 0, sums.ah .. ' ' .. sums.vendor)
    assert(sums.units == 47 and sums.stacks == 3 and sums.items == 2)
    -- a missing AH price: not counted, not replaced by the vendor price; marked partial
    sums = M.ValueSums({{id = 2589, count = 27, stacks = 2}, {id = 765, count = 18, stacks = 1}, {id = 3371, count = 10, stacks = 1}})
    assert(sums.ah == 270 and sums.ahMissing == 2, 'Silverleaf and Vial without AH: ' .. sums.ah)
    assert(sums.vendor == 135 + 90 and sums.vendorMissing == 1, 'Vial without vendor price: ' .. sums.vendor)
    local parts = M.TotalParts({sums = sums}, 0)
    assert(#parts == 2 and parts[1]:find('^AH: 270c') and parts[1]:find('(partial)', 1, true), parts[1])
    assert(parts[2]:find('^Vendor: 225c') and parts[2]:find('(partial)', 1, true), parts[2])
    -- skipped items are left out (same set as Fill Mail)
    sums = M.ValueSums({{id = 2589, count = 27, stacks = 2}, {id = 4306, count = 20, stacks = 1, skipped = true}})
    assert(sums.ah == 270 and sums.items == 1)
    -- nothing priced: says so, never "0c"
    sums = M.ValueSums({{id = 765, count = 18, stacks = 1}})
    parts = M.TotalParts({sums = sums}, 0)
    assert(parts[1]:find('no price', 1, true) and not parts[1]:find('0c', 1, true), parts[1])
    -- empty list: no sums; Gold alone when the letter has money
    sums = M.ValueSums({})
    assert(#M.TotalParts({sums = sums}, 0) == 0, 'empty list: nothing shown')
    parts = M.TotalParts({sums = sums}, 5000)
    assert(#parts == 1 and parts[1] == 'Gold: 5000c', parts[1])
    -- the frame: real bags, Gold from the letter, never added to AH / Vendor
    event('MAIL_SHOW'); M.ShowFrame(); f.view = 'items'
    SendMailMoney.copper = 12345
    M.RefreshFrame()
    local info = f.totalInfo
    assert(info and info.sums.items > 0, 'sums of the Items list')
    local text = ''
    for _, l in ipairs(f.totalLines) do if l.shown and l.text then text = text .. l.text .. '|' end end
    assert(text:find('AH: ' .. info.sums.ah .. 'c', 1, true) and text:find('Vendor: ', 1, true), text)
    assert(text:find('Gold: 12345c', 1, true), 'Gold apart: ' .. text)
    assert(info.sums.ah < 12345, 'gold not in AH')
    -- tooltip: unpriced count and the AH source
    GameTooltip.lines = {}
    f.totalHit.scripts.OnEnter(f.totalHit)
    local tip = table.concat(GameTooltip.lines, '\n')
    -- 1.5: sums and missing prices at once; sources under Shift.
    assert(tip:find('without AH price', 1, true) and tip:find('Gold: 12345c', 1, true) and tip:find('Hold Shift for details', 1, true), tip)
    assert(not tip:find('Auctionator', 1, true), tip)
    IsShiftKeyDown = function() return true end
    GameTooltip.lines = {}
    f.totalHit.scripts.OnEnter(f.totalHit)
    IsShiftKeyDown = nil
    tip = table.concat(GameTooltip.lines, '\n')
    assert(tip:find('without AH price', 1, true) and tip:find('Auctionator', 1, true), tip)
    assert(tip:find('Gold: 12345c', 1, true) and tip:find('not part of AH or Vendor', 1, true) and not tip:find('Hold Shift for details', 1, true), tip)
    f.totalHit.scripts.OnLeave(f.totalHit)
    assert(not M.tipAgain)
    SendMailMoney.copper = 789
    IsShiftKeyDown = function() return true end
    f.totalHit.scripts.OnEnter(f.totalHit)
    IsShiftKeyDown = nil
    shiftFrame.scripts.OnEvent(shiftFrame, 'MODIFIER_STATE_CHANGED', 'LSHIFT', 0)
    tip = table.concat(GameTooltip.lines, '\n')
    assert(tip:find('Hold Shift for details', 1, true) and tip:find('Gold: 789c', 1, true), tip)
    f.totalHit.scripts.OnHide(f.totalHit)
    assert(not M.tipAgain)
    SendMailMoney.copper = 0
    local saved = GetSendMailItem
    GetSendMailItem = function(i) if i == 1 then return 'occupied' end end
    M.TotalTooltip(f.totalHit, {sums = {items = 1, units = 420, stacks = 21, ahMissing = 1, vendorMissing = 1}}, 0)
    GetSendMailItem = saved
    tip = table.concat(GameTooltip.lines, '\n')
    assert(tip:find('1 item type, 420 units, 21 stacks', 1, true) and tip:find('Free attachment slots: 11', 1, true), tip)
    -- layout: one line beside "Sort: value" when it fits; a narrow window or wider text: more lines, never over Sort
    market[765], market[3371] = 20, 3                              -- everything priced: short text
    NgcFarm.Prices.Vendor = function() return 5 end
    MailFrame:SetSize(338, 424); M.Layout(); M.RefreshFrame()
    assert(f.totalRows == 1 and f.bottom.h == M.BOTTOM_H, 'one line at the default width: ' .. tostring(f.totalRows) .. ' ' .. tostring(f.bottom.h) .. ' ' .. tostring(f.totalLines[1].text) .. ' | ' .. tostring(f.totalLines[2].text) .. ' sort ' .. tostring(f.sort.shown))
    local sortLeft = f.sort.point[2]
    assert(f.totalLines[1].point[2] + f.totalLines[1].w <= f.w - 12, 'inside the frame')
    f.totalLines[1].GetUnboundedStringWidth = function(self) return #(self.text or '') * 12 end   -- a wide font
    M.Layout(); M.RefreshFrame()
    assert(f.totalRows >= 2, 'wide text: two lines (' .. tostring(f.totalRows) .. ')')
    assert(f.bottom.h >= M.BOTTOM_H + 14, 'the panel grows by a line')
    assert(f.totalLines[2].shown and f.totalLines[2].point[3] < f.totalLines[1].point[3], 'second line below the first')
    assert(f.sep.point[3] <= -52 - 14 and f.collectAll.point[3] <= -60 - 14, 'rows below move down')
    local sortTextW = 62
    assert(12 + f.totalLines[1].w <= f.w - 12 - sortTextW, 'lines end before Sort: value')
    f.totalLines[1].GetUnboundedStringWidth = nil
    MailFrame:SetSize(338, 424); M.Layout(); M.RefreshFrame()
    assert(f.totalRows == 1 and f.bottom.h == M.BOTTOM_H, 'back to one line')
    NgcFarm = nil
end)

if failed > 0 then error(failed .. ' test(s) failed') end
print('all tests passed')
