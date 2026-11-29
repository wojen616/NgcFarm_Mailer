-- Finances tests (mocked WoW API; NgcFarmAPI stubbed). Run like test_mailer.lua (Lua 5.1+ / lupa).
local noop = function() end
local F = {}
local FM = {__index = function(_, k) return F[k] or (type(k) == 'string' and k:match('^%u') and noop) or nil end}
function F:SetScript(k, v) self.scripts[k] = v end
function F:HookScript(k, v) local old = self.scripts[k]; self.scripts[k] = function(...) if old then old(...) end; v(...) end end
function F:RegisterEvent(e) self.events[e] = true end
function F:SetSize(w, h) self.w, self.h = w, h end
function F:SetWidth(w) self.w = w end
function F:SetHeight(h) self.h = h end
function F:GetWidth() return self.w end
function F:GetHeight() return self.h end
function F:SetPoint(...) self.point = {...} end
function F:Show() self.shown = true end
function F:Hide() self.shown = false end
function F:IsShown() return self.shown end
function F:IsVisible() local f = self; while f do if not f.shown then return false end; f = f.parent end; return true end
function F:SetText(t) self.text = t end
function F:GetText() return self.text end
function F:SetChecked(v) self.checked = v end
function F:GetChecked() return self.checked end
function F:CreateTexture() return CreateFrame('Texture', nil, self) end
function F:CreateFontString() return CreateFrame('FontString', nil, self) end
function F:AddLine(t) self.lines = self.lines or {}; self.lines[#self.lines + 1] = t end
function F:SetText2(t) self.title = t end
function F:GetEffectiveScale() return 1 end
function F:GetLeft() return self.left end
function F:GetRight() return self.right end
function CreateFrame(kind, name, parent)
    local f = setmetatable({kind = kind, parent = parent, scripts = {}, events = {}, shown = true}, FM)
    if name then _G[name] = f end
    return f
end
GameTooltip = CreateFrame('GameTooltip')
function GameTooltip:SetText(t) self.title = t; self.lines = {} end
function GameTooltip:SetOwner() self.title = nil; self.lines = {} end
function GameTooltip:SetHyperlink(l) self.title = l; self.lines = {} end
UIParent = CreateFrame('Frame', 'UIParent'); UIParent.right = 1920; UIParent.w, UIParent.h = 1920, 1080
NUM_BAG_SLOTS = 4
ATTACHMENTS_MAX_SEND = 12
ATTACHMENTS_MAX_RECEIVE = 16
AUCTION_SOLD_MAIL_SUBJECT = 'Auction successful: %s'
AUCTION_EXPIRED_MAIL_SUBJECT = 'Auction expired: %s'
AUCTION_REMOVED_MAIL_SUBJECT = 'Auction cancelled: %s'
AUCTION_OUTBID_MAIL_SUBJECT = 'Outbid on %s'
AUCTION_WON_MAIL_SUBJECT = 'Auction won: %s'
AUCTION_INVOICE_MAIL_SUBJECT = 'Sale Pending: %s'
COD_PAYMENT = 'COD Payment: %s'
local AH = 'Alliance Auction House'

local player, realmName, faction = 'Bank', 'Living Flame', 'Alliance'
function UnitName() return player end
function GetRealmName() return realmName end
function UnitFactionGroup() return faction end
function GetLocale() return 'enUS' end
-- Server clock (UTC) and realm clock (UTC+1).
local now = 20786 * 86400 + 12 * 3600          -- Sun 29.11.2026 12:00 UTC = 13:00 realm
local realmOffset = 3600
local clockNow = 1000
function GetServerTime() return now end
function time() return now end
function date(fmt, t) return os.date(fmt, t or now) end
function GetGameTime() local s = now + realmOffset; return math.floor(s % 86400 / 3600), math.floor(s % 3600 / 60) end
function GetTime() return clockNow end
local playerMoney = 1000000
function GetMoney() return playerMoney end

local names = {[2589] = 'Linen Cloth', [4306] = 'Silk Cloth', [2318] = 'Light Leather', [765] = 'Silverleaf', [8836] = 'Arthas\' Tears'}
local byName = {}
for id, n in pairs(names) do byName[n] = id end
function GetItemInfo(x)
    local id = type(x) == 'number' and x or byName[x]
    if not id then return nil end
    return names[id], '|cffffffff|Hitem:' .. id .. '|h[' .. names[id] .. ']|h|r'
end
C_Item = {RequestLoadItemDataByID = noop, GetItemIconByID = function(id) return 100 + id end}
C_Container = {GetContainerNumSlots = function() return 0 end, GetContainerItemInfo = function() return nil end,
    GetContainerNumFreeSlots = function() return 20, 0 end}

-- Inbox: {sender, subject, money, cod, items = {{id, n}}, canReply, returned, gm, invoice = {...}}
local inbox = {}
local takeNow = true                     -- the game empties the mail at once (worst case for reading it)
function GetInboxNumItems() return #inbox end
function GetInboxHeaderInfo(i)
    local m = inbox[i]
    if not m then return nil end
    local canReply = m.canReply
    if canReply == nil and m.sender ~= AH and not m.system then canReply = true end
    if m.sender == AH or m.system then canReply = false end
    return nil, nil, m.sender, m.subject, m.money or 0, m.cod or 0, 29.5, #(m.items or {}), false, m.returned or false,
        false, canReply, m.gm or false
end
function GetInboxInvoiceInfo(i)
    local v = inbox[i] and inbox[i].invoice
    if not v then return nil end
    return v.type, v.item, v.buyer, v.bid, v.buyout, v.deposit, v.cut, 0, 0, 0, v.count
end
function GetInboxItem(i, a)
    local it = inbox[i] and inbox[i].items and inbox[i].items[a]
    if not it then return nil end
    return names[it.id], it.id, 100 + it.id, it.n, 1, true
end
function GetInboxItemLink(i, a)
    local it = inbox[i] and inbox[i].items and inbox[i].items[a]
    return it and ('|cffffffff|Hitem:' .. it.id .. '|h[' .. names[it.id] .. ']|h|r') or nil
end
local queue = {}                         -- deferred server answers (takeNow = false)
local function dropEmpty(m) for i, x in ipairs(inbox) do if x == m and (x.money or 0) == 0 and #(x.items or {}) == 0 then table.remove(inbox, i) end end end
local owed = 0                           -- money the server still has to pay (tests pay it with gain)
local function doMoney(m) if m and (m.money or 0) > 0 then owed = owed + m.money; m.money = 0; dropEmpty(m) end end
local function doItem(m, a) if m and m.items and m.items[a or 1] then table.remove(m.items, a or 1); dropEmpty(m) end end
function TakeInboxMoney(i) local m = inbox[i]; if takeNow then doMoney(m) else queue[#queue + 1] = function() doMoney(m) end end end
function TakeInboxItem(i, a) local m = inbox[i]; if takeNow then doItem(m, a) else queue[#queue + 1] = function() doItem(m, a) end end end
function AutoLootMailItem(i) local m = inbox[i]; doMoney(m); while m and m.items and #m.items > 0 do doItem(m, 1) end end
local originals = {}
function hooksecurefunc(name, fn)
    local orig = _G[name]
    if type(orig) ~= 'function' then return end
    originals[name] = originals[name] or orig
    _G[name] = function(...) local r = {orig(...)}; fn(...); return (table.unpack or unpack)(r) end
end
local function unhook() for name, f in pairs(originals) do _G[name] = f end end

local saved = {}
NgcFarmAPI = {
    RegisterModule = function(info) NgcFarmAPI.registered = info end,
    DB = function(id) saved[id] = saved[id] or {}; return saved[id] end,
    Open = function() return true end,
    UI = {GOLD = {1, 1, 1}, THEME = {dim = {.5, .5, .5}, text = {1, 1, 1}, bg = {0, 0, 0, 1}, line = {0, 0, 0, 1},
            card = {0, 0, 0, 1}, control = {0, 0, 0, 1}, controlEdge = {0, 0, 0, 1}, accent = {1, 1, 1}},
        label = function(parent, text) local l = CreateFrame('FontString', nil, parent); l.text = text; return l end,
        button = function(parent, text, x, y, w, fn) local b = CreateFrame('Button', nil, parent); b.text = text; b:SetScript('OnClick', fn); return b end,
        edit = function(parent) return CreateFrame('EditBox', nil, parent) end,
        toggle = function(parent) return CreateFrame('CheckButton', nil, parent) end,
        skin = noop},
    Money = function(c) return c .. 'c' end,
}
-- Mailer settings from before 0.8.0 must survive.
saved.mailer = {goldOnly = true, refill = false, sort = 'name', history = {{t = 1, to = 'Bank', stacks = 2}},
    chars = {['Bank-LivingFlame'] = {banker = 'Vault', ignored = {[2589] = {name = 'Linen Cloth'}}},
        ['Farmer-LivingFlame'] = {banker = 'Bank', ignored = {}}}}

local ns = {}
local function loadAddon(n)
    for _, file in ipairs({'Mailer.lua', 'Finance.lua', 'FinanceUI.lua'}) do assert(loadfile(file))('NgcFarm_Mailer', n) end
end
loadAddon(ns)
local M, Fin, FUI = ns.Mailer, ns.Finance, ns.FinanceUI
local function event(name)
    for _, f in ipairs({M._events, Fin._events}) do if f.events[name] then f.scripts.OnEvent(f, name) end end
end
local function gain(amount) owed = math.max(0, owed - amount); playerMoney = playerMoney + amount; event('PLAYER_MONEY') end
local function serve() local q = queue; queue = {}; for _, fn in ipairs(q) do fn() end; event('MAIL_INBOX_UPDATE') end
local function wait(sec) clockNow = clockNow + sec; Fin.Check() end
local function tx() return Fin.Char().tx end
local function lastTx() local t = tx(); return t[#t] end
local function openMail(list) inbox = list or {}; event('MAIL_SHOW'); event('MAIL_INBOX_UPDATE') end
local function closeMail() event('MAIL_CLOSED') end
local function reset()
    local c = Fin.Char(); c.tx, c.days = {}, {}; c.since = now - 30 * 86400
    for k in pairs(Fin.DB().chars) do if k ~= 'Bank-LivingFlame' then Fin.DB().chars[k] = nil end end
    c.goal = nil
    for i = #Fin._pending, 1, -1 do Fin._pending[i] = nil end
    Fin.Check()
end
local function sale(item, count, money, extra)
    local m = {sender = AH, subject = AUCTION_SOLD_MAIL_SUBJECT:format(item), money = money,
        invoice = {type = 'seller', item = item, bid = money + 50, deposit = 30, cut = 80, count = count}}
    for k, v in pairs(extra or {}) do m[k] = v end
    return m
end
local function plain(t) return (tostring(t):gsub('|c%x%x%x%x%x%x%x%x', ''):gsub('|r', '')) end

local failed = 0
local function check(name, fn)
    local ok, err = pcall(fn)
    print((ok and 'ok   ' or 'FAIL ') .. name .. (ok and '' or ('\n     ' .. tostring(err))))
    if not ok then failed = failed + 1 end
end

check('calendar: day numbers, weekdays, months, parsing (dd.mm.yyyy, yyyy-mm-dd, no 31.02.)', function()
    assert(Fin.DaysFromCivil(2026, 11, 29) == 20786 and Fin.DaysFromCivil(1970, 1, 1) == 0)
    for _, d in ipairs({0, 59, 60, 365, 11016, 20786, 20818, 21000}) do
        local y, m, dd = Fin.CivilFromDays(d)
        assert(Fin.DaysFromCivil(y, m, dd) == d, 'round trip ' .. d)
    end
    assert(Fin.Weekday(20786) == 6 and Fin.Weekday(20787) == 0, 'Sunday / Monday')
    assert(Fin.WeekStart(20786) == 20780)
    local a, b = Fin.MonthRange(20786)
    assert(a == 20758 and b == 20787, 'November 2026')
    assert(Fin.ParseDay('29.11.2026') == 20786 and Fin.ParseDay('2026-11-29') == 20786 and Fin.ParseDay(' 1.11.2026 ') == 20758)
    assert(Fin.ParseDay('29.11', 20786) == 20786)
    assert(Fin.ParseDay('31.02.2026') == nil and Fin.ParseDay('abc') == nil and Fin.ParseDay('13.13.2026') == nil)
    assert(Fin.DayLabel(20786, true, true) == 'Sun 29.11.2026')
end)

check('time: realm time from the game clock (15-minute steps); local time when the client has none', function()
    local off, kind = Fin.Offset()
    assert(off == 3600 and kind == 'realm', off)
    local real = GetGameTime
    GetGameTime = function() local s = now + 3600 + 50; return math.floor(s % 86400 / 3600), math.floor(s % 3600 / 60) end
    assert(Fin.Offset() == 3600, 'a clock a minute off still gives the hour')
    GetGameTime = nil
    local _, k2 = Fin.Offset()
    assert(k2 == 'local')
    GetGameTime = real
    -- 23:30 realm = 22:30 UTC on the 29th; 00:30 realm on the 30th = 23:30 UTC on the 29th
    assert(Fin.DayOf(20786 * 86400 + 22 * 3600 + 1800) == 20786)
    assert(Fin.DayOf(20786 * 86400 + 23 * 3600 + 1800) == 20787, 'past realm midnight = next day')
end)

check('saved data: finance table added; banker, ignored items, Gold only, history untouched', function()
    local c = Fin.Char()
    assert(c and c.since == now and Fin.DB().schema == 1)
    local m = saved.mailer
    assert(m.goldOnly == true and m.refill == false and m.sort == 'name' and #m.history == 1)
    assert(m.chars['Bank-LivingFlame'].banker == 'Vault' and m.chars['Bank-LivingFlame'].ignored[2589])
    assert(M.GoldOnly() and M.Banker() == 'Vault')
    assert(c.realm == 'LivingFlame' and c.faction == 'Alliance')
end)

check('classification: invoice, AH subject, own characters, players, returned, outbid, unknown', function()
    reset()
    local function kind(m) inbox = {m}; return Fin.Classify(Fin.ReadMail(1, true)) end
    local k, src, item, qty = kind(sale('Linen Cloth', 20, 5000))
    assert(k == 'ah_sale' and src == 'invoice' and item == 'Linen Cloth' and qty == 20)
    k, src, item, qty = kind({sender = AH, subject = 'Auction successful: Silk Cloth', money = 900})
    assert(k == 'ah_sale' and src == 'subject' and item == 'Silk Cloth' and qty == nil, 'subject: exact item name, quantity unknown')
    k, src, item = kind({sender = AH, subject = 'Auction successful: Silk Cloth (5)', money = 900})
    assert(k == 'ah_sale' and item == nil, 'not exactly an item name: not assigned')
    assert(kind({sender = 'Farmer', subject = 'NgcFarm 29.11.2026', money = 100}) == 'transfer', 'own character')
    assert(kind({sender = 'Stranger', subject = 'for you', money = 100}) == 'player')
    assert(kind({sender = 'Farmer', subject = 'x', money = 100, returned = true}) == 'returned')
    assert(kind({sender = AH, subject = 'Outbid on Silk Cloth', money = 100}) == 'ah_refund')
    assert(kind({sender = AH, subject = 'Auction expired: Silk Cloth', items = {{id = 4306, n = 20}}}) == 'expired')
    assert(kind({sender = AH, subject = 'Auction cancelled: Silk Cloth', items = {{id = 4306, n = 20}}}) == 'cancelled')
    assert(kind({sender = 'Some Bank', system = true, subject = 'Auction successful: Silk Cloth', money = 5}) == 'unknown', 'AH text, unknown sender')
    assert(kind({sender = 'Stranger', subject = 'Auction successful: Silk Cloth', money = 5}) == 'player', 'a player cannot fake a sale')
    assert(kind({sender = 'Event Master', system = true, subject = 'Your reward', money = 5}) == 'system')
    assert(kind({sender = 'GM', subject = 'x', money = 5, gm = true, canReply = false}) == 'system')
    assert(kind({sender = 'Who', subject = 'x', money = 5, canReply = 'maybe'}) == 'unknown', 'no reliable flags: unknown')
end)

check('a take counts only once confirmed: money up and the mail gone; one record per sale', function()
    reset()
    openMail({sale('Linen Cloth', 20, 5000)})
    TakeInboxMoney(1)
    assert(#tx() == 0, 'not on the click')
    event('MAIL_INBOX_UPDATE'); event('MAIL_SUCCESS')
    assert(#tx() == 0, 'not without the money')
    gain(5000)
    assert(#tx() == 1)
    local t = lastTx()
    assert(t.k == 'ah_sale' and t.a == 5000 and t.item == 2589 and t.qty == 20 and t.sale == 5050 and t.cut == 80 and t.dep == 30)
    assert(t.conf == 'mail' and t.src == 'invoice' and t.d == 20786 and t.h == 13)
    event('PLAYER_MONEY'); event('MAIL_INBOX_UPDATE'); gain(5000)
    assert(#tx() == 1, 'more events / money: nothing more')
    closeMail()
end)

check('the mail is read before the game empties it (copy from the last inbox update)', function()
    reset()
    openMail({sale('Silk Cloth', 5, 7000)})
    takeNow = true                                             -- the mock empties the mail inside the call
    TakeInboxMoney(1)
    gain(7000)
    assert(#tx() == 1 and lastTx().name == 'Silk Cloth' and lastTx().qty == 5, 'invoice kept from the copy')
    closeMail()
end)

check('the same mail clicked twice: one money, one record; the extra take is dropped', function()
    reset()
    takeNow = false
    openMail({sale('Linen Cloth', 20, 5000)})
    TakeInboxMoney(1); TakeInboxMoney(1)                       -- impatient click / Take All retry
    assert(#Fin._pending == 2)
    serve(); gain(5000)
    assert(#tx() == 1)
    wait(Fin.DROP_AFTER + 1)
    assert(#tx() == 1 and #Fin._pending == 0, 'the repeat got no money: dropped')
    takeNow = true
    closeMail()
end)

check('a retry of one mail never takes the money of the next, different mail', function()
    reset()
    takeNow = false
    openMail({sale('Linen Cloth', 20, 5000), {sender = 'Farmer', subject = 'gold', money = 1200}})
    TakeInboxMoney(2); TakeInboxMoney(2)                       -- 1200 clicked twice
    serve(); gain(1200)
    assert(#tx() == 1 and lastTx().k == 'transfer' and #Fin._pending == 0, 'the repeat is gone right away')
    TakeInboxMoney(1); serve(); gain(5000)
    assert(#tx() == 2 and lastTx().k == 'ah_sale' and lastTx().a == 5000)
    takeNow = true
    closeMail()
end)

check('identical sales (same item, money, subject) both count', function()
    reset()
    takeNow = false
    openMail({sale('Linen Cloth', 20, 5000), sale('Linen Cloth', 20, 5000), sale('Linen Cloth', 20, 5000)})
    TakeInboxMoney(3); TakeInboxMoney(2)
    serve(); gain(5000); gain(5000)
    assert(#tx() == 2, #tx())
    TakeInboxMoney(1); serve(); gain(5000)
    assert(#tx() == 3)
    takeNow = true
    closeMail()
end)

check('indexes move: new mail arrives between the take and its money; the right mail is recorded', function()
    reset()
    takeNow = false
    openMail({{sender = 'Farmer', subject = 'gold', money = 300}, sale('Light Leather', 10, 2500)})
    TakeInboxMoney(2)
    table.insert(inbox, 1, {sender = 'Stranger', subject = 'hi', money = 999})   -- arrives on top
    serve(); gain(2500)
    assert(#tx() == 1 and lastTx().k == 'ah_sale' and lastTx().a == 2500 and lastTx().name == 'Light Leather')
    takeNow = true
    closeMail()
end)

check('other money changes never count: no take, a loss, or too little money', function()
    reset()
    openMail({sale('Linen Cloth', 20, 5000)})
    gain(5000)
    assert(#tx() == 0, 'money without a take')
    takeNow = false
    TakeInboxMoney(1)
    playerMoney = playerMoney - 30; event('PLAYER_MONEY')     -- postage
    gain(1000)                                               -- something else, too little
    serve()
    wait(4)
    assert(#tx() == 0, 'not enough money for this mail')
    wait(Fin.DROP_AFTER)
    assert(#tx() == 0 and #Fin._pending == 0)
    takeNow = true
    closeMail()
end)

check('money alone confirms after a moment when the inbox cannot show it (mailbox closed)', function()
    reset()
    takeNow = false
    openMail({sale('Linen Cloth', 20, 5000)})
    TakeInboxMoney(1)
    closeMail()
    gain(5000)
    assert(#tx() == 1 and lastTx().conf == 'money')
    takeNow = true
end)

check('Gold only (Mailer Take All): sales, transfers, unknown kept apart; items and expired stay', function()
    reset()
    local timers = {}
    C_Timer = {After = function(_, fn) timers[#timers + 1] = fn end}
    openMail({sale('Linen Cloth', 20, 5000), {sender = 'Farmer', subject = 'NgcFarm 28.11.2026', money = 1200, items = {{id = 765, n = 5}}},
        {sender = 'Stranger', subject = 'thanks', money = 400},
        {sender = AH, subject = 'Auction expired: Silk Cloth', items = {{id = 4306, n = 20}}},
        {sender = 'Who', subject = 'x', money = 77, canReply = 'maybe'}})
    assert(M.GoldOnly())
    local _, _, started = M.TakeAll()
    assert(started == 'started')
    for _ = 1, 30 do
        if not M.Taking() then break end
        if owed > 0 then local p = owed; owed = 0; gain(p) end    -- the server pays the take
        event('MAIL_INBOX_UPDATE')
        local t = timers; timers = {}; for _, fn in ipairs(t) do fn() end
    end
    assert(not M.Taking())
    C_Timer = nil
    local kinds = {}
    for _, t in ipairs(tx()) do kinds[t.k] = (kinds[t.k] or 0) + t.a end
    assert(kinds.ah_sale == 5000 and kinds.transfer == 1200 and kinds.player == 400 and kinds.unknown == 77, 'by kind')
    assert(kinds.expired == nil, 'expired items stay in the mailbox with Gold only: not counted')
    assert(#inbox == 2, 'item mails stay')
    closeMail()
end)

check('auctions back: expired / cancelled counted when their items are taken (game window), never twice', function()
    reset()
    takeNow = false
    openMail({{sender = AH, subject = 'Auction expired: Silk Cloth', items = {{id = 4306, n = 20}}},
        {sender = AH, subject = 'Auction cancelled: Linen Cloth', items = {{id = 2589, n = 10}}},
        {sender = 'Farmer', subject = 'NgcFarm', items = {{id = 765, n = 5}}}})
    TakeInboxItem(1, 1)
    assert(#tx() == 0)
    serve()
    assert(#tx() == 1 and lastTx().k == 'expired' and lastTx().item == 4306 and lastTx().qty == 20 and lastTx().a == 0)
    TakeInboxItem(1, 1); serve()
    assert(#tx() == 2 and lastTx().k == 'cancelled' and lastTx().item == 2589)
    TakeInboxItem(1, 1); serve()
    assert(#tx() == 2, 'items from other mail are not finances')
    takeNow = true
    closeMail()
    local r = Fin.Report({period = 'today'})
    assert(r.totals.ex == 1 and r.totals.ca == 1 and r.received == 0)
    assert(#r.returns == 2)
end)

check('AutoLootMailItem (open all): the money is recorded once', function()
    reset()
    openMail({sale('Linen Cloth', 20, 5000)})
    AutoLootMailItem(1)
    gain(5000)
    assert(#tx() == 1 and lastTx().a == 5000)
    closeMail()
end)

check('reopening the mailbox and /reload: nothing imported, nothing counted twice', function()
    reset()
    openMail({sale('Linen Cloth', 20, 5000), {sender = 'Stranger', subject = 'x', money = 100}})
    closeMail(); openMail(inbox); closeMail(); openMail(inbox)
    assert(#tx() == 0, 'reading the inbox records nothing')
    TakeInboxMoney(1); gain(5000)
    assert(#tx() == 1)
    local before = #tx()
    unhook()
    local ns2 = {}
    loadAddon(ns2)                                             -- /reload: same SavedVariables, code again
    Fin = ns2.Finance; M = ns2.Mailer; FUI = ns2.FinanceUI
    event('PLAYER_LOGIN'); openMail(inbox)
    assert(#tx() == before and Fin.Report({period = 'today'}).totals.ah == 5000, 'kept, not doubled')
    gain(5000)
    assert(#tx() == before, 'money after the reload without a take: nothing')
    closeMail()
end)

-- Fill a history: day offsets from today -> list of {kind, amount, item, qty}.
local function seed(days, char)
    local c = Fin.Char(char)
    local off = Fin.Offset()
    local today = Fin.DayOf(now, off)
    for back, list in pairs(days) do
        for _, e in ipairs(list) do
            c.seq = c.seq + 1
            local t = Fin.DayStart(today - back, off) + (e.hour or 10) * 3600
            c.tx[#c.tx + 1] = {id = c.seq, t = t, d = today - back, h = e.hour or 10, k = e[1], a = e[2], item = e.item,
                name = e.item and names[e.item] or e.name, qty = e.qty, src = 'invoice', conf = 'mail'}
        end
        Fin.RollDay(c, today - back)
    end
    table.sort(c.tx, function(a, b) return a.t < b.t end)
    Fin.version = Fin.version + 1
end

check('report: periods, rolling days, realm day boundary, no data before collection, today partial', function()
    reset()
    local c = Fin.Char()
    c.since = Fin.DayStart(20786 - 3) + 15 * 3600            -- 26.11 15:00 realm
    seed({[0] = {{'ah_sale', 1000, item = 2589, qty = 10}}, [1] = {{'ah_sale', 2000, item = 4306, qty = 4}, {'transfer', 500}},
        [2] = {{'unknown', 300}}, [3] = {{'ah_sale', 700}}})
    local r = Fin.Report({period = '7d'})
    assert(r.from == 20780 and r.to == 20786 and #r.buckets == 7 and r.unit == 'day')
    assert(r.buckets[1].nodata and r.buckets[3].nodata and not r.buckets[4].nodata, 'before 26.11: no data, not zero')
    assert(r.buckets[4].partialStart and r.buckets[7].partial)
    assert(r.totals.ah == 3700 and r.totals.tr == 500 and r.totals.un == 300 and r.received == 4500)
    assert(r.fullDays == 2 and r.avgDay == 1000, 'full days 27.11 and 28.11: (0 + 2000) / 2')
    assert(r.best.day == 20785 and r.best.value == 2000)
    assert(r.incomplete == 300 + 700 and r.unassigned == 700 and r.attributed == 3000)
    local t = Fin.Report({period = 'today'})
    assert(t.unit == 'hour' and #t.buckets == 24 and t.buckets[11].ah == 1000 and t.buckets[14].partial and t.buckets[15].future)
    local cu = Fin.Report({period = 'custom', from = 20784, to = 20785})
    assert(cu.totals.ah == 2000 and cu.totals.un == 300 and #cu.buckets == 2)
    local long = Fin.Report({period = 'custom', from = 20786 - 200, to = 20786})
    assert(long.unit == 'week' and not long.detailCovers)
end)

check('comparison: same span before, cut at the same time; no % from zero; none before collection', function()
    reset()
    local c = Fin.Char()
    c.since = now - 40 * 86400
    seed({[0] = {{'ah_sale', 1500, hour = 9}, {'ah_sale', 9999, hour = 20}}, [1] = {{'ah_sale', 1000, hour = 9}, {'ah_sale', 4000, hour = 20}}})
    -- now is 13:00 realm: today counts 1500 (the 20:00 one is a seeded future entry, outside "now")
    local r = Fin.Report({period = 'today'})
    assert(r.compare.value == 1000 and r.compare.current == 1500 and math.floor(r.compare.pct + .5) == 50, 'yesterday until 13:00 only')
    reset(); c.since = now - 40 * 86400
    seed({[0] = {{'ah_sale', 1500, hour = 9}}})
    r = Fin.Report({period = 'today'})
    assert(r.compare.fromZero and r.compare.pct == nil, 'zero base: no infinite growth')
    c.since = now - 3600
    r = Fin.Report({period = '7d'})
    assert(r.compare.unavailable == 'before')
end)

check('top items: weighted price per unit, sort by amount or units, share; unassigned apart', function()
    reset()
    seed({[1] = {{'ah_sale', 1000, item = 2589, qty = 10}, {'ah_sale', 300, item = 2589, qty = 1}, {'ah_sale', 2000, item = 4306, qty = 40},
        {'ah_sale', 500, item = 4306}, {'ah_sale', 800}, {'transfer', 9000}}})
    local r = Fin.Report({period = '7d'})
    local linen, silk = r.items[1].id == 2589 and r.items[1] or r.items[2], r.items[1].id == 4306 and r.items[1] or r.items[2]
    assert(r.items[1].id == 4306, 'by amount: silk 2500 first')
    assert(linen.avg == 118, 'linen (1000 + 300) / 11 units = 118, not (100 + 300) / 2')
    assert(silk.avg == 50 and silk.units == 40 and silk.unknownQty == 1, 'silk: only the sale with a quantity')
    assert(math.abs(silk.share - 2500 / 4600) < 1e-9 and r.unassigned == 800 and r.unassignedN == 1)
    local u = Fin.Report({period = '7d', sort = 'units'})
    assert(u.items[1].id == 4306 and u.items[2].id == 2589)
    local more = Fin.Report({period = '7d', sort = 'units'})
    assert(more.totals.tr == 9000 and more.totals.ah == 4600, 'transfers never in AH sales')
end)

check('forecast: needs 7 full days; average of full days, zeros count, transfers/unknown left out', function()
    reset()
    local c = Fin.Char()
    c.since = Fin.DayStart(20786 - 6) + 8 * 3600              -- 5 full days so far
    seed({[1] = {{'ah_sale', 7000}}, [2] = {{'transfer', 99999}}})
    local f = Fin.Forecast()
    assert(f.insufficient and f.days == 5)
    c.since = Fin.DayStart(20786 - 11) + 8 * 3600             -- 10 full days (19.11 partial, 20.-28.11 ...)
    seed({[4] = {{'ah_sale', 3000}, {'unknown', 50000}}})
    f = Fin.Forecast()
    assert(not f.insufficient and f.days == 10 and f.avg == 1000 and f.next7 == 7000 and f.next30 == 30000)
    assert(f.weekMin == nil, 'one whole week: no range')
    c.since = now - 40 * 86400
    f = Fin.Forecast()
    assert(f.days == 28 and f.weeks == 4 and f.weekMin == 0 and f.weekMax == 10000)
    -- today's big batch does not count (not a full day)
    seed({[0] = {{'ah_sale', 1000000}}})
    assert(Fin.Forecast().avg == f.avg)
end)

check('goal: calendar week / month of this character; progress, left, per day; history unchanged', function()
    reset()
    seed({[0] = {{'ah_sale', 3000}}, [5] = {{'ah_sale', 2000}}, [6] = {{'ah_sale', 1000}}, [7] = {{'ah_sale', 5000}}})
    local n = #tx()
    Fin.SetGoal('week', 10000)
    local g = Fin.GoalProgress()
    assert(g.first == 20780 and g.last == 20786 and g.done == 6000 and g.left == 4000 and g.daysLeft == 1 and g.perDay == 4000)
    Fin.SetGoal('month', 100000)
    g = Fin.GoalProgress()
    assert(g.first == 20758 and g.last == 20787 and g.done == 11000 and g.daysLeft == 2 and g.perDay == 44500)
    assert(#tx() == n, 'the goal never touches operations')
    Fin.SetGoal(nil, nil)
    assert(Fin.GoalProgress() == nil)
end)

check('marking: unknown / player mail as transfer or other income; original kept; undo; AH sales cannot', function()
    reset()
    seed({[0] = {{'unknown', 400}, {'ah_sale', 1000}}})
    local u, a = tx()[1], tx()[2]
    assert(Fin.Mark('Bank-LivingFlame', u.id, 'transfer'))
    local r = Fin.Report({period = 'today'})
    assert(r.totals.un == 0 and r.totals.tr == 400 and u.k == 'unknown' and u.cls == 'transfer')
    assert(Fin.Mark('Bank-LivingFlame', u.id, 'other') and Fin.Report({period = 'today'}).totals.ot == 400)
    assert(Fin.Mark('Bank-LivingFlame', u.id, nil) and Fin.Report({period = 'today'}).totals.un == 400 and u.cls == nil)
    assert(not Fin.Mark('Bank-LivingFlame', a.id, 'transfer'), 'a recognised sale stays a sale')
    assert(Fin.Report({period = 'today'}).totals.ah == 1000)
end)

check('retention: operations 90 days, daily totals 400 days; old ranges from daily totals', function()
    reset()
    local c = Fin.Char()
    c.since = now - 500 * 86400
    seed({[10] = {{'ah_sale', 100}}, [95] = {{'ah_sale', 200}}, [300] = {{'ah_sale', 300}}, [450] = {{'ah_sale', 400}}})
    Fin.Prune(c)
    assert(#c.tx == 1 and c.tx[1].a == 100, 'details: 90 days')
    local today = Fin.Today()
    assert(c.days[today - 95] and c.days[today - 300] and not c.days[today - 450], 'daily totals: 400 days')
    local r = Fin.Report({period = 'custom', from = today - 310, to = today})
    assert(r.totals.ah == 600, 'old days from their totals')
end)

check('newer saved data (downgrade): read, nothing new written', function()
    reset()
    Fin.DB().schema = 99; Fin._migrated = nil
    Fin.DB()
    openMail({sale('Linen Cloth', 20, 5000)})
    TakeInboxMoney(1); gain(5000)
    assert(#tx() == 0)
    closeMail()
    Fin.DB().schema = 1; Fin._migrated = nil; Fin.DB()
end)

check('scope: this character by default; realm = same realm and faction only', function()
    reset()
    seed({[0] = {{'ah_sale', 1000}}})
    local db = Fin.DB()
    db.chars['Alt-LivingFlame'] = {since = now - 86400, seq = 1, realm = 'LivingFlame', faction = 'Alliance',
        tx = {{id = 1, t = now - 60, d = 20786, h = 12, k = 'ah_sale', a = 500}}, days = {[20786] = {ah = 500, ahN = 1, ahQ = 0, tr = 0, ot = 0, un = 0, ex = 0, ca = 0}}}
    db.chars['Horde-LivingFlame'] = {since = now - 86400, seq = 1, realm = 'LivingFlame', faction = 'Horde', tx = {{id = 1, t = now, d = 20786, h = 12, k = 'ah_sale', a = 7}},
        days = {[20786] = {ah = 7, ahN = 1, ahQ = 0, tr = 0, ot = 0, un = 0, ex = 0, ca = 0}}}
    db.chars['Far-OtherRealm'] = {since = now - 86400, seq = 1, realm = 'OtherRealm', faction = 'Alliance', tx = {{id = 1, t = now, d = 20786, h = 12, k = 'ah_sale', a = 9}},
        days = {[20786] = {ah = 9, ahN = 1, ahQ = 0, tr = 0, ot = 0, un = 0, ex = 0, ca = 0}}}
    assert(Fin.Report({period = 'today'}).totals.ah == 1000)
    local r = Fin.Report({period = 'today', scope = 'realm'})
    assert(r.totals.ah == 1500 and #r.chars == 2)
    assert(#Fin.History({period = 'today', scope = 'realm'}) == 2)
end)

check('history: newest first; filters by group, auctions back and item', function()
    reset()
    seed({[0] = {{'ah_sale', 1000, item = 2589, qty = 10, hour = 9}, {'unknown', 50, hour = 10}, {'expired', 0, item = 4306, qty = 20, hour = 11}},
        [1] = {{'ah_sale', 300, item = 4306, qty = 1}}})
    local all = Fin.History({period = '7d'})
    assert(#all == 4 and all[1].tx.k == 'expired' and all[4].tx.d == 20785)
    assert(#Fin.History({period = '7d'}, {group = 'ah'}) == 2)
    assert(#Fin.History({period = '7d'}, {group = 'expired'}) == 1)
    assert(#Fin.History({period = '7d'}, {item = 'i4306'}) == 2)
    assert(#Fin.History({period = '7d'}, {group = 'ah', item = 'i4306'}) == 1)
    assert(#Fin.History({period = '7d'}, nil, 2) == 2)
end)

check('UI: module page Finances tab paints data, tooltips and the full history with marking', function()
    reset()
    local c = Fin.Char()
    c.since = now - 20 * 86400
    seed({[0] = {{'ah_sale', 1000, item = 2589, qty = 10}, {'unknown', 50}}, [1] = {{'ah_sale', 3000, item = 4306, qty = 4}},
        [3] = {{'expired', 0, item = 4306, qty = 20}}, [9] = {{'ah_sale', 9000, name = 'Unknown Thing'}}})
    local page = CreateFrame('Frame')
    NgcFarmAPI.registered.Build(page, NgcFarmAPI)
    M.PageView('finance')
    assert(page.financeView.shown and not page.main.shown)
    local P = page.fin
    assert(P and P.w == 980 and P.paintedKey, 'painted at the page size')
    assert(plain(P.tiles[2].value.text) == '4000c' and P.tiles[3].value.text == '14', plain(P.tiles[2].value.text))
    assert(P.note.text:find('data since', 1, true) and P.note.text:find('realm', 1, true))
    -- every tooltip renders
    for _, t in ipairs(P.tiles) do t.scripts.OnEnter(t) end
    for _, b in ipairs(P.periods) do b.scripts.OnEnter(b) end
    P.info.scripts.OnEnter(P.info); P.fcHit.scripts.OnEnter(P.fcHit); P.goalHit.scripts.OnEnter(P.goalHit)
    for _, row in ipairs(P.sumRows) do row.scripts.OnEnter(row) end
    for _, hb in ipairs(P.chart.hits) do hb.scripts.OnEnter(hb) end
    assert(#P.chart.hits == 7 and GameTooltip.title)
    -- options
    for _, b in ipairs(P.chartOpts) do b.scripts.OnClick(b) end
    assert(FUI.Settings().chart == 'all' and FUI.Settings().cumulative == true and FUI.Settings().compare == true)
    for _, b in ipairs(P.periods) do b.scripts.OnClick(b); assert(FUI.Settings().period == b.period) end
    assert(P.fromBox.shown, 'range boxes for Range')
    P.fromBox:SetText('20.11.2026'); P.toBox:SetText('29.11.2026'); P.apply.scripts.OnClick(P.apply)
    assert(FUI.Settings().from == 20777 and FUI.Settings().to == 20786 and #P.report.buckets == 10)
    P.periods[2].scripts.OnClick(P.periods[2])
    P.rankTabs[2].scripts.OnClick(P.rankTabs[2]); assert(P.rankRows[1].data and P.rankRows[1].data.expired == 1)
    P.rankTabs[1].scripts.OnClick(P.rankTabs[1])
    local row = P.rankRows[1]
    row.scripts.OnEnter(row)
    row.scripts.OnClick(row)                                  -- the item's operations
    assert(P.mode == 'history' and P.filter.item and P.hist.shown)
    P.itemChip.scripts.OnClick(P.itemChip)
    assert(P.filter.item == nil)
    P.histFilters[5].scripts.OnClick(P.histFilters[5])        -- Unknown
    local hr = P.histRows[1]
    assert(hr.entry and hr.entry.tx.k == 'unknown')
    hr.scripts.OnClick(hr)
    assert(P.selected and P.markTransfer.shown)
    P.markTransfer.scripts.OnClick(P.markTransfer)
    assert(P.selected.tx.cls == 'transfer' and P.markUndo.shown)
    P.markUndo.scripts.OnClick(P.markUndo)
    assert(P.selected.tx.cls == nil)
    P.back.scripts.OnClick(P.back); assert(P.mode == 'dashboard')
    -- goal from the edit box
    P.goalBox:SetText('500'); P.goalSet.scripts.OnClick(P.goalSet)
    assert(Fin.Goal().amount == 5000000 and P.goalBar.shown)
    P.goalBox:SetText('abc'); P.goalSet.scripts.OnClick(P.goalSet)
    assert(Fin.Goal().amount == 5000000 and P.goalError, 'a bad amount keeps the goal')
    P.goalClear.scripts.OnClick(P.goalClear); assert(Fin.Goal() == nil)
    M.PageView('items'); assert(not page.financeView.shown)
end)

check('UI: no data says how to start; the panel never shows made-up numbers', function()
    local c = Fin.Char()
    c.tx, c.days = {}, {}
    Fin.version = Fin.version + 1
    local page = CreateFrame('Frame')
    NgcFarmAPI.registered.Build(page, NgcFarmAPI)
    M.PageView('finance')
    assert(page.fin.empty.shown and page.fin.empty.text:find('Take mail to start collecting statistics', 1, true))
    assert(not page.fin.tiles[1].shown and not page.fin.chartCard.shown)
end)

local function geometry(f)
    local p = f.point or {}
    return table.concat({f.w, f.h, tostring(p[1]), tostring(p[2] and (p[2] == MailFrame and 'MF' or p[2] == UIParent and 'UI' or '?')), tostring(p[3]), tostring(p[4]), tostring(p[5])}, ',')
end
local function setScreen(w, h) UIParent.w, UIParent.h, UIParent.right = w, h, w end

check('mailbox frame: Items -> Finances -> Items and Ignored -> Finances -> Ignored give back the same size and place', function()
    reset()
    seed({[0] = {{'ah_sale', 1000}}})
    MailFrame = CreateFrame('Frame', 'MailFrame'); MailFrame.w, MailFrame.h = 338, 424; MailFrame.left, MailFrame.right = 20, 358
    event('MAIL_SHOW')
    M.ShowFrame()
    local f = M.frame
    local compact = geometry(f)
    assert(f.w == 338 and f.h == 424 and f.point[1] == 'TOPLEFT' and f.point[3] == 'TOPRIGHT', compact)
    M.SetView('finance')
    assert(f.w == 1000 and f.h == 790 and f.fin.shown and not f.list.shown, 'big for the charts: ' .. geometry(f))
    M.SetView('items')
    assert(geometry(f) == compact and not f.fin.shown and f.list.shown, 'Items: ' .. geometry(f))
    M.SetView('ignored'); local ign = geometry(f)
    assert(ign == compact)
    M.SetView('finance'); M.SetView('ignored')
    assert(geometry(f) == compact and f.view == 'ignored')
    for _ = 1, 25 do M.SetView('finance'); M.SetView('items'); M.SetView('finance'); M.SetView('ignored') end
    assert(geometry(f) == compact, 'many switches: still the same')
    local panels = #FUI.panels
    for _ = 1, 5 do M.SetView('finance') end
    assert(#FUI.panels == panels, 'no new panel per click')
    M.SetView('items')
    closeMail()
end)

check('mailbox frame: closing it or the mailbox while on Finances opens compact on Items next time', function()
    M.ShowFrame()
    local f = M.frame
    local compact = geometry(f)
    M.SetView('finance')
    M.HideFrame()
    M.ShowFrame()
    assert(f.view == 'items' and geometry(f) == compact, 'close button: ' .. geometry(f))
    M.SetView('finance')
    f.fin.goalBox.focus = true
    closeMail()                                              -- the mailbox closes with Finances open
    assert(f.view == 'items')
    event('MAIL_SHOW'); M.ShowFrame()
    assert(geometry(f) == compact and f.list.shown and not f.fin.shown)
    -- /reload: nothing about the frame size is saved, so nothing wrong can come back
    for k in pairs(saved.mailer) do assert(not tostring(k):find('[Ww]idth') and not tostring(k):find('[Hh]eight') and k ~= 'size', k) end
    for k in pairs(saved.mailer.finance.ui) do assert(k ~= 'w' and k ~= 'h' and k ~= 'size' and k ~= 'expanded', k) end
    closeMail()
end)

check('mailbox frame: screen size and UI scale; never off screen; an odd mail window size stays compact', function()
    local f = M.frame
    event('MAIL_SHOW'); M.ShowFrame()
    -- small screen, mailbox in the middle: no room on either side -> centred
    setScreen(1024, 768); MailFrame.left, MailFrame.right = 300, 638
    M.SetView('finance')
    assert(f.w == 984 and f.h == 728 and f.side == 'center' and f.point[1] == 'CENTER', geometry(f))
    M.SetView('items')
    assert(f.w == 338 and f.h == 424 and f.side ~= 'center')
    -- a bigger UI scale on the frame (its own units are bigger): the size follows
    setScreen(1920, 1080); MailFrame.left, MailFrame.right = 20, 358
    f.scaleOverride = 1.5
    local base = F.GetEffectiveScale
    F.GetEffectiveScale = function(self) return self.scaleOverride or 1 end
    M.SetView('finance')
    assert(f.w == 1000 and f.h == 680, 'screen 1080 / 1.5 = 720 high in the frame\'s units: ' .. geometry(f))
    M.SetView('items')
    assert(f.w == 338 and f.h == 424)
    F.GetEffectiveScale = base; f.scaleOverride = nil
    -- a mail window reporting a silly size (another addon) never makes Items big
    MailFrame.w, MailFrame.h = 1400, 900
    M.Layout()
    assert(f.w == 338 and f.h == 424, geometry(f))
    MailFrame.w, MailFrame.h = 338, 424
    -- a narrow screen: Finances switches between charts and details
    setScreen(700, 600)
    M.SetView('finance')
    assert(f.w == 660 and f.fin.narrow, 'narrow layout below 820')
    f.fin.narrowSwitch.scripts.OnClick(f.fin.narrowSwitch)
    assert(f.fin.narrowRight and f.fin.sumCard.shown and not f.fin.chartCard.shown)
    setScreen(1920, 1080)
    M.SetView('items')
    closeMail()
end)

check('mailbox frame: an error inside Finances never blocks the frame size', function()
    local f = M.frame
    event('MAIL_SHOW'); M.ShowFrame()
    local errors = {}
    geterrorhandler = function() return function(e) errors[#errors + 1] = e end end
    local paint = FUI.Paint
    FUI.Paint = function() error('boom') end
    f.fin.paintedKey = nil
    M.SetView('finance')
    assert(f.w == 1000 and #errors >= 1, 'error reported, layout done')
    M.SetView('items')
    assert(f.w == 338 and f.h == 424)
    FUI.Paint = paint; geterrorhandler = nil
    closeMail()
end)

check('Finances fits the big frame: no card past the bottom; status line inside', function()
    reset()
    seed({[0] = {{'ah_sale', 1000, item = 2589, qty = 10}}, [1] = {{'ah_sale', 2000, item = 4306, qty = 3}}})
    local f = M.frame
    event('MAIL_SHOW'); M.ShowFrame()
    for _, size in ipairs({{1920, 1080}, {1280, 800}, {1024, 768}, {1161, 768}}) do
        setScreen(size[1], size[2])
        M.SetView('items'); M.SetView('finance')
        local P = f.fin
        local bottom = P.h
        local function inside(card)
            if not card.shown then return true end
            local y = -card.point[5]
            return y + card.h <= bottom + .5
        end
        for _, card in ipairs({P.chartCard, P.rankCard, P.sumCard, P.fcCard, P.goalCard, P.recentCard}) do
            assert(inside(card), ('card past the bottom at %dx%d: %s + %s > %s'):format(size[1], size[2], -card.point[5], card.h, bottom))
        end
        assert(P.recentCard.shown, 'recent fits at ' .. size[1] .. 'x' .. size[2])
        assert(144 + P.h <= f.h - 24, 'status line below the panel')
    end
    setScreen(1920, 1080)
    M.SetView('items')
    closeMail()
end)

check('item icons: names from invoices get their item id from bags, mail and items sent to the banker', function()
    reset()
    -- an item the client has not cached: GetItemInfo(name) knows nothing, the id is known from history
    names[2592] = 'Wool Cloth'
    local cachedNames = {}
    local realInfo = GetItemInfo
    GetItemInfo = function(x)
        if x == 'Wool Cloth' and not cachedNames[x] then return nil end
        if x == 2592 and not cachedNames['Wool Cloth'] then return nil end
        return realInfo(x)
    end
    byName['Wool Cloth'] = 2592
    local requestedIds = {}
    C_Item.RequestLoadItemDataByID = function(id) requestedIds[id] = true end
    saved.mailer.history[#saved.mailer.history + 1] = {t = now - 3600, to = 'Bank', stacks = 1, items = {[2592] = 20}}
    seed({[0] = {{'ah_sale', 1200, name = 'Wool Cloth', qty = 20}}})
    local r = Fin.Report({period = 'today'})
    assert(r.items[1].id == nil and FUI.IconOf(nil, 'Wool Cloth'):find('QuestionMark'), 'unknown at first')
    -- a fresh session learns the sent items; the server answers later
    unhook(); local ns3 = {}; loadAddon(ns3); Fin, M, FUI = ns3.Finance, ns3.Mailer, ns3.FinanceUI
    Fin.Report({period = 'today'})
    assert(requestedIds[2592], 'asked the server for the item sent to the banker')
    cachedNames['Wool Cloth'] = true
    Fin._events.scripts.OnEvent(Fin._events, 'GET_ITEM_INFO_RECEIVED', 2592, true)
    r = Fin.Report({period = 'today'})
    assert(r.items[1].id == 2592 and FUI.IconOf(r.items[1].id) == 100 + 2592, 'icon by id')
    assert(Fin.DB().names['Wool Cloth'] == 2592, 'kept for the next session')
    -- mail attachments teach names as well
    names[2996] = 'Bolt of Linen Cloth'; byName['Bolt of Linen Cloth'] = 2996
    openMail({{sender = AH, subject = 'Auction expired: Bolt of Linen Cloth', items = {{id = 2996, n = 5}}}})
    assert(Fin.DB().names['Bolt of Linen Cloth'] == 2996)
    closeMail()
    GetItemInfo = realInfo
end)

check('no data: one short line, the rest in the About tooltip', function()
    local c = Fin.Char()
    c.tx, c.days = {}, {}
    Fin.version = Fin.version + 1
    event('MAIL_SHOW'); M.ShowFrame(); M.SetView('finance')
    local P = M.frame.fin
    assert(P.empty.shown and P.empty.text == 'Take mail to start collecting statistics.' and P.empty.w <= 360)
    P.info.scripts.OnEnter(P.info)
    local found = false
    for _, l in ipairs(GameTooltip.lines or {}) do if tostring(type(l) == 'table' and l[1] or l):find('older mail is not imported', 1, true) then found = true end end
    assert(found, 'the longer note is in About this data')
    M.SetView('items')
    closeMail()
end)

print(failed == 0 and 'all tests passed' or (failed .. ' failed'))
if failed > 0 then os.exit(1) end
