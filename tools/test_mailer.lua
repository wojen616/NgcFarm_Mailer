-- texlua tools/test_mailer.lua   (mocked WoW API; NgcFarmAPI stubbed)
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
function GetRealmName() return 'Living Flame' end
local player = 'Farmer'
function UnitName() return player end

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
function hooksecurefunc(name, fn) hooks[name] = fn end
-- Inbox: {sender, subject, money, cod, items = {[attachment] = itemID}}
local inbox = {}
freeSlots = 20
function GetInboxNumItems() return #inbox end
-- AH mail sets canReply = false (player mail can be answered), invoice = 'seller' / 'buyer' / ...
function GetInboxHeaderInfo(i)
    local m = inbox[i]; local n = 0
    if not m then return nil end
    for _ in pairs(m.items) do n = n + 1 end
    return nil, nil, m.sender, m.subject, m.money or 0, m.cod or 0, 30, n, false, m.returned or false, false,
        m.canReply ~= false, m.gm or false
end
function GetInboxInvoiceInfo(i) return inbox[i] and inbox[i].invoice end
-- The client's own strings (enUS here; a test switches them to another language).
locale = 'enUS'
function GetLocale() return locale end
AUCTION_EXPIRED_MAIL_SUBJECT = 'Auction expired: %s'
AUCTION_REMOVED_MAIL_SUBJECT = 'Auction cancelled: %s'
AUCTION_SOLD_MAIL_SUBJECT = 'Auction successful: %s'
AUCTION_WON_MAIL_SUBJECT = 'Auction won: %s'
AUCTION_OUTBID_MAIL_SUBJECT = 'Outbid on %s'
AUCTION_INVOICE_MAIL_SUBJECT = 'Sale Pending: %s'
FACTION_ALLIANCE, FACTION_HORDE = 'Alliance', 'Horde'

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
        button = function(parent, text, x, y, w, fn) local b = CreateFrame('Button', nil, parent); b.text = text; b:SetScript('OnClick', fn); return b end,
        edit = function(parent) return CreateFrame('EditBox', nil, parent) end,
        skin = noop},
    Money = function(c) return c .. 'c' end,
    ItemValue = function(id, count) local unit = ({[2589] = 10, [4306] = 50, [2318] = 30, [3371] = 1})[id]; return unit and unit * count end,
}
-- 0.2.0 data (one banker / ignore list for the account) is moved to the first character.
NgcFarmAPI.DB('mailer').banker = 'Oldbank'
NgcFarmAPI.DB('mailer').ignored = {[1234] = {name = 'Old Ignored'}}

local ns = {}
assert(loadfile('Mailer.lua'))('NgcFarm_Mailer', ns)
local M = ns.Mailer
local failed = 0
local function check(name, fn)
    local ok, err = pcall(fn)
    print((ok and 'ok   ' or 'FAIL ') .. name .. (ok and '' or ('\n     ' .. tostring(err))))
    if not ok then failed = failed + 1 end
