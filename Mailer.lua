local _, ns = ...
-- NgcFarm Mailer: an NgcFarm module (sidebar -> Modules -> Mailer) that prepares mail with
-- items for your "banker" character.
--  * the NgcFarm tab pinned to the mailbox toggles the Mailer frame (same size as the mailbox)
--  * Items: the mailable items in your bags (profession / reagent bags too); the red x ignores one
--  * Fill Mail: Send Mail tab, banker as recipient, stacks attached one at a time (confirmed by
--    the mail events); it never sends
--  * Ignored: its own tab here and on the module page (same data); Restore brings an item back
--  * after you send a Mailer mail, the next one is filled (option); Take All on the banker
--    (NgcFarm mail; with Gold only just the money, from any mail, items stay in the mailbox)
--  * values per item (NgcFarm prices), a history of what went to the banker
--  * Finances (Finance.lua, FinanceUI.lua): money taken from mail, AH sales, auctions back,
--    forecast and goal; a tab in the frame (which widens for it) and on the module page
-- Banker and ignored items are kept per character in NgcFarmDB.modules.mailer.chars["Name-Realm"].
local Mailer = {VERSION = '0.8.1'}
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
-- Saved data. NgcFarmDB is shared by the account and NgcFarm has no per-character settings,
-- so banker and ignored items are kept per character.
---------------------------------------------------------------------------------------------
local function realm()
    local r = (GetNormalizedRealmName and GetNormalizedRealmName()) or (GetRealmName and GetRealmName()) or ''
    return (r:gsub('%s+', ''))
end
local function moduleDB()
    local m = API and API.DB('mailer') or Mailer._db
    if not m then m = {}; Mailer._db = m end
    if type(m.chars) ~= 'table' then m.chars = {} end
    -- 0.6.0 (never released) had Auction House filters; they mean something else than Gold only.
    m.takeAH, m.takeExpired, m.ahSenders = nil, nil, nil
    return m
end
local scratch = {ignored = {}}              -- before the character name is known
local function db()
    local m = moduleDB()
    local name = UnitName and UnitName('player')
    if not name or name == '' or name == UNKNOWNOBJECT then return scratch, m end
    local key = name .. '-' .. realm()
    local c = m.chars[key]
    if type(c) ~= 'table' then
        c = {}
        m.chars[key] = c
        -- 0.2.0 kept one banker / ignore list for the account: it goes to the first character.
        if m.banker ~= nil or type(m.ignored) == 'table' then
            c.banker, c.ignored = m.banker, m.ignored
            m.banker, m.ignored = nil, nil
        end
    end
    if type(c.ignored) ~= 'table' then c.ignored = {} end
    return c, m
end
Mailer.DB = db
Mailer.ModuleDB = moduleDB
Mailer.Realm = realm

function Mailer.HasValues() return API and type(API.ItemValue) == 'function' or false end
function Mailer.SortMode() return moduleDB().sort == 'name' and 'name' or 'value' end
function Mailer.ToggleSort()
    moduleDB().sort = Mailer.SortMode() == 'value' and 'name' or 'value'
    Mailer.RefreshAll()
end
function Mailer.RefillOn() return moduleDB().refill ~= false end
local function money(c) return API and API.Money and API.Money(c) or (tostring(c) .. 'c') end

-- Character names: "Name" (this realm) or "Name-Realm". Names may have spaces on WoW Forever;
-- realm spaces are dropped, like the game does.
function Mailer.ParseName(text)
    local s = trim(text)
    if s == '' then return nil end
    local name, r = s:match('^([^%-]+)%-(.*)$')
    name = trim(name or s)
    name = name:gsub('%s+', ' ')                 -- WoW Forever names may have spaces ("Ngc Bank")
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

function Mailer.Banker()
    local b = trim(db().banker)
    return b ~= '' and b or nil
end
function Mailer.SetBanker(text)
    local name, err = Mailer.ParseName(text)
    if err then Mailer.bankerError = err; Mailer.RefreshAll(); return false, err end
    Mailer.bankerError = nil
    db().banker = name
    Mailer.RefreshAll()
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

