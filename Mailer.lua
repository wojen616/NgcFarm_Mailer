local _, ns = ...
-- NgcFarm Mailer: an NgcFarm module (sidebar -> Modules -> Mailer) that prepares mail with
-- items for your "banker" character.
--  * the NgcFarm tab pinned to the mailbox toggles the Mailer frame (same size as the mailbox)
--  * Items: the mailable items in your bags (profession / reagent bags too); the red x ignores one
--  * Fill Mail: Send Mail tab, banker as recipient, stacks attached one at a time (confirmed by
--    the mail events); it never sends
--  * Ignored: its own tab here and on the module page (same data); Restore brings an item back
-- Banker and ignored items are kept per character in NgcFarmDB.modules.mailer.chars["Name-Realm"].
local Mailer = {VERSION = '0.3.3'}
ns.Mailer = Mailer
_G.NgcFarmMailer = Mailer

local MEDIA = 'Interface\\AddOns\\NgcFarm_Mailer\\'
local ICON = MEDIA .. 'mailer'              -- NgcFarm logo with a small white envelope
local LOGO = MEDIA .. 'mailer_logo'         -- the same, 128 px, for the frame header
local WHITE = 'Interface\\Buttons\\WHITE8X8'
local API = _G.NgcFarmAPI
local ROW = 22
local GOLD_HEX, GREEN_HEX, DIM_HEX = 'd9a16b', '8bd5ab', '8f8f94'
local ATTACH_TIMEOUT = 2                    -- seconds to wait for an attachment to be confirmed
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

-- Character names: "Name" (this realm) or "Name-Realm". Realm spaces are dropped, like the game does.
function Mailer.ParseName(text)
    local s = trim(text)
    if s == '' then return nil end
    local name, r = s:match('^([^%-]+)%-(.*)$')
    name = trim(name or s)
    if name == '' or name:find('[%s%d%p]') then return nil, 'A character name has letters only.' end
    if r then
        r = r:gsub('%s+', '')
        if r == '' then return nil, 'Add the realm after the dash, or remove the dash.' end
        return name .. '-' .. r
    end
    return name