end
local function plain(t) return (t:gsub('|c%x%x%x%x%x%x%x%x', ''):gsub('|r', '')) end
local function visibleRows(list) local t = {}; for _, r in ipairs(list.rows) do if r.shown and r.data then t[#t + 1] = r.data.id end end; return table.concat(t, ',') end
local function event(name) M._events.scripts.OnEvent(M._events, name) end
local function attachedCount() local n = 0; for _ in pairs(attached) do n = n + 1 end; return n end
local function runFill()                                     -- confirmations arrive as events
    for _ = 1, 50 do if not M.Filling() then break end; event('MAIL_SEND_INFO_UPDATE') end
    assert(not M.Filling(), 'fill finished')
end
local function clearMail() for k in pairs(attached) do attached[k] = nil end; resetBags(); SendMailNameEditBox:SetText(''); SendMailSubjectEditBox:SetText('') end

check('registers as the NgcFarm module "mailer" with the Mailer icon', function()
    assert(registered and registered.id == 'mailer' and registered.name == 'Mailer' and registered.Build and registered.OnShow)
    assert(registered.icon == 'Interface\\AddOns\\NgcFarm_Mailer\\Media\\mailer')
    assert(M._events.events.MAIL_SHOW and M._events.events.MAIL_SEND_INFO_UPDATE and M._events.events.GET_ITEM_INFO_RECEIVED)
end)

check('settings are per character; 0.2.0 data moves to the first character', function()
    assert(M.Banker() == 'Oldbank' and M.DB().ignored[1234])
    local m = db.mailer
    assert(m.chars['Farmer-LivingFlame'] and m.banker == nil and m.ignored == nil)
    player = 'Alt'
    assert(M.Banker() == nil and next(M.DB().ignored) == nil, 'another character starts empty')
    player = 'Farmer'
    M.Unignore(1234)
end)

check('banker names: Name or Name-Realm, checked and normalised', function()
    assert(M.ParseName('  Bankalt ') == 'Bankalt')
    assert(M.ParseName('Bankalt-Living Flame') == 'Bankalt-LivingFlame')
    assert(M.ParseName('Bankalt-Azjol-Nerub') == 'Bankalt-Azjol-Nerub')
    assert(M.ParseName('Bánkalt') == 'Bánkalt', 'accented letters')
    assert(M.ParseName('Ngc Bank') == 'Ngc Bank' and M.ParseName(' Ngc   Bank ') == 'Ngc Bank', 'spaces (WoW Forever)')
    assert(M.ParseName('Ngc Bank-Living Flame') == 'Ngc Bank-LivingFlame')
    assert(M.SameCharacter('ngc  bank', 'Ngc Bank-LivingFlame') and not M.SameCharacter('NgcBank', 'Ngc Bank'))
    assert(select(2, M.ParseName('Bank1')) and select(2, M.ParseName('Bank.alt')) and select(2, M.ParseName('Bankalt-')))
    assert(M.ParseName('') == nil and select(2, M.ParseName('')) == nil)
    assert(M.SameCharacter('bankalt', 'Bankalt-LivingFlame'), 'same realm without the suffix')
    assert(not M.SameCharacter('Bankalt', 'Bankalt-Other'))
end)

check('module page: banker saved from the edit box; a bad name is not saved and is explained', function()
    local page = CreateFrame('Frame')
    registered.Build(page, NgcFarmAPI)
    page.banker:SetText('  Bankalt ')
    page.banker.scripts.OnEnterPressed(page.banker)
    assert(M.Banker() == 'Bankalt' and page.status:GetText():find('Bankalt', 1, true))
    page.banker:SetText('Bank 4')
    page.banker.scripts.OnEnterPressed(page.banker)
    assert(M.Banker() == 'Bankalt', 'kept the old one')
    assert(page.status:GetText():find('letters and spaces only', 1, true) and page.banker:GetText() == 'Bank 4')
    page.banker:SetText('')
    page.banker.scripts.OnEditFocusLost(page.banker)
    assert(M.Banker() == nil and not page.status:GetText():find('letters and spaces only', 1, true), 'cleared')
    M.SetBanker('Bankalt')
    assert(page.banker:GetText() == 'Bankalt')
end)

check('scan: bags 0-4 + reagent bag, no bank; bound / quest / locked / not loaded left out; grouped', function()
    NUM_REAGENTBAG_SLOTS = 1
    bags[1][3] = {id = 5001, n = 1}
    local list, stacks, info = M.Scan()
    local byId = {}; for _, e in ipairs(list) do byId[e.id] = e end
    assert(byId[2589] and byId[2589].count == 27 and byId[2589].stacks == 2, 'linen grouped 20+7')
    assert(byId[765], 'profession bag')
    assert(byId[3371], 'reagent bag')
    assert(not byId[9999], 'not the bank')
    assert(not byId[6948], 'soulbound left out')
    assert(not byId[5000], 'quest item (bindType 4) left out even though it is not soulbound')
    assert(not byId[2447] and info.locked == 1, 'locked slot (in the mail) left out')
    assert(not byId[5001] and info.loading == 1 and requested[5001], 'item data requested')
    local function names_(l) local t = {}; for _, e in ipairs(l) do t[#t + 1] = e.name end; return table.concat(t, ',') end
    -- by value (default): silk 1000, leather 450, linen 270, vial 10, silverleaf without a price last
    assert(names_(list) == 'Silk Cloth,Light Leather,Linen Cloth,Empty Vial,Silverleaf', names_(list))
    assert(info.value == 1730 and info.unpriced == 1, tostring(info.value))
    assert(byId[4306].value == 1000 and byId[765].value == nil)
    assert(#stacks == 6 and stacks[1].id == 4306, 'Fill Mail takes the most valuable first')
    M.ToggleSort()
    assert(names_(M.Scan()) == 'Empty Vial,Light Leather,Linen Cloth,Silk Cloth,Silverleaf' and db.mailer.sort == 'name')
    M.ToggleSort()
    assert(M.SortMode() == 'value')
    cached[5001] = true
    list = M.Scan()
    local found; for _, e in ipairs(list) do if e.id == 5001 then found = true end end
    assert(found, 'shows up once the data is loaded')
    NUM_REAGENTBAG_SLOTS = nil
    resetBags()
end)

check('mailbox tab: once, toggles the frame; frame takes the mailbox size and side', function()
    MailFrame = CreateFrame('Frame', 'MailFrame'); MailFrame:SetSize(338, 424); MailFrame.left, MailFrame.right = 20, 358
    event('MAIL_SHOW')
    local tab = NgcFarmMailerTab
    assert(tab and tab.parent == MailFrame and tab.point[3] == 'TOPRIGHT')
    assert(tab.normal == 'Interface\\AddOns\\NgcFarm_Mailer\\Media\\mailer')
    assert(tab.checkedTex and tab.checkedTex.blend == 'ADD', 'checked glow is additive, the icon stays visible')
    assert(not M.frame or not M.frame:IsShown(), 'closed until clicked')
    tab.scripts.OnClick(tab, 'LeftButton')
    local f = NgcFarmMailerFrame
    assert(f and f:IsShown() and f.parent == MailFrame and f.w == 338 and f.h == 424)
    assert(f.point[1] == 'TOPLEFT' and f.point[3] == 'TOPRIGHT' and f.side == 'right')
    assert(visibleRows(f.list) == '4306,2318,2589,765', visibleRows(f.list))
    assert(f.list.rows[1].value.text:find('10', 1, true) and f.list.rows[4].value.text:find('—', 1, true), 'value column')
    assert(f.total.text:find('Total: 1720c', 1, true) and f.total.text:find('1 item without a price', 1, true), f.total.text)
    assert(f.sort.text.text:find('Sort: value', 1, true))
    assert(f.status:GetText():find('4 items, 5 stacks to mail, 1 in the mail', 1, true), f.status:GetText())
    tab.scripts.OnClick(tab, 'RightButton')
    assert(opened == 'mailer')
    tab.scripts.OnClick(tab, 'LeftButton')
    assert(not f:IsShown() and tab.checked == false)
    -- no room on the right: to the left of the mailbox, and a bigger mailbox is followed
    MailFrame:SetSize(400, 480); MailFrame.left, MailFrame.right = 1500, 1900
    tab.scripts.OnClick(tab, 'LeftButton')
    assert(f.side == 'left' and f.point[1] == 'TOPRIGHT' and f.point[3] == 'TOPLEFT' and f.w == 400 and f.h == 480)
    MailFrame:SetSize(338, 424); MailFrame.left, MailFrame.right = 20, 358
    event('MAIL_CLOSED'); event('MAIL_SHOW')
    assert(NgcFarmMailerTab == tab and NgcFarmMailerFrame == f, 'not duplicated')
    M.Layout()
end)

check('red x ignores (all stacks of it); Ignored tab with Restore; module page in sync', function()
    local f = M.frame
    local row; for _, r in ipairs(f.list.rows) do if r.data and r.data.id == 2589 then row = r end end
    assert(row and row.action.text.text:find('x', 1, true))
    row.action.scripts.OnClick(row.action)
    assert(M.DB().ignored[2589] and M.DB().ignored[2589].name == 'Linen Cloth')
    assert(not visibleRows(f.list):find('2589'), 'both linen stacks gone')
    assert(f.tabIgnored.text == 'Ignored (1)' and M.page.tabIgnored.text == 'Ignored (1)')
    f.tabIgnored.scripts.OnClick(f.tabIgnored)
    assert(visibleRows(f.list) == '2589' and f.list.rows[1].action.text.text:find('Restore', 1, true))
    M.page.tabIgnored.scripts.OnClick(M.page.tabIgnored)
    assert(visibleRows(M.page.ignoredList) == '2589', 'same data on the module page')
    M.page.ignoredList.rows[1].action.scripts.OnClick(M.page.ignoredList.rows[1].action)
    assert(M.DB().ignored[2589] == nil and visibleRows(f.list) == '' and f.tabIgnored.text == 'Ignored (0)', 'synced')
    f.tabItems.scripts.OnClick(f.tabItems)
    assert(visibleRows(f.list):find('2589'), 'back on Items')
    M.page.tabMain.scripts.OnClick(M.page.tabMain)
end)

check('ignored items stay listed when they are not in the bags', function()
    M.Ignore({id = 777, name = 'Gone Thing', icon = 1})
    local list = M.IgnoredList()
    assert(#list == 1 and list[1].name == 'Gone Thing')
    M.Unignore(777)
end)

check('Fill Mail: Send Mail tab, banker, stacks attached right away (short pause between them); nothing sent', function()
    M.Ignore({id = 2318, name = 'Light Leather'})
    local f = M.frame
    local timers = {}
    C_Timer = {After = function(seconds, fn) timers[#timers + 1] = {seconds, fn} end}
    f.fill.scripts.OnClick(f.fill)
    assert(M.Filling() and attachedCount() == 1 and timers[1][1] <= .1, 'the next stack a moment later, no waiting for events')
    assert(f.fill.enabledFlag == false and f.fill.text == 'Filling…')
    for _ = 1, 20 do
        local t = table.remove(timers, 1)
        if not t then break end
        t[2]()
    end
    assert(not M.Filling() and attachedCount() == 4, 'done after 3 short pauses: ' .. attachedCount())
    C_Timer = nil
    for k in pairs(attached) do attached[k] = nil end; resetBags()
    f.fill.scripts.OnClick(f.fill)                  -- without timers: all at once
    assert(tabClicked == 2 and SendMailNameEditBox.text == 'Bankalt')
    assert(SendMailSubjectEditBox.text == 'NgcFarm 25.11.2026', tostring(SendMailSubjectEditBox.text))
    runFill()
    assert(attachedCount() == 4, 'linen x2, silk, silverleaf: ' .. attachedCount())
    for _, a in pairs(attached) do assert(not (a.bag == 1 and a.slot == 1), 'ignored leather not attached') end
    assert(f.status:GetText():find('Attached 4 stacks', 1, true), f.status:GetText())
    -- linen 20*10 + 7*10, silk 20*50; silverleaf has no price
    assert(f.status:GetText():find('Mail value: 1270c (1 item without a price).', 1, true), f.status:GetText())
    assert(f.fill.enabledFlag == true)
    M.Unignore(2318)
end)

check('Fill Mail keeps existing attachments and only fills free slots up to the limit', function()
    -- the same banker, already 4 attached: 8 free slots; 20 more stacks waiting
    bags[2] = {}; for i = 1, 16 do bags[2][i] = {id = 4306, n = 20} end
    local ok, msg = M.Fill()
    assert(ok and msg == nil)
    runFill()
    assert(attachedCount() == 12)
    assert(M.message:find('Attached 8 stacks', 1, true) and M.message:find('go in the next mail after you send', 1, true), M.message)
    ok, msg = M.Fill()
    assert(ok and msg:find('full', 1, true) and msg:find('Mail value: ', 1, true), msg)
    local total, missing = M.MailValue()
    assert(total == 1270 + 8 * 1000 and missing == 1, tostring(total))   -- + 8 silk: the most valuable first
    clearMail()
    assert(M.MailValue() == nil, 'empty mail: no value')
    local itemValue = NgcFarmAPI.ItemValue; NgcFarmAPI.ItemValue = nil
    M.Fill(); runFill()
    assert(not M.message:find('Mail value', 1, true), 'older NgcFarm without ItemValue: no value line')
    NgcFarmAPI.ItemValue = itemValue
    clearMail()
end)

check('Fill Mail stops on another recipient, gold or COD, and changes nothing', function()
    SendMailNameEditBox:SetText('Someoneelse')
    local ok, msg = M.Fill()
    assert(not ok and msg:find('Someoneelse', 1, true) and attachedCount() == 0)
    assert(SendMailNameEditBox.text == 'Someoneelse')
    SendMailNameEditBox:SetText('bankalt-LivingFlame')
    SendMailMoney.copper = 500
    ok, msg = M.Fill(); assert(not ok and msg:find('gold', 1, true) and attachedCount() == 0)
    SendMailMoney.copper = 0
    SendMailCODButton:SetChecked(true)
    ok, msg = M.Fill(); assert(not ok and msg:find('COD', 1, true) and attachedCount() == 0)
    SendMailCODButton:SetChecked(false)
    ok = M.Fill(); runFill()
    assert(ok and attachedCount() == 5 and SendMailNameEditBox.text == 'bankalt-LivingFlame', 'same banker: recipient kept')
    clearMail()
end)

check('Fill Mail: refused items, closing the mailbox, cursor in use, no banker, banker himself', function()
    refuse[4306] = true
    M.Fill(); runFill()
    assert(attachedCount() == 4 and not Cursor and M.message:find('1 stack could not be attached', 1, true), M.message)
    refuse[4306] = nil
    clearMail()
    local timers = {}
    C_Timer = {After = function(_, fn) timers[#timers + 1] = fn end}
    M.Fill()
    assert(M.Filling() and attachedCount() == 1)
    event('MAIL_CLOSED')
    assert(not M.Filling() and M.message:find('mailbox was closed', 1, true))
    for _, fn in ipairs(timers) do fn() end
    assert(attachedCount() == 1, 'nothing more after closing')
    C_Timer = nil
    local ok, msg = M.Fill(); assert(not ok and msg:find('mailbox', 1, true))
    event('MAIL_SHOW'); clearMail()
    Cursor = {bag = 0, slot = 1}
    ok, msg = M.Fill(); assert(not ok and msg:find('cursor', 1, true)); Cursor = nil
    M.SetBanker('farmer-LivingFlame')
    ok, msg = M.Fill(); assert(not ok and msg:find('is the banker', 1, true))
    M.SetBanker('')
    ok, msg = M.Fill(); assert(not ok and msg:find('No banker set', 1, true) and attachedCount() == 0)
    M.RefreshFrame()
    assert(M.frame.fill.enabledFlag == false, 'Fill Mail disabled without a banker')
    M.SetBanker('Bankalt')
    assert(M.frame.fill.enabledFlag == true)
end)

check('a slot the client has not listed yet is never clicked twice', function()
    clearMail()
    lost = true                               -- the click takes the stack, the list stays empty
    local clicked = {}
    local click = ClickSendMailItemButton
    ClickSendMailItemButton = function(i) assert(not clicked[i], 'slot ' .. i .. ' clicked twice'); clicked[i] = true; click(i) end
    M.Fill(); runFill()
    local n = 0; for _ in pairs(clicked) do n = n + 1 end
    assert(n == 5 and M.message:find('Attached 5 stacks', 1, true), M.message)
    ClickSendMailItemButton, lost = click, false
    clearMail()
end)

check('subject: written only when the player has not typed one', function()
    clearMail()
    SendMailSubjectEditBox:SetText('For the guild bank')
    M.Fill(); runFill()
    assert(SendMailSubjectEditBox.text == 'For the guild bank', 'typed subject kept')
    clearMail()
    -- the game put the attached item's name there (attached by hand before Fill Mail)
    bags[0][1].locked = true; attached[1] = {bag = 0, slot = 1, id = 2589}
    SendMailSubjectEditBox:SetText('Linen Cloth')
    M.Fill(); runFill()
    assert(SendMailSubjectEditBox.text == 'NgcFarm 25.11.2026', 'item-name subject replaced')
    clearMail()
    SendMailSubjectEditBox:SetText('NgcFarm 24.11.2026')
    M.Fill(); runFill()
    assert(SendMailSubjectEditBox.text == 'NgcFarm 25.11.2026', 'an earlier Mailer subject gets today')
    SendMailSubjectEditBox:SetText('Linen'); SendMailNameEditBox:SetText('Someoneelse')
    M.Fill()
    assert(SendMailSubjectEditBox.text == 'Linen', 'nothing touched when Fill Mail stops')
    clearMail()
end)

-- The game sends the mail: the hook sees it, the stacks leave the bags, the form clears.
local function sendMail(to)
    hooks.SendMail(to, SendMailSubjectEditBox.text, '')
    for k, a in pairs(attached) do bags[a.bag][a.slot] = false; attached[k] = nil end
    event('MAIL_SEND_SUCCESS')
end

check('after a Mailer mail is sent, the next one is filled; history records it', function()
    clearMail()
    bags[2] = {}; for i = 1, 16 do bags[2][i] = {id = 4306, n = 20} end    -- 21 stacks to mail
    M.Fill(); runFill()
    assert(attachedCount() == 12 and M.message:find('9 more go in the next mail', 1, true), M.message)
    sendMail('Bankalt')
    runFill()
    assert(attachedCount() == 9, 'the rest went into the next mail: ' .. attachedCount())
    assert(M.message:find('Attached 9 stacks', 1, true) and not M.message:find('more', 1, true), M.message)
    local h = db.mailer.history
    assert(#h == 1 and h[1].stacks == 12 and h[1].to == 'Bankalt' and h[1].from == 'Farmer-LivingFlame', 'recorded')
    assert(h[1].value == 12 * 1000 and h[1].items[4306] == 240 and h[1].t == now, tostring(h[1].value))
    sendMail('Bankalt')
    assert(not M.Filling() and attachedCount() == 0, 'nothing left: no refill')
    assert(#db.mailer.history == 2)
    -- off: the option on the module page
    local page = M.page
    page.refill:SetChecked(false); page.refill.scripts.OnClick(page.refill)
    assert(db.mailer.refill == false and not M.RefillOn())
    clearMail()
    bags[2] = {}; for i = 1, 16 do bags[2][i] = {id = 4306, n = 20} end
    M.Fill(); runFill()
    assert(M.message:find('more: send, then Fill Mail again', 1, true), M.message)
    sendMail('Bankalt')
    assert(attachedCount() == 0 and not M.Filling(), 'no refill when off')
    page.refill:SetChecked(true); page.refill.scripts.OnClick(page.refill)
    assert(M.RefillOn())
    -- a mail to someone else is not in the history
    attached[1] = {bag = 0, slot = 1, id = 2589}
    sendMail('Someoneelse')
    assert(#db.mailer.history == 3, 'only banker mail is recorded (3rd = the one above)')
    clearMail()
end)

check('history: totals and one row per day on the module page', function()
    local h = db.mailer.history
    h[#h + 1] = {t = now - 3 * 86400, to = 'Bankalt', stacks = 4, value = 500, gold = 2000, items = {}}
    h[#h + 1] = {t = now - 30 * 86400, to = 'Bankalt', stacks = 2, value = 100, items = {}}
    local days, totals = M.HistorySummary()
    assert(#days == 3 and days[1].label == '25.11.2026' and days[1].mails == 3, days[1].label)
    assert(totals.today.mails == 3 and totals.week.mails == 4 and totals.all.mails == 5)
    assert(totals.week.value == totals.today.value + 2500 and totals.all.value == totals.week.value + 100)
    local page = M.page
    page.tabHistory.scripts.OnClick(page.tabHistory)
    assert(page.historyView:IsShown() and not page.main:IsShown())
    assert(plain(page.historyRows[1].day.text):find('+ 25.11.2026', 1, true) and page.historyRows[1].mails.text == '3', page.historyRows[1].day.text)
    assert(page.historyRows[2].value.text:find('2500c', 1, true) and page.historyRows[2].value.text:find('2000c gold', 1, true))
    assert(page.historyRows[4].day.text == '' and page.historyTotals.text:find('All: ', 1, true))
    -- a click on a day lists its mails (newest first); a mail can be deleted on its own
    local hit = page.historyRows[1].hit
    hit.scripts.OnClick(hit)
    assert(plain(page.historyRows[1].day.text):find('– 25.11.2026', 1, true))
    assert(plain(page.historyRows[2].day.text):find('12:00', 1, true) and plain(page.historyRows[2].day.text):find('Farmer', 1, true))
    assert(plain(page.historyRows[5].day.text):find('+ 22.11.2026', 1, true), 'the next day after its 3 mails')
    page.historyRows[2].hit.scripts.OnEnter(page.historyRows[2].hit)          -- mail tooltip: items
    page.historyRows[3].del.scripts.OnClick(page.historyRows[3].del)
    assert(page.historyRows[3].del.text.text:find('Click again', 1, true) and #db.mailer.history == 5)
    local doomed = page.historyRows[3].del.entry.mail
    page.historyRows[3].del.scripts.OnClick(page.historyRows[3].del)
    assert(#db.mailer.history == 4, 'one mail deleted')
    for _, e in ipairs(db.mailer.history) do assert(e ~= doomed) end
    assert(page.historyRows[1].mails.text == '2' and plain(page.historyRows[4].day.text):find('+ 22.11.2026', 1, true))
    hit.scripts.OnClick(hit)
    assert(plain(page.historyRows[1].day.text):find('+ 25.11.2026', 1, true) and plain(page.historyRows[2].day.text):find('22.11.2026', 1, true), 'closed again')
    db.mailer.history[#db.mailer.history + 1] = doomed
    -- delete a day: the first click asks, the second deletes
    local del = page.historyRows[2].del
    assert(del.text.text:find('x', 1, true) and not page.historyRows[4].del.shown)
    del.scripts.OnClick(del)
    assert(del.text.text:find('Click again to delete', 1, true) and #db.mailer.history == 5, 'asks first')
    del.scripts.OnClick(del)
    assert(#db.mailer.history == 4 and not plain(page.historyRows[2].day.text):find(days[2].label, 1, true), 'that day is gone')
    assert(page.historyRows[3].day.text == '' and page.historyRows[2].del.text.text == '|cffff3b3bx|r')
    -- clear all: twice as well; switching tabs drops a pending confirmation
    page.historyClear.scripts.OnClick(page.historyClear)
    assert(page.historyClear.text == 'Click again to clear' and #db.mailer.history == 4)
    page.tabMain.scripts.OnClick(page.tabMain); page.tabHistory.scripts.OnClick(page.tabHistory)
    assert(page.historyClear.text == 'Clear history', 'confirmation dropped')
    page.historyClear.scripts.OnClick(page.historyClear); page.historyClear.scripts.OnClick(page.historyClear)
    assert(#db.mailer.history == 0 and page.historyEmpty.text:find('Nothing sent', 1, true) and page.historyClear.enabledFlag == false)
    -- many days scroll with the mouse wheel
    for i = 1, 20 do db.mailer.history[i] = {t = now - i * 86400, to = 'Bankalt', stacks = 1, value = 10, items = {}} end
    M.Refresh()
    assert(plain(page.historyRows[1].day.text):find(os.date('%d.%m.%Y', now - 86400), 1, true) and page.historyNote.text:find('Rows 1-16 of 20', 1, true))
    page.historyView.scripts.OnMouseWheel(page.historyView, -1)
    assert(page.historyOffset == 3 and plain(page.historyRows[1].day.text):find(os.date('%d.%m.%Y', now - 4 * 86400), 1, true))
    page.historyView.scripts.OnMouseWheel(page.historyView, -10)
    assert(page.historyOffset == 4, 'stops at the last day')
    db.mailer.history = {}
    page.tabMain.scripts.OnClick(page.tabMain)
end)

check('module page Items: the bag list away from the mailbox, with values and the red x', function()
    event('MAIL_CLOSED')
    local page = M.page
    page.tabItems.scripts.OnClick(page.tabItems)
    assert(page.itemsView:IsShown() and not page.main:IsShown())
    assert(visibleRows(page.itemsList) == '4306,2318,2589,765', visibleRows(page.itemsList))
    assert(page.itemsTotal.text:find('Total: 1720c', 1, true))
    page.itemsSort.scripts.OnClick(page.itemsSort)
    assert(visibleRows(page.itemsList) == '2318,2589,4306,765', 'sorted by name')
    page.itemsSort.scripts.OnClick(page.itemsSort)
    page.itemsList.rows[1].action.scripts.OnClick(page.itemsList.rows[1].action)
    assert(M.DB().ignored[4306] and not visibleRows(page.itemsList):find('4306'), 'ignored from the page')
    M.Unignore(4306)
    page.tabMain.scripts.OnClick(page.tabMain)
    event('MAIL_SHOW')
end)

check('Take All: items and gold from NgcFarm mail only, never COD; one take per confirmation', function()
    inbox = {
        {sender = 'Alt', subject = 'NgcFarm 25.11.2026', items = {[1] = 2589, [2] = 4306}},
        {sender = 'Guildie', subject = 'Hello', money = 500, items = {[1] = 2318}},
        {sender = 'Alt2', subject = 'NgcFarm 24.11.2026', money = 1500, items = {[1] = 765}},
        {sender = 'Scammer', subject = 'NgcFarm loot', cod = 100, items = {[1] = 2589}},
    }
    freeSlots = 20
    local f = M.frame
    M.RefreshFrame()
    assert(f.take.enabledFlag == true and f.take.text == 'Take All (2)', tostring(f.take.text))
    f.take.scripts.OnClick(f.take)
    assert(M.Taking() and f.take.text == 'Taking…' and f.fill.enabledFlag == false)
    for _ = 1, 20 do if not M.Taking() then break end; event('MAIL_INBOX_UPDATE') end
    assert(not M.Taking())
    assert(#inbox == 2 and inbox[1].subject == 'Hello' and inbox[2].cod == 100, 'other mail and COD mail untouched')
    assert(M.message:find('Took 3 stacks and 1500c from NgcFarm mail.', 1, true), M.message)
    M.RefreshFrame()
    assert(f.take.enabledFlag == false and f.take.text == 'Take All')
    local ok, msg = M.TakeAll(); assert(ok and msg:find('No NgcFarm mail', 1, true))
end)

check('Take All stops on full bags, a closed mailbox, or no answer', function()
    inbox = {{subject = 'NgcFarm 25.11.2026', items = {[1] = 2589, [2] = 4306}}}
    freeSlots = 1
    M.TakeAll()
    for _ = 1, 10 do if not M.Taking() then break end; event('BAG_UPDATE') end
    assert(M.message:find('Took 1 stack', 1, true) and M.message:find('bags are full', 1, true) and M.message:find('1 NgcFarm mail left', 1, true), M.message)
    freeSlots = 20
    M.TakeAll()
    assert(M.Taking())
    event('MAIL_CLOSED')
    assert(not M.Taking() and M.message:find('mailbox was closed', 1, true))
    event('MAIL_SHOW')
    local timers = {}
    C_Timer = {After = function(_, fn) timers[#timers + 1] = fn end}
    takeWorks = false
    inbox = {{subject = 'NgcFarm 25.11.2026', items = {[1] = 2589}}}
    M.TakeAll()
    for _ = 1, 200 do local fn = table.remove(timers, 1); if not fn then break end; fn() end
    assert(not M.Taking() and M.message:find('did not answer', 1, true), M.message)
    -- no events at all: the short re-check moves on as soon as the inbox shows the take
    takeWorks = true
    inbox = {{subject = 'NgcFarm 25.11.2026', money = 300, items = {[1] = 2589, [2] = 4306}}}
    timers = {}
    M.TakeAll()
    local rounds = 0
    for _ = 1, 50 do local fn = table.remove(timers, 1); if not fn then break end; rounds = rounds + 1; fn() end
    assert(not M.Taking() and #inbox == 0 and rounds <= 8, 'fast without events: ' .. rounds)
    assert(M.message:find('Took 2 stacks and 300c', 1, true), M.message)
    takeWorks, C_Timer, inbox = true, nil, {}
    M.RefreshFrame()
end)

-- Auction House filters for Take All -----------------------------------------------------------
local ALLY, HORDE, GOBLIN = 'Alliance Auction House', 'Horde Auction House', 'Blackwater Auction House'
local function ah(sender, kind, extra)
    local subjects = {expired = 'Auction expired: %s', cancelled = 'Auction cancelled: %s', sold = 'Auction successful: %s',
        won = 'Auction won: %s', outbid = 'Outbid on %s'}
    local m = {sender = sender, subject = subjects[kind]:format('Linen Cloth'), canReply = false, items = {}}
    if kind == 'expired' or kind == 'cancelled' then m.items[1] = 2589 end
    if kind == 'sold' then m.money = 900; m.invoice = 'seller' end
    if kind == 'won' then m.items[1] = 4306; m.invoice = 'buyer' end
    if kind == 'outbid' then m.money = 250 end
    for k, v in pairs(extra or {}) do m[k] = v end
    return m
end
local function setFilter(a, e) M.SetTakeFilter('ah', a); M.SetTakeFilter('expired', e) end
local function runTake()
    local ok, msg, state = M.TakeAll()
    for _ = 1, 60 do if not M.Taking() then break end; event('MAIL_INBOX_UPDATE') end
    assert(not M.Taking(), 'take finished')
    return ok, msg, state
end
local function mixedInbox()
    return {
        {sender = 'Alt', subject = 'NgcFarm 25.11.2026', items = {[1] = 765}},             -- 1 NgcFarm
        ah(ALLY, 'expired'),                                                               -- 2
        ah(HORDE, 'expired'),                                                              -- 3
        ah(GOBLIN, 'expired'),                                                             -- 4 neutral AH
        ah(ALLY, 'sold'),                                                                  -- 5
        ah(HORDE, 'won'),                                                                  -- 6
        ah(ALLY, 'cancelled'),                                                             -- 7
        ah(HORDE, 'outbid'),                                                               -- 8
        {sender = 'Guildie', subject = 'Hello', money = 500, items = {[1] = 2318}},        -- 9 player
        {sender = 'Trickster', subject = 'Auction expired: Linen Cloth', items = {[1] = 2589}},   -- 10 player, AH subject
        {sender = 'Auction House', subject = 'Auction expired: Linen Cloth', canReply = false, items = {[1] = 2589}}, -- 11 unknown sender
        ah(ALLY, 'expired', {cod = 100}),                                                  -- 12 COD
    }
end
local function left()
    local t = {}
    for _, m in ipairs(inbox) do t[#t + 1] = (m.sender or '?') .. '|' .. m.subject end
    return t
end
local function has(list, sender, subject)
    for _, l in ipairs(list) do if l == sender .. '|' .. subject then return true end end
    return false
end

check('AH filters: both off by default; Take All behaves as before', function()
    local f = M.TakeFilter()
    assert(f.ah == false and f.expired == false and db.mailer.takeAH == nil and db.mailer.takeExpired == nil)
    inbox = mixedInbox(); freeSlots = 40
    assert(M.InboxCount() == 1, 'only the NgcFarm mail: ' .. M.InboxCount())
    runTake()
    assert(#inbox == 11 and inbox[1].sender == ALLY, 'only the NgcFarm mail was taken')
    assert(M.message:find('from NgcFarm mail', 1, true), M.message)
end)

check('AH subjects: the client templates, anchored, escaped; %1$s; a missing string recognises nothing', function()
    assert(M.SubjectKind('Auction expired: Linen Cloth') == 'expired')
    assert(M.SubjectKind('Auction cancelled: Linen Cloth') == 'cancelled')
    assert(M.SubjectKind('Auction successful: Linen Cloth') == 'sold' and M.SubjectKind('Auction won: X') == 'won')
    assert(M.SubjectKind('Outbid on Linen Cloth') == 'outbid' and M.SubjectKind('Sale Pending: X') == 'pending')
    assert(M.SubjectKind('Expired: Linen Cloth') == nil and M.SubjectKind('Re: Auction expired: Linen Cloth') == nil)
    assert(M.SubjectKind('Auction expired') == nil and M.SubjectKind('') == nil and M.SubjectKind(nil) == nil)
    local saved = AUCTION_EXPIRED_MAIL_SUBJECT
    AUCTION_EXPIRED_MAIL_SUBJECT = 'Enchère (expirée) - %1$s.'
    assert(M.SubjectKind('Enchère (expirée) - Linen Cloth.') == 'expired', 'magic characters and %1$s')
    assert(M.SubjectKind('EnchèreX(expirée) - Linen Cloth.') == nil and M.SubjectKind('Enchère (expirée) - Linen Cloth!') == nil)
    AUCTION_EXPIRED_MAIL_SUBJECT = nil
    assert(M.SubjectKind('Auction expired: Linen Cloth') == nil, 'no client string: not recognised')
    -- two templates that both fit: not guessed
    AUCTION_EXPIRED_MAIL_SUBJECT = 'Auction %s'
    assert(M.SubjectKind('Auction won: X') == nil, 'ambiguous')
    AUCTION_EXPIRED_MAIL_SUBJECT = saved
end)

check('AH classification: kinds and sides; player, returned, GM, unknown and inconsistent mail not recognised', function()
    inbox = mixedInbox()
    local function kind(i) return table.concat({tostring((M.ClassifyMail(i))), tostring(select(2, M.ClassifyMail(i)))}, ':') end
    assert(kind(2) == 'expired:alliance' and kind(3) == 'expired:horde' and kind(4) == 'expired:neutral', kind(4))
    assert(kind(5) == 'sold:alliance' and kind(6) == 'won:horde' and kind(7) == 'cancelled:alliance' and kind(8) == 'outbid:horde')
    assert(kind(1) == 'nil:not system mail' and kind(9) == 'nil:not system mail', kind(1))
    assert(kind(10) == 'nil:not system mail', 'a player cannot make AH mail with the subject: ' .. kind(10))
    assert(kind(11) == 'nil:unknown sender', '"Auction" in the sender is not enough')
    inbox = {
        ah(ALLY, 'expired', {money = 100}),                      -- gold in an expired auction
        ah(ALLY, 'expired', {items = {}}),                       -- no item
        ah(ALLY, 'expired', {invoice = 'seller'}),               -- invoice does not fit
        ah(ALLY, 'sold', {invoice = 'buyer'}),
        ah(ALLY, 'expired', {returned = true}),
        ah(ALLY, 'expired', {gm = true}),
        {sender = ALLY, subject = 'Your auction', canReply = false, items = {[1] = 2589}},   -- unknown subject
        {sender = ALLY, subject = 'Something', canReply = false, money = 700, invoice = 'seller', items = {}},  -- invoice alone: sold
        ah(ALLY, 'won', {money = 5}),
    }
    for i = 1, 7 do assert(M.ClassifyMail(i) == nil, 'mail ' .. i .. ' ' .. kind(i)) end
    assert(kind(8) == 'sold:alliance' and M.ClassifyMail(9) == nil)
end)

check('AH filters: AH mail only = recognised Alliance / Horde mail; neutral, player, unknown, NgcFarm and COD stay', function()
    inbox = mixedInbox(); freeSlots = 40
    setFilter(true, false)
    assert(M.InboxCount() == 6, 'expired x2, sold, won, cancelled, outbid: ' .. M.InboxCount())
    runTake()
    local l = left()
    assert(#l == 6, table.concat(l, ', '))
    assert(has(l, 'Alt', 'NgcFarm 25.11.2026') and has(l, GOBLIN, 'Auction expired: Linen Cloth') and has(l, 'Guildie', 'Hello'))
    assert(has(l, 'Trickster', 'Auction expired: Linen Cloth') and has(l, 'Auction House', 'Auction expired: Linen Cloth'))
    assert(inbox[6].cod == 100 and inbox[6].items[1] == 2589, 'COD mail untouched')
    assert(M.message:find('Took 4 stacks and 1150c from Auction House mail.', 1, true), M.message)
end)

check('AH filters: expired auctions only = expired from any recognised AH; cancelled, sold, bought, player stay', function()
    inbox = mixedInbox(); freeSlots = 40
    setFilter(false, true)
    assert(M.InboxCount() == 3, M.InboxCount())
    runTake()
    local l = left()
    assert(#l == 9, table.concat(l, ', '))
    assert(not has(l, HORDE, 'Auction expired: Linen Cloth') and not has(l, GOBLIN, 'Auction expired: Linen Cloth'))
    assert(has(l, ALLY, 'Auction successful: Linen Cloth') and has(l, HORDE, 'Auction won: Linen Cloth'))
    assert(has(l, ALLY, 'Auction cancelled: Linen Cloth') and has(l, HORDE, 'Outbid on Linen Cloth'))
    assert(inbox[#inbox].cod == 100, 'the only Alliance "expired" left is the COD one')
    assert(M.message:find('Took 3 stacks from expired auctions.', 1, true), M.message)
end)

check('AH filters: both = expired auctions from the Alliance / Horde AH only', function()
    inbox = mixedInbox(); freeSlots = 40
    setFilter(true, true)
    assert(M.InboxCount() == 2, M.InboxCount())
    runTake()
    local l = left()
    assert(#l == 10 and has(l, GOBLIN, 'Auction expired: Linen Cloth') and not has(l, HORDE, 'Auction expired: Linen Cloth'))
    assert(M.message:find('Took 2 stacks from expired Alliance / Horde auctions.', 1, true), M.message)
    setFilter(false, false)
end)

check('AH filters: no match -> "No mail matches the filters." in the frame; Take All does nothing', function()
    inbox = {{sender = 'Guildie', subject = 'Hello', money = 500, items = {[1] = 2318}}, ah(ALLY, 'sold')}
    setFilter(false, true)
    M.message = nil
    local f = M.frame
    M.RefreshFrame()
    assert(f.filterInfo.text == 'No mail matches the filters.', tostring(f.filterInfo.text))
    assert(f.take.enabledFlag == false and f.take.text == 'Take All')
    local ok, msg = M.TakeAll()
    assert(ok and msg == 'No mail matches the filters.' and #inbox == 2)
    setFilter(true, false)
    assert(f.filterInfo.text == 'Take All: 1 mail (Auction House mail).' and f.take.text == 'Take All (1)', f.filterInfo.text)
    setFilter(false, false)
    assert(f.filterInfo.text == '', 'no filter: no line')
end)

check('AH filters: indexes move while taking (new mail on top, mail removed): each take re-checks its mail', function()
    inbox = {ah(ALLY, 'expired'), {sender = 'Guildie', subject = 'Hello', items = {[1] = 2318}}, ah(HORDE, 'expired'),
        ah(ALLY, 'cancelled'), ah(HORDE, 'expired', {items = {[1] = 2589, [2] = 4306}})}
    freeSlots = 40
    setFilter(false, true)
    local base, n = TakeInboxItem, 0
    TakeInboxItem = function(i, a)
        local m = inbox[i]
        assert(M.ClassifyMail(i) == 'expired', 'took from a mail that is not an expired auction: ' .. tostring(m.subject))
        base(i, a); n = n + 1
        if n == 1 then table.insert(inbox, 1, {sender = 'Newbie', subject = 'Auction expired: Silk Cloth', items = {[1] = 4306}}) end
        if n == 2 then table.remove(inbox, 2) end              -- someone else's take: indexes shift down
    end
    runTake()
    TakeInboxItem = base
    local l = left()
    assert(#l == 3 and has(l, 'Newbie', 'Auction expired: Silk Cloth') and has(l, ALLY, 'Auction cancelled: Linen Cloth'), table.concat(l, ', '))
    assert(n >= 3, 'both attachments of the two-item mail: ' .. n)
    setFilter(false, false)
end)

check('AH filters: full bags and a closed mailbox stop Take All; matching mail is counted', function()
    inbox = {ah(ALLY, 'expired'), ah(HORDE, 'expired'), {sender = 'Guildie', subject = 'Hello', items = {[1] = 2318}}}
    freeSlots = 1
    setFilter(true, true)
    runTake()
    assert(M.message:find('Took 1 stack from expired', 1, true) and M.message:find('bags are full', 1, true)
        and M.message:find('1 matching mail left', 1, true), M.message)
    freeSlots = 20
    local timers = {}
    C_Timer = {After = function(_, fn) timers[#timers + 1] = fn end}
    takeWorks = false
    M.TakeAll()
    assert(M.Taking())
    event('MAIL_CLOSED')
    assert(not M.Taking() and M.message:find('mailbox was closed', 1, true))
    event('MAIL_SHOW')
    takeWorks, C_Timer = true, nil
    setFilter(false, false)
end)

check('AH filters: the switches are locked while Take All runs; frame and module page share them', function()
    local f, page = M.frame, M.page
    inbox = {ah(ALLY, 'expired')}
    freeSlots = 20
    local timers = {}
    C_Timer = {After = function(_, fn) timers[#timers + 1] = fn end}
    takeWorks = false
    setFilter(true, false)
    assert(f.filterAH.checked and page.filterAH.checked, 'page shows the frame setting')
    M.TakeAll()
    assert(M.Taking() and f.filterAH.enabledFlag == false and f.filterExpired.enabledFlag == false)
    assert(page.filterExpired.enabledFlag == false, 'locked on the module page too')
    f.filterExpired:SetChecked(true); f.filterExpired.scripts.OnClick(f.filterExpired)
    assert(M.TakeFilter().expired == false and f.filterExpired.checked == false, 'click undone')
    assert(M.SetTakeFilter('ah', false) == false and M.TakeFilter().ah == true)
    event('MAIL_CLOSED'); event('MAIL_SHOW')
    takeWorks, C_Timer = true, nil
    M.RefreshAll()
    assert(f.filterAH.enabledFlag == true and page.filterAH.enabledFlag == true, 'unlocked')
    page.filterExpired:SetChecked(true); page.filterExpired.scripts.OnClick(page.filterExpired)
    M.RefreshFrame()
    assert(db.mailer.takeExpired == true and f.filterExpired.checked == true, 'set on the page, shown at the mailbox')
    setFilter(false, false)
    assert(db.mailer.takeAH == false and db.mailer.takeExpired == false)
end)

check('AH filters: another client language (subjects and senders from the client, senders learned from invoices)', function()
    locale = 'deDE'
    local saved = {AUCTION_EXPIRED_MAIL_SUBJECT, AUCTION_SOLD_MAIL_SUBJECT, FACTION_ALLIANCE, FACTION_HORDE}
    AUCTION_EXPIRED_MAIL_SUBJECT, AUCTION_SOLD_MAIL_SUBJECT = 'Auktion abgelaufen: %s', 'Auktion erfolgreich: %s'
    FACTION_ALLIANCE, FACTION_HORDE = 'Allianz', 'Horde'
    local DE = 'Auktionshaus der Allianz'
    inbox = {
        {sender = DE, subject = 'Auktion abgelaufen: Leinenstoff', canReply = false, items = {[1] = 2589}},
        {sender = DE, subject = 'Auction expired: Linen Cloth', canReply = false, items = {[1] = 2589}},   -- English subject
    }
    setFilter(true, true)
    assert(M.InboxCount() == 0, 'unknown German sender: nothing taken yet')
    -- a sale arrives: its invoice proves the sender is the Auction House
    inbox[3] = {sender = DE, subject = 'Auktion erfolgreich: Leinenstoff', canReply = false, money = 800, invoice = 'seller', items = {}}
    assert(M.InboxCount() == 1 and M.AuctionSender(DE) == 'alliance', 'learned; only the German subject fits')
    assert(db.mailer.ahSenders[DE] == true)
    -- a player cannot teach a sender: an invoice only comes with system mail
    inbox[4] = {sender = 'Faker', subject = 'Auktion erfolgreich: X', money = 1, invoice = 'seller', items = {}}
    M.InboxCount()
    assert(db.mailer.ahSenders.Faker == nil)
    -- a learned sender whose name does not show the faction: AH mail, side unknown
    local RU = 'Аукционный дом Орды'
    FACTION_HORDE = 'Орда'
    inbox = {{sender = RU, subject = 'Auktion erfolgreich: X', canReply = false, money = 5, invoice = 'seller', items = {}},
        {sender = RU, subject = 'Auktion abgelaufen: X', canReply = false, items = {[1] = 2589}}}
    setFilter(false, true); assert(M.InboxCount() == 1, 'expired only: any recognised AH')
    setFilter(true, true); assert(M.InboxCount() == 0, 'both: the side must be Alliance or Horde')
    setFilter(true, false); assert(M.InboxCount() == 0)
    setFilter(false, false)
    db.mailer.ahSenders = nil
    locale = 'enUS'
    AUCTION_EXPIRED_MAIL_SUBJECT, AUCTION_SOLD_MAIL_SUBJECT, FACTION_ALLIANCE, FACTION_HORDE = saved[1], saved[2], saved[3], saved[4]
    inbox = {}
end)

check('scroll: the mouse wheel moves through a long list', function()
    for i = 1, 40 do bags[3][i] = {id = 10000 + i, n = 1}; names[10000 + i] = ('Item %02d'):format(i); cached[10000 + i] = true end
    local f = M.frame
    M.RefreshFrame()
    local first = f.list.rows[1].data.id
    f.list.scripts.OnMouseWheel(f.list, -1)
    assert(f.list.offset == 3 and f.list.rows[1].data.id ~= first)
    f.list.scripts.OnMouseWheel(f.list, 100)
    assert(f.list.offset == 0)
    f.list.scripts.OnMouseWheel(f.list, -100)
    assert(f.list.offset == #f.list.data - f.list.visible)
    resetBags()
end)

check('bag changes refresh only what is on screen', function()
    local timers = {}
    C_Timer = {After = function(_, fn) timers[#timers + 1] = fn end}
    local f, page = M.frame, M.page
    local frameShown, pageShown = f:IsShown(), page:IsShown()
    f:Hide(); page:Hide()
    event('BAG_UPDATE'); event('GET_ITEM_INFO_RECEIVED')
    assert(#timers == 0, 'nothing on screen: no refresh while farming')
    page:Show(); event('BAG_UPDATE')
    assert(#timers == 1, 'module page on screen: one refresh')
    event('BAG_UPDATE'); assert(#timers == 1, 'a burst refreshes once')
    timers[1]()
    C_Timer = nil
    if frameShown then f:Show() end
    if not pageShown then page:Hide() end
end)

check('AH filters: saved in NgcFarmDB (account-wide) and back after /reload', function()
    M.SetTakeFilter('ah', true); M.SetTakeFilter('expired', true)
    -- /reload: SavedVariables keep NgcFarmDB (here: the same db table), the addon code runs again
    local ns2 = {}
    assert(loadfile('Mailer.lua'))('NgcFarm_Mailer', ns2)
    local M2 = ns2.Mailer
    local f = M2.TakeFilter()
    assert(f.ah == true and f.expired == true, 'filters kept')
    local page = CreateFrame('Frame')
    registered.Build(page, NgcFarmAPI)
    assert(page.filterAH.checked == true and page.filterExpired.checked == true, 'module page shows them after the reload')
    player = 'Alt'
    assert(M2.TakeFilter().ah == true, 'account-wide like the other options')
    player = 'Farmer'
    M2.SetTakeFilter('ah', false); M2.SetTakeFilter('expired', false)
end)

print(failed == 0 and 'all tests passed' or (failed .. ' failed'))
if failed > 0 then os.exit(1) end
