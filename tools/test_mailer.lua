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
        button = function(parent, text, x, y, w, fn) local b = CreateFrame('Button', nil, parent); b.text = text; b:SetScript('OnClick', fn); return b end,
        edit = function(parent) return CreateFrame('EditBox', nil, parent) end,
        skin = noop},
    Money = function(c) return c .. 'c' end,
    ItemValue = function(id, count) local unit = ({[2589] = 10, [4306] = 50, [2318] = 30, [3371] = 1})[id]; return unit and unit * count end,
}
-- NgcFarm's price mechanism (1.4.2 Total: AH from it, never the vendor price in its place)
NgcFarm = {Prices = {
    Market = function(id) local unit = ({[2589] = 10, [4306] = 50, [2318] = 30, [3371] = 1})[id]; return unit, unit and {source = 'Auctionator'} or 'no-market-price' end,
    Source = function() return 'auctionator' end, SOURCE_NAMES = {auctionator = 'Auctionator'},
    FallbackEnabled = function() return false end}}
-- 0.2.0 data (one banker / ignore list for the account) is moved to the first character.
NgcFarmAPI.DB('mailer').banker = 'Oldbank'
NgcFarmAPI.DB('mailer').ignored = {[1234] = {name = 'Old Ignored'}}

local ns = {}
local function loadAddon(n)                                  -- the files of the TOC, in order
    for _, file in ipairs({'Mailer.lua', 'Characters.lua', 'Collect.lua', 'Rules.lua', 'Panels.lua'}) do assert(loadfile(file))('NgcFarm_Mailer', n) end
end
loadAddon(ns)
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

check('NgcFarm 3.4 shortcut: opens the Mailer page away from a mailbox, its window at one; never fills or sends', function()
    local sc = registered.shortcut
    assert(sc and sc.label == 'Mailer' and sc.action == 'Open mailer' and type(sc.Open) == 'function')
    local toc = assert(io.open('NgcFarm_Mailer.toc', 'rb')):read('*a')
    assert(toc:find('## X-NgcFarm-Module: mailer', 1, true) and toc:find('## X-NgcFarm-Action: Open mailer', 1, true))
    opened = nil
    assert(not M.mailboxOpen and sc.Open() == true and opened == 'mailer', 'page')
    assert(sc.Hint():find('Mailbox closed', 1, true))
    local shown, sent = nil, 0
    local show, fill, mf = M.ShowFrame, M.Fill, _G.MailFrame
    M.ShowFrame = function() shown = true end
    M.Fill = function() sent = sent + 1 end
    _G.MailFrame = mf or {}
    M.mailboxOpen = true; opened = nil
    local ok, err = pcall(function()
        assert(sc.Open() == true and shown and opened == nil and sent == 0, 'the window beside the mailbox')
        assert(sc.Hint():find('beside the mailbox', 1, true))
    end)
    M.mailboxOpen = false; M.ShowFrame, M.Fill, _G.MailFrame = show, fill, mf
    assert(ok, err)
end)

