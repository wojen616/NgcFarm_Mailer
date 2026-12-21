local _, ns = ...
-- NgcFarm Mailer: the panels of 1.4.0.
--  * Inbox (a tab of the Mailer window): what Collect All / Collect from Alts would take, the
--    progress, the last result (kept until the next run, also after the window closes) and mail
--    that expires soon; the expiring mail is also marked in the game's inbox list (option).
--  * The favorites button next to "To:" in Send Mail (fills in the recipient, never sends).
--  * Module page tabs: My characters (and favorite recipients), Send rules (rules + preview).
local Mailer = ns.Mailer
local H = Mailer._H
local try, label, button, place, setEnabled = H.try, H.label, H.button, H.place, H.setEnabled
local WHITE = H.WHITE
local function hideTip() if GameTooltip then GameTooltip:Hide() end end
local function T() return H.theme() end
local function dimColor(fs) local t = T(); try(fs, 'SetTextColor', t.dim[1], t.dim[2], t.dim[3]) end
local function goldColor(fs) local g = H.gold(); try(fs, 'SetTextColor', g[1], g[2], g[3]) end
local function tip(owner, title, ...)
    if not GameTooltip then return end
    GameTooltip:SetOwner(owner, 'ANCHOR_RIGHT'); GameTooltip:SetText(title)
    for i = 1, select('#', ...) do
        local l = select(i, ...)
        if l then GameTooltip:AddLine(l, 1, 1, 1, true) end
    end
    GameTooltip:Show()
end
local function toggle(parent, x, y, onClick)
    local U = H.ui()
    local c
    if U.toggle then c = U.toggle(parent, x, y) else
        c = CreateFrame('CheckButton', nil, parent, 'UICheckButtonTemplate'); c:SetPoint('TOPLEFT', x, y - 2); c:SetSize(22, 22)
    end
    c:SetScript('OnClick', function(self) try(self, 'Paint'); onClick(self:GetChecked() and true or false, self) end)
    return c
end
local function edit(parent, x, y, w)
    local U = H.ui()
    local e
    if U.edit then e = U.edit(parent, x, y, w) else
        e = CreateFrame('EditBox', nil, parent, 'InputBoxTemplate'); e:SetSize(w, 23); e:SetPoint('TOPLEFT', x, y)
        try(e, 'SetAutoFocus', false)
    end
    try(e, 'SetAutoFocus', false)
    return e
end
-- A small text button (x, Up, Down): text only, soft highlight.
local function textBtn(parent, w, text, fn)
    local b = CreateFrame('Button', nil, parent)
    b:SetSize(w, 18)
    b.text = label(b, text, 0, -3, w, 12); try(b.text, 'SetJustifyH', 'CENTER')
    try(b, 'SetHighlightTexture', WHITE)
    local hl = try(b, 'GetHighlightTexture'); if hl then try(hl, 'SetVertexColor', 1, 1, 1, .1) end
    b:SetScript('OnClick', fn)
    return b
end

---------------------------------------------------------------------------------------------
-- A plain popup menu (one, reused): entries {text, func, title, disabled, hint}.
---------------------------------------------------------------------------------------------
local POP_ROWS, POP_ROW = 14, 20
function Mailer.Popup(owner, entries, width)
    local m = Mailer.popup
    if not m then
        local t = T()
        m = CreateFrame('Frame', 'NgcFarmMailerPopup', UIParent, 'BackdropTemplate')
        H.skin(m, t.bg, t.controlEdge)
        try(m, 'SetFrameStrata', 'FULLSCREEN_DIALOG'); try(m, 'SetClampedToScreen', true)
        try(m, 'EnableMouse', true); try(m, 'EnableMouseWheel', true)
        m.rows, m.offset = {}, 0
        m:SetScript('OnMouseWheel', function(self, delta) self.offset = self.offset - (delta or 0); Mailer.PaintPopup() end)
        m:Hide()
        Mailer.popup = m
    end
    if m:IsShown() and m.owner == owner then m:Hide(); return m end
    m.owner, m.entries, m.offset, m.width = owner, entries or {}, 0, width or 260
    m:Show()
    Mailer.PaintPopup()
    return m