-- Mailable items, not ignored, grouped by item id (best quality first, then name), and the
-- real stacks Fill Mail may attach. Locked slots (in the mail, being moved) are left out.
function Mailer.Scan()
    local ignored = db().ignored
    local byId, order, stacks, attached, loading = {}, {}, {}, 0, 0
    for _, bag in ipairs(Mailer.Bags()) do
        for slot = 1, numSlots(bag) do
            local it = slotInfo(bag, slot)
            if it and it.itemID then
                local ok = mailable(bag, slot, it)
                if ok == nil then
                    loading = loading + 1
                elseif ok and it.locked then
                    attached = attached + 1
                elseif ok and not ignored[it.itemID] then
                    local e = byId[it.itemID]
                    if not e then
                        e = {id = it.itemID, link = it.link, icon = it.icon, quality = it.quality, count = 0, stacks = 0}
                        byId[it.itemID] = e; order[#order + 1] = e
                    end
                    e.count = e.count + (it.count or 1); e.stacks = e.stacks + 1
                    e.link = e.link or it.link; e.icon = e.icon or it.icon
                    stacks[#stacks + 1] = {bag = bag, slot = slot, id = it.itemID}
                elseif ok and type(ignored[it.itemID]) == 'table' then
                    local v = ignored[it.itemID]             -- keep the saved name / icon current
                    v.link = it.link or v.link; v.icon = it.icon or v.icon; v.name = nameOf(it.itemID, it.link)
                end
            end
        end
    end
    local values, total, unpriced = Mailer.HasValues(), 0, 0
    local learn = Mailer.Finance and Mailer.Finance.LearnName
    for _, e in ipairs(order) do
        e.name = nameOf(e.id, e.link)
        if learn and e.link then learn(e.name, e.id) end
        if values then
            local v = API.ItemValue(e.id, e.count)
            e.value = type(v) == 'number' and v or nil
            if e.value then total = total + e.value else unpriced = unpriced + 1 end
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
    return order, stacks, {locked = attached, loading = loading, value = values and total or nil, unpriced = unpriced}
end

function Mailer.IgnoredList()
    local out = {}
    for id, v in pairs(db().ignored) do
        if type(v) ~= 'table' then v = {}; db().ignored[id] = v end
        if not v.name or v.name:find('^item ') then v.name = nameOf(id, v.link) end
        out[#out + 1] = {id = id, name = v.name, link = v.link, icon = v.icon or itemIcon(id)}
    end
    table.sort(out, function(a, b) return a.name < b.name end)
    return out
end
function Mailer.Ignore(e)
    if not (e and e.id) then return end
    db().ignored[e.id] = {name = e.name, link = e.link, icon = e.icon}
    Mailer.RefreshAll()
end
function Mailer.Unignore(id)
    db().ignored[id] = nil
    Mailer.RefreshAll()
end

---------------------------------------------------------------------------------------------
-- Fill Mail. It checks the draft first (another recipient, gold or COD: stop), then attaches
-- stack after stack into free attachment slots: an attachment counts once the cursor is empty
-- after the click; slots used are remembered, so a slot the client has not listed yet is never
-- clicked twice. A short pause between stacks lets the client update its locks. Closing the
-- mailbox stops it. It never sends.
---------------------------------------------------------------------------------------------
local fill, take                         -- the running Fill Mail / Take All, if any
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

function Mailer.Fill()
    if fill then return false, 'Fill Mail is still attaching items.' end
    if take then return false, 'Take All is still running.' end
    local banker = Mailer.Banker()
    if not banker then return false, 'No banker set. Enter one in NgcFarm → Modules → Mailer.' end
    if not Mailer.mailboxOpen then return false, 'Open a mailbox first.' end
    local me = UnitName and UnitName('player')
    if me and Mailer.SameCharacter(banker, me) then return false, 'This character is the banker. Log in to another one to mail.' end
    if cursorBusy() then return false, 'Put down the item on your cursor first.' end
    if not (SendMailFrame and try(SendMailFrame, 'IsShown')) then
        if type(MailFrameTab_OnClick) == 'function' then MailFrameTab_OnClick(nil, 2)
        elseif MailFrameTab2 then try(MailFrameTab2, 'Click') end
    end
    local box = SendMailNameEditBox
    local to = trim(box and box:GetText())
    if to ~= '' and not Mailer.SameCharacter(to, banker) then
        return false, ('This mail is for %s, not your banker. Send it or clear the recipient first.'):format(to)
    end
    if draftCOD() then return false, 'This mail has COD set. Send it or clear COD first.' end
    if draftMoney() > 0 then return false, 'This mail has gold in it. Send it or clear the gold first.' end
    if to == '' and box then box:SetText(banker) end
    local free = freeAttachCount()
    if free == 0 then return true, 'The mail is full.' .. valueText() .. ' Send it, then press Fill Mail again.', 0 end
    local _, stacks = Mailer.Scan()
    if #stacks == 0 then return true, 'Nothing to attach.', 0 end
    Mailer.SetSubject()                  -- before attaching, so the game does not put an item name there
    fill = {queue = stacks, banker = banker, added = 0, failed = 0, total = math.min(free, #stacks), used = {}}
    Mailer.message = ('Attaching 0/%d…'):format(fill.total)
    Mailer.Step()
    return true, nil, 'started'          -- progress and result go to the status line
end

function Mailer.FinishFill(reason)
    local s = fill
    if not s then return end
    fill = nil
    local msg
    if reason == 'closed' or reason == 'cursor' then
        msg = ('Fill Mail stopped: %s (%s attached).'):format(reason == 'closed' and 'the mailbox was closed'
            or 'an item is on your cursor', plural(s.added, 'stack'))
    elseif s.added == 0 then
        msg = s.failed > 0 and 'No item could be attached.' or 'Nothing to attach.'
    else
        msg = ('Attached %s for |cff%s%s|r.%s Check the mail and press Send.'):format(plural(s.added, 'stack'), GOLD_HEX, s.banker, valueText())
    end
    local left = #s.queue
    Mailer.refillPending = not reason and left > 0 and s.added > 0
    if not reason and left > 0 then
        msg = msg .. (Mailer.RefillOn() and (' %d more go in the next mail after you send this one.'):format(left)
            or (' %d more: send, then Fill Mail again.'):format(left))
    end
    if s.failed > 0 then msg = msg .. (' %s could not be attached.'):format(plural(s.failed, 'stack')) end
    say(msg)
end

function Mailer.Step()
    local s = fill
    if not s then return end
    if not Mailer.mailboxOpen then return Mailer.FinishFill('closed') end
    if cursorBusy() then return Mailer.FinishFill('cursor') end
    while true do
        local slot = freeAttachSlot(s.used)
        if not slot or #s.queue == 0 then return Mailer.FinishFill() end
        local q = table.remove(s.queue, 1)
        local it = slotInfo(q.bag, q.slot)
        -- The bags may have changed since the scan: only the same, free, still allowed item.
        if it and it.itemID == q.id and not it.locked and not db().ignored[q.id] then
            pickup(q.bag, q.slot)
            if cursorBusy() then
                if ClickSendMailItemButton then ClickSendMailItemButton(slot) end
                if cursorBusy() then
                    if ClearCursor then ClearCursor() end         -- refused (e.g. not mailable)
                    s.failed = s.failed + 1
                else
                    s.used[slot] = true
                    s.added = s.added + 1
                    say(('Attaching %d/%d…'):format(s.added, s.total))
                    if after(STEP_DELAY, Mailer.Step) then return end
                end
            end
        end
    end
end

---------------------------------------------------------------------------------------------
-- Take All (on the banker): items and gold from mail whose subject starts with "NgcFarm", one
-- take at a time, each confirmed by the inbox / bag / money events. COD mail is never touched.
-- Gold only (option, off by default, account-wide NgcFarmDB.modules.mailer.goldOnly): only the
-- money, from any mail that has money (not only NgcFarm mail), with TakeInboxMoney; items stay in
-- the mailbox and mails without money are skipped.
---------------------------------------------------------------------------------------------
function Mailer.GoldOnly() return moduleDB().goldOnly == true end
function Mailer.SetGoldOnly(on)
    if take then return false, 'Take All is running: Gold only changes when it is done.' end
    moduleDB().goldOnly = on and true or false
    Mailer.RefreshAll()
    return true
end

local function isNgcSubject(s) return type(s) == 'string' and s:find('^NgcFarm') ~= nil end
local function header(i)
    local _, _, sender, subject, m, cod, _, count = GetInboxHeaderInfo(i)
    return sender, subject, tonumber(m) or 0, tonumber(cod) or 0, tonumber(count) or 0
end
-- Mail i as Take All sees it (goldOnly: the mode of the run): in scope with something to take,
-- and the gold / attachments Take All may take from it (attachments: 0 in Gold only).
local function takeableAt(i, goldOnly)
    local _, subject, m, cod, count = header(i)
    if cod > 0 then return false, 0, 0 end
    if goldOnly then return m > 0, m, 0 end
    return isNgcSubject(subject) and (m > 0 or count > 0), m, count
end
-- Mails in scope with something to take, and the gold / attachments in them.
local function inboxTotals(goldOnly)
    if not (GetInboxNumItems and GetInboxHeaderInfo) then return 0, 0, 0 end
    if goldOnly == nil then goldOnly = Mailer.GoldOnly() end
    local mails, gold, items = 0, 0, 0
    for i = 1, GetInboxNumItems() or 0 do
        local ok, m, count = takeableAt(i, goldOnly)
        if ok then mails, gold, items = mails + 1, gold + m, items + count end
    end
    return mails, gold, items
end
function Mailer.InboxCount() return (inboxTotals()) end
function Mailer.Taking() return take ~= nil end
local function scopeName(goldOnly) return goldOnly and 'mail' or 'NgcFarm mail' end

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

function Mailer.TakeAll()
    if take then return false, 'Take All is still running.' end
    if fill then return false, 'Fill Mail is still attaching items.' end
    if not Mailer.mailboxOpen then return false, 'Open a mailbox first.' end
    if cursorBusy() then return false, 'Put down the item on your cursor first.' end
    local goldOnly = Mailer.GoldOnly()        -- fixed for the whole run (the switch is locked)
    if inboxTotals(goldOnly) == 0 then
        return true, goldOnly and 'No mail with money to take.' or 'No NgcFarm mail with items or gold.'
    end
    take = {items = 0, gold = 0, tries = 0, token = 0, goldOnly = goldOnly}
    Mailer.message = goldOnly and 'Taking the money from your mail…' or 'Taking NgcFarm mail…'
    Mailer.RefreshAll()                       -- locks the Gold only switch
    Mailer.TakeStep()
    return true, nil, 'started'
end

function Mailer.FinishTake(reason)
    local t = take
    if not t then return end
    take = nil
    local scope = scopeName(t.goldOnly)
    local got = {}
    if t.items > 0 then got[#got + 1] = plural(t.items, 'stack') end
    if t.gold > 0 then got[#got + 1] = money(t.gold) end
    local msg = #got > 0 and ('Took %s from %s.'):format(table.concat(got, ' and '), scope) or 'Nothing taken.'
    if reason == 'closed' then msg = 'Take All stopped: the mailbox was closed. ' .. msg
    elseif reason == 'full' then msg = msg .. ' Your bags are full.'
    elseif reason == 'stuck' then msg = msg .. ' The mailbox did not answer; try again.' end
    if t.goldOnly and t.gold > 0 then msg = msg .. ' Items stay in the mailbox.' end
    local left = inboxTotals(t.goldOnly)
    if reason ~= 'closed' and left > 0 then
        msg = msg .. (' %s left.'):format(t.goldOnly and ('%d mail%s with money'):format(left, left == 1 and '' or 's')
            or plural(left, 'NgcFarm mail'))
    end
    say(msg)
    Mailer.Refresh()                          -- unlocks the switch on the module page too
end

function Mailer.TakeStep()
    local t = take
    if not t then return end
    t.wait = nil
    if not Mailer.mailboxOpen then return Mailer.FinishTake('closed') end
    if t.tries >= 3 then return Mailer.FinishTake('stuck') end
    -- Every step looks at the inbox afresh: indexes move when a mail is emptied or new mail comes
    -- in, so the mail (COD, money, subject) is checked again right before each take. From the last
    -- mail down: an emptied mail disappears without moving the ones before it.
    for i = GetInboxNumItems() or 0, 1, -1 do
        local ok, m = takeableAt(i, t.goldOnly)
        if ok then
            local _, gold, items = inboxTotals(t.goldOnly)
            local function arm()
                t.token = t.token + 1
                local token, waited = t.token, 0
                t.wait = {gold = gold, items = items}
                -- Events usually confirm first; a short re-check covers events that come before the
                -- inbox is updated. Only past ATTACH_TIMEOUT does it count as no answer.
                local function check()
                    if take ~= t or not t.wait or t.token ~= token then return end
                    waited = waited + TAKE_CHECK
                    if not Mailer.TakeConfirm(waited >= ATTACH_TIMEOUT) then after(TAKE_CHECK, check) end
                end
                after(TAKE_CHECK, check)
            end
            if m > 0 then arm(); TakeInboxMoney(i); return end    -- the money only, never AutoLootMailItem
            if t.goldOnly then break end                           -- (not reached: no money = not in scope)
            if freeBagSlots() == 0 then return Mailer.FinishTake('full') end
            for a = 1, ATTACHMENTS_MAX_RECEIVE or 16 do
                if GetInboxItem(i, a) then arm(); TakeInboxItem(i, a); return end
            end
        end
    end
    Mailer.FinishTake()
end

-- Called on inbox / bag / money events (and once on timeout): the next take once the inbox
-- holds less gold or fewer attachments than before.
function Mailer.TakeConfirm(timeout)
    local t = take
    if not (t and t.wait) then return true end
    local _, gold, items = inboxTotals(t.goldOnly)
    if gold < t.wait.gold or items < t.wait.items then
        t.gold = t.gold + math.max(0, t.wait.gold - gold)
        t.items = t.items + math.max(0, t.wait.items - items)
        t.tries = 0
        t.wait = nil
        if not after(STEP_DELAY, Mailer.TakeStep) then Mailer.TakeStep() end
        return true
    elseif timeout then
        t.tries = t.tries + 1
        t.wait = nil
        Mailer.TakeStep()
        return true
    end
    return false
end

---------------------------------------------------------------------------------------------
-- History: every mail sent to this character's banker (all characters, account-wide), newest
-- last, the last 1000 kept. Recorded from SendMail and committed on MAIL_SEND_SUCCESS.
---------------------------------------------------------------------------------------------
local HISTORY_MAX = 1000
local sending
function Mailer.SnapshotSend(to)
    sending = nil
    local banker = Mailer.Banker()
    if not (banker and Mailer.SameCharacter(trim(to), banker)) then return end
    local items, stacks = {}, 0
    for i = 1, ATTACHMENTS_MAX_SEND or 12 do
        local id, count = attachment(i)
        if count then
            stacks = stacks + 1
            if id then items[id] = (items[id] or 0) + count end
        end
    end
    local value, missing = Mailer.MailValue()
    sending = {to = banker, stacks = stacks, items = items, value = value or 0, missing = missing or 0, gold = draftMoney()}
end
function Mailer.RecordSent()
    local s = sending
    sending = nil
    if not s then return end
    local m = moduleDB()
    if type(m.history) ~= 'table' then m.history = {} end
    s.t = time and time() or 0
    local name = UnitName and UnitName('player')
    s.from = name and (name .. '-' .. realm()) or nil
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
-- A scrolling list of item rows (manual rows, mouse wheel). mode 'items' (count, value, red x
-- = ignore) or 'ignored' (Restore).
---------------------------------------------------------------------------------------------
local function newRow(L, i)
    local T = theme()
    local r = CreateFrame('Button', nil, L)
    place(r, 'TOPLEFT', 0, -(i - 1) * ROW)
    local bg = r:CreateTexture(nil, 'BACKGROUND'); try(bg, 'SetAllPoints')
    try(bg, 'SetColorTexture', 1, 1, 1, i % 2 == 0 and .03 or 0)
    try(r, 'SetHighlightTexture', WHITE)
    local hl = try(r, 'GetHighlightTexture'); if hl then try(hl, 'SetVertexColor', 1, 1, 1, .06) end
    r.icon = r:CreateTexture(nil, 'ARTWORK'); r.icon:SetSize(18, 18); place(r.icon, 'LEFT', 4, 0)
    try(r.icon, 'SetTexCoord', .07, .93, .07, .93)
    r.name = label(r, '', 28, -5, 100, 12); try(r.name, 'SetWordWrap', false); try(r.name, 'SetHeight', 14)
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
        if not e then return end
        if GameTooltip then try(GameTooltip, 'Hide') end
        if L.mode == 'items' then Mailer.Ignore(e) else Mailer.Unignore(e.id) end
    end)
    act:SetScript('OnEnter', function(self)
        if not GameTooltip then return end
        GameTooltip:SetOwner(self, 'ANCHOR_RIGHT')
        GameTooltip:SetText(L.mode == 'items' and 'Ignore this item' or 'Restore')
        GameTooltip:AddLine(L.mode == 'items' and 'Fill Mail will leave it in your bags. See the Ignored tab.'
            or 'Back on the Mailer list when it is in your bags.', 1, 1, 1, true)
        GameTooltip:Show()
    end)
    act:SetScript('OnLeave', function() if GameTooltip then GameTooltip:Hide() end end)
    r.action = act
    r:SetScript('OnEnter', function(self)
        local e = self.data
        if not (e and GameTooltip) then return end
        GameTooltip:SetOwner(self, 'ANCHOR_RIGHT')
        GameTooltip:SetHyperlink(e.link or ('item:' .. e.id))
        if L.mode == 'items' and Mailer.HasValues() then
            GameTooltip:AddLine(('NgcFarm value (x%d): %s'):format(e.count or 1, e.value and money(e.value) or 'no price'), .85, .63, .42)
        end
        GameTooltip:Show()
    end)
    r:SetScript('OnLeave', function() if GameTooltip then GameTooltip:Hide() end end)
    r:Hide()
    return r
end

local function layoutRow(r, w, mode)
    local items = mode == 'items'
    local actW = items and 18 or 60
    r:SetSize(w - 8, ROW)
    r.action:SetWidth(actW); try(r.action.text, 'SetWidth', actW)
    r.action.text:SetText(items and '|cffff3b3bx|r' or ('|cff%sRestore|r'):format(GREEN_HEX))
    local right = w - 8 - actW - 6
    local valueW = items and Mailer.HasValues() and 72 or 0
    local countW = items and 44 or 0
    place(r.value, 'TOPLEFT', right - valueW, -5); try(r.value, 'SetWidth', math.max(1, valueW))
    place(r.count, 'TOPLEFT', right - valueW - countW, -5); try(r.count, 'SetWidth', math.max(1, countW))
    try(r.name, 'SetWidth', math.max(40, right - valueW - countW - 32))
end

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
    function L:Paint()
        if not self.visible then return end
        local layout = self.mode .. tostring(Mailer.HasValues())
        if self.layoutMode ~= layout then
            for i = 1, self.visible do layoutRow(self.rows[i], self.w, self.mode) end
            self.layoutMode = layout
        end
        local total = #self.data
        self.offset = math.max(0, math.min(self.offset, total - self.visible))
        local items, values = self.mode == 'items', Mailer.HasValues()
        for i = 1, self.visible do
            local r, e = self.rows[i], self.data[self.offset + i]
            r.data = e
            if e then
                try(r.icon, 'SetTexture', e.icon or itemIcon(e.id) or 'Interface\\Icons\\INV_Misc_QuestionMark')
                r.name:SetText(e.link and e.link:gsub('[%[%]]', '') or e.name)
                r.count:SetText(items and ('x' .. (e.count or 1)) or '')
                r.value:SetText(items and values and shortMoney(e.value) or '')
                r:Show()
            else
                r:Hide()
            end
        end
        self.empty:SetText(total == 0 and (self.emptyText or '') or '')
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
        GameTooltip:AddLine('By value (most valuable first; Fill Mail takes them in this order) or by name.', 1, 1, 1, true)
        GameTooltip:Show()
    end)
    b:SetScript('OnLeave', function() if GameTooltip then GameTooltip:Hide() end end)
    return b
end
local function totalText(info)
    if not info.value then return '' end
    local t = ('Total: %s'):format(money(info.value))
    if info.unpriced > 0 then t = t .. (' |cff%s(%s without a price)|r'):format(DIM_HEX, plural(info.unpriced, 'item')) end
    return t
end
local function paintSort(b)
    if Mailer.HasValues() then
        b.text:SetText(('|cff%sSort: %s|r'):format(DIM_HEX, Mailer.SortMode())); b:Show()
    else
        b:Hide()
    end
end

-- The Gold only switch (Take All), on the mailbox frame and the module page: same saved data.
local GOLD_TIP = 'Collect money only. Leave items in the mailbox.'
local function goldTooltip(self)
    if not GameTooltip then return end
    GameTooltip:SetOwner(self, 'ANCHOR_RIGHT'); GameTooltip:SetText('Gold only')
    GameTooltip:AddLine(GOLD_TIP, 1, 1, 1, true)
    if take then GameTooltip:AddLine('Locked while Take All runs.', 1, .35, .35, true) end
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
            setEnabled(c, not take)
        end
        try(c, 'SetAlpha', take and .45 or 1)
    end
end
local function goldSummary()
    if not Mailer.GoldOnly() then return '' end
    local n, gold = inboxTotals(true)
    if n == 0 then return 'No mail with money.' end
    return ('%d mail%s, %s'):format(n, n == 1 and '' or 's', money(gold))
end

-- Shared look for the Finances panel (FinanceUI.lua).
Mailer.Kit = {try = try, skin = skin, label = label, button = button, place = place, setEnabled = setEnabled,
    theme = theme, gold = gold, money = money, shortMoney = shortMoney, paintTab = paintTab, ui = ui, after = after,
    WHITE = WHITE, GOLD_HEX = GOLD_HEX, GREEN_HEX = GREEN_HEX, DIM_HEX = DIM_HEX, nameOf = nameOf, itemIcon = itemIcon}

---------------------------------------------------------------------------------------------
-- The Mailer frame next to the mailbox: the mail window's current size, NgcFarm look.
---------------------------------------------------------------------------------------------
-- The compact size (Items, Ignored): the mail window's size, within sane bounds, so a mail window
-- that reports an odd size can never make the compact frame big.
local function mailSize()
    local MF = _G.MailFrame
    local w = tonumber(try(MF, 'GetWidth')) or 0
    local h = tonumber(try(MF, 'GetHeight')) or 0
    if w < 250 or w > 480 then w = 338 end
    if h < 300 or h > 640 then h = 424 end
    return w, h
end

function Mailer.MailboxFrame()
    if Mailer.frame then return Mailer.frame end
    local MF = _G.MailFrame
    if not MF then return nil end
    local T, g = theme(), gold()
    local f = CreateFrame('Frame', 'NgcFarmMailerFrame', MF, 'BackdropTemplate')
    skin(f, T.bg, T.line)
    try(f, 'EnableMouse', true)
    try(f, 'SetClampedToScreen', true)
    f.logo = f:CreateTexture(nil, 'ARTWORK'); f.logo:SetSize(26, 26); place(f.logo, 'TOPLEFT', 10, -8)
    try(f.logo, 'SetTexture', LOGO)
    f.title = label(f, 'NgcFarm Mailer', 44, -14, 200, 14); try(f.title, 'SetTextColor', g[1], g[2], g[3])
    f.close = CreateFrame('Button', nil, f)
    f.close:SetSize(22, 22); place(f.close, 'TOPRIGHT', -6, -8)
    f.close.text = label(f.close, 'x', 6, -2, 14, 16); try(f.close.text, 'SetTextColor', T.dim[1], T.dim[2], T.dim[3])
    try(f.close, 'SetHighlightTexture', WHITE)
    local ch = try(f.close, 'GetHighlightTexture'); if ch then try(ch, 'SetVertexColor', 1, 1, 1, .08) end
    f.close:SetScript('OnClick', function() Mailer.HideFrame() end)
    f.accent = f:CreateTexture(nil, 'ARTWORK'); place(f.accent, 'TOPLEFT', 1, -40)
    try(f.accent, 'SetColorTexture', g[1], g[2], g[3], .9)
    f.to = label(f, '', 12, -54, 200, 13)
    f.take = button(f, 'Take All', 0, -48, 104, function()
        local _, msg = Mailer.TakeAll()
        if msg then say(msg) else Mailer.RefreshFrame() end
    end)
    f.take:SetScript('OnEnter', function(self)
        if not GameTooltip then return end
        GameTooltip:SetOwner(self, 'ANCHOR_RIGHT'); GameTooltip:SetText('Take All')
        if Mailer.GoldOnly() then
            GameTooltip:AddLine('Gold only: takes the money from every mail that has money. Items stay in the mailbox; COD mail is never touched.', 1, 1, 1, true)
            if Mailer.InboxCount() == 0 then GameTooltip:AddLine('No mail with money.', 1, .82, .4, true) end
        else
            GameTooltip:AddLine('Takes the items and gold from mail whose subject starts with "NgcFarm". COD mail is never touched.', 1, 1, 1, true)
        end
        GameTooltip:Show()
    end)
    f.take:SetScript('OnLeave', function() if GameTooltip then GameTooltip:Hide() end end)
    f.fill = button(f, 'Fill Mail', 0, -48, 104, function()
        local _, msg = Mailer.Fill()
        if msg then say(msg) else Mailer.RefreshFrame() end
    end)
    -- Take All: Gold only, right under the Take All / Fill Mail buttons; what it would take next to it.
    f.gold = goldToggle(f, 12, -80)
    f.goldLabel = label(f, 'Gold only', 54, -83, 70, 12)
    f.goldSwitch = {f.gold, f.goldLabel}
    f.goldInfo = label(f, '', 128, -84, 200, 11); try(f.goldInfo, 'SetTextColor', T.dim[1], T.dim[2], T.dim[3])
    f.tabItems = button(f, 'Items', 12, -110, 96, function() Mailer.SetView('items') end)
    f.tabIgnored = button(f, 'Ignored', 112, -110, 120, function() Mailer.SetView('ignored') end)
    f.tabFinance = button(f, 'Finances', 236, -110, 90, function() Mailer.SetView('finance') end)
    f.list = makeList(f, 10, -144, 300, 200)
    f.status = label(f, '', 12, -300, 200, 12); try(f.status, 'SetTextColor', T.dim[1], T.dim[2], T.dim[3])
    f.total = label(f, '', 12, -320, 200, 12)
    f.sort = textButton(f, 90, function() Mailer.ToggleSort() end)
    f.view = 'items'
    f:Hide()
    Mailer.frame = f
    return f
end

-- Size and side: the mail window's size; to its right (past the tab) or, without room on the
-- screen there, to its left. Clamped to the screen either way.
-- Geometry has one owner: Mailer.Layout. Finances needs room for its charts: the frame grows to
-- 1000 x 790 (less on a small screen, measured in the frame's own units so UI scale and the mail
-- window's scale count) while that tab is open. Any other tab, closing the frame or the mailbox goes
-- back to the compact size and place beside the mailbox; nothing of it is saved.
local FIN_W, FIN_H = 1000, 790
local function screenSize(f)
    local uw = tonumber(UIParent and try(UIParent, 'GetWidth')) or 0
    local uh = tonumber(UIParent and try(UIParent, 'GetHeight')) or 0
    if uw <= 0 then uw = 1920 end
    if uh <= 0 then uh = 1080 end
    local us = tonumber(UIParent and try(UIParent, 'GetEffectiveScale')) or 1
    local fs = tonumber(f and try(f, 'GetEffectiveScale')) or us
    if us <= 0 or fs <= 0 then us, fs = 1, 1 end
    return uw * us / fs, uh * us / fs
end
function Mailer.FinanceSize(f)
    local sw, sh = screenSize(f or Mailer.frame)
    local cw, ch = mailSize()
    return math.floor(math.max(cw, math.min(FIN_W, sw - 40))), math.floor(math.max(ch, math.min(FIN_H, sh - 40)))
end
local function safe(fn, ...)
    local ok, err = pcall(fn, ...)
    if not ok then local h = geterrorhandler and geterrorhandler(); if h then h(err) end end
end
function Mailer.Layout()
    local f, MF = Mailer.frame, _G.MailFrame
    if not (f and MF) then return end
    local fin = f.view == 'finance'
    local w, h = mailSize()
    if fin then w, h = Mailer.FinanceSize(f) end
    f:SetSize(w, h)
    local side = 'right'
    local scale = tonumber(try(MF, 'GetEffectiveScale')) or 1
    local right, left = tonumber(try(MF, 'GetRight')), tonumber(try(MF, 'GetLeft'))
    local screen = UIParent and (tonumber(try(UIParent, 'GetRight')) or 0) * (tonumber(try(UIParent, 'GetEffectiveScale')) or 1) or 0
    local noRight = right and screen > 0 and (right + 36 + w) * scale > screen
    local noLeft = not left or (left - 4 - w) * scale < 0
    if noRight and not noLeft then side = 'left' elseif fin and noRight and noLeft then side = 'center' end
    if side == 'right' then place(f, 'TOPLEFT', MF, 'TOPRIGHT', 36, 0)
    elseif side == 'left' then place(f, 'TOPRIGHT', MF, 'TOPLEFT', -4, 0)
    else place(f, 'CENTER', UIParent, 'CENTER', 0, 0) end          -- no room beside the mailbox: on screen anyway
    f.side = side
    f.accent:SetSize(w - 2, 2)
    try(f.title, 'SetWidth', w - 90)
    try(f.to, 'SetWidth', w - 244)
    place(f.take, 'TOPLEFT', w - 224, -48)
    place(f.fill, 'TOPLEFT', w - 116, -48)
    try(f.goldInfo, 'SetWidth', w - 140)
    local FUI = Mailer.FinanceUI
    if fin and FUI then
        f.list:Hide(); f.total:Hide(); f.sort:Hide()
        place(f.status, 'TOPLEFT', 12, -(h - 24)); try(f.status, 'SetWidth', w - 24)
        if not f.fin then f.fin = FUI.Create(f, 'frame') end      -- once; later only sized and shown
        place(f.fin, 'TOPLEFT', f, 'TOPLEFT', 12, -144)
        FUI.SetSize(f.fin, w - 24, h - 144 - 34)
        safe(f.fin.Show, f.fin)                                   -- a Finances error never blocks the frame
    else
        if f.fin then f.fin:Hide() end
        f.list:Show(); f.total:Show()
        f.list:Resize(w - 20, h - 144 - 66)
        place(f.status, 'TOPLEFT', 12, -(h - 60)); try(f.status, 'SetWidth', w - 24)
        place(f.total, 'TOPLEFT', 12, -(h - 24)); try(f.total, 'SetWidth', w - 120)
        place(f.sort, 'TOPLEFT', w - 102, -(h - 24))
    end
end

function Mailer.SetView(view)
    local f = Mailer.frame
    if not f then return end
    f.view = (view == 'ignored' or view == 'finance') and view or 'items'
    f.list.offset = 0
    if GameTooltip then try(GameTooltip, 'Hide') end
    if f.fin and f.view ~= 'finance' and Mailer.FinanceUI then safe(Mailer.FinanceUI.Leave, f.fin) end
    Mailer.Layout()                                  -- every switch: size and place from the view alone
    Mailer.RefreshFrame()
end

function Mailer.ShowFrame()
    local f = Mailer.MailboxFrame()
    if not f then return end
    Mailer.message = nil
    Mailer.Layout()
    f:Show()
    select(2, db()).frameOpen = true
    if Mailer.tab then try(Mailer.tab, 'SetChecked', true) end
    Mailer.RefreshFrame()
end
-- Leaving the frame (close button, closed mailbox): the next time it opens compact, on Items.
local function leaveFinance()
    local f = Mailer.frame
    if f and f.view == 'finance' then
        f.view = 'items'
        if f.fin and Mailer.FinanceUI then safe(Mailer.FinanceUI.Leave, f.fin) end
        Mailer.Layout()
    end
end
function Mailer.HideFrame()
    leaveFinance()
    if Mailer.frame then Mailer.frame:Hide() end
    select(2, db()).frameOpen = false
    if Mailer.tab then try(Mailer.tab, 'SetChecked', false) end
end
function Mailer.ToggleFrame()
    if Mailer.frame and Mailer.frame:IsShown() then Mailer.HideFrame() else Mailer.ShowFrame() end
end

function Mailer.RefreshFrame()
    local f = Mailer.frame
    if not (f and f:IsShown()) then return end
    local banker = Mailer.Banker()
    f.to:SetText(banker and ('To: |cff%s%s|r'):format(GOLD_HEX, banker) or ('|cff%sNo banker: NgcFarm → Modules|r'):format(DIM_HEX))
    setEnabled(f.fill, banker and Mailer.mailboxOpen and not fill and not take)
    f.fill:SetText(fill and 'Filling…' or 'Fill Mail')
    local inbox = Mailer.InboxCount()
    setEnabled(f.take, Mailer.mailboxOpen and not fill and not take and inbox > 0)
    f.take:SetText(take and 'Taking…' or (inbox > 0 and ('Take All (%d)'):format(inbox) or 'Take All'))
    paintGold(f.goldSwitch)
    f.goldInfo:SetText(Mailer.mailboxOpen and goldSummary() or '')
    paintTab(f.tabFinance, f.view == 'finance')
    if f.view == 'finance' then
        paintTab(f.tabItems, false); paintTab(f.tabIgnored, false)
        f.tabIgnored:SetText('Ignored (' .. #Mailer.IgnoredList() .. ')')
        f.status:SetText(Mailer.message or '')
        if f.fin and Mailer.FinanceUI then safe(Mailer.FinanceUI.Update, f.fin) end
        return                                     -- no bag scan for a view without the bag list
    end
    local list, stacks, info
    if (fill or take) and Mailer.lastScan then
        list, stacks, info = (table.unpack or unpack)(Mailer.lastScan)          -- busy: no bag rescan on every event
    else
        list, stacks, info = Mailer.Scan()
        Mailer.lastScan = {list, stacks, info}
    end
    local ignored = Mailer.IgnoredList()
    f.tabIgnored:SetText('Ignored (' .. #ignored .. ')')
    paintTab(f.tabItems, f.view == 'items'); paintTab(f.tabIgnored, f.view == 'ignored')
    if f.view == 'items' then
        f.list:SetData(list, 'items', 'No mailable items in your bags.')
    else
        f.list:SetData(ignored, 'ignored', 'No ignored items. The red x on the Items tab adds one.')
    end
    local summary = ('%s, %s to mail'):format(plural(#list, 'item'), plural(#stacks, 'stack'))
    if info.locked > 0 then summary = summary .. (', %d in the mail'):format(info.locked) end
    if info.loading > 0 then summary = summary .. ', loading item data…' end
    f.status:SetText(Mailer.message or summary)
    f.total:SetText(totalText(info))
    paintSort(f.sort)
end

---------------------------------------------------------------------------------------------
-- Module page in the NgcFarm main window: Mailer (settings), Items, Ignored and History.
-- Items works anywhere (no mailbox needed): the same list, values and red x as at the mailbox.
---------------------------------------------------------------------------------------------
local PAGE_VIEWS = {main = true, items = true, ignored = true, history = true, finance = true}
local HISTORY_ROWS = 16
local HISTORY_NOTE = 'Mail sent to your banker from all your characters; value = NgcFarm prices when sent, plus gold. Click a day for its mails; the red x deletes a day or a mail (click twice).'

function Mailer.Build(page, api)
    local U = api.UI or {}
    local T, g = theme(), gold()
    local title = label(page, 'MAILER', 22, -20, 600, 14); title:SetTextColor(g[1], g[2], g[3])
    page.tabMain = button(page, 'Mailer', 22, -48, 110, function() Mailer.PageView('main') end)
    page.tabItems = button(page, 'Items', 138, -48, 110, function() Mailer.PageView('items') end)
    page.tabIgnored = button(page, 'Ignored', 254, -48, 130, function() Mailer.PageView('ignored') end)
    page.tabHistory = button(page, 'History', 390, -48, 110, function() Mailer.PageView('history') end)
    page.tabFinance = button(page, 'Finances', 506, -48, 120, function() Mailer.PageView('finance') end)

    -- Mailer: banker and options.
    local main = CreateFrame('Frame', nil, page)
    main:SetPoint('TOPLEFT', 0, -84); main:SetSize(980, 520)
    page.main = main
    local head = label(main, 'BANKER (THIS CHARACTER)', 22, -8, 400, 12); head:SetTextColor(g[1], g[2], g[3])
    local edit
    if U.edit then edit = U.edit(main, 22, -30, 220) else
        edit = CreateFrame('EditBox', nil, main, 'InputBoxTemplate'); edit:SetSize(220, 23); edit:SetPoint('TOPLEFT', 22, -30)
        try(edit, 'SetAutoFocus', false)
    end
    try(edit, 'SetMaxLetters', 48)
    edit:SetScript('OnEnterPressed', function(self) Mailer.SetBanker(self:GetText()); try(self, 'ClearFocus') end)
    edit:SetScript('OnEditFocusLost', function(self) Mailer.SetBanker(self:GetText()) end)
    edit:SetScript('OnEscapePressed', function(self) self:SetText(Mailer.Banker() or ''); try(self, 'ClearFocus') end)
    page.banker = edit
    local hint = label(main, 'Name (spaces allowed), or Name-Realm for another realm. Press Enter to save.', 256, -34, 640, 12)
    hint:SetTextColor(T.dim[1], T.dim[2], T.dim[3])
    page.status = label(main, '', 22, -70, 960, 13)
    local opt = label(main, 'OPTIONS', 22, -104, 400, 12); opt:SetTextColor(g[1], g[2], g[3])
    if U.toggle then
        page.refill = U.toggle(main, 22, -126)
        page.refill:SetScript('OnClick', function(self)
            try(self, 'Paint')
            moduleDB().refill = self:GetChecked() and true or false
        end)
    else
        page.refill = CreateFrame('CheckButton', nil, main, 'UICheckButtonTemplate'); page.refill:SetPoint('TOPLEFT', 22, -122)
        page.refill:SetScript('OnClick', function(self) moduleDB().refill = self:GetChecked() and true or false end)
    end
    label(main, 'Fill the next mail after you send one', 72, -128, 320, 13)
    local refillNote = label(main, 'When more stacks are left, Fill Mail runs again right after a send. You still press Send.', 400, -129, 560, 12)
    refillNote:SetTextColor(T.dim[1], T.dim[2], T.dim[3])
    page.gold = goldToggle(main, 22, -156)
    page.goldLabel = label(main, 'Gold only', 72, -158, 320, 13)
    local goldNote = label(main, 'Take All collects money only, from any mail; items stay in the mailbox. COD is never paid.', 400, -159, 560, 12)
    goldNote:SetTextColor(T.dim[1], T.dim[2], T.dim[3])
    page.goldSwitch = {page.gold, page.goldLabel}
    page.help = label(main, table.concat({
        'At a mailbox, the NgcFarm tab on the right of the mail window opens the Mailer frame:',
        '  • Items lists what in your bags (profession bags too) can be mailed, with NgcFarm values; the red x ignores an item;',
        '  • Fill Mail opens Send Mail, enters your banker and attaches stacks up to the attachment limit, most valuable first;',
        '    it never sends: check the mail and press Send. It stops when the mail has another recipient, gold or COD;',
        '  • Take All (on the banker) takes items and gold from mail with the NgcFarm subject; COD mail is never touched;',
        '    with Gold only it takes just the money, from any mail with money, and leaves the items in the mailbox;',
        '  • Ignored lists the items Fill Mail leaves in your bags; Restore brings one back;',
        '  • Finances (for the banker): money taken from mail, Auction House sales, auctions back, a forecast and a goal.',
        'Right-click the tab to open this page. Banker and ignored items are saved per character; the options for the account.'}, '\n'), 22, -200, 960, 12)
    page.help:SetTextColor(T.dim[1], T.dim[2], T.dim[3])

    -- Items: the bag list, also away from a mailbox.
    local items = CreateFrame('Frame', nil, page)
    items:SetPoint('TOPLEFT', 0, -84); items:SetSize(980, 520)
    page.itemsView = items
    page.itemsHint = label(items, 'What Fill Mail would send from your bags. Fill Mail itself works at a mailbox.', 22, -8, 620, 12)
    page.itemsHint:SetTextColor(T.dim[1], T.dim[2], T.dim[3])
    page.itemsList = makeList(items, 16, -32, 620, ROW * 16)
    page.itemsTotal = label(items, '', 22, -(40 + ROW * 16), 480, 13)
    page.itemsSort = textButton(items, 90, function() Mailer.ToggleSort() end)
    place(page.itemsSort, 'TOPLEFT', 538, -(40 + ROW * 16))
    items:Hide()

    -- Ignored.
    local ign = CreateFrame('Frame', nil, page)
    ign:SetPoint('TOPLEFT', 0, -84); ign:SetSize(980, 520)
    page.ignoredView = ign
    page.ignoredHint = label(ign, 'Fill Mail leaves these items in your bags (this character). Restore brings one back.', 22, -8, 900, 12)
    page.ignoredHint:SetTextColor(T.dim[1], T.dim[2], T.dim[3])
    page.ignoredList = makeList(ign, 16, -32, 620, ROW * 16)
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
                GameTooltip:SetText(('%s  %s → %s'):format(fmtDate('%H:%M', e.t or 0), e.from or '?', e.to or '?'))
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

    -- Finances: the same panel as at the mailbox, at the page's size.
    local fin = CreateFrame('Frame', nil, page)
    fin:SetPoint('TOPLEFT', 22, -84); fin:SetSize(980, 566)
    page.financeView = fin
    if Mailer.FinanceUI then
        page.fin = Mailer.FinanceUI.Create(fin, 'page')
        page.fin:SetPoint('TOPLEFT', 0, 0)
        Mailer.FinanceUI.SetSize(page.fin, 980, 566)
    end
    fin:Hide()

    page.view = 'main'
    Mailer.page = page
    -- Bag changes are not followed while the page is hidden: catch up when it shows
    -- again (also when NgcFarm's main window reopens on this page).
    if type(page.HookScript) == 'function' then pcall(page.HookScript, page, 'OnShow', function() Mailer.Refresh() end) end
    Mailer.Refresh()
end

function Mailer.PageView(view)
    local page = Mailer.page
    if not page then return end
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
            local from = type(e.from) == 'string' and e.from:gsub('%-.*$', '') or '?'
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
    page.historyEmpty:SetText(#days == 0 and 'Nothing sent to the banker yet.' or '')
    page.historyClear:SetText(page.historyConfirm == 'all' and 'Click again to clear' or 'Clear history')
    setEnabled(page.historyClear, #days > 0)
    if #rows > #page.historyRows then
        page.historyNote:SetText(('Rows %d-%d of %d (mouse wheel to scroll). '):format(page.historyOffset + 1,
            math.min(#rows, page.historyOffset + #page.historyRows), #rows) .. HISTORY_NOTE)
    else
        page.historyNote:SetText(HISTORY_NOTE)
    end
end

function Mailer.Refresh()
    local page = Mailer.page
    if not page then return end
    local banker = Mailer.Banker()
    if page.banker and not try(page.banker, 'HasFocus') and not Mailer.bankerError then page.banker:SetText(banker or '') end
    local line = 'Banker: ' .. (banker and ('|cff%s%s|r'):format(GOLD_HEX, banker) or ('|cff%snot set yet|r'):format(DIM_HEX))
        .. '     Mailbox: ' .. (Mailer.mailboxOpen and ('|cff%sopen|r'):format(GREEN_HEX) or ('|cff%sclosed|r'):format(DIM_HEX))
    if Mailer.bankerError then line = line .. '     |cffff5555' .. Mailer.bankerError .. '|r' end
    page.status:SetText(line)
    page.refill:SetChecked(Mailer.RefillOn())
    paintGold(page.goldSwitch)
    local ignored = Mailer.IgnoredList()
    page.tabIgnored:SetText('Ignored (' .. #ignored .. ')')
    local view = page.view
    paintTab(page.tabMain, view == 'main'); paintTab(page.tabItems, view == 'items')
    paintTab(page.tabIgnored, view == 'ignored'); paintTab(page.tabHistory, view == 'history')
    paintTab(page.tabFinance, view == 'finance')
    local frames = {main = page.main, items = page.itemsView, ignored = page.ignoredView, history = page.historyView,
        finance = page.financeView}
    for key, frame in pairs(frames) do if key == view then frame:Show() else frame:Hide() end end
    if try(page, 'IsVisible') == false then return end         -- NgcFarm window closed: skip the bag scan
    if view == 'items' then
        local list, _, info = Mailer.Scan()
        page.itemsList:SetData(list, 'items', 'No mailable items in your bags.')
        page.itemsTotal:SetText(totalText(info))
        paintSort(page.itemsSort)
    elseif view == 'ignored' then
        page.ignoredList:SetData(ignored, 'ignored', 'No ignored items.')
    elseif view == 'history' then
        paintHistory(page)
    elseif view == 'finance' and page.fin then
        Mailer.FinanceUI.Update(page.fin)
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
        GameTooltip:AddLine('Click: items to mail to your banker.', 1, 1, 1, true)
        GameTooltip:AddLine('Right-click: Mailer settings in NgcFarm.', 1, 1, 1, true)
        GameTooltip:Show()
    end)
    b:SetScript('OnLeave', function() GameTooltip:Hide() end)
    Mailer.tab = b
    return b
end

if API and API.RegisterModule then
    API.RegisterModule({id = 'mailer', name = 'Mailer', icon = ICON,
        description = 'Prepare mail with your farmed items for your banker character.',
        Build = Mailer.Build, OnShow = Mailer.Refresh})
end

-- Every send, whatever started it: the history keeps those addressed to the banker.
if type(hooksecurefunc) == 'function' then
    pcall(hooksecurefunc, 'SendMail', function(to) Mailer.SnapshotSend(to) end)
end

-- After a Mailer mail with stacks left is sent, prepare the next one (option, on by default).
local function refill()
    if not (Mailer.refillPending and Mailer.RefillOn() and Mailer.mailboxOpen) then Mailer.refillPending = false; return end
    Mailer.refillPending = false
    local function go()
        if not Mailer.mailboxOpen or fill or take then return end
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
    'GET_ITEM_INFO_RECEIVED', 'ITEM_DATA_LOAD_RESULT'}) do
    pcall(events.RegisterEvent, events, e)       -- an event this client does not have is skipped
end
local takeEvents = {MAIL_INBOX_UPDATE = true, MAIL_SUCCESS = true, PLAYER_MONEY = true, BAG_UPDATE = true, BAG_UPDATE_DELAYED = true}
events:SetScript('OnEvent', function(_, event)
    if event == 'MAIL_SHOW' then
        Mailer.mailboxOpen = true
        local tab = Mailer.MailboxTab()
        if tab then tab:Show() end
        if select(2, db()).frameOpen then Mailer.ShowFrame() end
        Mailer.Refresh()
    elseif event == 'MAIL_CLOSED' then
        Mailer.mailboxOpen = false
        Mailer.refillPending = false
        sending = nil
        leaveFinance()
        if fill then Mailer.FinishFill('closed') end
        if take then Mailer.FinishTake('closed') end
        Mailer.Refresh()
    else
        if takeEvents[event] and take then Mailer.TakeConfirm(false) end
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