check('settings are account-wide; 0.2.0 data becomes the default profile', function()
    assert(M.Banker() == 'Oldbank' and M.ActiveProfile().ignored[1234])
    local m = db.mailer
    assert(m.recipients and m.recipients.migrated['@account'] and #M.Profiles() == 1)
    player = 'Alt'
    assert(M.Banker() == 'Oldbank' and M.ActiveProfile().ignored[1234], 'another character sees the same profiles')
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
    assert(M.Banker() == 'Bankalt' and page.banker:GetText() == 'Bankalt')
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
    assert(f.list.rows[1].group and f.list.rows[1].group.name == 'Trade Goods' and f.list.rows[1].group.count == 4, '1.3.0: group header first')
    assert(f.list.rows[2].value.text:find('10', 1, true) and f.list.rows[5].value.text:find('—', 1, true), 'value column')
    assert(f.total.text:find('AH: 1720c', 1, true) and f.total.text:find('(partial)', 1, true), f.total.text)
    assert(f.total.text:find('Vendor: 80c', 1, true) and not f.total.text:find('Gold', 1, true), f.total.text)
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

check('red - ignores (all stacks of it); Ignored tab with Restore; module page in sync', function()
    local f = M.frame
    local row; for _, r in ipairs(f.list.rows) do if r.data and r.data.id == 2589 then row = r end end
    assert(row and row.minus.shown and row.minus.active and not row.action.shown, 'Items: + / - instead of the x')
    row.minus.scripts.OnClick(row.minus)
    assert(M.ActiveProfile().ignored[2589] and M.ActiveProfile().ignored[2589].name == 'Linen Cloth')
    assert(not visibleRows(f.list):find('2589'), 'both linen stacks gone')
    assert(f.tabIgnored.text == 'Ignored (1)' and M.page.tabIgnored.text == 'Ignored (1)')
    f.tabIgnored.scripts.OnClick(f.tabIgnored)
    assert(visibleRows(f.list) == '2589' and f.list.rows[2].action.text.text:find('Restore', 1, true))
    M.page.tabIgnored.scripts.OnClick(M.page.tabIgnored)
    assert(visibleRows(M.page.ignoredList) == '2589', 'same data on the module page')
    M.page.ignoredList.rows[2].action.scripts.OnClick(M.page.ignoredList.rows[2].action)
    assert(M.ActiveProfile().ignored[2589] == nil and visibleRows(f.list) == '' and f.tabIgnored.text == 'Ignored (0)', 'synced')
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
    ok, msg = M.Fill(); assert(not ok and msg:find('is the recipient', 1, true))
    M.SetBanker('')
    ok, msg = M.Fill(); assert(not ok and msg:find('No recipient', 1, true) and attachedCount() == 0)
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

check('module page Items: the bag list away from the mailbox, with values and the red -', function()
    event('MAIL_CLOSED')
    local page = M.page
    page.tabItems.scripts.OnClick(page.tabItems)
    assert(page.itemsView:IsShown() and not page.main:IsShown())
    assert(visibleRows(page.itemsList) == '4306,2318,2589,765', visibleRows(page.itemsList))
    assert(page.itemsTotal.text:find('AH: 1720c', 1, true), page.itemsTotal.text)
    page.itemsSort.scripts.OnClick(page.itemsSort)
    assert(visibleRows(page.itemsList) == '2318,2589,4306,765', 'sorted by name')
    page.itemsSort.scripts.OnClick(page.itemsSort)
    page.itemsList.rows[2].minus.scripts.OnClick(page.itemsList.rows[2].minus)
    assert(M.ActiveProfile().ignored[4306] and not visibleRows(page.itemsList):find('4306'), 'ignored from the page')
    M.Unignore(4306)
    page.tabMain.scripts.OnClick(page.tabMain)
    event('MAIL_SHOW')
end)

check('Collect All (1.4.0): items and gold from every mail, never COD; button turns into Stop; one take per confirmation', function()
    inbox = {
        {sender = 'Alt', subject = 'NgcFarm 25.11.2026', items = {[1] = 2589, [2] = 4306}},
        {sender = 'Guildie', subject = 'Hello', money = 500, items = {[1] = 2318}},
        {sender = 'Alt2', subject = 'NgcFarm 24.11.2026', money = 1500, items = {[1] = 765}},
        {sender = 'Scammer', subject = 'NgcFarm loot', cod = 100, items = {[1] = 2589}},
    }
    freeSlots = 20
    local f = M.frame
    M.SetView('items')
    M.RefreshFrame()
    assert(f.take == f.collectAll and f.collectAll.enabledFlag == true and f.collectAll.text == 'Collect All', tostring(f.collectAll.text))
    f.collectAll.scripts.OnClick(f.collectAll)
    assert(M.Collecting() and f.collectAll.text == 'Stop' and f.collectAll.enabledFlag == true and f.fill.enabledFlag == false)
    assert(f.collectAlts.enabledFlag == false and f.status.text:find('Collecting all mail: 0/3', 1, true), f.status.text)
    for _ = 1, 20 do if not M.Collecting() then break end; event('MAIL_INBOX_UPDATE') end
    assert(not M.Collecting())
    assert(#inbox == 1 and inbox[1].cod == 100, 'COD mail untouched')
    assert(M.message == 'Collect All: 20s 0c, 4 items.', M.message)
    local res = M.LastCollect()
    assert(res.full == 3 and res.partial == 0 and res.units == 4 and res.stacks == 4 and res.gold == 2000 and res.skipped.cod == 1)
    M.RefreshFrame()
    assert(f.collectAll.enabledFlag == false and f.collectAll.text == 'Collect All')
    local ok, msg = M.TakeAll(); assert(ok and msg:find('No mail to collect', 1, true) and msg:find('1 COD message', 1, true), msg)
end)

check('Collect All stops on full bags, a closed mailbox, or no answer', function()
    inbox = {{subject = 'NgcFarm 25.11.2026', items = {[1] = 2589, [2] = 4306}}}
    freeSlots = 1
    M.TakeAll()
    for _ = 1, 10 do if not M.Collecting() then break end; event('BAG_UPDATE') end
    assert(M.message:find('1 item', 1, true) and M.message:find('bags are full', 1, true), M.message)
    assert(M.LastCollect().partial == 1 and M.LastCollect().reason == 'full')
    freeSlots = 20
    M.TakeAll()
    assert(M.Collecting())
    event('MAIL_CLOSED')
    assert(not M.Collecting() and M.message:find('mailbox was closed', 1, true))
    event('MAIL_SHOW'); event('MAIL_INBOX_UPDATE')
    local timers = {}
    C_Timer = {After = function(_, fn) timers[#timers + 1] = fn end}
    takeWorks = false
    inbox = {{subject = 'NgcFarm 25.11.2026', items = {[1] = 2589}}}
    M.TakeAll()
    for _ = 1, 400 do local fn = table.remove(timers, 1); if not fn then break end; fn() end
    assert(not M.Collecting() and M.message:find('did not answer', 1, true), M.message)
    -- no events at all: the short re-check moves on as soon as the inbox shows the take
    takeWorks = true
    inbox = {{subject = 'NgcFarm 25.11.2026', money = 300, items = {[1] = 2589, [2] = 4306}}}
    timers = {}
    M.TakeAll()
    local rounds = 0
    for _ = 1, 50 do local fn = table.remove(timers, 1); if not fn then break end; rounds = rounds + 1; fn() end
    assert(not M.Collecting() and #inbox == 0 and rounds <= 8, 'fast without events: ' .. rounds)
    assert(M.message == 'Collect All: 3s 0c, 2 items.', M.message)
    takeWorks, C_Timer, inbox = true, nil, {}
    M.RefreshFrame()
end)

-- Gold only (Take All) ---------------------------------------------------------------------------
local moneyTakes, itemTakes = 0, 0
local function countingTakes()
    local tm, ti = TakeInboxMoney, TakeInboxItem
    TakeInboxMoney = function(i) moneyTakes = moneyTakes + 1; return tm(i) end
    TakeInboxItem = function(i, a) itemTakes = itemTakes + 1; return ti(i, a) end
    return function() TakeInboxMoney, TakeInboxItem = tm, ti end
end
local function runTake()
    event('MAIL_INBOX_UPDATE')
    local ok, msg = M.TakeAll()
    for _ = 1, 60 do if not M.Taking() then break end; event('MAIL_INBOX_UPDATE') end
    assert(not M.Taking(), 'take finished')
    return ok, msg
end
local function mixed()
    return {
        {sender = 'Alliance Auction House', subject = 'Auction successful: Linen Cloth', money = 900, items = {}},   -- 1 money only
        {sender = 'Alt', subject = 'NgcFarm 25.11.2026', items = {[1] = 765}},                                       -- 2 items only (NgcFarm)
        {sender = 'Guildie', subject = 'Hello', money = 500, items = {[1] = 2318, [2] = 2589}},                       -- 3 money + items
        {sender = 'Scammer', subject = 'Pay me', money = 0, cod = 100, items = {[1] = 2589}},                         -- 4 COD
        {sender = 'Alt2', subject = 'NgcFarm 24.11.2026', money = 1500, items = {[1] = 4306}},                       -- 5 NgcFarm money + item
        {sender = 'Horde Auction House', subject = 'Auction expired: Silk Cloth', items = {[1] = 4306}},             -- 6 items only (AH)
    }
end

check('Gold only: off by default; Collect All takes items and gold from every mail but COD', function()
    assert(M.GoldOnly() == false and db.mailer.goldOnly == nil)
    inbox = mixed(); freeSlots = 40
    assert(M.InboxCount() == 5, M.InboxCount())
    runTake()
    assert(#inbox == 1 and inbox[1].cod == 100, 'everything but COD taken')
    assert(M.message == 'Collect All: 29s 0c, 5 items.', M.message)
end)

check('Gold only: money from every mail with money; items, item-only mail and COD stay; never takes an item', function()
    inbox = mixed(); freeSlots = 40
    local restore = countingTakes(); moneyTakes, itemTakes = 0, 0
    assert(M.SetGoldOnly(true) and db.mailer.goldOnly == true)
    assert(M.InboxCount() == 3, 'money only, money + items, NgcFarm with money: ' .. M.InboxCount())
    local f = M.frame
    M.RefreshFrame()
    assert(f.take.text == 'Collect All' and M.GoldSummary() == '3 messages · 29s 0c', M.GoldSummary())
    runTake()
    restore()
    assert(itemTakes == 0 and moneyTakes == 3, ('money %d, items %d'):format(moneyTakes, itemTakes))
    -- the money-only mail is empty (the game removes it); mails with items keep them, money gone
    assert(#inbox == 5, #inbox)
    local bySender = {}
    for _, m in ipairs(inbox) do bySender[m.sender] = m end
    assert(bySender.Guildie.money == 0 and bySender.Guildie.items[1] == 2318 and bySender.Guildie.items[2] == 2589)
    assert(bySender.Alt2.money == 0 and bySender.Alt2.items[1] == 4306)
    assert(bySender.Alt.items[1] == 765 and bySender['Horde Auction House'].items[1] == 4306, 'item-only mail untouched')
    assert(bySender.Scammer.cod == 100 and bySender.Scammer.items[1] == 2589, 'COD untouched')
    assert(M.message == 'Collect All: 29s 0c.', M.message)
    local lines = table.concat(M.CollectLines(M.LastCollect()), '|')
    assert(lines:find('Items stay in the mailbox (Gold only).', 1, true) and not lines:find('Skipped', 1, true), lines)
    M.RefreshFrame()
    assert(M.GoldSummary() == 'Nothing to collect.' and f.take.enabledFlag == false)
    local ok, msg = M.TakeAll()
    assert(ok and msg:find('No mail to collect.', 1, true), msg)
    M.SetGoldOnly(false)
    assert(M.GoldSummary() == '' and M.InboxCount() == 4, 'standard mode: the four mails with items')
end)

check('Gold only: full bags do not stop it (money needs no bag space)', function()
    inbox = mixed(); freeSlots = 0
    M.SetGoldOnly(true)
    runTake()
    assert(not M.message:find('bags are full', 1, true) and M.message == 'Collect All: 29s 0c.', M.message)
    freeSlots = 20
    M.SetGoldOnly(false)
end)

check('Gold only: indexes move while taking; each take re-checks its mail; closed mailbox stops', function()
    inbox = {{sender = 'A', subject = 'x', money = 100, items = {}}, {sender = 'B', subject = 'y', items = {[1] = 2589}},
        {sender = 'C', subject = 'z', money = 200, items = {[1] = 2318}}}
    M.SetGoldOnly(true)
    local base, n = TakeInboxMoney, 0
    TakeInboxMoney = function(i)
        assert((inbox[i].money or 0) > 0 and (inbox[i].cod or 0) == 0, 'took money from a mail without money')
        base(i); n = n + 1
        if n == 1 then table.insert(inbox, 1, {sender = 'New', subject = 'w', cod = 50, items = {[1] = 765}}) end   -- new COD mail on top
    end
    runTake()
    TakeInboxMoney = base
    assert(n == 2 and #inbox == 3, n .. ' takes, ' .. #inbox .. ' mails')
    assert(inbox[1].sender == 'New' and inbox[1].cod == 50 and inbox[3].sender == 'C' and inbox[3].items[1] == 2318)
    -- closed mailbox
    local timers = {}
    C_Timer = {After = function(_, fn) timers[#timers + 1] = fn end}
    takeWorks = false
    inbox = {{sender = 'A', subject = 'x', money = 100, items = {}}}
    M.TakeAll()
    assert(M.Taking())
    event('MAIL_CLOSED')
    assert(not M.Taking() and M.message:find('mailbox was closed', 1, true))
    event('MAIL_SHOW')
    takeWorks, C_Timer = true, nil
    M.SetGoldOnly(false)
end)

check('Gold only: money that will not come stops after 3 tries (no endless retry)', function()
    local timers = {}
    C_Timer = {After = function(_, fn) timers[#timers + 1] = fn end}
    local base, calls = TakeInboxMoney, 0
    TakeInboxMoney = function() calls = calls + 1 end                    -- the client never takes it
    inbox = {{sender = 'A', subject = 'x', money = 100, items = {[1] = 2589}}}
    M.SetGoldOnly(true)
    M.TakeAll()
    for _ = 1, 500 do local fn = table.remove(timers, 1); if not fn then break end; fn() end
    TakeInboxMoney = base
    assert(not M.Taking() and calls == 3 and M.message:find('did not answer', 1, true), calls .. ' ' .. M.message)
    assert(inbox[1].money == 100 and inbox[1].items[1] == 2589)
    C_Timer = nil
    M.SetGoldOnly(false)
end)

check('Gold only: locked while Take All runs; mailbox frame and module page share it', function()
    local f, page = M.frame, M.page
    local timers = {}
    C_Timer = {After = function(_, fn) timers[#timers + 1] = fn end}
    takeWorks = false
    inbox = {{sender = 'A', subject = 'x', money = 100, items = {}}}
    page.gold:SetChecked(true); page.gold.scripts.OnClick(page.gold)
    M.RefreshFrame()
    assert(f.gold.checked == true and M.GoldOnly(), 'set on the page, shown at the mailbox')
    M.TakeAll()
    assert(M.Taking() and f.gold.enabledFlag == false and page.gold.enabledFlag == false)
    f.gold:SetChecked(false); f.gold.scripts.OnClick(f.gold)
    assert(M.GoldOnly() == true and f.gold.checked == true, 'click undone while locked')
    assert(M.SetGoldOnly(false) == false)
    event('MAIL_CLOSED'); event('MAIL_SHOW')
    takeWorks, C_Timer = true, nil
    M.RefreshAll()
    assert(f.gold.enabledFlag == true and page.gold.enabledFlag == true, 'unlocked')
    f.gold:SetChecked(false); f.gold.scripts.OnClick(f.gold)
    M.Refresh()
    assert(db.mailer.goldOnly == false and page.gold.checked == false)
    inbox = {}
end)

check('scroll: the mouse wheel moves through a long list', function()
    M.SetView('items')
    for i = 1, 40 do bags[3][i] = {id = 10000 + i, n = 1}; names[10000 + i] = ('Item %02d'):format(i); cached[10000 + i] = true end
    local f = M.frame
    M.RefreshFrame()
    local first = f.list.rows[2].data.id
    f.list.scripts.OnMouseWheel(f.list, -1)
    assert(f.list.offset == 3 and f.list.rows[2].data.id ~= first)
    f.list.scripts.OnMouseWheel(f.list, 100)
    assert(f.list.offset == 0)
    f.list.scripts.OnMouseWheel(f.list, -100)
    assert(f.list.offset == #f.list.display - f.list.visible, 'to the last row (headers count as rows)')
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

check('Gold only: saved in NgcFarmDB (account-wide) and back after /reload; 0.6.0 filters removed, not migrated', function()
    M.SetGoldOnly(true)
    db.mailer.takeAH, db.mailer.takeExpired, db.mailer.ahSenders = true, true, {X = true}   -- left by the 0.6.0 test build
    -- /reload: SavedVariables keep NgcFarmDB (here: the same db table), the addon code runs again
    local ns2 = {}
    unhook(); loadAddon(ns2)
    local M2 = ns2.Mailer
    assert(M2.GoldOnly() == true, 'kept')
    local page = CreateFrame('Frame')
    registered.Build(page, NgcFarmAPI)
    assert(page.gold.checked == true, 'module page shows it after the reload')
    assert(db.mailer.takeAH == nil and db.mailer.takeExpired == nil and db.mailer.ahSenders == nil)
    player = 'Alt'
    assert(M2.GoldOnly() == true, 'account-wide like the other options')
    player = 'Farmer'
    M2.SetGoldOnly(false)
    db.mailer.takeAH = true                     -- an old filter alone never turns Gold only on
    assert(M2.GoldOnly() == false)
end)

print(failed == 0 and 'all tests passed' or (failed .. ' failed'))
if failed > 0 then os.exit(1) end
