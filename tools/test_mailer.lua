-- texlua tools/test_mailer.lua   (mocked WoW API; NgcFarmAPI stubbed)
local noop = function() end
local F = {}
local FM = {__index = function(_, k) return F[k] or (type(k) == 'string' and k:match('^%u') and noop) or nil end}
function F:SetScript(k, v) self.scripts[k] = v end
function F:RegisterEvent(e) self.events[e] = true end
function F:SetSize(w, h) self.w, self.h = w, h end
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
function F:SetChecked(v) self.checked = v end
function F:SetEnabled(v) self.enabledFlag = v end
function F:CreateTexture() return CreateFrame('Texture', nil, self) end
function F:CreateFontString() return CreateFrame('FontString', nil, self) end
function F:AddLine(t) self.lines = self.lines or {}; self.lines[#self.lines + 1] = t end
function CreateFrame(kind, name, parent)
    local f = setmetatable({kind = kind, parent = parent, scripts = {}, events = {}, shown = true}, FM)
    if name then _G[name] = f end
    return f
end
GameTooltip = CreateFrame('GameTooltip')
NUM_BAG_SLOTS = 4

-- Bags: bag 4 is a profession bag (herbs). Slot contents: {itemID, count, bound, locked}
local bags
local function resetBags()
    bags = {
        [0] = {{id = 2589, n = 20}, {id = 6948, n = 1, bound = true}, {id = 2589, n = 7}, {id = 4306, n = 20}},
        [1] = {{id = 2318, n = 15}, {id = 5000, n = 1, quest = true}},
        [2] = {}, [3] = {},
        [4] = {{id = 765, n = 18}, {id = 2447, n = 5, locked = true}},
    }
end
resetBags()
local names = {[2589] = 'Linen Cloth', [6948] = 'Hearthstone', [4306] = 'Silk Cloth', [2318] = 'Light Leather',
    [5000] = 'Quest Thing', [765] = 'Silverleaf', [2447] = 'Peacebloom'}
C_Container = {
    GetContainerNumSlots = function(bag) return bags[bag] and #bags[bag] or 0 end,
    GetContainerItemInfo = function(bag, slot)
        local s = bags[bag] and bags[bag][slot]
        if not s then return nil end
        return {itemID = s.id, stackCount = s.n, hyperlink = '|cffffffff|Hitem:' .. s.id .. '|h[' .. names[s.id] .. ']|h|r',
            iconFileID = 100 + s.id, quality = 1, isBound = s.bound or s.quest or false, isLocked = s.locked or false}
    end,
    PickupContainerItem = function(bag, slot) Cursor = {bag = bag, slot = slot} end,
}
local attached = {}
function GetSendMailItem(i) return attached[i] and 'x' or nil end
function ClickSendMailItemButton(i)
    assert(Cursor, 'an item on the cursor')
    attached[i] = Cursor; Cursor = nil
end
function CursorHasItem() return Cursor ~= nil end
function ClearCursor() Cursor = nil end
function UnitName() return 'Farmer' end
local tabClicked
function MailFrameTab_OnClick(_, id) tabClicked = id; SendMailFrame.shown = true end
SendMailFrame = CreateFrame('Frame', 'SendMailFrame'); SendMailFrame.shown = false
SendMailNameEditBox = CreateFrame('EditBox', 'SendMailNameEditBox')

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
}

local ns = {}
assert(loadfile('Mailer.lua'))('NgcFarm_Mailer', ns)
local M = ns.Mailer
local failed = 0
local function check(name, fn)
    local ok, err = pcall(fn)
    print((ok and 'ok   ' or 'FAIL ') .. name .. (ok and '' or ('\n     ' .. tostring(err))))
    if not ok then failed = failed + 1 end
