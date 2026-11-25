local _, ns = ...
-- NgcFarm Mailer: an NgcFarm module (sidebar -> Modules -> Mailer) for sending farmed
-- goods to a "banker" character.
--  * the NgcFarm tab pinned to the mailbox toggles the Mailer frame (same size as the mailbox)
--  * the frame lists the mailable items in your bags (profession bags too); the red x ignores one
--  * "Fill mail" switches to Send Mail, enters the banker and attaches the stacks (you press Send)
--  * ignored items have their own tab, here and on the module page; x there brings them back
local Mailer = {VERSION = '0.2.0'}
ns.Mailer = Mailer
_G.NgcFarmMailer = Mailer

local MEDIA = 'Interface\\AddOns\\NgcFarm_Mailer\\'
local ICON = MEDIA .. 'mailer'              -- NgcFarm logo with a small white envelope
local LOGO = MEDIA .. 'mailer_logo'         -- the same, 128 px, for the frame header
local WHITE = 'Interface\\Buttons\\WHITE8X8'
local API = _G.NgcFarmAPI
local ROW = 22
local GOLD_HEX = 'd9a16b'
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
    b.enabled = on and true or false
end
local function tooltipFor(owner, link, name, extra)
    if not GameTooltip then return end
    GameTooltip:SetOwner(owner, 'ANCHOR_RIGHT')
    if link and type(GameTooltip.SetHyperlink) == 'function' then GameTooltip:SetHyperlink(link) else GameTooltip:SetText(name or '') end
    if extra then GameTooltip:AddLine(extra, .58, .58, .6, true) end
    GameTooltip:Show()
end

-- Saved data (NgcFarmDB.modules.mailer): banker, ignored[itemID] = {name, link, icon}, frameOpen.
local function db()
    local d = API and API.DB('mailer') or Mailer._db
    if not d then d = {}; Mailer._db = d end
    if type(d.ignored) ~= 'table' then d.ignored = {} end
    return d
end
Mailer.DB = db

function Mailer.Banker()
    local b = trim(db().banker)
    return b ~= '' and b or nil
end
function Mailer.SetBanker(name)
    local b = trim(name)
    db().banker = b ~= '' and b or nil
    Mailer.RefreshAll()
end

-- Bags 0..4: the backpack and the four bag slots (profession bags sit in those too).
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

-- Hidden tooltip, read only when the client does not say whether a slot is bound, and once per
-- item id to spot items that can never be mailed (quest items, conjured items).
local scanTip
local function tooltipFlags(bag, slot)
    if not scanTip then
        if not CreateFrame then return nil end
        scanTip = CreateFrame('GameTooltip', 'NgcFarmMailerScanTip', nil, 'GameTooltipTemplate')
    end
    if type(scanTip.SetBagItem) ~= 'function' then return nil end
    try(scanTip, 'SetOwner', WorldFrame or UIParent, 'ANCHOR_NONE')
    try(scanTip, 'ClearLines')
    scanTip:SetBagItem(bag, slot)
    local flags = {}
    for i = 2, math.min(6, try(scanTip, 'NumLines') or 0) do
        local fs = _G['NgcFarmMailerScanTipTextLeft' .. i]
        local t = fs and fs:GetText()
        if t then
            if t == ITEM_SOULBOUND or t == ITEM_ACCOUNTBOUND or t == ITEM_BNETACCOUNTBOUND then flags.bound = true end
            if t == ITEM_BIND_QUEST or t == ITEM_CONJURED then flags.never = true end
        end
    end
    return flags
end
local neverMail = {}    -- itemID -> true/false (quest / conjured), checked once per session
local function mailable(bag, slot, it)
    if it.bound then return false end
    if C_Item and C_Item.IsBound and ItemLocation and ItemLocation.CreateFromBagAndSlot then
        local ok, bound = pcall(C_Item.IsBound, ItemLocation:CreateFromBagAndSlot(bag, slot))
        if ok and bound then return false end
    end
    local never = neverMail[it.itemID]
    if never == nil or it.bound == nil then
        local flags = tooltipFlags(bag, slot) or {}
        if it.bound == nil and flags.bound then return false end
        if never == nil then never = flags.never and true or false; neverMail[it.itemID] = never end
    end
    return not never