end
function Mailer.ClosePopup() if Mailer.popup then Mailer.popup:Hide() end end
function Mailer.PaintPopup()
    local m = Mailer.popup
    if not (m and m:IsShown()) then return end
    local list, w = m.entries, m.width
    local n = math.max(1, math.min(#list, POP_ROWS))
    m.offset = math.max(0, math.min(m.offset, #list - n))
    m:SetSize(w, n * POP_ROW + 6)
    place(m, 'TOPLEFT', m.owner, 'BOTTOMLEFT', 0, -2)
    local t, g = T(), H.gold()
    for i = 1, math.max(n, #m.rows) do
        local e = i <= n and list[m.offset + i]
        local r = m.rows[i]
        if e and not r then
            r = CreateFrame('Button', nil, m)
            r.text = label(r, '', 8, -4, 100, 12); try(r.text, 'SetWordWrap', false); try(r.text, 'SetHeight', 14)
            try(r, 'SetHighlightTexture', WHITE)
            local hl = try(r, 'GetHighlightTexture'); if hl then try(hl, 'SetVertexColor', 1, 1, 1, .08) end
            r:SetScript('OnClick', function(self)
                local en = self.entry
                if not en or en.title or en.disabled then return end
                m:Hide()
                if en.func then en.func(en) end
            end)
            r:SetScript('OnEnter', function(self)
                local en = self.entry
                if en and en.hint then tip(self, en.text, en.hint) end
            end)
            r:SetScript('OnLeave', hideTip)
            m.rows[i] = r
        end
        if e then
            r.entry = e
            r:SetSize(w - 6, POP_ROW); place(r, 'TOPLEFT', m, 'TOPLEFT', 3, -3 - (i - 1) * POP_ROW)
            try(r.text, 'SetWidth', w - 22)
            r.text:SetText(e.text or '')
            local c = e.title and g or (e.disabled and t.dim or t.text)
            try(r.text, 'SetTextColor', c[1], c[2], c[3])
            r:Show()
        elseif r then
            r.entry = nil; r:Hide()
        end
    end
    if #list == 0 then
        local r = m.rows[1]
        if r then r.entry = {text = 'Nothing to choose.', disabled = true}; r.text:SetText('Nothing to choose.'); dimColor(r.text); r:Show() end
    end
end

---------------------------------------------------------------------------------------------
-- Inbox tab of the Mailer window.
---------------------------------------------------------------------------------------------
local INBOX_LINE = 14
function Mailer.BuildInboxView(f)
    local v = CreateFrame('Frame', nil, f)
    f.inboxView = v
    v.offset = 0
    v.expiry = toggle(v, 0, 0, function(on) Mailer.SetExpiryOn(on) end)
    v.expiry:SetScript('OnEnter', function(self)
        tip(self, 'Mark expiring mail', 'Mail with less than 3 days left: orange in the inbox list and listed here.')
    end)
    v.expiry:SetScript('OnLeave', hideTip)
    v.expiryLabel = label(v, 'Mark expiring', 0, 0, 100, 11); dimColor(v.expiryLabel)
    try(v.expiryLabel, 'SetWordWrap', false)
    v.lines = {}
    try(v, 'EnableMouseWheel', true)
    v:SetScript('OnMouseWheel', function(self, delta) self.offset = math.max(0, self.offset - (delta or 0) * 2); Mailer.PaintInboxView(f) end)
    v:Hide()
    return v
end
function Mailer.LayoutInboxView(f)
    local v = f.inboxView
    if not v then return end
    local w, h = (f.contentW or 300) - 20, f.contentH or 180
    -- [switch] Mark expiring at the top right, one line, measured by the client; the first text
    -- line ends before the switch.
    local m = tonumber((try(v.expiryLabel, 'GetUnboundedStringWidth'))) or tonumber((try(v.expiryLabel, 'GetStringWidth')))
    local lw = math.ceil((m and m > 0) and m or 72) + 4
    local tw = tonumber((try(v.expiry, 'GetWidth'))) or 38
    place(v.expiryLabel, 'TOPRIGHT', v, 'TOPRIGHT', 0, -3); try(v.expiryLabel, 'SetWidth', lw)
    place(v.expiry, 'RIGHT', v.expiryLabel, 'LEFT', -6, 0)
    local firstW = math.max(40, w - 4 - (lw + 6 + tw) - 8)
    local n = math.max(1, math.floor((h - 4) / INBOX_LINE))
    for i = 1, n do
        local l = v.lines[i]
        if not l then l = label(v, '', 2, 0, w - 4, 11); try(l, 'SetWordWrap', false); try(l, 'SetHeight', INBOX_LINE); v.lines[i] = l end
        place(l, 'TOPLEFT', v, 'TOPLEFT', 2, -2 - (i - 1) * INBOX_LINE)
        try(l, 'SetWidth', i == 1 and firstW or (w - 4))
        l:Show()
    end
    for i = n + 1, #v.lines do v.lines[i]:Hide() end
    v.visible = n
end
-- The lines of the Inbox tab: {text, kind = 'head' | 'text' | 'dim' | 'warn' | 'good'}.
function Mailer.InboxLines()
    local out = {}
    local function add(text, kind) out[#out + 1] = {text = text, kind = kind or 'text'} end
    add('COLLECT', 'head')
    if not Mailer.mailboxOpen then add('Open a mailbox to see your mail.', 'dim')
    else
        local all = Mailer.InboxSummary('all')
        add('Collect All: ' .. Mailer.SummaryLine(all))
        if Mailer.AltCount() > 0 then add('From alts: ' .. Mailer.SummaryLine(Mailer.InboxSummary('alts')))
        else add('From alts: add your characters in NgcFarm → Mailer → My characters.', 'dim') end
        if not all.goldOnly and all.mails > 0 then add('Items = units (stack sizes added up). COD mail is not counted.', 'dim') end
    end
    local pr = Mailer.CollectProgress()
    if pr then add(pr, 'good') end
    local res = not Mailer.Collecting() and Mailer.LastCollect() or nil
    if res then
        local when = (date and res.t and res.t > 0) and date('%H:%M', res.t) or nil
        add('LAST COLLECTION' .. (when and ('  ' .. when) or ''), 'head')
        for i, l in ipairs(Mailer.CollectLines(res)) do
            add(l, (i == 1 and 'text') or (l:find('^Stopped early') and 'warn') or (l:find('^Skipped') and 'dim') or 'text')
        end
    end
    if Mailer.mailboxOpen then
        local exp = Mailer.ExpiringMail()
        add(('EXPIRING SOON: %d message%s under %d days'):format(#exp, #exp == 1 and '' or 's', Mailer.EXPIRY_DAYS), 'head')
        if #exp == 0 then add('No mail expires in the next 3 days.', 'dim') end
        for _, m in ipairs(exp) do
            local what = m.deletes and 'deleted' or 'returned'
            local stuff = {}
            if m.count > 0 then stuff[#stuff + 1] = m.count == 1 and '1 item' or (m.count .. ' items') end
            if m.money > 0 then stuff[#stuff + 1] = Mailer.MoneyText(m.money) end
            if m.cod > 0 then stuff[#stuff + 1] = 'COD' end
            add(('%s  %s — %s%s (%s then)'):format(Mailer.TimeLeft(m.days), m.sender or '?', m.subject ~= '' and m.subject or '(no subject)',
                #stuff > 0 and (', ' .. table.concat(stuff, ', ')) or '', what), Mailer.ExpiryOn() and 'warn' or 'text')
        end
    end
    return out
end
function Mailer.PaintInboxView(f)
    local v = f and f.inboxView
    if not (v and v.visible) then return end
    v.expiry:SetChecked(Mailer.ExpiryOn()); try(v.expiry, 'Paint')
    local lines = Mailer.InboxLines()
    v.offset = math.max(0, math.min(v.offset, #lines - v.visible))
    local t, g = T(), H.gold()
    for i = 1, v.visible do
        local l, e = v.lines[i], lines[v.offset + i]
        if e then
            l:SetText(e.text)
            local c = (e.kind == 'head' and g) or (e.kind == 'dim' and t.dim) or (e.kind == 'warn' and {1, .6, .2})
                or (e.kind == 'good' and {.55, .84, .67}) or t.text
            try(l, 'SetTextColor', c[1], c[2], c[3])
        else
            l:SetText('')
        end
    end
end

---------------------------------------------------------------------------------------------
-- The game's inbox list: mail with less than 3 days left gets an orange bar and its time left
-- (option). Hooked once on the inbox update; nothing changes when the option is off.
---------------------------------------------------------------------------------------------
function Mailer.PaintInboxHighlight()
    local on = Mailer.ExpiryOn()
    for i = 1, INBOXITEMS_TO_DISPLAY or 7 do
        local row, btn = _G['MailItem' .. i], _G['MailItem' .. i .. 'Button']
        if row then
            local bar = row.ngcExpire
            local index = btn and btn.index
            local days
            if on and index and btn:IsShown() and GetInboxHeaderInfo then days = select(7, GetInboxHeaderInfo(index)) end
            days = tonumber(days)
            if days and days < Mailer.EXPIRY_DAYS then
                if not bar then
                    bar = row:CreateTexture(nil, 'OVERLAY'); bar:SetSize(3, 30)
                    try(bar, 'SetColorTexture', 1, .55, .1, .9)
                    place(bar, 'LEFT', row, 'LEFT', -4, 0)
                    row.ngcExpire = bar
                end
                bar:Show()
                local exp = _G['MailItem' .. i .. 'ExpireTime']
                if exp and days >= 1 then exp:SetText('|cffff9933' .. Mailer.TimeLeft(days) .. '|r') end
            elseif bar then
                bar:Hide()
            end
        end
    end
end

-- Hooks on the mail window, once (the inbox list and the favorites button by "To:").
function Mailer.InstallMailHooks()
    if Mailer.mailHooks then return end
    Mailer.mailHooks = true
    if type(hooksecurefunc) == 'function' then
        if type(_G.InboxFrame) == 'table' and type(_G.InboxFrame.Update) == 'function' then
            pcall(hooksecurefunc, _G.InboxFrame, 'Update', function() Mailer.PaintInboxHighlight() end)
        elseif type(_G.InboxFrame_Update) == 'function' then
            pcall(hooksecurefunc, 'InboxFrame_Update', function() Mailer.PaintInboxHighlight() end)
        end
    end
    Mailer.FavoritesButton()
    -- Gold typed into the letter shows as "Gold" next to the Total (presentation only).
    for _, name in ipairs({'SendMailMoneyGold', 'SendMailMoneySilver', 'SendMailMoneyCopper'}) do
        local e = _G[name]
        if type(e) == 'table' and type(e.HookScript) == 'function' then
            pcall(e.HookScript, e, 'OnTextChanged', function()
                if Mailer.frame and Mailer.frame:IsShown() and Mailer.RefreshFrame then Mailer.RefreshFrame() end
            end)
        end
    end
end

-- The favorites button: right of the recipient box in Send Mail. A pick only fills in the name.
function Mailer.FavoriteEntries()
    local out = {}
    local choices = Mailer.RecipientChoices()
    local favs, mine = {}, {}
    for _, c in ipairs(choices) do if c.favorite then favs[#favs + 1] = c else mine[#mine + 1] = c end end
    local function entry(c)
        return {text = c.label .. (c.mine and '' or ''), address = c.address,
            func = function(e) Mailer.FillRecipient(e.address) end, hint = 'Fills in "To:" only. Nothing is sent.'}
    end
    if #favs > 0 then
        out[#out + 1] = {text = 'Favorites', title = true}
        for _, c in ipairs(favs) do out[#out + 1] = entry(c) end
    end
    if #mine > 0 then
        out[#out + 1] = {text = 'My characters', title = true}
        for _, c in ipairs(mine) do out[#out + 1] = entry(c) end
    end
    if #out == 0 then
        out[1] = {text = 'No favorites yet: add them in NgcFarm → Mailer → My characters.', disabled = true}
    end
    return out
end
function Mailer.FavoritesButton()
    if Mailer.favButton then return Mailer.favButton end
    local box = _G.SendMailNameEditBox
    if not box then return nil end
    local b = CreateFrame('Button', 'NgcFarmMailerFavorites', box:GetParent() or box)
    b:SetSize(22, 22)
    place(b, 'LEFT', box, 'RIGHT', 4, 0)
    local icon = b:CreateTexture(nil, 'ARTWORK'); try(icon, 'SetAllPoints'); try(icon, 'SetTexture', H.ICON)
    b.icon = icon
    try(b, 'SetHighlightTexture', 'Interface\\Buttons\\ButtonHilight-Square', 'ADD')
    b:SetScript('OnClick', function(self) Mailer.Popup(self, Mailer.FavoriteEntries(), 220) end)
    b:SetScript('OnEnter', function(self)
        tip(self, 'Favorite recipients', 'Pick a favorite or one of your characters: it fills in "To:". Nothing is sent.',
            'Manage them in NgcFarm → Mailer → My characters.')
    end)
    b:SetScript('OnLeave', hideTip)
    if type(b.HookScript) == 'function' then pcall(b.HookScript, b, 'OnHide', function() Mailer.ClosePopup() end) end
    Mailer.favButton = b
    return b
end

---------------------------------------------------------------------------------------------
-- Module page: My characters + favorite recipients.
---------------------------------------------------------------------------------------------
local CHAR_ROWS = 14
local SOURCE = {auto = 'Detected', history = 'Detected', manual = 'Added by hand'}
local CHARS_NOTE = 'Shared by all characters of this WoW account. A character is added when you log in to it with NgcFarm Mailer enabled; one you have not logged in to since: add it by name. Collect from Alts uses this list (name and realm must match exactly).'
local FAV_NOTE = 'The button next to "To:" in Send Mail lists these first, then your characters. A click fills in the recipient; nothing is sent. The star on My characters adds one of yours.'

local function charRow(parent, x, y, w, kind)
    local r = CreateFrame('Button', nil, parent)
    r:SetSize(w, 20); place(r, 'TOPLEFT', x, y)
    try(r, 'SetHighlightTexture', WHITE)
    local hl = try(r, 'GetHighlightTexture'); if hl then try(hl, 'SetVertexColor', 1, 1, 1, .04) end
    if kind == 'mine' then
        r.star = textBtn(r, 20, '', function()
            local e = r.entry
            if e then Mailer.ToggleFavorite(e.id) end
        end)
        place(r.star, 'LEFT', r, 'LEFT', 0, 0)
        r.star:SetScript('OnEnter', function(self)
            local e = r.entry
            if e then tip(self, e.favorite and 'Remove from favorites' or 'Add to favorites', 'Favorites are listed first by "To:" in Send Mail.') end
        end)
        r.star:SetScript('OnLeave', hideTip)
    end
    r.name = label(r, '', kind == 'mine' and 24 or 4, -4, 220, 12); try(r.name, 'SetWordWrap', false)
    r.info = label(r, '', 250, -4, w - 290, 11); dimColor(r.info); try(r.info, 'SetWordWrap', false)
    r.del = textBtn(r, 20, '|cffff3b3bx|r', function()
        local e = r.entry
        if not e then return end
        if kind == 'mine' then Mailer.RemoveMyCharacter(e.id) else Mailer.RemoveFavorite(e.id) end
    end)
    place(r.del, 'RIGHT', r, 'RIGHT', 0, 0)
    r.del:SetScript('OnEnter', function(self)
        if kind == 'mine' then tip(self, 'Remove from My characters', 'If you log in to it with the addon again, it is added again.')
        else tip(self, 'Remove from favorites') end
    end)
    r.del:SetScript('OnLeave', hideTip)
    r:Hide()
    return r
end

function Mailer.BuildCharactersView(page)
    local v = CreateFrame('Frame', nil, page)
    v:SetPoint('TOPLEFT', 0, -84); v:SetSize(980, 520)
    page.charsView = v
    local head = label(v, 'MY CHARACTERS', 22, -8, 400, 12); goldColor(head)
    local note = label(v, CHARS_NOTE, 22, -26, 460, 11); dimColor(note); try(note, 'SetWordWrap', true); try(note, 'SetHeight', 44)
    v.mine, v.mineOffset = {}, 0
    for i = 1, CHAR_ROWS do v.mine[i] = charRow(v, 18, -76 - (i - 1) * 22, 470, 'mine') end
    v.mineEmpty = label(v, '', 22, -80, 460, 12); dimColor(v.mineEmpty)
    local ay = -76 - CHAR_ROWS * 22 - 8
    v.mineEdit = edit(v, 22, ay, 300)
    v.mineAdd = button(v, 'Add character', 330, ay, 140, function()
        local ok, msg = Mailer.AddMyCharacter(v.mineEdit:GetText())
        if ok then v.mineEdit:SetText(''); page.charsError = nil else page.charsError = msg end
        Mailer.Refresh()
    end)
    v.mineEdit:SetScript('OnEnterPressed', function() v.mineAdd.scripts = v.mineAdd.scripts; local fn = v.mineAdd:GetScript('OnClick'); if fn then fn(v.mineAdd) end; try(v.mineEdit, 'ClearFocus') end)
    v.mineEdit:SetScript('OnEscapePressed', function(self) self:SetText(''); try(self, 'ClearFocus') end)
    v.mineHint = label(v, '', 22, ay - 28, 460, 11); dimColor(v.mineHint)

    local fh = label(v, 'FAVORITE RECIPIENTS', 520, -8, 400, 12); goldColor(fh)
    local fnote = label(v, FAV_NOTE, 520, -26, 440, 11); dimColor(fnote); try(fnote, 'SetWordWrap', true); try(fnote, 'SetHeight', 44)
    v.favs, v.favOffset = {}, 0
    for i = 1, CHAR_ROWS do v.favs[i] = charRow(v, 516, -76 - (i - 1) * 22, 444, 'fav') end
    v.favEmpty = label(v, '', 520, -80, 440, 12); dimColor(v.favEmpty)
    v.favEdit = edit(v, 520, ay, 280)
    v.favAdd = button(v, 'Add favorite', 808, ay, 140, function()
        local ok, msg = Mailer.AddFavorite(v.favEdit:GetText())
        if ok then v.favEdit:SetText(''); page.charsError = nil else page.charsError = msg end
        Mailer.Refresh()
    end)
    v.favEdit:SetScript('OnEnterPressed', function() local fn = v.favAdd:GetScript('OnClick'); if fn then fn(v.favAdd) end; try(v.favEdit, 'ClearFocus') end)
    v.favEdit:SetScript('OnEscapePressed', function(self) self:SetText(''); try(self, 'ClearFocus') end)
    v.status = label(v, '', 22, ay - 48, 940, 12)
    try(v, 'EnableMouseWheel', true)
    v:SetScript('OnMouseWheel', function(_, delta)
        v.mineOffset = math.max(0, v.mineOffset - (delta or 0) * 3); v.favOffset = math.max(0, v.favOffset - (delta or 0) * 3)
        Mailer.Refresh()
    end)
    v:Hide()
end
function Mailer.PaintCharactersView(page)
    local v = page.charsView
    if not v then return end
    local list = Mailer.MyCharacters()
    v.mineOffset = math.max(0, math.min(v.mineOffset, #list - CHAR_ROWS))
    for i, r in ipairs(v.mine) do
        local e = list[v.mineOffset + i]
        r.entry = e
        if e then
            r.name:SetText(e.label .. (e.me and ' |cffffd100(this character)|r' or ''))
            r.star.text:SetText(e.favorite and '|cffffd100*|r' or ('|cff%s*|r'):format(H.DIM_HEX))
            r.info:SetText(SOURCE[e.source] or 'Detected')
            r:Show()
        else r:Hide() end
    end
    v.mineEmpty:SetText(#list == 0 and 'No characters yet. Log in to your characters with the addon, or add them by name below.' or '')
    local realmless = Mailer.Realm() == ''
    v.mineHint:SetText(realmless and 'First name and surname, e.g. "Ada Bank". Enter adds.' or 'Name, or Name-Realm for another realm. Enter adds.')
    local favs = Mailer.Favorites()
    v.favOffset = math.max(0, math.min(v.favOffset, #favs - CHAR_ROWS))
    for i, r in ipairs(v.favs) do
        local e = favs[v.favOffset + i]
        r.entry = e
        if e then
            r.name:SetText(e.label)
            r.info:SetText(e.mine and 'My character' or '')
            r:Show()
        else r:Hide() end
    end
    v.favEmpty:SetText(#favs == 0 and 'No favorites yet.' or '')
    local me = Mailer.Me()
    local line = me and ('Logged in: %s (on the list).'):format(Mailer.CharLabel(me)) or
        '|cffff5555The client has not told this character\'s full name yet: it is added after the next login.|r'
    if page.charsError then line = line .. '     |cffff5555' .. page.charsError .. '|r' end
    v.status:SetText(line)
end

---------------------------------------------------------------------------------------------
-- Module page: Send rules and the preview.
---------------------------------------------------------------------------------------------
local RULE_ROWS, PKG_ROWS = 7, 5
local RULES_NOTE = 'Optional: put items or categories in a package for one character (herbs → alt A, ore → alt B). The most specific rule wins (item, then subcategory, then category), then the higher one in the list; a stack is in one package only. "Keep" = units of each item left in your bags (whole stacks are mailed, so at least that many stay).'
local PREVIEW_NOTE = 'Prepare mail fills the Send Mail form for that character, with Fill Mail\'s checks (mailable items only, no gold / COD / other recipient). You press Send for each mail; with "Fill the next mail" on, the next one is prepared after you send. Postage is an estimate (30c per item).'

local function ruleRow(v, page, i)
    local y = -84 - (i - 1) * 26
    local r = CreateFrame('Frame', nil, v)
    r:SetSize(940, 24); place(r, 'TOPLEFT', 18, y)
    r.on = toggle(r, 0, 0, function(on)
        local rule = r.rule
        if rule then Mailer.ToggleSendRule(rule.id, on) end
    end)
    r.on:SetScript('OnEnter', function(self) tip(self, 'Rule on / off', 'An off rule is kept, but plans nothing.') end)
    r.on:SetScript('OnLeave', hideTip)
    r.cond = label(r, '', 40, -6, 300, 12); try(r.cond, 'SetWordWrap', false)
    r.to = label(r, '', 350, -6, 230, 12); try(r.to, 'SetWordWrap', false)
    r.keepLabel = label(r, 'Keep', 590, -6, 40, 11); dimColor(r.keepLabel)
    r.keep = edit(r, 628, 0, 54); try(r.keep, 'SetNumeric', true); try(r.keep, 'SetMaxLetters', 6)
    r.keep:SetScript('OnEnterPressed', function(self)
        local rule = r.rule
        if rule then
            local ok, msg = Mailer.SetRuleKeep(rule.id, tonumber(self:GetText()) or 0)
            page.rulesError = not ok and msg or nil
        end
        try(self, 'ClearFocus')
    end)
    r.keep:SetScript('OnEscapePressed', function(self) try(self, 'ClearFocus'); Mailer.Refresh() end)
    r.keep:SetScript('OnEnter', function(self) tip(self, 'Keep in bags', 'Units of each item this rule leaves in your bags. Enter saves.') end)
    r.keep:SetScript('OnLeave', hideTip)
    r.up = textBtn(r, 34, 'Up', function() if r.rule then Mailer.MoveSendRule(r.rule.id, -1) end end)
    r.down = textBtn(r, 44, 'Down', function() if r.rule then Mailer.MoveSendRule(r.rule.id, 1) end end)
    place(r.up, 'LEFT', r, 'LEFT', 696, 0); place(r.down, 'LEFT', r, 'LEFT', 732, 0)
    r.del = textBtn(r, 60, '|cffff3b3bDelete|r', function()
        local rule = r.rule
        if not rule then return end
        if page.ruleConfirm ~= rule.id then page.ruleConfirm = rule.id; Mailer.Refresh(); return end
        page.ruleConfirm = nil
        Mailer.RemoveSendRule(rule.id)
    end)
    place(r.del, 'LEFT', r, 'LEFT', 784, 0)
    r:Hide()
    return r
end

function Mailer.BuildRulesView(page)
    local v = CreateFrame('Frame', nil, page)
    v:SetPoint('TOPLEFT', 0, -84); v:SetSize(980, 520)
    page.rulesView = v
    local head = label(v, 'SEND RULES', 22, -8, 400, 12); goldColor(head)
    local note = label(v, RULES_NOTE, 22, -26, 940, 11); dimColor(note); try(note, 'SetWordWrap', true); try(note, 'SetHeight', 30)
    local cols = {{'ON', 18}, {'ITEM OR CATEGORY', 58}, {'TO', 368}, {'KEEP', 608}}
    for _, c in ipairs(cols) do local l = label(v, c[1], c[2], -64, 200, 10); goldColor(l) end
    v.rows, v.offset = {}, 0
    for i = 1, RULE_ROWS do v.rows[i] = ruleRow(v, page, i) end
    v.empty = label(v, 'No rules yet. Add one below.', 58, -90, 600, 12); dimColor(v.empty)
    -- New rule: condition (item or category), recipient, keep.
    local ay = -84 - RULE_ROWS * 26 - 6
    local nl = label(v, 'New rule:', 22, ay - 5, 80, 12); goldColor(nl)
    v.newCond = nil
    v.condBtn = button(v, 'Category…', 96, ay, 120, function(self)
        local entries = {}
        for _, c in ipairs(Mailer.RuleCategories()) do
            entries[#entries + 1] = {text = c.label .. (c.count > 0 and ('  |cff8f8f94(%d in bags)|r'):format(c.count) or ''),
                func = function() v.newCond = {classID = c.classID, subclassID = c.subclassID}; v.condEdit:SetText(''); Mailer.Refresh() end}
        end
        Mailer.Popup(self, entries, 300)
    end)
    v.condEdit = edit(v, 222, ay, 170)
    v.condEdit:SetScript('OnTextChanged', function(self)
        local t = self:GetText()
        if H.trim(t) ~= '' then v.newCond = t end
    end)
    v.condEdit:SetScript('OnReceiveDrag', function(self)
        local kind, id, link
        if GetCursorInfo then kind, id, link = GetCursorInfo() end
        if kind == 'item' then v.newCond = link or id; self:SetText(link or tostring(id)); if ClearCursor then ClearCursor() end end
    end)
    try(v.condEdit, 'SetScript', 'OnMouseUp', function(self) local fn = self:GetScript('OnReceiveDrag'); if fn then fn(self) end end)
    v.condEdit:SetScript('OnEnter', function(self) tip(self, 'Item', 'Drop an item here, shift-click it, or type its ID.') end)
    v.condEdit:SetScript('OnLeave', hideTip)
    local tl = label(v, 'To:', 402, ay - 5, 30, 12)
    v.toEdit = edit(v, 430, ay, 170)
    v.toBtn = button(v, 'v', 604, ay, 26, function(self)
        local entries = {}
        for _, c in ipairs(Mailer.RecipientChoices()) do
            entries[#entries + 1] = {text = c.label .. (c.mine and '' or ' |cff8f8f94(favorite)|r'), func = function() v.toEdit:SetText(c.address) end}
        end
        Mailer.Popup(self, entries, 220)
    end)
    v.toBtn:SetScript('OnEnter', function(self) tip(self, 'Choose a character', 'My characters and favorites.') end)
    v.toBtn:SetScript('OnLeave', hideTip)
    local kl = label(v, 'Keep:', 640, ay - 5, 40, 12)
    v.keepEdit = edit(v, 682, ay, 54); try(v.keepEdit, 'SetNumeric', true); try(v.keepEdit, 'SetMaxLetters', 6)
    v.add = button(v, 'Add rule', 746, ay, 110, function()
        local ok, res = Mailer.AddSendRule(v.newCond, v.toEdit:GetText(), tonumber(v.keepEdit:GetText()) or 0)
        if ok then
            v.newCond = nil; v.condEdit:SetText(''); v.keepEdit:SetText(''); page.rulesError = nil
        else page.rulesError = res end
        Mailer.Refresh()
    end)
    v.newLabel = label(v, '', 96, ay - 28, 860, 11); dimColor(v.newLabel)
    -- Preview.
    local py = ay - 52
    local ph = label(v, 'PREVIEW', 22, py, 200, 12); goldColor(ph)
    v.previewInfo = label(v, '', 110, py, 850, 11); dimColor(v.previewInfo)
    v.pkgs = {}
    for i = 1, PKG_ROWS do
        local y = py - 20 - (i - 1) * 26
        local r = CreateFrame('Button', nil, v)
        r:SetSize(940, 24); place(r, 'TOPLEFT', 18, y)
        try(r, 'SetHighlightTexture', WHITE)
        local hl = try(r, 'GetHighlightTexture'); if hl then try(hl, 'SetVertexColor', 1, 1, 1, .04) end
        r.text = label(r, '', 4, -6, 760, 12); try(r.text, 'SetWordWrap', false)
        r.go = button(r, 'Prepare mail', 780, 0, 140, function()
            local pkg = r.pkg
            if not pkg then return end
            local _, msg = Mailer.FillPackage(pkg.id)
            page.rulesError = msg
            Mailer.RefreshAll()
        end)
        r.go:SetScript('OnEnter', function(self)
            tip(self, 'Prepare mail', 'Fills the Send Mail form for this character. You press Send.',
                not Mailer.mailboxOpen and 'Open a mailbox first.' or nil)
        end)
        r.go:SetScript('OnLeave', hideTip)
        r:SetScript('OnEnter', function(self)
            local pkg = self.pkg
            if not (pkg and GameTooltip) then return end
            GameTooltip:SetOwner(self, 'ANCHOR_RIGHT'); GameTooltip:SetText(pkg.label)
            for n, it in ipairs(pkg.items) do
                if n > 14 then GameTooltip:AddLine(('… %d more'):format(#pkg.items - 14), .58, .58, .6); break end
                GameTooltip:AddLine(('%s x%d (%s)%s'):format(it.name, it.units, it.stacks == 1 and '1 stack' or (it.stacks .. ' stacks'),
                    it.kept > 0 and ('; %d stay'):format(it.kept) or ''), 1, 1, 1)
            end
            if pkg.blocked then GameTooltip:AddLine(pkg.blocked, 1, .35, .35, true) end
            GameTooltip:Show()
        end)
        r:SetScript('OnLeave', hideTip)
        r:Hide()
        v.pkgs[i] = r
    end
    v.noPkg = label(v, '', 22, py - 26, 900, 12); dimColor(v.noPkg)
    v.previewNote = label(v, PREVIEW_NOTE, 22, py - 20 - PKG_ROWS * 26 - 4, 940, 11); dimColor(v.previewNote)
    try(v.previewNote, 'SetWordWrap', true); try(v.previewNote, 'SetHeight', 30)
    v.status = label(v, '', 22, py - 20 - PKG_ROWS * 26 - 38, 940, 12)
    try(v, 'EnableMouseWheel', true)
    v:SetScript('OnMouseWheel', function(_, delta) v.offset = math.max(0, v.offset - (delta or 0)); Mailer.Refresh() end)
    v:Hide()
end

-- "Nix Bank — 47 units in 5 stacks (3 items) · 1 mail · postage 1s 50c"
function Mailer.PackageLine(pkg)
    local line = ('%s — %d unit%s in %d stack%s (%d item%s) · %d mail%s · postage %s'):format(pkg.label,
        pkg.units, pkg.units == 1 and '' or 's', #pkg.stacks, #pkg.stacks == 1 and '' or 's',
        #pkg.items, #pkg.items == 1 and '' or 's', pkg.mails, pkg.mails == 1 and '' or 's', Mailer.MoneyText(pkg.postage))
    if pkg.blocked then line = line .. '  |cffff5555' .. pkg.blocked .. '|r' end
    return line
end
function Mailer.PaintRulesView(page)
    local v = page.rulesView
    if not v then return end
    local rules = Mailer.SendRules()
    v.offset = math.max(0, math.min(v.offset, #rules - RULE_ROWS))
    for i, r in ipairs(v.rows) do
        local rule = rules[v.offset + i]
        r.rule = rule
        if rule then
            r.on:SetChecked(rule.enabled); try(r.on, 'Paint')
            local pr = rule.kind == 'item' and 'Item' or (rule.subclassID and 'Subcategory' or 'Category')
            r.cond:SetText(('%s  |cff%s%s|r'):format(Mailer.RuleCondLabel(rule), H.DIM_HEX, pr))
            r.to:SetText('→ ' .. Mailer.RuleRecipientLabel(rule))
            if not try(r.keep, 'HasFocus') then r.keep:SetText(tostring(rule.keep or 0)) end
            try(r, 'SetAlpha', rule.enabled and 1 or .5)
            setEnabled(r.up, v.offset + i > 1); setEnabled(r.down, v.offset + i < #rules)
            r.del.text:SetText(page.ruleConfirm == rule.id and '|cffff3b3bSure?|r' or '|cffff3b3bDelete|r')
            r:Show()
        else r:Hide() end
    end
    if #rules > 0 then v.empty:Hide() else v.empty:Show() end
    local c = v.newCond
    local what
    if type(c) == 'table' and c.classID then
        what = Mailer.RuleCondLabel({kind = 'class', classID = c.classID, subclassID = c.subclassID})
    elseif c and Mailer.ItemId(c) then what = H.nameOf(Mailer.ItemId(c), type(c) == 'string' and c or nil) end
    v.newLabel:SetText(what and ('New rule for: %s'):format(what) or 'Choose a category, or drop an item / type its ID, then the recipient.')
    local plan = Mailer.SendPlan()
    local info = {}
    if plan.loading > 0 then info[#info + 1] = ('loading item data for %d stack%s…'):format(plan.loading, plan.loading == 1 and '' or 's') end
    if Mailer.mailboxOpen then info[#info + 1] = 'mailbox open' else info[#info + 1] = 'open a mailbox to prepare mail' end
    v.previewInfo:SetText(table.concat(info, ' · '))
    local busy = Mailer._fill ~= nil or Mailer.Collecting()
    for i, r in ipairs(v.pkgs) do
        local pkg = plan.packages[i]
        r.pkg = pkg
        if pkg then
            r.text:SetText(Mailer.PackageLine(pkg))
            setEnabled(r.go, Mailer.mailboxOpen and not pkg.blocked and not busy)
            r:Show()
        else r:Hide() end
    end
    local noText = ''
    if #plan.packages == 0 then
        noText = plan.rules == 0 and 'No rule is on.' or 'Nothing in your bags matches the rules now (or "Keep" leaves it all).'
    elseif #plan.packages > PKG_ROWS then
        noText = ''
    end
    v.noPkg:SetText(noText)
    local line = Mailer.message and Mailer._fill and Mailer.message or ''
    if page.rulesError then line = '|cffff5555' .. page.rulesError .. '|r' end
    v.status:SetText(line)
end