end
local function ids(list) local t = {}; for _, e in ipairs(list) do t[#t + 1] = e.id end; return table.concat(t, ',') end
local function visibleRows(list) local t = {}; for _, r in ipairs(list.rows) do if r.shown and r.data then t[#t + 1] = r.data.id end end; return table.concat(t, ',') end

check('registers as the NgcFarm module "mailer" with the Mailer icon', function()
    assert(registered and registered.id == 'mailer' and registered.name == 'Mailer' and registered.Build and registered.OnShow)
    assert(registered.icon == 'Interface\\AddOns\\NgcFarm_Mailer\\mailer')
end)

check('module page: banker is saved from the edit box (trimmed) and shown', function()
    local page = CreateFrame('Frame')
    registered.Build(page, NgcFarmAPI)
    assert(page.status:GetText():find('not set yet', 1, true) and page.status:GetText():find('closed', 1, true))
    page.banker:SetText('  Bankalt ')
    page.banker.scripts.OnEnterPressed(page.banker)
    assert(db.mailer.banker == 'Bankalt', tostring(db.mailer.banker))
    assert(page.status:GetText():find('Bankalt', 1, true))
    page.banker:SetText('')
    page.banker.scripts.OnEditFocusLost(page.banker)
    assert(db.mailer.banker == nil, 'cleared')
    M.SetBanker('Bankalt')
    assert(page.banker:GetText() == 'Bankalt')
end)

check('scan: mailable items from all bags incl. the profession bag, grouped, bound/quest left out', function()
    local list, stacks = M.Scan()
    local byId = {}; for _, e in ipairs(list) do byId[e.id] = e end
    assert(byId[2589] and byId[2589].count == 27 and byId[2589].stacks == 2, 'linen grouped 20+7')
    assert(byId[765] and byId[2447], 'herbs from bag 4 (profession bag)')
    assert(not byId[6948], 'soulbound hearthstone left out')
    assert(not byId[5000], 'quest item left out')
    assert(#list == 5 and #stacks == 6, #list .. ' ' .. #stacks)
    assert(byId[2589].name == 'Linen Cloth')
    local sorted = {}; for _, e in ipairs(list) do sorted[#sorted + 1] = e.name end
    assert(table.concat(sorted, ',') == 'Light Leather,Linen Cloth,Peacebloom,Silk Cloth,Silverleaf', table.concat(sorted, ','))
end)

check('mailbox tab: pinned to the mailbox, Mailer icon, click toggles the frame (same size as the mailbox)', function()
    MailFrame = CreateFrame('Frame', 'MailFrame'); MailFrame:SetSize(338, 424)
    local ev = M._events
    assert(ev.events.MAIL_SHOW and ev.events.MAIL_CLOSED and ev.events.BAG_UPDATE)
    ev.scripts.OnEvent(ev, 'MAIL_SHOW')
    local tab = NgcFarmMailerTab
    assert(tab and tab.parent == MailFrame and tab:IsShown(), 'a child of the mailbox')
    assert(tab.point[1] == 'TOPLEFT' and tab.point[2] == MailFrame and tab.point[3] == 'TOPRIGHT')
    assert(tab.normal == 'Interface\\AddOns\\NgcFarm_Mailer\\mailer', 'logo with the envelope')
    assert(not M.frame or not M.frame:IsShown(), 'closed until clicked')
    tab.scripts.OnClick(tab, 'LeftButton')
    local f = NgcFarmMailerFrame
    assert(f and f == M.frame and f:IsShown() and f.parent == MailFrame)
    assert(f.w == 338 and f.h == 424, 'same size as the mailbox')
    assert(f.point[2] == MailFrame and f.point[3] == 'TOPRIGHT', 'beside it')
    assert(tab.checked == true and db.mailer.frameOpen == true)
    assert(f.to:GetText():find('Bankalt', 1, true))
    assert(visibleRows(f.list) == '2318,2589,2447,4306,765', visibleRows(f.list))
    assert(f.status:GetText():find('5 items, 6 stacks', 1, true), f.status:GetText())
    tab.scripts.OnClick(tab, 'RightButton')
    assert(opened == 'mailer', 'right-click opens the module page')
    tab.scripts.OnClick(tab, 'LeftButton')
    assert(not f:IsShown() and db.mailer.frameOpen == false and tab.checked == false)
    tab.scripts.OnClick(tab, 'LeftButton')
    assert(f:IsShown())
end)

check('red x ignores an item; Ignored tab lists it; x there brings it back', function()
    local f = M.frame
    local row
    for _, r in ipairs(f.list.rows) do if r.data and r.data.id == 4306 then row = r end end
    assert(row and row.x.text.text:find('x', 1, true))
    row.x.scripts.OnClick(row.x)
    assert(db.mailer.ignored[4306] and db.mailer.ignored[4306].name == 'Silk Cloth', 'saved for the mailer')
    assert(not visibleRows(f.list):find('4306'), 'gone from the list')
    assert(f.tabIgnored.text == 'Ignored (1)', tostring(f.tabIgnored.text))
    assert(M.page.tabIgnored.text == 'Ignored (1)', 'module page tab too')
    f.tabIgnored.scripts.OnClick(f.tabIgnored)
    assert(visibleRows(f.list) == '4306' and f.list.mode == 'ignored')
    local _, stacks = M.Scan()
    for _, s in ipairs(stacks) do assert(s.id ~= 4306, 'ignored stacks are not attached') end
    f.list.rows[1].x.scripts.OnClick(f.list.rows[1].x)
    assert(db.mailer.ignored[4306] == nil and visibleRows(f.list) == '' and f.tabIgnored.text == 'Ignored (0)')
    f.tabItems.scripts.OnClick(f.tabItems)
    assert(visibleRows(f.list):find('4306'), 'back on the list')
end)

check('module page Ignored tab lists ignored items and can remove them', function()
    M.Ignore({id = 765, name = 'Silverleaf', icon = 865})
    local page = M.page
    page.tabIgnored.scripts.OnClick(page.tabIgnored)
    assert(page.ignoredView:IsShown() and not page.main:IsShown())
    assert(visibleRows(page.ignoredList) == '765')
    page.ignoredList.rows[1].x.scripts.OnClick(page.ignoredList.rows[1].x)
    assert(db.mailer.ignored[765] == nil and visibleRows(page.ignoredList) == '')
    page.tabMain.scripts.OnClick(page.tabMain)
    assert(page.main:IsShown() and not page.ignoredView:IsShown())
end)

check('Fill mail: Send Mail tab, banker, non-ignored unlocked stacks attached, nothing sent', function()
    M.Ignore({id = 2318, name = 'Light Leather'})
    local f = M.frame
    f.fill.scripts.OnClick(f.fill)
    assert(tabClicked == 2, 'switched to Send Mail')
    assert(SendMailNameEditBox.text == 'Bankalt')
    local n = 0; for _ in pairs(attached) do n = n + 1 end
    assert(n == 4, 'linen x2, silk, silverleaf (peacebloom locked, leather ignored): ' .. n)
    for _, a in pairs(attached) do assert(not (a.bag == 1 and a.slot == 1), 'ignored leather not attached') end
    assert(f.status:GetText():find('Attached 4 stacks', 1, true), f.status:GetText())
    M.Unignore(2318)
end)

check('Fill mail stops at 12 attachments and says how many are left', function()
    for k in pairs(attached) do attached[k] = nil end
    bags[2] = {}; for i = 1, 14 do bags[2][i] = {id = 4306, n = 20} end
    local ok, msg, added, left = M.Fill()
    assert(ok and added == 12 and left == 7, tostring(added) .. ' ' .. tostring(left))
    assert(msg:find('7 more', 1, true))
    local ok2, msg2 = M.Fill()
    assert(ok2 and msg2:find('full', 1, true), msg2)
    for k in pairs(attached) do attached[k] = nil end
    resetBags()
end)

check('Fill mail needs a banker, an open mailbox and not the banker himself', function()
    local ev = M._events
    ev.scripts.OnEvent(ev, 'MAIL_CLOSED')
    local ok, msg = M.Fill(); assert(not ok and msg:find('mailbox', 1, true))
    assert(M.page.status:GetText():find('closed', 1, true))
    ev.scripts.OnEvent(ev, 'MAIL_SHOW')
    assert(M.frame:IsShown(), 'reopens with the mailbox when it was left open')
    M.SetBanker('farmer')
    ok, msg = M.Fill(); assert(not ok and msg:find('You are the banker', 1, true))
    M.SetBanker('')
    ok, msg = M.Fill(); assert(not ok and msg:find('Set your banker', 1, true))
    assert(M.frame.fill.enabledFlag == false, 'Fill mail disabled without a banker')
    M.SetBanker('Bankalt')
    assert(M.frame.fill.enabledFlag == true)
end)

check('scroll: the mouse wheel moves through a long list', function()
    for i = 1, 40 do bags[3][i] = {id = 10000 + i, n = 1}; names[10000 + i] = ('Item %02d'):format(i) end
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

print(failed == 0 and 'all tests passed' or (failed .. ' failed'))
if failed > 0 then os.exit(1) end