end

local function nameOf(e)
    local n = e.link and e.link:match('%[(.-)%]')
    if not n and GetItemInfo then n = GetItemInfo(e.id) end
    return n or ('item ' .. tostring(e.id))
end

-- Mailable items grouped by item id (sorted: best quality first, then name), and the stacks
-- that Fill mail may attach (not ignored).
function Mailer.Scan()
    local d = db()
    local byId, order, stacks = {}, {}, {}
    for bag = 0, NUM_BAG_SLOTS or 4 do
        for slot = 1, numSlots(bag) do
            local it = slotInfo(bag, slot)
            if it and it.itemID and mailable(bag, slot, it) then
                local e = byId[it.itemID]
                if not e then
                    e = {id = it.itemID, link = it.link, icon = it.icon, quality = it.quality, count = 0, stacks = 0}
                    byId[it.itemID] = e; order[#order + 1] = e
                end
                e.count = e.count + (it.count or 1); e.stacks = e.stacks + 1
                e.link = e.link or it.link; e.icon = e.icon or it.icon
                if not d.ignored[it.itemID] then
                    stacks[#stacks + 1] = {bag = bag, slot = slot, id = it.itemID, locked = it.locked}
                end
            end
        end
    end
    local list = {}
    for _, e in ipairs(order) do
        e.name = nameOf(e)
        local ign = d.ignored[e.id]
        if ign then
            ign.name, ign.link, ign.icon = e.name, e.link or ign.link, e.icon or ign.icon   -- keep it current
        else
            list[#list + 1] = e
        end
    end
    table.sort(list, function(a, b)
        if (a.quality or 1) ~= (b.quality or 1) then return (a.quality or 1) > (b.quality or 1) end
        return a.name < b.name
    end)
    return list, stacks
end

function Mailer.IgnoredList()
    local out = {}
    for id, v in pairs(db().ignored) do
        if type(v) ~= 'table' then v = {} end
        out[#out + 1] = {id = id, name = v.name or ('item ' .. tostring(id)), link = v.link, icon = v.icon}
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

-- Fill mail: Send Mail tab, banker as the recipient, then non-ignored stacks into the free
-- attachment slots. It does not send; the player checks and presses Send.
function Mailer.Fill()
    local banker = Mailer.Banker()
    if not banker then return false, 'Set your banker first: NgcFarm → Modules → Mailer.' end
    if not Mailer.mailboxOpen then return false, 'Open a mailbox first.' end
    local me = UnitName and UnitName('player')
    if me and banker:lower() == me:lower() then return false, 'You are the banker. Log in to another character to mail.' end
    if not (SendMailFrame and try(SendMailFrame, 'IsShown')) then
        if type(MailFrameTab_OnClick) == 'function' then MailFrameTab_OnClick(nil, 2)
        elseif MailFrameTab2 then try(MailFrameTab2, 'Click') end
    end
    if SendMailNameEditBox then SendMailNameEditBox:SetText(banker) end
    if CursorHasItem and CursorHasItem() and ClearCursor then ClearCursor() end
    local _, stacks = Mailer.Scan()
    local free = {}
    for i = 1, ATTACHMENTS_MAX_SEND or 12 do
        if not (GetSendMailItem and GetSendMailItem(i)) then free[#free + 1] = i end
    end
    local added, left = 0, 0
    for _, s in ipairs(stacks) do
        if not s.locked then                                    -- locked = already attached / moving
            if added < #free and ClickSendMailItemButton then
                added = added + 1
                pickup(s.bag, s.slot)
                ClickSendMailItemButton(free[added])
            else
                left = left + 1
            end
        end
    end
    if CursorHasItem and CursorHasItem() and ClearCursor then ClearCursor() end
    if added == 0 then
        if #free == 0 then return true, 'The mail is full. Press Send, then Fill mail again.', 0, left end
        return true, 'Nothing to attach.', 0, 0
    end
    local msg = ('Attached %d stack%s for |cff%s%s|r. Check it and press Send.'):format(added, added == 1 and '' or 's', GOLD_HEX, banker)
    if left > 0 then msg = msg .. (' %d more: Fill mail again after sending.'):format(left) end
    return true, msg, added, left
end

-- A scrolling list of item rows (manual rows; mouse wheel scrolls). mode 'items' or 'ignored'.
local function makeList(parent, x, y, w, h)
    local T = theme()
    local L = CreateFrame('Frame', nil, parent)
    L:SetPoint('TOPLEFT', x, y); L:SetSize(w, h)
    L.rows, L.offset, L.data, L.mode = {}, 0, {}, 'items'
    local n = math.max(1, math.floor(h / ROW))
    L.visible = n
    for i = 1, n do
        local r = CreateFrame('Button', nil, L)
        r:SetPoint('TOPLEFT', 0, -(i - 1) * ROW); r:SetSize(w - 8, ROW)
        local bg = r:CreateTexture(nil, 'BACKGROUND'); try(bg, 'SetAllPoints')
        try(bg, 'SetColorTexture', 1, 1, 1, i % 2 == 0 and .03 or 0)
        try(r, 'SetHighlightTexture', WHITE)
        local hl = try(r, 'GetHighlightTexture'); if hl then try(hl, 'SetVertexColor', 1, 1, 1, .06) end
        r.icon = r:CreateTexture(nil, 'ARTWORK'); r.icon:SetSize(18, 18); r.icon:SetPoint('LEFT', 4, 0)
        try(r.icon, 'SetTexCoord', .07, .93, .07, .93)
        r.name = label(r, '', 28, -5, w - 110, 12); try(r.name, 'SetWordWrap', false); try(r.name, 'SetHeight', 14)
        r.count = label(r, '', w - 92, -5, 56, 12); try(r.count, 'SetJustifyH', 'RIGHT')
        try(r.count, 'SetTextColor', T.dim[1], T.dim[2], T.dim[3])
        local x2 = CreateFrame('Button', nil, r)
        x2:SetSize(18, 18); x2:SetPoint('RIGHT', r, 'RIGHT', -2, 0)
        x2.text = label(x2, '|cffff3b3bx|r', 5, -1, 12, 14)
        try(x2, 'SetHighlightTexture', WHITE)
        local xh = try(x2, 'GetHighlightTexture'); if xh then try(xh, 'SetVertexColor', 1, .2, .2, .15) end
        x2:SetScript('OnClick', function()
            local e = r.data
            if not e then return end
            if L.mode == 'items' then Mailer.Ignore(e) else Mailer.Unignore(e.id) end
            if GameTooltip then try(GameTooltip, 'Hide') end
        end)
        x2:SetScript('OnEnter', function(self)
            if not GameTooltip then return end
            GameTooltip:SetOwner(self, 'ANCHOR_RIGHT')
            GameTooltip:SetText(L.mode == 'items' and 'Ignore this item' or 'Stop ignoring')
            GameTooltip:AddLine(L.mode == 'items' and 'The Mailer will leave it in your bags. See the Ignored tab.'
                or 'It goes back on the Mailer list.', 1, 1, 1, true)
            GameTooltip:Show()
        end)
        x2:SetScript('OnLeave', function() if GameTooltip then GameTooltip:Hide() end end)
        r.x = x2
        r:SetScript('OnEnter', function(self) if self.data then tooltipFor(self, self.data.link, self.data.name) end end)
        r:SetScript('OnLeave', function() if GameTooltip then GameTooltip:Hide() end end)
        r:Hide()
        L.rows[i] = r
    end
    L.empty = label(L, '', 6, -8, w - 12, 12); try(L.empty, 'SetTextColor', T.dim[1], T.dim[2], T.dim[3])
    L.track = L:CreateTexture(nil, 'BACKGROUND'); L.track:SetSize(3, h); L.track:SetPoint('TOPRIGHT', 0, 0)
    try(L.track, 'SetColorTexture', 1, 1, 1, .06)
    L.thumb = L:CreateTexture(nil, 'ARTWORK'); L.thumb:SetSize(3, h)
    local g = gold(); try(L.thumb, 'SetColorTexture', g[1], g[2], g[3], .8)
    try(L, 'EnableMouseWheel', true)
    L:SetScript('OnMouseWheel', function(self, delta) self.offset = self.offset - (delta or 0) * 3; self:Paint() end)
    function L:SetData(data, mode, emptyText)
        self.data, self.mode, self.emptyText = data or {}, mode or self.mode, emptyText
        self:Paint()
    end
    function L:Paint()
        local total = #self.data
        self.offset = math.max(0, math.min(self.offset, total - self.visible))
        for i, r in ipairs(self.rows) do
            local e = self.data[self.offset + i]
            r.data = e
            if e then
                try(r.icon, 'SetTexture', e.icon or (GetItemIcon and GetItemIcon(e.id)) or 'Interface\\Icons\\INV_Misc_QuestionMark')
                r.name:SetText(e.link and e.link:gsub('[%[%]]', '') or e.name)
                r.count:SetText(self.mode == 'items' and ('x' .. (e.count or 1)) or '')
                r:Show()
            else
                r:Hide()
            end
        end
        self.empty:SetText(total == 0 and (self.emptyText or '') or '')
        if total > self.visible then
            local th = math.max(16, h * self.visible / total)
            self.thumb:SetHeight(th); self.thumb:ClearAllPoints()
            self.thumb:SetPoint('TOPRIGHT', 0, -(h - th) * self.offset / (total - self.visible))
            self.thumb:Show(); self.track:Show()
        else
            self.thumb:Hide(); self.track:Hide()
        end
    end
    return L
end
Mailer.MakeList = makeList

local function paintTab(b, active)
    local T, g = theme(), gold()
    skin(b, active and T.card or T.control, active and {g[1], g[2], g[3], 1} or T.controlEdge)
    local fs = try(b, 'GetFontString')
    if fs then try(fs, 'SetTextColor', active and g[1] or T.text[1], active and g[2] or T.text[2], active and g[3] or T.text[3]) end
    b.active = active
end

-- The Mailer frame next to the mailbox: same size as the mail window, NgcFarm look.
function Mailer.MailboxFrame()
    if Mailer.frame then return Mailer.frame end
    local MF = _G.MailFrame
    if not MF then return nil end
    local T, g = theme(), gold()
    local w = tonumber(try(MF, 'GetWidth')) or 0; if w < 250 then w = 338 end
    local h = tonumber(try(MF, 'GetHeight')) or 0; if h < 300 then h = 424 end
    local f = CreateFrame('Frame', 'NgcFarmMailerFrame', MF, 'BackdropTemplate')
    f:SetSize(w, h); f:SetPoint('TOPLEFT', MF, 'TOPRIGHT', 36, 0)
    skin(f, T.bg, T.line)
    try(f, 'EnableMouse', true)
    f.logo = f:CreateTexture(nil, 'ARTWORK'); f.logo:SetSize(26, 26); f.logo:SetPoint('TOPLEFT', 10, -8)
    try(f.logo, 'SetTexture', LOGO)
    f.title = label(f, 'NgcFarm Mailer', 44, -14, w - 90, 14); try(f.title, 'SetTextColor', g[1], g[2], g[3])
    f.close = CreateFrame('Button', nil, f)
    f.close:SetSize(22, 22); f.close:SetPoint('TOPRIGHT', -6, -8)
    f.close.text = label(f.close, 'x', 6, -2, 14, 16); try(f.close.text, 'SetTextColor', T.dim[1], T.dim[2], T.dim[3])
    try(f.close, 'SetHighlightTexture', WHITE)
    local ch = try(f.close, 'GetHighlightTexture'); if ch then try(ch, 'SetVertexColor', 1, 1, 1, .08) end
    f.close:SetScript('OnClick', function() Mailer.HideFrame() end)
    f.accent = f:CreateTexture(nil, 'ARTWORK'); f.accent:SetSize(w - 2, 2); f.accent:SetPoint('TOPLEFT', 1, -40)
    try(f.accent, 'SetColorTexture', g[1], g[2], g[3], .9)
    f.to = label(f, '', 12, -54, w - 136, 13)
    f.fill = button(f, 'Fill mail', w - 116, -48, 104, function()
        local _, msg = Mailer.Fill()
        f.msg = msg
        Mailer.RefreshFrame()
    end)
    f.tabItems = button(f, 'Items', 12, -84, 96, function() Mailer.SetView('items') end)
    f.tabIgnored = button(f, 'Ignored', 112, -84, 120, function() Mailer.SetView('ignored') end)
    f.list = makeList(f, 10, -118, w - 20, h - 118 - 40)
    f.status = label(f, '', 12, -(h - 30), w - 24, 12); try(f.status, 'SetTextColor', T.dim[1], T.dim[2], T.dim[3])
    f.view = 'items'
    f:Hide()
    Mailer.frame = f
    return f
end

function Mailer.SetView(view)
    local f = Mailer.frame
    if not f then return end
    f.view = view == 'ignored' and 'ignored' or 'items'
    Mailer.RefreshFrame()
end

function Mailer.ShowFrame()
    local f = Mailer.MailboxFrame()
    if not f then return end
    f.msg = nil
    f:Show(); db().frameOpen = true
    if Mailer.tab then try(Mailer.tab, 'SetChecked', true) end
    Mailer.RefreshFrame()
end
function Mailer.HideFrame()
    if Mailer.frame then Mailer.frame:Hide() end
    db().frameOpen = false
    if Mailer.tab then try(Mailer.tab, 'SetChecked', false) end
end
function Mailer.ToggleFrame()
    if Mailer.frame and Mailer.frame:IsShown() then Mailer.HideFrame() else Mailer.ShowFrame() end
end

function Mailer.RefreshFrame()
    local f = Mailer.frame
    if not (f and f:IsShown()) then return end
    local banker = Mailer.Banker()
    f.to:SetText(banker and ('To: |cff%s%s|r'):format(GOLD_HEX, banker) or '|cff8f8f94Set your banker: NgcFarm → Modules → Mailer|r')
    setEnabled(f.fill, banker and Mailer.mailboxOpen)
    local list, stacks = Mailer.Scan()
    local ignored = Mailer.IgnoredList()
    f.tabIgnored:SetText('Ignored (' .. #ignored .. ')')
    paintTab(f.tabItems, f.view == 'items'); paintTab(f.tabIgnored, f.view == 'ignored')
    if f.view == 'items' then
        f.list:SetData(list, 'items', 'No mailable items in your bags.')
    else
        f.list:SetData(ignored, 'ignored', 'No ignored items. The red x on the Items tab adds one.')
    end
    f.status:SetText(f.msg or ('%d item%s, %d stack%s to mail'):format(#list, #list == 1 and '' or 's', #stacks, #stacks == 1 and '' or 's'))
end

-- Module page in the NgcFarm main window: Mailer (banker) and Ignored sub-tabs.
function Mailer.Build(page, api)
    local U = api.UI or {}
    local T, g = theme(), gold()
    local title = label(page, 'MAILER', 22, -20, 600, 14); title:SetTextColor(g[1], g[2], g[3])
    page.tabMain = button(page, 'Mailer', 22, -48, 110, function() Mailer.PageView('main') end)
    page.tabIgnored = button(page, 'Ignored', 138, -48, 130, function() Mailer.PageView('ignored') end)

    local main = CreateFrame('Frame', nil, page)
    main:SetPoint('TOPLEFT', 0, -84); main:SetSize(980, 520)
    page.main = main
    local head = label(main, 'BANKER', 22, -8, 300, 12); head:SetTextColor(g[1], g[2], g[3])
    local edit
    if U.edit then edit = U.edit(main, 22, -30, 220) else
        edit = CreateFrame('EditBox', nil, main, 'InputBoxTemplate'); edit:SetSize(220, 23); edit:SetPoint('TOPLEFT', 22, -30)
        try(edit, 'SetAutoFocus', false)
    end
    local function save(self) Mailer.SetBanker(self:GetText()); try(self, 'ClearFocus') end
    edit:SetScript('OnEnterPressed', save)
    edit:SetScript('OnEditFocusLost', function(self) Mailer.SetBanker(self:GetText()) end)
    page.banker = edit
    local hint = label(main, 'The character that receives your mail. Press Enter to save.', 256, -34, 600, 12)
    hint:SetTextColor(T.dim[1], T.dim[2], T.dim[3])
    page.status = label(main, '', 22, -70, 960, 13)
    page.help = label(main, table.concat({
        'At a mailbox, the NgcFarm tab on the right of the mail window opens the Mailer frame:',
        '  • it lists the items in your bags (profession bags too) that can be mailed;',
        '  • Fill mail opens Send Mail, enters your banker and attaches up to 12 stacks; check it and press Send;',
        '  • the red x next to an item ignores it: the Mailer leaves it in your bags (Ignored tab).',
        'Right-click the tab to open this page.'}, '\n'), 22, -104, 960, 12)
    page.help:SetTextColor(T.dim[1], T.dim[2], T.dim[3])

    local ign = CreateFrame('Frame', nil, page)
    ign:SetPoint('TOPLEFT', 0, -84); ign:SetSize(980, 520)
    page.ignoredView = ign
    page.ignoredHint = label(ign, 'Ignored items stay in your bags. The red x brings an item back to the Mailer list.', 22, -8, 900, 12)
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
    Mailer.Refresh()
end

function Mailer.Refresh()
    local page = Mailer.page
    if not page then return end
    local banker = Mailer.Banker()
    if page.banker and not try(page.banker, 'HasFocus') then page.banker:SetText(banker or '') end
    page.status:SetText('Banker: ' .. (banker and ('|cff%s%s|r'):format(GOLD_HEX, banker) or '|cff8f8f94not set yet|r')
        .. '     Mailbox: ' .. (Mailer.mailboxOpen and '|cff8bd5abopen|r' or '|cff8f8f94closed|r'))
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

-- The NgcFarm tab pinned to the right edge of the mailbox (like the side tabs of the
-- spellbook / professions window). Left-click: the Mailer frame; right-click: the module page.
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
    try(b, 'SetCheckedTexture', 'Interface\\Buttons\\CheckButtonHilight', 'ADD')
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
        description = 'Mail your farmed goods to your banker character.',
        Build = Mailer.Build, OnShow = Mailer.Refresh})
end

-- Bag changes come in bursts: refresh once, a moment later.
local pending
local function soon()
    if not (Mailer.frame and Mailer.frame:IsShown()) then return end
    if C_Timer and C_Timer.After then
        if pending then return end
        pending = true
        C_Timer.After(.15, function() pending = nil; Mailer.RefreshFrame() end)
    else
        Mailer.RefreshFrame()
    end
end

local events = CreateFrame('Frame')
for _, e in ipairs({'MAIL_SHOW', 'MAIL_CLOSED', 'BAG_UPDATE', 'BAG_UPDATE_DELAYED', 'ITEM_LOCK_CHANGED',
    'MAIL_SEND_INFO_UPDATE', 'MAIL_SEND_SUCCESS', 'GET_ITEM_INFO_RECEIVED'}) do events:RegisterEvent(e) end
events:SetScript('OnEvent', function(_, event)
    if event == 'MAIL_SHOW' then
        Mailer.mailboxOpen = true
        local tab = Mailer.MailboxTab()
        if tab then tab:Show() end
        if db().frameOpen then Mailer.ShowFrame() end
        Mailer.Refresh()
    elseif event == 'MAIL_CLOSED' then
        Mailer.mailboxOpen = false
        Mailer.Refresh()
    else
        if event == 'MAIL_SEND_SUCCESS' and Mailer.frame then Mailer.frame.msg = nil end
        soon()
    end
end)
Mailer._events = events