end
local function splitName(s)
    local n, r = s:match('^([^%-]+)%-(.+)$')
    return (n or s):lower(), (r or realm()):gsub('%s+', ''):lower()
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
    if never == nil or it.bound == nil then
        local flags = tooltipFlags(bag, slot)
        if it.bound == nil and flags.bound then return false end
        if never == nil then never = flags.never and true or false end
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
    for _, e in ipairs(order) do e.name = nameOf(e.id, e.link) end
    table.sort(order, function(a, b)
        if (a.quality or 1) ~= (b.quality or 1) then return (a.quality or 1) > (b.quality or 1) end
        return a.name < b.name
    end)
    return order, stacks, {locked = attached, loading = loading}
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
-- one stack at a time into a free attachment slot and waits for the mail events to confirm it
-- before the next one. Closing the mailbox stops it. It never sends.
---------------------------------------------------------------------------------------------
local fill
local function freeAttachSlot()
    for i = 1, ATTACHMENTS_MAX_SEND or 12 do
        if not (GetSendMailItem and GetSendMailItem(i)) then return i end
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
    fill = {queue = stacks, banker = banker, added = 0, failed = 0, total = math.min(free, #stacks), token = 0}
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
    if not reason and left > 0 then msg = msg .. (' %d more: send, then Fill Mail again.'):format(left) end
    if s.failed > 0 then msg = msg .. (' %s could not be attached.'):format(plural(s.failed, 'stack')) end
    say(msg)
end

function Mailer.Step()
    local s = fill
    if not s then return end
    s.wait = nil
    if not Mailer.mailboxOpen then return Mailer.FinishFill('closed') end
    if cursorBusy() then return Mailer.FinishFill('cursor') end
    local slot = freeAttachSlot()
    while true do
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
                    s.wait, s.token = slot, s.token + 1
                    local token = s.token
                    say(('Attaching %d/%d…'):format(s.added + 1, s.total))
                    after(ATTACH_TIMEOUT, function()
                        if fill == s and s.wait and s.token == token then Mailer.Confirm(true) end
                    end)
                    return
                end
            end
        end
    end
end

-- Called on mail / lock events (and once on timeout): the next stack once the slot is filled.
function Mailer.Confirm(timeout)
    local s = fill
    if not (s and s.wait) then return end
    if GetSendMailItem and GetSendMailItem(s.wait) then
        s.added = s.added + 1
        Mailer.Step()
    elseif timeout then
        s.failed = s.failed + 1
        Mailer.Step()
    end
end

---------------------------------------------------------------------------------------------
-- A scrolling list of item rows (manual rows, mouse wheel). mode 'items' (red x = ignore) or
-- 'ignored' (Restore).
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
    r.count = label(r, '', 0, -5, 54, 12); try(r.count, 'SetJustifyH', 'RIGHT')
    try(r.count, 'SetTextColor', T.dim[1], T.dim[2], T.dim[3])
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
        GameTooltip:Show()
    end)
    r:SetScript('OnLeave', function() if GameTooltip then GameTooltip:Hide() end end)
    r:Hide()
    return r
end

local function layoutRow(r, w, mode)
    local actW = mode == 'items' and 18 or 60
    r:SetSize(w - 8, ROW)
    r.action:SetWidth(actW); try(r.action.text, 'SetWidth', actW)
    r.action.text:SetText(mode == 'items' and '|cffff3b3bx|r' or ('|cff%sRestore|r'):format(GREEN_HEX))
    local countX = w - 8 - actW - 8 - 54
    try(r.name, 'SetWidth', math.max(40, countX - 32))
    place(r.count, 'TOPLEFT', countX, -5)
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
        if self.layoutMode ~= self.mode then
            for i = 1, self.visible do layoutRow(self.rows[i], self.w, self.mode) end
            self.layoutMode = self.mode
        end
        local total = #self.data
        self.offset = math.max(0, math.min(self.offset, total - self.visible))
        for i = 1, self.visible do
            local r, e = self.rows[i], self.data[self.offset + i]
            r.data = e
            if e then
                try(r.icon, 'SetTexture', e.icon or itemIcon(e.id) or 'Interface\\Icons\\INV_Misc_QuestionMark')
                r.name:SetText(e.link and e.link:gsub('[%[%]]', '') or e.name)
                r.count:SetText(self.mode == 'items' and ('x' .. (e.count or 1)) or '')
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

---------------------------------------------------------------------------------------------
-- The Mailer frame next to the mailbox: the mail window's current size, NgcFarm look.
---------------------------------------------------------------------------------------------
local function mailSize()
    local MF = _G.MailFrame
    local w = tonumber(try(MF, 'GetWidth')) or 0
    local h = tonumber(try(MF, 'GetHeight')) or 0
    return w >= 250 and w or 338, h >= 300 and h or 424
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
    f.fill = button(f, 'Fill Mail', 0, -48, 104, function()
        local _, msg = Mailer.Fill()
        if msg then say(msg) else Mailer.RefreshFrame() end
    end)
    f.tabItems = button(f, 'Items', 12, -84, 96, function() Mailer.SetView('items') end)
    f.tabIgnored = button(f, 'Ignored', 112, -84, 120, function() Mailer.SetView('ignored') end)
    f.list = makeList(f, 10, -118, 300, 200)
    f.status = label(f, '', 12, -300, 200, 12); try(f.status, 'SetTextColor', T.dim[1], T.dim[2], T.dim[3])
    f.view = 'items'
    f:Hide()
    Mailer.frame = f
    return f
end

-- Size and side: the mail window's size; to its right (past the tab) or, without room on the
-- screen there, to its left. Clamped to the screen either way.
function Mailer.Layout()
    local f, MF = Mailer.frame, _G.MailFrame
    if not (f and MF) then return end
    local w, h = mailSize()
    f:SetSize(w, h)
    local side = 'right'
    local scale = tonumber(try(MF, 'GetEffectiveScale')) or 1
    local right, left = tonumber(try(MF, 'GetRight')), tonumber(try(MF, 'GetLeft'))
    local screen = UIParent and (tonumber(try(UIParent, 'GetRight')) or 0) * (tonumber(try(UIParent, 'GetEffectiveScale')) or 1) or 0
    if right and screen > 0 and (right + 36 + w) * scale > screen and left and (left - 4 - w) * scale >= 0 then side = 'left' end
    if side == 'right' then place(f, 'TOPLEFT', MF, 'TOPRIGHT', 36, 0) else place(f, 'TOPRIGHT', MF, 'TOPLEFT', -4, 0) end
    f.side = side
    f.accent:SetSize(w - 2, 2)
    try(f.title, 'SetWidth', w - 90)
    try(f.to, 'SetWidth', w - 136)
    place(f.fill, 'TOPLEFT', w - 116, -48)
    f.list:Resize(w - 20, h - 118 - 40)
    place(f.status, 'TOPLEFT', 12, -(h - 30)); try(f.status, 'SetWidth', w - 24)
end

function Mailer.SetView(view)
    local f = Mailer.frame
    if not f then return end
    f.view = view == 'ignored' and 'ignored' or 'items'
    f.list.offset = 0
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
function Mailer.HideFrame()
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
    f.to:SetText(banker and ('To: |cff%s%s|r'):format(GOLD_HEX, banker) or ('|cff%sNo banker: NgcFarm → Modules → Mailer|r'):format(DIM_HEX))
    setEnabled(f.fill, banker and Mailer.mailboxOpen and not fill)
    f.fill:SetText(fill and 'Filling…' or 'Fill Mail')
    local list, stacks, info = Mailer.Scan()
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
end

---------------------------------------------------------------------------------------------
-- Module page in the NgcFarm main window: Mailer (banker) and Ignored sub-tabs.
---------------------------------------------------------------------------------------------
function Mailer.Build(page, api)
    local U = api.UI or {}
    local T, g = theme(), gold()
    local title = label(page, 'MAILER', 22, -20, 600, 14); title:SetTextColor(g[1], g[2], g[3])
    page.tabMain = button(page, 'Mailer', 22, -48, 110, function() Mailer.PageView('main') end)
    page.tabIgnored = button(page, 'Ignored', 138, -48, 130, function() Mailer.PageView('ignored') end)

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
    local hint = label(main, 'Name, or Name-Realm for another realm. Press Enter to save.', 256, -34, 640, 12)
    hint:SetTextColor(T.dim[1], T.dim[2], T.dim[3])
    page.status = label(main, '', 22, -70, 960, 13)
    page.help = label(main, table.concat({
        'At a mailbox, the NgcFarm tab on the right of the mail window opens the Mailer frame:',
        '  • Items lists what in your bags (profession bags too) can be mailed; the red x ignores an item;',
        '  • Fill Mail opens Send Mail, enters your banker and attaches stacks up to the attachment limit;',
        '    it never sends: check the mail and press Send. It stops when the mail has another recipient, gold or COD;',
        '  • Ignored lists the items Fill Mail leaves in your bags; Restore brings one back.',
        'Right-click the tab to open this page. Banker and ignored items are saved per character.'}, '\n'), 22, -104, 960, 12)
    page.help:SetTextColor(T.dim[1], T.dim[2], T.dim[3])

    local ign = CreateFrame('Frame', nil, page)
    ign:SetPoint('TOPLEFT', 0, -84); ign:SetSize(980, 520)
    page.ignoredView = ign
    page.ignoredHint = label(ign, 'Fill Mail leaves these items in your bags (this character). Restore brings one back.', 22, -8, 900, 12)
    page.ignoredHint:SetTextColor(T.dim[1], T.dim[2], T.dim[3])
    page.ignoredList = makeList(ign, 16, -32, 620, ROW * 16)
    ign:Hide()

    page.view = 'main'
    Mailer.page = page
    Mailer.Refresh()
end

function Mailer.PageView(view)
    local page = Mailer.page
    if not page then return end
    page.view = view == 'ignored' and 'ignored' or 'main'
    page.ignoredList.offset = 0
    Mailer.Refresh()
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
    local ignored = Mailer.IgnoredList()
    page.tabIgnored:SetText('Ignored (' .. #ignored .. ')')
    paintTab(page.tabMain, page.view == 'main'); paintTab(page.tabIgnored, page.view == 'ignored')
    if page.view == 'ignored' then
        page.main:Hide(); page.ignoredView:Show()
        page.ignoredList:SetData(ignored, 'ignored', 'No ignored items.')
    else
        page.ignoredView:Hide(); page.main:Show()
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

-- Bag and item-data events come in bursts: refresh once, a moment later.
local pending
local function soon()
    if not (Mailer.frame and Mailer.frame:IsShown()) and not Mailer.page then return end
    if pending then return end
    pending = true
    if not after(.15, function() pending = nil; Mailer.RefreshAll() end) then pending = nil; Mailer.RefreshAll() end
end

local events = CreateFrame('Frame')
for _, e in ipairs({'MAIL_SHOW', 'MAIL_CLOSED', 'BAG_UPDATE', 'BAG_UPDATE_DELAYED', 'ITEM_LOCK_CHANGED',
    'MAIL_SEND_INFO_UPDATE', 'MAIL_SEND_SUCCESS', 'MAIL_FAILED', 'GET_ITEM_INFO_RECEIVED', 'ITEM_DATA_LOAD_RESULT'}) do
    pcall(events.RegisterEvent, events, e)       -- an event this client does not have is skipped
end
events:SetScript('OnEvent', function(_, event)
    if event == 'MAIL_SHOW' then
        Mailer.mailboxOpen = true
        local tab = Mailer.MailboxTab()
        if tab then tab:Show() end
        if select(2, db()).frameOpen then Mailer.ShowFrame() end
        Mailer.Refresh()
    elseif event == 'MAIL_CLOSED' then
        Mailer.mailboxOpen = false
        if fill then Mailer.FinishFill('closed') end
        Mailer.Refresh()
    else
        if (event == 'MAIL_SEND_INFO_UPDATE' or event == 'ITEM_LOCK_CHANGED') and fill then Mailer.Confirm(false) end
        if event == 'MAIL_SEND_SUCCESS' then Mailer.message = nil end
        soon()
    end
end)
Mailer._events = events
