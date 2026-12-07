-- tools/test_send_mode.lua: send mode per profile (All except ignored / Selected items only)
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


-- A 0.9.0 account file: profiles without a send mode or a Selected list.
local function v090()
    return {goldOnly = false, refill = true,
        recipients = {version = 1, nextId = 3, default = 'p1', order = {'p1', 'p2'}, migrated = {['Ngc-'] = 1},
            profiles = {p1 = {id = 'p1', name = 'Banker', character = 'Ngc Bank', realm = '', ignored = ids({2589})},
                p2 = {id = 'p2', name = 'Tailor', character = 'Szczur Jajcaty', realm = '', ignored = ids({765})}}}}
end
db.mailer = v090(); reload()
event('MAIL_SHOW')
local f = M.MailboxFrame(); M.ShowFrame()
local function has(id) return visibleRows(f.list):find(tostring(id), 1, true) ~= nil end
local function runFill() for _ = 1, 30 do if not M.Filling() then break end; event('MAIL_SEND_INFO_UPDATE') end end
local function attachedIds() local t = {}; for _, a in pairs(attached) do t[a.id] = (t[a.id] or 0) + 1 end; return t end

check('existing profiles keep "All except ignored" and their Ignored list; versioned, idempotent', function()
    local bank, tailor = M.Profile('p1'), M.Profile('p2')
    assert(bank.mode == 'ignored' and tailor.mode == 'ignored', 'no change in behaviour')
    assert(bank.ignored[2589] and count(bank.ignored) == 1 and tailor.ignored[765] and type(bank.selected) == 'table' and next(bank.selected) == nil)
    assert(M.Recipients().version == 2)
    reload(); event('MAIL_SHOW'); f = M.MailboxFrame(); M.ShowFrame()
    assert(#M.Profiles() == 2 and M.Profile('p1').mode == 'ignored' and M.Profile('p1').ignored[2589])
    assert(not has(2589) and has(4306), 'Items as in 0.9.0: ' .. visibleRows(f.list))
end)

check('per profile: Banker all except ignored, Tailor selected cloth only; switching refreshes at once', function()
    local tailor = M.Profile('p2')
    assert(M.SetMode('p2', 'selected') and M.Select(4306, 'p2') and M.Select('|cffffffff|Hitem:2589::::::::60:::::|h[Linen Cloth]|h|r', 'p2'))
    assert(M.Profile('p1').mode == 'ignored', 'the other profile untouched')
    M.SelectProfile('p2')
    assert(visibleRows(f.list) == '4306,2589', 'only the selected items: ' .. visibleRows(f.list))
    assert(f.tabIgnored.text == 'Selected (2)', f.tabIgnored.text)
    assert(f.total.text:find('AH: 1270c', 1, true) and not f.total.text:find('partial', 1, true), f.total.text)       -- silk 20*50 + linen 27*10
    M.SelectProfile('p1')
    assert(has(4306) and not has(2589) and f.tabIgnored.text == 'Ignored (1)')
end)

check('switching the mode keeps both lists; only the list of the mode works', function()
    M.SetMode('p2', 'ignored')
    local t = M.Profile('p2')
    assert(t.selected[4306] and t.selected[2589] and t.ignored[765], 'both lists as they were')
    M.SelectProfile('p2')
    assert(has(4306) and has(2318) and not has(765), 'Ignored rule: ' .. visibleRows(f.list))
    M.SetMode('p2', 'selected')
    assert(visibleRows(f.list) == '4306,2589' and t.ignored[765] and count(t.selected) == 2)
end)

check('rules by item id, once: drag from the bags, item link, item ID; bad text explained', function()
    local cursor
    GetCursorInfo = function() if cursor then return 'item', cursor.id, cursor.link end end
    ClearCursor = function() cursor = nil; Cursor = nil end
    f.tabIgnored.scripts.OnClick(f.tabIgnored)
    assert(f.rules.drop.shown and f.rules.edit.shown and f.rules.sel.shown, 'Selected mode: the add row shows')
    cursor = {id = 2318, link = '|Hitem:2318|h[Light Leather]|h'}
    f.rules.drop.scripts.OnReceiveDrag(f.rules.drop)
    assert(M.Profile('p2').selected[2318] and cursor == nil, 'dragged in, cursor cleared')
    f.rules.edit:SetText('765'); f.rules.edit.scripts.OnEnterPressed(f.rules.edit)
    assert(M.Profile('p2').selected[765] and f.rules.edit.text == '', 'by item ID')
    f.rules.edit:SetText('#765'); f.rules.edit.scripts.OnEnterPressed(f.rules.edit)
    assert(count(M.Profile('p2').selected) == 4, 'no duplicates')
    f.rules.edit:SetText('linen'); f.rules.edit.scripts.OnEnterPressed(f.rules.edit)
    assert(f.status.text:find('Use an item link or an item ID.', 1, true) and f.rules.edit.text == 'linen')
    assert(f.tabIgnored.text == 'Selected (4)')
    GetCursorInfo = nil
    M.Unselect(765, 'p2'); M.Unselect(2318, 'p2')
end)

check('Selected list: icon, name, count in the bags (0 when none), x removes; not added to Ignored', function()
    M.Select(12345, 'p2'); names[12345] = 'Mageweave Cloth'; cached[12345] = true
    M.RefreshFrame()
    local rows = {}
    for _, r in ipairs(f.list.rows) do if r.shown and r.data then rows[r.data.id] = r end end
    assert(rows[4306] and rows[4306].count.text == 'x20' and rows[2589].count.text == 'x27', rows[4306] and rows[4306].count.text)
    assert(rows[12345] and rows[12345].count.text == 'x0', 'kept on the list with 0 when not in the bags')
    assert(rows[12345].action.text.text:find('x', 1, true))
    rows[12345].action.scripts.OnEnter(rows[12345].action)
    assert(GameTooltip.text == 'Remove from Selected')
    rows[12345].action.scripts.OnClick(rows[12345].action)
    assert(not M.Profile('p2').selected[12345] and not M.Profile('p2').ignored[12345], 'off Selected, not on Ignored')
    -- back in the bags later: on the list again and sent
    M.Select(12345, 'p2')
    bags[2] = {{id = 12345, n = 5}}
    f.tabItems.scripts.OnClick(f.tabItems)
    assert(has(12345), 'qualifies again once it is in the bags')
    bags[2] = {}
    M.Unselect(12345, 'p2')
end)

check('Items + / -: Selected mode: + inactive, - moves it to Ignored; Ignored mode: + to Selected, mode kept', function()
    M.SelectProfile('p2'); f.tabItems.scripts.OnClick(f.tabItems)
    local row; for _, r in ipairs(f.list.rows) do if r.data and r.data.id == 2589 then row = r end end
    assert(not row.plus.active and row.minus.active, 'already on Selected: + inactive')
    row.plus.scripts.OnEnter(row.plus)
    assert(GameTooltip.text == 'Add to selected')
    row.minus.scripts.OnEnter(row.minus)
    assert(GameTooltip.text == 'Add to ignored')
    row.minus.scripts.OnClick(row.minus)
    assert(not M.Profile('p2').selected[2589] and M.Profile('p2').ignored[2589] and not has(2589))
    assert(M.Profile('p2').mode == 'selected', 'the send mode stays')
    M.Unignore(2589, 'p2'); M.Select(2589, 'p2')
    M.SelectProfile('p1')
    for _, r in ipairs(f.list.rows) do if r.data and r.data.id == 4306 then row = r end end
    assert(row.plus.active and row.minus.active)
    row.plus.scripts.OnClick(row.plus)
    assert(M.Profile('p1').selected[4306] and not M.Profile('p1').ignored[4306] and M.Profile('p1').mode == 'ignored')
    assert(has(4306), 'still sent (All except ignored)')
    for _, r in ipairs(f.list.rows) do if r.data and r.data.id == 4306 then row = r end end
    assert(not row.plus.active and row.minus.active)
    row.minus.scripts.OnClick(row.minus)
    assert(M.Profile('p1').ignored[4306] and not M.Profile('p1').selected[4306] and not has(4306))
    M.Unignore(4306, 'p1')
end)

check('empty Selected: nothing is sent, short message', function()
    local p = M.AddProfile(); M.SetProfileCharacter(p.id, 'Iperyt Fadheit'); M.SetMode(p.id, 'selected')
    M.SelectProfile(p.id)
    assert(visibleRows(f.list) == '' and f.list.empty.text == 'Add items to choose what to send.', tostring(f.list.empty.text))
    assert(f.status.text == 'Add items to choose what to send.')
    clearMail()
    local ok, msg = M.Fill()
    assert(not ok and msg == 'Add items to choose what to send.' and attachedCount() == 0 and SendMailNameEditBox.text == '')
    M.DeleteProfile(p.id)
end)

check('on Selected but cannot be mailed (soulbound, quest item): shown in red, never in Items or the mail', function()
    M.Select(6948, 'p2'); M.Select(5000, 'p2')                      -- Hearthstone (bound), quest item
    M.SelectProfile('p2'); f.tabIgnored.scripts.OnClick(f.tabIgnored)
    local rows = {}
    for _, r in ipairs(f.list.rows) do if r.shown and r.data then rows[r.data.id] = r end end
    assert(rows[6948].count.text:find('ff5555', 1, true) and rows[5000].count.text:find('ff5555', 1, true), rows[6948].count.text)
    f.tabItems.scripts.OnClick(f.tabItems)
    assert(not has(6948) and not has(5000))
    clearMail()
    M.Fill(); runFill()
    local got = attachedIds()
    assert(not got[6948] and not got[5000] and got[4306] == 1 and got[2589] == 2, 'only the mailable selected items')
    for _, a in pairs(attached) do assert(a.id == 4306 or a.id == 2589) end
    M.Unselect(6948, 'p2'); M.Unselect(5000, 'p2')
    clearMail()
end)

check('Fill Mail checks every slot again before it attaches (bags changed meanwhile)', function()
    clearMail()
    local timers = {}
    C_Timer = {After = function(_, fn) timers[#timers + 1] = fn end}
    M.Fill()
    assert(M.Filling() and attachedCount() == 1)
    bags[0][1] = {id = 2318, n = 15}                 -- the second linen stack's slot now holds leather (not selected)
    bags[0][3] = {id = 2318, n = 15}
    for _ = 1, 10 do local fn = table.remove(timers, 1); if not fn then break end; fn() end
    local got = attachedIds()
    assert(not got[2318], 'a slot that changed to an item outside Selected is skipped')
    C_Timer = nil
    clearMail()
end)

check('changing the mode while Fill Mail runs stops it; the recipient stays locked; no refill under old rules', function()
    clearMail()
    local timers = {}
    C_Timer = {After = function(_, fn) timers[#timers + 1] = fn end}
    M.SelectProfile('p2')
    M.Fill()
    assert(M.Filling() and attachedCount() == 1)
    assert(not M.SelectProfile('p1'), 'recipient locked while it runs')
    M.SetMode('p2', 'ignored')
    assert(not M.Filling() and M.message:find('the send mode changed', 1, true), M.message)
    for _, fn in ipairs(timers) do fn() end
    assert(attachedCount() == 1, 'the queue made for the old rule is dropped')
    C_Timer = nil
    -- a refill planned under the old rules is dropped when the rules change
    M.SetMode('p2', 'selected'); clearMail()
    bags[2] = {}; for i = 1, 16 do bags[2][i] = {id = 4306, n = 20} end
    M.Fill(); runFill()
    assert(M.refillPending)
    M.Unselect(2589, 'p2')
    assert(not M.refillPending, 'rule change drops the planned next mail')
    M.Select(2589, 'p2')
    clearMail(); for i = 1, 16 do bags[2][i] = {id = 4306, n = 20} end
    M.Fill(); runFill(); assert(M.refillPending)
    M.SetMode('p2', 'ignored')
    assert(not M.refillPending)
    M.SetMode('p2', 'selected')
    resetBags(); clearMail()
end)

check('settings page: send mode buttons and the list follow the profile selected there, not the mailbox pick', function()
    local page = CreateFrame('Frame'); registered.Build(page, NgcFarmAPI)
    M.SelectProfile('p1')
    M.PageProfile('p2')
    assert(page.rulesHead.text == 'Selected items for this recipient' and page.tabIgnored.text == 'Selected (2)', page.tabIgnored.text)
    assert(page.rules.drop.shown and visibleRows(page.profIgnored) ~= '')
    page.rules.all.scripts.OnClick(page.rules.all)
    assert(M.Profile('p2').mode == 'ignored' and M.Profile('p1').mode == 'ignored' and page.rulesHead.text == 'Ignored items for this recipient')
    assert(not page.rules.drop.shown and page.tabIgnored.text == 'Ignored (1)')
    page.rules.sel.scripts.OnClick(page.rules.sel)
    assert(M.Profile('p2').mode == 'selected' and M.ActiveProfile().id == 'p1', 'the mailbox pick unchanged')
    page.rules.edit:SetText('2318'); page.rules.edit.scripts.OnEnterPressed(page.rules.edit)
    assert(M.Profile('p2').selected[2318] and not M.Profile('p1').selected[2318])
    M.Unselect(2318, 'p2')
end)

check('another character sees the same modes and lists (account-wide); /reload keeps them', function()
    login('Chlebek', 'Bozy')
    assert(M.Profile('p2').mode == 'selected' and M.Profile('p2').selected[4306] and M.Profile('p1').mode == 'ignored')
    reload()
    assert(M.Profile('p2').mode == 'selected' and count(M.Profile('p2').selected) == 2 and M.Profile('p2').ignored[765])
    login('Ngc', 'Fadheit')
    event('MAIL_SHOW'); f = M.MailboxFrame(); M.ShowFrame()
end)

check('Take All and Gold only do not care about the send mode', function()
    inbox = {{sender = 'X', subject = 'NgcFarm 1.1.2026', money = 10, items = {[1] = 765}}, {sender = 'Y', subject = 'Hi', money = 5, items = {}}}
    M.SelectProfile('p2'); local a = M.InboxCount()
    M.SelectProfile('p1'); local b = M.InboxCount()
    M.SetGoldOnly(true); local c = M.InboxCount(); M.SetGoldOnly(false)
    assert(a == 2 and b == 2 and c == 2)
    inbox = {}
end)

check('layout: the rule tab keeps the compact size; the list starts under the mode / add rows, above the panel', function()
    M.SelectProfile('p2')
    f.tabIgnored.scripts.OnClick(f.tabIgnored)
    assert(f.w == 338 and f.h == 424)
    local top = -f.list.point[3]
    assert(top == -M.CONTENT_Y + 62, 'under mode + add rows: ' .. top)
    assert(top + f.list.h <= f.h - M.BOTTOM_H, 'above the bottom panel')
    M.SetMode('p2', 'ignored')
    assert(-f.list.point[3] == -M.CONTENT_Y + 32 and not f.rules.drop.shown)
    M.SetMode('p2', 'selected')
    f.tabItems.scripts.OnClick(f.tabItems)
    assert(-f.list.point[3] == -M.CONTENT_Y and not f.rules.all.shown and f.w == 338)
    local made = #f.list.rows
    for _ = 1, 5 do M.SetMode('p2', 'ignored'); M.SetMode('p2', 'selected'); f.tabIgnored.scripts.OnClick(f.tabIgnored); f.tabItems.scripts.OnClick(f.tabItems) end
    assert(#f.list.rows <= made + 2, 'rows reused')
end)

if failed > 0 then error(failed .. ' test(s) failed') end
print('all tests passed')
