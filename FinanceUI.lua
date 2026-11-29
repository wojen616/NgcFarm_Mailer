local _, ns = ...
-- NgcFarm Mailer: the Finances panel. One panel per place it shows in (the Mailer frame at the
-- mailbox, widened while Finances is open, and the Mailer page in NgcFarm). Data: Finance.lua.
-- Painted when it is shown, when the data changes and when an option changes; never per frame.
local Mailer, F = ns.Mailer, ns.Finance
local K = Mailer.Kit
local try, skin, label, place, setEnabled = K.try, K.skin, K.label, K.place, K.setEnabled
local WHITE, GOLD_HEX, DIM_HEX = K.WHITE, K.GOLD_HEX, K.DIM_HEX
local FUI = {panels = {}}
ns.FinanceUI = FUI
Mailer.FinanceUI = FUI

local floor = math.floor
local TILE_H, HEAD_H, ROW_H = 54, 52, 20
local COLORS = {ah = {.85, .63, .42}, tr = {.45, .6, .78}, ot = {.52, .74, .6}, un = {.55, .55, .58}}
local SERIES = {{'ah', 'AH sales'}, {'tr', 'Transfers'}, {'ot', 'Other inflows'}, {'un', 'Unknown source'}}
local NARROW = 820

local function money(c) return K.money(floor((c or 0) + .5)) end
local function short(c) return K.shortMoney(c) end
-- Axis labels: "1.2k g", "350 g", "45 s", "0".
local function axisMoney(c)
    c = c or 0
    if c <= 0 then return '0' end
    local g = c / 10000
    if g >= 1000 then return ('%.1fk g'):format(g / 1000):gsub('%.0k', 'k') end
    if g >= 1 then return ('%d g'):format(floor(g + .5)) end
    if c >= 100 then return ('%d s'):format(floor(c / 100 + .5)) end
    return ('%d c'):format(c)
end
FUI.AxisMoney = axisMoney
local function niceMax(v)
    if v <= 0 then return 10000 end
    local p = 10 ^ floor(math.log10 and math.log10(v) or (math.log(v) / math.log(10)))
    for _, m in ipairs({1, 1.25, 1.5, 2, 2.5, 3, 4, 5, 6, 8, 10}) do if m * p >= v then return m * p end end
    return 10 * p
end
FUI.NiceMax = niceMax
local function pct(x) return ('%d%%'):format(floor(x * 100 + .5)) end
local function plural(n, word) return ('%d %s%s'):format(n, word, n == 1 and '' or 's') end
local function dim(fs) local T = K.theme(); try(fs, 'SetTextColor', T.dim[1], T.dim[2], T.dim[3]) end
local function goldText(fs) local g = K.gold(); try(fs, 'SetTextColor', g[1], g[2], g[3]) end
local function tip(owner, title, lines)
    if not GameTooltip then return end
    GameTooltip:SetOwner(owner, 'ANCHOR_RIGHT')
    GameTooltip:SetText(title)
    for _, l in ipairs(lines or {}) do
        if type(l) == 'table' then
            if l.double and GameTooltip.AddDoubleLine then GameTooltip:AddDoubleLine(l[1], l[2], 1, 1, 1, 1, 1, 1)
            else GameTooltip:AddLine(l[1], l.r or 1, l.g or 1, l.b or 1, true) end
        else GameTooltip:AddLine(l, 1, 1, 1, true) end
    end
    GameTooltip:Show()
end
local function hideTip() if GameTooltip then GameTooltip:Hide() end end
local function hover(frame, fn)
    frame:SetScript('OnEnter', fn)
    frame:SetScript('OnLeave', hideTip)
end
local function tex(parent, layer)
    local t = parent:CreateTexture(nil, layer or 'ARTWORK')
    try(t, 'SetTexture', WHITE)
    return t
end
local function color(t, c, a) try(t, 'SetColorTexture', c[1], c[2], c[3], a or 1) end

-- Small flat button (period, options): a chip with a label; active = gold edge and text.
local function chip(parent, text, w, fn)
    local b = CreateFrame('Button', nil, parent, 'BackdropTemplate')
    b:SetSize(w, 20)
    b.text = label(b, text, 0, -4, w, 11); try(b.text, 'SetJustifyH', 'CENTER')
    b:SetScript('OnClick', fn)
    function b:SetActive(on)
        local T, g = K.theme(), K.gold()
        skin(self, on and T.card or T.control, on and {g[1], g[2], g[3], 1} or T.controlEdge)
        if on then goldText(self.text) else try(self.text, 'SetTextColor', T.text[1], T.text[2], T.text[3]) end
        self.active = on
    end
    function b:SetLabel(t) self.text:SetText(t) end
    b:SetActive(false)
    return b
end
local function card(parent, title)
    local T = K.theme()
    local c = CreateFrame('Frame', nil, parent, 'BackdropTemplate')
    skin(c, T.card, T.line)
    c.title = label(c, title or '', 10, -8, 300, 11); goldText(c.title)
    return c
end

---------------------------------------------------------------------------------------------
-- Settings of the panel (account-wide, in the finance table): period, scope, chart options.
---------------------------------------------------------------------------------------------
local function settings()
    local s = F.DB().ui
    if s.period ~= 'today' and s.period ~= '7d' and s.period ~= '30d' and s.period ~= 'custom' then s.period = '7d' end
    if s.chart ~= 'all' then s.chart = 'ah' end
    if s.sort ~= 'units' then s.sort = 'total' end
    if s.rank ~= 'returns' then s.rank = 'sales' end
    if s.scope ~= 'realm' then s.scope = 'char' end
    return s
end
FUI.Settings = settings
local function opts()
    local s = settings()
    local scope = s.scope
    if scope == 'realm' and F.RealmCharCount() < 2 then scope = 'char' end
    return {period = s.period, from = s.from, to = s.to, scope = scope, sort = s.sort}
end
FUI.Opts = opts
local function changed() FUI.RefreshAll(true) end

---------------------------------------------------------------------------------------------
-- The chart: bars per hour / day / week (stacked by source with "All money"), running total as
-- a line, the previous period as ticks. Before data collection: a faint column, never a zero bar.
---------------------------------------------------------------------------------------------
local AXIS_W, XLAB_H = 52, 16
local function newChart(parent)
    local C = CreateFrame('Frame', nil, parent)
    C.area = CreateFrame('Frame', nil, C)
    C.pool, C.hits, C.lines, C.dots, C.ylab, C.xlab, C.grid = {}, {}, {}, {}, {}, {}, {}
    for i = 1, 3 do
        C.ylab[i] = label(C, '', 0, 0, AXIS_W - 6, 10); try(C.ylab[i], 'SetJustifyH', 'RIGHT'); dim(C.ylab[i])
        C.grid[i] = tex(C.area, 'BACKGROUND'); try(C.grid[i], 'SetColorTexture', 1, 1, 1, .05)
    end
    C.unit = label(C, '', 0, 0, AXIS_W - 6, 9); try(C.unit, 'SetJustifyH', 'RIGHT'); dim(C.unit)
    C.used = 0
    function C:Tex()
        self.used = self.used + 1
        local t = self.pool[self.used]
        if not t then t = tex(self.area, 'ARTWORK'); self.pool[self.used] = t end
        t:Show()
        return t
    end
    return C
end

local function bucketTitle(r, b)
    if r.unit == 'hour' then return ('%02d:00–%02d:00, %s'):format(b.hour, b.hour + 1, F.DayLabel(b.day, true)) end
    if r.unit == 'week' then return ('%s – %s'):format(F.DayLabel(b.day, true, true), F.DayLabel(b.last, true, true)) end
    return F.DayLabel(b.day, true, true)
end

local function paintChart(C, r, s, w, h)
    C:SetSize(w, h)
    local W, H = w - AXIS_W - 4, h - XLAB_H
    place(C.area, 'TOPLEFT', C, 'TOPLEFT', AXIS_W, 0); C.area:SetSize(W, H)
    for _, t in ipairs(C.pool) do t:Hide() end
    for _, pool in pairs(C.lines) do for _, l in pairs(pool) do if l then try(l, 'Hide') end end end
    for _, l in ipairs(C.xlab) do l:SetText('') end
    C.used = 0
    local buckets, n = r.buckets, #r.buckets
    local all = s.chart == 'all'
    local prev = s.compare and F.PreviousBuckets(r, all and 'all' or 'ah') or {}
    local function total(b) return all and (b.ah + b.tr + b.ot + b.un) or b.ah end
    local cum, run, maxV = {}, 0, 0
    for i, b in ipairs(buckets) do
        run = run + (b.nodata and 0 or total(b))
        cum[i] = run
        maxV = math.max(maxV, s.cumulative and run or total(b), prev[i] or 0)
    end
    if s.cumulative and s.compare then
        local p = 0
        for i = 1, n do p = p + (prev[i] or 0); maxV = math.max(maxV, p) end
    end
    local top = niceMax(maxV)
    C.top = top
    for i = 1, 3 do
        local v = top * (i - 1) / 2
        local y = H * (i - 1) / 2
        C.ylab[i]:SetText(axisMoney(v)); place(C.ylab[i], 'BOTTOMLEFT', C, 'TOPLEFT', 0, -(H - y) - 5)
        C.grid[i]:SetSize(W, 1); place(C.grid[i], 'BOTTOMLEFT', C.area, 'BOTTOMLEFT', 0, y)
    end
    local slot = W / math.max(1, n)
    local barW = math.max(2, floor(slot * .72))
    local function x(i) return (i - 1) * slot + (slot - barW) / 2 end
    local function yOf(v) return math.max(0, math.min(H, H * v / top)) end
    -- bars (or a faint column where there is no data)
    for i, b in ipairs(buckets) do
        if b.nodata or b.future then
            local t = C:Tex()
            try(t, 'SetColorTexture', 1, 1, 1, b.nodata and .035 or .015)
            t:SetSize(barW, H); place(t, 'BOTTOMLEFT', C.area, 'BOTTOMLEFT', x(i), 0)
        elseif not s.cumulative then
            local y0 = 0
            for _, sr in ipairs(SERIES) do
                local v = b[sr[1]] or 0
                if v > 0 and (all or sr[1] == 'ah') then
                    local hgt = math.max(1, yOf(y0 + v) - yOf(y0))
                    local t = C:Tex()
                    color(t, COLORS[sr[1]], b.partial and .55 or .95)
                    t:SetSize(barW, hgt); place(t, 'BOTTOMLEFT', C.area, 'BOTTOMLEFT', x(i), yOf(y0))
                    y0 = y0 + v
                end
            end
        end
        if s.compare and not s.cumulative and prev[i] then
            local t = C:Tex()
            try(t, 'SetColorTexture', 1, 1, 1, .7)
            t:SetSize(barW + 4, 2); place(t, 'BOTTOMLEFT', C.area, 'BOTTOMLEFT', x(i) - 2, yOf(prev[i]) - 1)
        end
    end
    -- running total: a line (dots when the client cannot draw lines)
    local function line(points, c, a, key)
        C.lines[key] = C.lines[key] or {}
        local pool = C.lines[key]
        for j = 2, #points do
            local l = pool[j]
            if not l then
                l = try(C.area, 'CreateLine')
                if l then try(l, 'SetThickness', 2) end
                pool[j] = l or false
            end
            if l then
                try(l, 'SetColorTexture', c[1], c[2], c[3], a)
                try(l, 'SetStartPoint', 'BOTTOMLEFT', C.area, points[j - 1][1], points[j - 1][2])
                try(l, 'SetEndPoint', 'BOTTOMLEFT', C.area, points[j][1], points[j][2])
                try(l, 'Show')
            end
        end
        for _, p in ipairs(points) do
            local t = C:Tex(); color(t, c, a); t:SetSize(4, 4); place(t, 'CENTER', C.area, 'BOTTOMLEFT', p[1], p[2])
        end
    end
    if s.cumulative then
        local pts = {}
        for i, b in ipairs(buckets) do
            if not b.nodata and not b.future then pts[#pts + 1] = {x(i) + barW / 2, yOf(cum[i])} end
        end
        line(pts, all and K.theme().text or COLORS.ah, 1, 'cur')
        if s.compare then
            local pp, p = {}, 0
            for i = 1, n do if prev[i] then p = p + prev[i]; pp[#pp + 1] = {x(i) + barW / 2, yOf(p)} end end
            line(pp, {1, 1, 1}, .45, 'prev')
        end
    end
    -- x labels: at most 8
    local step = math.max(1, math.ceil(n / 8))
    local k = 0
    for i = 1, n, step do
        k = k + 1
        local l = C.xlab[k]
        if not l then l = label(C, '', 0, 0, 70, 10); dim(l); try(l, 'SetJustifyH', 'CENTER'); C.xlab[k] = l end
        local b = buckets[i]
        l:SetText(r.unit == 'hour' and ('%02d'):format(b.hour) or F.DayLabel(b.day))
        try(l, 'SetWidth', math.max(40, slot * step))
        place(l, 'TOP', C.area, 'BOTTOMLEFT', x(i) + barW / 2, -3)
    end
    C.unit:SetText(r.unit == 'hour' and 'hour' or '')
    place(C.unit, 'TOPLEFT', C, 'TOPLEFT', 0, -H - 3)
    -- hover columns
    for i = 1, math.max(n, #C.hits) do
        local hb = C.hits[i]
        if i <= n then
            if not hb then
                hb = CreateFrame('Button', nil, C.area)
                try(hb, 'SetHighlightTexture', WHITE)
                local hl = try(hb, 'GetHighlightTexture'); if hl then try(hl, 'SetVertexColor', 1, 1, 1, .05) end
                C.hits[i] = hb
            end
            hb:SetSize(math.max(2, slot), H); place(hb, 'BOTTOMLEFT', C.area, 'BOTTOMLEFT', (i - 1) * slot, 0)
            hb.index = i
            hover(hb, function(self) FUI.BucketTooltip(self, C.report, C.settings, self.index, C.prev, C.cum) end)
            hb:Show()
        elseif hb then hb:Hide() end
    end
    C.report, C.settings, C.prev, C.cum = r, s, prev, cum
end

function FUI.BucketTooltip(owner, r, s, i, prev, cum)
    local b = r.buckets[i]
    if not b then return end
    local lines = {}
    if b.nodata then
        lines[#lines + 1] = ('Before data collection started (%s). Not a day without sales.'):format(r.since and F.TimeLabel(r.since, r.offset, true) or '?')
    elseif b.future then
        lines[#lines + 1] = 'Later today.'
    else
        lines[#lines + 1] = {('AH sales: %s (%s)'):format(money(b.ah), plural(b.ahN, 'sale'))}
        if b.tr > 0 or s.chart == 'all' then lines[#lines + 1] = 'Transfers: ' .. money(b.tr) end
        if b.ot > 0 or s.chart == 'all' then lines[#lines + 1] = 'Other inflows: ' .. money(b.ot) end
        if b.un > 0 or s.chart == 'all' then lines[#lines + 1] = 'Unknown source: ' .. money(b.un) end
        lines[#lines + 1] = 'All money taken: ' .. money(b.ah + b.tr + b.ot + b.un)
        if (b.ex or 0) + (b.ca or 0) > 0 then lines[#lines + 1] = ('Auctions back: %d expired, %d cancelled'):format(b.ex, b.ca) end
        if s.cumulative and cum then lines[#lines + 1] = 'Running total: ' .. money(cum[i]) end
        if b.partial then lines[#lines + 1] = {r.unit == 'hour' and 'This hour is not over yet.' or 'Includes today, which is not over yet.', r = 1, g = .82, b = .4} end
        if b.partialStart then lines[#lines + 1] = {('Collection started on %s.'):format(F.TimeLabel(r.since, r.offset, true)), r = 1, g = .82, b = .4} end
    end
    if s.compare and prev then
        lines[#lines + 1] = prev[i] and ('Previous period: %s'):format(money(prev[i])) or 'Previous period: no data'
    end
    lines[#lines + 1] = {('Dates by when the mail was taken (%s time).'):format(r.timeKind), r = .6, g = .6, b = .62}
    tip(owner, bucketTitle(r, b), lines)
end

---------------------------------------------------------------------------------------------
-- Ranking (top sales / auctions back) rows
---------------------------------------------------------------------------------------------
local function rankRow(parent)
    local T = K.theme()
    local row = CreateFrame('Button', nil, parent)
    row:SetHeight(ROW_H)
    try(row, 'SetHighlightTexture', WHITE)
    local hl = try(row, 'GetHighlightTexture'); if hl then try(hl, 'SetVertexColor', 1, 1, 1, .05) end
    row.icon = row:CreateTexture(nil, 'ARTWORK'); row.icon:SetSize(16, 16); place(row.icon, 'LEFT', row, 'LEFT', 4, 0)
    try(row.icon, 'SetTexCoord', .07, .93, .07, .93)
    row.name = label(row, '', 26, -4, 150, 11); try(row.name, 'SetWordWrap', false); try(row.name, 'SetHeight', 13)
    row.c1 = label(row, '', 0, -4, 50, 11); try(row.c1, 'SetJustifyH', 'RIGHT')
    row.c2 = label(row, '', 0, -4, 80, 11); try(row.c2, 'SetJustifyH', 'RIGHT')
    row.c3 = label(row, '', 0, -4, 74, 11); try(row.c3, 'SetJustifyH', 'RIGHT')
    row.barBg = tex(row, 'BACKGROUND'); try(row.barBg, 'SetColorTexture', 1, 1, 1, .06)
    row.bar = tex(row, 'ARTWORK'); color(row.bar, COLORS.ah, .85)
    row.c4 = label(row, '', 0, -4, 40, 11); try(row.c4, 'SetJustifyH', 'RIGHT'); dim(row.c4)
    try(row.c1, 'SetTextColor', T.text[1], T.text[2], T.text[3])
    return row
end
local function layoutRank(row, w)
    row:SetWidth(w)
    local x = w - 8
    place(row.c4, 'TOPLEFT', row, 'TOPLEFT', x - 36, -4); try(row.c4, 'SetWidth', 36); x = x - 40
    row.barBg:SetSize(56, 6); place(row.barBg, 'LEFT', row, 'LEFT', x - 56, 0); row.barX = x - 56; x = x - 64
    place(row.c3, 'TOPLEFT', row, 'TOPLEFT', x - 74, -4); x = x - 78
    place(row.c2, 'TOPLEFT', row, 'TOPLEFT', x - 80, -4); x = x - 84
    place(row.c1, 'TOPLEFT', row, 'TOPLEFT', x - 50, -4); x = x - 54
    try(row.name, 'SetWidth', math.max(60, x - 28))
end

---------------------------------------------------------------------------------------------
-- The panel
---------------------------------------------------------------------------------------------
local PERIODS = {{'today', 'Today', 56}, {'7d', '7 days', 58}, {'30d', '30 days', 62}, {'custom', 'Range', 56}}
local FILTERS = {{nil, 'All', 36}, {'ah', 'AH', 34}, {'other', 'Other', 48}, {'transfer', 'Transfers', 70},
    {'unknown', 'Unknown', 64}, {'expired', 'Expired', 58}, {'cancelled', 'Cancelled', 70}}

function FUI.Create(parent, host)
    local T = K.theme()
    local P = CreateFrame('Frame', nil, parent)
    P.host = host
    P.mode = 'dashboard'
    P.filter = {}
    P.rankOffset, P.histOffset = 0, 0

    -- header: periods, range, scope, data note
    P.head = CreateFrame('Frame', nil, P)
    P.periods = {}
    local x = 0
    for _, p in ipairs(PERIODS) do
        local b = chip(P.head, p[2], p[3], function()
            local s = settings()
            s.period = p[1]
            if p[1] == 'custom' and not (s.from and s.to) then
                local today = F.Today(); s.from, s.to = today - 13, today
            end
            P.histOffset = 0
            changed()
        end)
        place(b, 'TOPLEFT', P.head, 'TOPLEFT', x, 0)
        b.period = p[1]
        hover(b, function(self) FUI.PeriodTooltip(self, self.period) end)
        P.periods[#P.periods + 1] = b
        x = x + p[3] + 4
    end
    local U = K.ui()
    local function dateBox(px)
        local e
        if U.edit then e = U.edit(P.head, px, 0, 84) else
            e = CreateFrame('EditBox', nil, P.head, 'InputBoxTemplate'); e:SetSize(84, 20); place(e, 'TOPLEFT', P.head, 'TOPLEFT', px, 0)
            try(e, 'SetAutoFocus', false)
        end
        try(e, 'SetHeight', 20); try(e, 'SetMaxLetters', 10)
        return e
    end
    P.rangeX = x + 6
    P.fromBox = dateBox(x + 6)
    P.toLabel = label(P.head, '–', x + 94, -4, 10, 12); dim(P.toLabel)
    P.toBox = dateBox(x + 106)
    local function applyRange()
        local s, today = settings(), F.Today()
        local a, b = F.ParseDay(P.fromBox:GetText(), today), F.ParseDay(P.toBox:GetText(), today)
        if a and b then
            if a > b then a, b = b, a end
            s.from, s.to = math.max(a, today - F.DAY_KEEP), math.min(b, today)
            P.rangeError = nil
        else
            P.rangeError = 'Dates as dd.mm.yyyy'
        end
        try(P.fromBox, 'ClearFocus'); try(P.toBox, 'ClearFocus')
        changed()
    end
    P.fromBox:SetScript('OnEnterPressed', applyRange); P.toBox:SetScript('OnEnterPressed', applyRange)
    P.apply = chip(P.head, 'Apply', 52, applyRange); place(P.apply, 'TOPLEFT', P.head, 'TOPLEFT', x + 196, 0)
    P.scope = chip(P.head, 'This character', 150, function()
        local s = settings()
        s.scope = s.scope == 'realm' and 'char' or 'realm'
        changed()
    end)
    hover(P.scope, function(self)
        local chars = F.ScopeChars('realm')
        local names = {}
        for _, c in ipairs(chars) do names[#names + 1] = (c.key:gsub('%-.*$', '')) end
        tip(self, 'Characters in the report', {
            'This character (default) or every character with Finances data on this realm and faction (one Auction House).',
            'On this realm: ' .. table.concat(names, ', '),
            {'Characters count from their own start of collection; others are not included.', r = .6, g = .6, b = .62}})
    end)
    P.note = label(P.head, '', 0, -28, 600, 11); dim(P.note)
    P.info = CreateFrame('Button', nil, P.head)
    P.info:SetSize(600, 14); place(P.info, 'TOPLEFT', P.head, 'TOPLEFT', 0, -26)
    hover(P.info, function(self) FUI.CompletenessTooltip(self, P.report) end)
    P.narrowSwitch = chip(P.head, 'Details', 70, function()
        P.narrowRight = not P.narrowRight; FUI.Paint(P)
    end)

    -- tiles
    P.tiles = {}
    local TILES = {
        {'received', 'Gold taken from mail'}, {'ah', 'AH sales'}, {'units', 'Units sold'},
        {'avg', 'AH per full day'}, {'cmp', 'Vs previous period'}}
    for i, t in ipairs(TILES) do
        local c = CreateFrame('Button', nil, P, 'BackdropTemplate')
        skin(c, T.card, T.line)
        c.key = t[1]
        c.title = label(c, t[2], 10, -7, 160, 10); dim(c.title)
        c.value = label(c, '', 10, -21, 170, 15)
        c.sub = label(c, '', 10, -39, 170, 10); dim(c.sub)
        try(c.title, 'SetWordWrap', false); try(c.value, 'SetWordWrap', false); try(c.sub, 'SetWordWrap', false)
        hover(c, function(self) FUI.TileTooltip(self, P.report, self.key) end)
        P.tiles[i] = c
    end

    -- left: chart card and ranking card
    P.chartCard = card(P, 'AH SALES')
    P.chartOpts = {}
    local function opt(text, w, key, value)
        local b = chip(P.chartCard, text, w, function()
            local s = settings()
            if value == nil then s[key] = not s[key] else s[key] = value end
            changed()
        end)
        b.key, b.value = key, value
        P.chartOpts[#P.chartOpts + 1] = b
        return b
    end
    opt('AH', 34, 'chart', 'ah'); opt('All money', 70, 'chart', 'all')
    opt('Bars', 42, 'cumulative', false); opt('Running total', 92, 'cumulative', true)
    opt('Compare', 64, 'compare', nil)
    hover(P.chartOpts[5], function(self) tip(self, 'Compare', {'Ticks (or a faint line) show the previous period of the same length, right before this one.',
        'Where that time lies before data collection, nothing is shown.'}) end)
    P.chart = newChart(P.chartCard)
    P.chartEmpty = label(P.chartCard, '', 10, -60, 400, 12); dim(P.chartEmpty)

    P.rankCard = card(P, '')
    P.rankTabs = {
        chip(P.rankCard, 'Top sales', 80, function() settings().rank = 'sales'; P.rankOffset = 0; changed() end),
        chip(P.rankCard, 'Auctions back', 100, function() settings().rank = 'returns'; P.rankOffset = 0; changed() end)}
    P.sortBtns = {
        chip(P.rankCard, 'By amount', 76, function() settings().sort = 'total'; changed() end),
        chip(P.rankCard, 'By units', 66, function() settings().sort = 'units'; changed() end)}
    P.rankHead = {}
    for i = 1, 5 do P.rankHead[i] = label(P.rankCard, '', 0, 0, 80, 10); goldText(P.rankHead[i]); try(P.rankHead[i], 'SetJustifyH', i == 1 and 'LEFT' or 'RIGHT') end
    P.rankRows = {}
    P.rankFoot = label(P.rankCard, '', 10, 0, 500, 11); dim(P.rankFoot)
    P.rankEmpty = label(P.rankCard, '', 10, -64, 500, 11); dim(P.rankEmpty)
    try(P.rankCard, 'EnableMouseWheel', true)
    P.rankCard:SetScript('OnMouseWheel', function(_, delta) P.rankOffset = math.max(0, P.rankOffset - (delta or 0) * 3); FUI.Paint(P) end)

    -- right: summary, forecast, goal, recent
    P.sumCard = card(P, 'SUMMARY')
    P.sumRows = {}
    for i = 1, 5 do
        local hit = CreateFrame('Button', nil, P.sumCard)
        hit.k = label(hit, '', 0, 0, 150, 11); dim(hit.k)
        hit.v = label(hit, '', 0, 0, 150, 11); try(hit.v, 'SetJustifyH', 'RIGHT')
        hit.index = i
        hover(hit, function(self) FUI.SummaryTooltip(self, P.report, self.index) end)
        P.sumRows[i] = hit
    end
    P.fcCard = card(P, 'ESTIMATED AH SALES')
    P.fcLines = {}
    for i = 1, 6 do P.fcLines[i] = label(P.fcCard, '', 10, 0, 300, 11) end
    P.fcHit = CreateFrame('Button', nil, P.fcCard)
    hover(P.fcHit, function(self) FUI.ForecastTooltip(self, P.forecast) end)

    P.goalCard = card(P, 'GOAL: AH SALES')
    P.goalWeek = chip(P.goalCard, 'Week', 50, function() P.goalPeriod = 'week'; FUI.Paint(P) end)
    P.goalMonth = chip(P.goalCard, 'Month', 54, function() P.goalPeriod = 'month'; FUI.Paint(P) end)
    if U.edit then P.goalBox = U.edit(P.goalCard, 0, 0, 80) else
        P.goalBox = CreateFrame('EditBox', nil, P.goalCard, 'InputBoxTemplate'); P.goalBox:SetSize(80, 20); try(P.goalBox, 'SetAutoFocus', false)
    end
    try(P.goalBox, 'SetHeight', 20); try(P.goalBox, 'SetMaxLetters', 9)
    local function setGoal()
        local gold = tonumber((P.goalBox:GetText() or ''):match('^%s*(%d+)%s*g?%s*$'))
        try(P.goalBox, 'ClearFocus')
        if gold and gold > 0 then F.SetGoal(P.goalPeriod or 'week', gold * 10000); P.goalError = nil
        else P.goalError = 'Whole gold, e.g. 500' end
        FUI.Paint(P)
    end
    P.goalBox:SetScript('OnEnterPressed', setGoal)
    P.goalSet = chip(P.goalCard, 'Set', 40, setGoal)
    P.goalClear = chip(P.goalCard, 'Clear', 46, function() F.SetGoal(nil, nil); P.goalBox:SetText(''); FUI.Paint(P) end)
    P.goalBarBg = tex(P.goalCard, 'BACKGROUND'); try(P.goalBarBg, 'SetColorTexture', 1, 1, 1, .07)
    P.goalBar = tex(P.goalCard, 'ARTWORK'); color(P.goalBar, COLORS.ah, .9)
    P.goalLines = {}
    for i = 1, 3 do P.goalLines[i] = label(P.goalCard, '', 10, 0, 300, 11) end
    P.goalHit = CreateFrame('Button', nil, P.goalCard)
    hover(P.goalHit, function(self) FUI.GoalTooltip(self, P.goal) end)

    P.recentCard = card(P, 'RECENT')
    P.fullHistory = chip(P.recentCard, 'Full history', 84, function() P.mode = 'history'; P.histOffset = 0; FUI.Paint(P) end)
    P.recentRows = {}

    -- full history: filters, table, details
    P.hist = CreateFrame('Frame', nil, P)
    P.histFilters = {}
    for _, f in ipairs(FILTERS) do
        local b = chip(P.hist, f[2], f[3], function() P.filter.group = f[1]; P.histOffset = 0; P.selected = nil; FUI.Paint(P) end)
        b.group = f[1]
        P.histFilters[#P.histFilters + 1] = b
    end
    P.itemChip = chip(P.hist, '', 160, function() P.filter.item = nil; P.filter.itemName = nil; P.histOffset = 0; FUI.Paint(P) end)
    hover(P.itemChip, function(self) tip(self, 'Item filter', {'Click to show every item again.'}) end)
    P.back = chip(P.hist, 'Back', 56, function() P.mode = 'dashboard'; P.selected = nil; FUI.Paint(P) end)
    P.histCard = card(P.hist, '')
    P.histHead = {}
    for i = 1, 7 do P.histHead[i] = label(P.histCard, '', 0, 0, 80, 10); goldText(P.histHead[i]) end
    P.histRows = {}
    P.histFoot = label(P.histCard, '', 10, 0, 500, 11); dim(P.histFoot)
    try(P.histCard, 'EnableMouseWheel', true)
    P.histCard:SetScript('OnMouseWheel', function(_, delta) P.histOffset = math.max(0, P.histOffset - (delta or 0) * 5); FUI.Paint(P) end)
    P.detail = card(P.hist, 'DETAILS')
    P.detailText = label(P.detail, '', 10, -28, 300, 11)
    P.markTransfer = chip(P.detail, 'Mark as transfer', 120, function() FUI.Mark(P, 'transfer') end)
    P.markOther = chip(P.detail, 'Mark as other income', 150, function() FUI.Mark(P, 'other') end)
    P.markUndo = chip(P.detail, 'Undo marking', 100, function() FUI.Mark(P, nil) end)

    P.empty = label(P, '', 0, 0, 600, 13); dim(P.empty); try(P.empty, 'SetJustifyH', 'CENTER')
    if type(P.HookScript) == 'function' then pcall(P.HookScript, P, 'OnShow', function() FUI.Paint(P) end) end
    FUI.panels[#FUI.panels + 1] = P
    return P
end

-- Leaving Finances: no edit box keeps the focus, no Finances tooltip stays, back to the dashboard.
function FUI.Leave(P)
    for _, e in ipairs({P.fromBox, P.toBox, P.goalBox}) do if e then try(e, 'ClearFocus') end end
    if GameTooltip then try(GameTooltip, 'Hide') end
    P.mode, P.selected = 'dashboard', nil
    P.paintedKey = nil
end

-- Item icon: by id (the id's icon is known even before the item is cached), else by an exact name the
-- game has tied to an id, else a question mark.
local QUESTION = 'Interface\\Icons\\INV_Misc_QuestionMark'
local function iconOf(id, name)
    id = id or F.ResolveItem(name)
    if not id then return QUESTION end
    local icon = K.itemIcon(id)
    if not icon and GetItemInfoInstant then icon = select(5, GetItemInfoInstant(id)) end
    return icon or QUESTION
end
FUI.IconOf = iconOf

function FUI.Mark(P, cls)
    local sel = P.selected
    if not sel then return end
    F.Mark(sel.key, sel.tx.id, cls)
end

local function visible(P)
    if not (P and P:IsShown()) then return false end
    if type(P.IsVisible) == 'function' then return P:IsVisible() ~= false end
    return true
end
function FUI.RefreshAll(force)
    for _, P in ipairs(FUI.panels) do
        if force then P.reportKey = nil end
        if visible(P) then FUI.Paint(P) end
    end
end
F.OnChange = function() FUI.RefreshAll(true) end

function FUI.SetSize(P, w, h)
    if P.w ~= w or P.h ~= h then P.paintedKey = nil end
    P.w, P.h = w, h
    P:SetSize(w, h)
end
-- Paint only when something it shows may have changed (data, options, size, day, 5 minutes).
local function paintKey(P)
    local s = settings()
    return table.concat({F.version, P.w or 0, P.h or 0, P.mode, s.period, tostring(s.from), tostring(s.to), s.scope, s.sort,
        s.rank, s.chart, tostring(s.cumulative), tostring(s.compare), F.Today(),
        floor((GetServerTime and GetServerTime() or time()) / 300), F.RealmCharCount()}, ':')
end
function FUI.Update(P)
    if paintKey(P) ~= P.paintedKey then FUI.Paint(P) end
end

---------------------------------------------------------------------------------------------
-- Painting
---------------------------------------------------------------------------------------------
local function report(P)
    local o = opts()
    local today = F.Today()
    local key = table.concat({F.version, o.period, tostring(o.from), tostring(o.to), o.scope, o.sort, today,
        o.period == 'today' and floor((GetServerTime and GetServerTime() or time()) / 300) or 0}, ':')
    if P.reportKey ~= key then
        P.report = F.Report(o)
        P.forecast = F.Forecast(o)
        P.reportKey = key
    end
    P.goal = F.GoalProgress()
    return P.report, o
end
FUI.GetReport = report

local function rangeText(r)
    if r.from == r.to then return F.DayLabel(r.from, true, true) end
    return ('%s – %s'):format(F.DayLabel(r.from, true), F.DayLabel(r.to, true))
end

local function paintHeader(P, r, s, w)
    for _, b in ipairs(P.periods) do b:SetActive(b.period == s.period) end
    local custom = s.period == 'custom'
    for _, e in ipairs({P.fromBox, P.toBox, P.toLabel, P.apply}) do if custom then e:Show() else e:Hide() end end
    if custom and not (try(P.fromBox, 'HasFocus') or try(P.toBox, 'HasFocus')) then
        P.fromBox:SetText(F.DayLabel(r.from, true)); P.toBox:SetText(F.DayLabel(r.to, true))
    end
    local realmN = F.RealmCharCount()
    if realmN > 1 then
        P.scope:Show()
        P.scope:SetLabel(r.scope == 'realm' and ('All characters (%d)'):format(#r.chars) or 'This character')
        P.scope:SetActive(r.scope == 'realm')
        place(P.scope, 'TOPRIGHT', P.head, 'TOPRIGHT', P.narrow and -76 or 0, 0)
    else
        P.scope:Hide()
    end
    if P.narrow then P.narrowSwitch:Show(); place(P.narrowSwitch, 'TOPRIGHT', P.head, 'TOPRIGHT', 0, 0)
        P.narrowSwitch:SetLabel(P.narrowRight and 'Charts' or 'Details')
    else P.narrowSwitch:Hide() end
    local note = ('%s  ·  data since %s  ·  %s time'):format(rangeText(r),
        r.since and F.DayLabel(F.DayOf(r.since, r.offset), true) or '—', r.timeKind == 'realm' and 'realm (server)' or 'local')
    if P.rangeError then note = note .. ('  ·  |cffff5555%s|r'):format(P.rangeError) end
    note = note .. ('  ·  |cff%s(i) about this data|r'):format(GOLD_HEX)
    P.note:SetText(note); try(P.note, 'SetWidth', w)
    P.info:SetWidth(w)
end

local function paintTiles(P, r, x0, y, w)
    local n = #P.tiles
    local gap = 8
    local tw = floor((w - gap * (n - 1)) / n)
    local cmp = r.compare
    local vals = {
        {money(r.received), 'all money, every source'},
        {money(r.totals.ah), plural(r.totals.ahN, 'recognised sale')},
        {tostring(r.totals.ahQ), r.ahCount > 0 and ('quantity known for %d of %d'):format(r.qtyKnown, r.ahCount) or 'no sales'},
        {r.avgDay and money(r.avgDay) or '—', r.fullDays > 0 and plural(r.fullDays, 'full day') or 'no full day in the period yet'},
    }
    if cmp.unavailable then
        vals[5] = {'—', cmp.unavailable == 'detail' and 'details kept 90 days' or 'no data for the previous period'}
    elseif cmp.fromZero then
        vals[5] = {cmp.current > 0 and 'new' or '0', 'previous period: 0'}
    else
        local p = cmp.pct or 0
        vals[5] = {('%s%d%%'):format(p > 0 and '+' or (p < 0 and '-' or '±'), floor(math.abs(p) + .5)),
            r.period == 'custom' and ('vs %s'):format(F.DayLabel(cmp.from) .. '–' .. F.DayLabel(cmp.to)) or 'same time of day before'}
    end
    for i, c in ipairs(P.tiles) do
        c:SetSize(tw, TILE_H); place(c, 'TOPLEFT', P, 'TOPLEFT', x0 + (i - 1) * (tw + gap), y)
        try(c.title, 'SetWidth', tw - 16); try(c.value, 'SetWidth', tw - 16); try(c.sub, 'SetWidth', tw - 16)
        c.value:SetText(vals[i][1]); c.sub:SetText(vals[i][2])
        if i == 3 or i == 5 then local T = K.theme(); try(c.value, 'SetTextColor', T.text[1], T.text[2], T.text[3]) else goldText(c.value) end
        c:Show()
    end
end

local function paintRank(P, r, s, w, h)
    local C = P.rankCard
    C:SetSize(w, h)
    local returns = s.rank == 'returns'
    P.rankTabs[1]:SetActive(not returns); P.rankTabs[2]:SetActive(returns)
    place(P.rankTabs[1], 'TOPLEFT', C, 'TOPLEFT', 8, -6); place(P.rankTabs[2], 'TOPLEFT', C, 'TOPLEFT', 92, -6)
    for i, b in ipairs(P.sortBtns) do
        if returns then b:Hide() else
            b:Show(); b:SetActive((i == 1) == (s.sort ~= 'units'))
        end
    end
    place(P.sortBtns[1], 'TOPRIGHT', C, 'TOPRIGHT', -78, -6); place(P.sortBtns[2], 'TOPRIGHT', C, 'TOPRIGHT', -8, -6)
    local heads = returns and {'ITEM', 'EXPIRED', 'CANCELLED', 'TOTAL', ''} or {'ITEM', 'UNITS', 'TOTAL', 'PER UNIT', 'SHARE'}
    local list = returns and r.returns or r.items
    local rowsTop = -48
    local nRows = math.max(1, floor((h + rowsTop - 24) / ROW_H))
    P.rankOffset = math.max(0, math.min(P.rankOffset, #list - nRows))
    local proto = P.rankRows[1] or rankRow(C)
    P.rankRows[1] = proto
    layoutRank(proto, w - 12)
    -- headers aligned with the right edges of the row columns (see layoutRank)
    local function headAt(i, fs, width)
        P.rankHead[i]:SetText(heads[i]); try(P.rankHead[i], 'SetWidth', width)
        place(P.rankHead[i], 'TOPRIGHT', C, 'TOPLEFT', 6 + fs, -32)
    end
    place(P.rankHead[1], 'TOPLEFT', C, 'TOPLEFT', 32, -32); P.rankHead[1]:SetText(heads[1])
    local rw = w - 12
    headAt(2, (rw - 8 - 40 - 64 - 78 - 84) , 50)
    headAt(3, (rw - 8 - 40 - 64 - 78), 80)
    headAt(4, (rw - 8 - 40 - 64), 74)
    headAt(5, (rw - 8), 96)
    for i = 1, math.max(nRows, #P.rankRows) do
        local row = P.rankRows[i]
        if i <= nRows then
            if not row then row = rankRow(C); P.rankRows[i] = row end
            layoutRank(row, rw)
            place(row, 'TOPLEFT', C, 'TOPLEFT', 6, rowsTop - (i - 1) * ROW_H)
            local e = list[P.rankOffset + i]
            row.data = e
            if e then
                try(row.icon, 'SetTexture', iconOf(e.id, e.name))
                row.name:SetText(e.name or (e.id and K.nameOf(e.id)) or '?')
                if returns then
                    row.c1:SetText(tostring(e.expired)); row.c2:SetText(tostring(e.cancelled))
                    row.c3:SetText(tostring(e.expired + e.cancelled)); row.c4:SetText('')
                    row.bar:Hide(); row.barBg:Hide()
                else
                    row.c1:SetText(e.units > 0 and (tostring(e.units) .. (e.unknownQty > 0 and '+' or '')) or '?')
                    row.c2:SetText(short(e.total)); row.c3:SetText(e.avg and short(e.avg) or '|cff8f8f94—|r')
                    row.c4:SetText(pct(e.share))
                    row.barBg:Show(); row.bar:Show()
                    row.bar:SetSize(math.max(1, 56 * e.share), 6); place(row.bar, 'LEFT', row, 'LEFT', row.barX, 0)
                end
                row.returns = returns
                hover(row, function(self) FUI.ItemTooltip(self, self.data, self.returns) end)
                row:SetScript('OnClick', function(self)
                    local d = self.data
                    if not d then return end
                    P.filter.item = d.id and ('i' .. d.id) or ('n' .. (d.name or ''))
                    P.filter.itemName = d.name or (d.id and K.nameOf(d.id))
                    P.filter.group = self.returns and nil or 'ah'
                    P.mode, P.histOffset, P.selected = 'history', 0, nil
                    FUI.Paint(P)
                end)
                row:Show()
            else row:Hide() end
        elseif row then row:Hide() end
    end
    local foot
    if returns then
        local ex, ca = r.totals.ex, r.totals.ca
        foot = ('Recognised expired auctions: %d  ·  cancelled: %d  ·  counted when their items were taken'):format(ex, ca)
    else
        foot = ('Not assigned to an item: %s (%s)'):format(short(r.unassigned), plural(r.unassignedN, 'sale'))
        if #list > nRows then foot = foot .. ('  ·  %d-%d of %d (mouse wheel)'):format(P.rankOffset + 1, math.min(#list, P.rankOffset + nRows), #list) end
    end
    if not r.detailCovers then foot = foot .. '  ·  items: last 90 days only' end
    P.rankFoot:SetText(foot); try(P.rankFoot, 'SetWidth', w - 20); place(P.rankFoot, 'BOTTOMLEFT', C, 'BOTTOMLEFT', 10, 8)
    P.rankEmpty:SetText(#list == 0 and (returns and 'No expired or cancelled auctions taken in this period.'
        or 'No AH sales assigned to an item in this period.') or '')
    C:Show()
end

local function summaryValues(r)
    return {
        {'Best day', r.best and ('%s  %s'):format(F.DayLabel(r.best.day), short(r.best.value)) or '—'},
        {'Recognised sales', tostring(r.totals.ahN)},
        {'Units sold (known)', tostring(r.totals.ahQ)},
        {'Assigned to items', short(r.attributed)},
        {'Incomplete classification', short(r.incomplete)},
    }
end

local function paintRight(P, r, s, x, y, w, h)
    local gap = 8
    -- summary
    local S = P.sumCard
    local sumH = 28 + 5 * 17 + 6
    S:SetSize(w, sumH); place(S, 'TOPLEFT', P, 'TOPLEFT', x, y); S:Show()
    for i, row in ipairs(P.sumRows) do
        local v = summaryValues(r)[i]
        row:SetSize(w - 20, 16); place(row, 'TOPLEFT', S, 'TOPLEFT', 10, -26 - (i - 1) * 17)
        row.k:SetText(v[1]); try(row.k, 'SetWidth', w * .55); place(row.k, 'TOPLEFT', row, 'TOPLEFT', 0, -2)
        row.v:SetText(v[2]); try(row.v, 'SetWidth', w * .45); place(row.v, 'TOPRIGHT', row, 'TOPRIGHT', 0, -2)
    end
    y = y - sumH - gap
    -- forecast
    local Fc, f = P.fcCard, P.forecast
    local fcH = 28 + 5 * 15 + 8
    Fc:SetSize(w, fcH); place(Fc, 'TOPLEFT', P, 'TOPLEFT', x, y); Fc:Show()
    local L = {}
    if f.insufficient then
        L = {'Not enough data for a forecast.', ('|cff%s%d of %d full days collected.|r'):format(DIM_HEX, f.days, f.need),
            ('|cff%sThe first, partial day of collection and today do not count.|r'):format(DIM_HEX)}
    else
        L = {('Next 7 days:  |cff%s~ %s|r'):format(GOLD_HEX, short(f.next7)), ('Next 30 days:  |cff%s~ %s|r'):format(GOLD_HEX, short(f.next30)),
            ('Average per day: %s'):format(short(floor(f.avg + .5))),
            ('|cff%sBase: %s, %s – %s|r'):format(DIM_HEX, plural(f.days, 'full day'), F.DayLabel(f.from), F.DayLabel(f.to))}
        if f.weekMin then L[#L + 1] = ('|cff%sWhole weeks in the base: %s – %s|r'):format(DIM_HEX, short(f.weekMin), short(f.weekMax)) end
    end
    L[#L + 1] = ('|cff%sEstimate from mail you took, not a promise.|r'):format(DIM_HEX)
    for i, fs in ipairs(P.fcLines) do
        fs:SetText(L[i] or ''); try(fs, 'SetWidth', w - 20); place(fs, 'TOPLEFT', Fc, 'TOPLEFT', 10, -26 - (i - 1) * 15)
    end
    P.fcHit:SetSize(w, fcH); place(P.fcHit, 'TOPLEFT', Fc, 'TOPLEFT', 0, 0)
    y = y - fcH - gap
    -- goal
    local G, g = P.goalCard, P.goal
    local goalH = 104
    G:SetSize(w, goalH); place(G, 'TOPLEFT', P, 'TOPLEFT', x, y); G:Show()
    P.goalPeriod = P.goalPeriod or (g and g.period) or 'week'
    P.goalWeek:SetActive(P.goalPeriod == 'week'); P.goalMonth:SetActive(P.goalPeriod == 'month')
    place(P.goalWeek, 'TOPLEFT', G, 'TOPLEFT', 10, -26); place(P.goalMonth, 'TOPLEFT', G, 'TOPLEFT', 64, -26)
    place(P.goalBox, 'TOPLEFT', G, 'TOPLEFT', 124, -26)
    local boxW = math.max(50, w - 124 - 100)
    try(P.goalBox, 'SetWidth', boxW)
    place(P.goalSet, 'TOPLEFT', G, 'TOPLEFT', 124 + boxW + 4, -26)
    place(P.goalClear, 'TOPLEFT', G, 'TOPLEFT', 124 + boxW + 48, -26)
    if g then P.goalClear:Show() else P.goalClear:Hide() end
    if g and not try(P.goalBox, 'HasFocus') then P.goalBox:SetText(tostring(floor(g.amount / 10000))) end
    local GL = {}
    if g then
        P.goalBarBg:Show(); P.goalBar:Show()
        P.goalBarBg:SetSize(w - 20, 8); place(P.goalBarBg, 'TOPLEFT', G, 'TOPLEFT', 10, -54)
        P.goalBar:SetSize(math.max(1, (w - 20) * g.pct), 8); place(P.goalBar, 'TOPLEFT', G, 'TOPLEFT', 10, -54)
        GL[1] = ('%s of %s  (%s)'):format(short(g.done), short(g.amount), pct(g.pct))
        GL[2] = g.left > 0 and ('Left: %s  ·  %s a day for %s'):format(short(g.left), short(g.perDay), plural(g.daysLeft, 'day'))
            or ('|cff%sGoal reached.|r'):format(K.GREEN_HEX)
        GL[3] = ('|cff%s%s %s – %s%s|r'):format(DIM_HEX, g.period == 'month' and 'Month' or 'Week', F.DayLabel(g.first, false, true),
            F.DayLabel(g.last, false, true), g.partialStart and '  ·  collection started later' or '')
    else
        P.goalBarBg:Hide(); P.goalBar:Hide()
        GL[1] = ('|cff%sNo goal. Enter gold for this %s and press Set.|r'):format(DIM_HEX, P.goalPeriod)
        GL[2] = P.goalError and ('|cffff5555%s|r'):format(P.goalError) or ('|cff%sCalendar %s, AH sales of this character.|r'):format(DIM_HEX, P.goalPeriod)
    end
    for i, fs in ipairs(P.goalLines) do
        fs:SetText(GL[i] or ''); try(fs, 'SetWidth', w - 20); place(fs, 'TOPLEFT', G, 'TOPLEFT', 10, -(g and 66 or 56) - (i - 1) * 14)
    end
    P.goalHit:SetSize(w, 40); place(P.goalHit, 'TOPLEFT', G, 'TOPLEFT', 0, -50)
    y = y - goalH - gap
    -- recent: what is left of the column, never past its bottom (no card at all below 34 px)
    local R = P.recentCard
    local rh = h - (sumH + fcH + goalH + 3 * gap)
    if rh < 34 then R:Hide(); return end
    R:SetSize(w, rh); place(R, 'TOPLEFT', P, 'TOPLEFT', x, y); R:Show()
    place(P.fullHistory, 'TOPRIGHT', R, 'TOPRIGHT', -8, -5)
    local n = math.max(0, floor((rh - 34) / 17))
    local list = F.History(opts(), nil, n)
    for i = 1, math.max(n, #P.recentRows) do
        local row = P.recentRows[i]
        if i <= n then
            if not row then
                row = CreateFrame('Button', nil, R)
                row.t = label(row, '', 0, -2, 80, 11); dim(row.t)
                row.k = label(row, '', 80, -2, 150, 11); try(row.k, 'SetWordWrap', false)
                row.a = label(row, '', 0, -2, 80, 11); try(row.a, 'SetJustifyH', 'RIGHT')
                try(row, 'SetHighlightTexture', WHITE)
                local hl = try(row, 'GetHighlightTexture'); if hl then try(hl, 'SetVertexColor', 1, 1, 1, .05) end
                row:SetScript('OnClick', function(self)
                    if not self.entry then return end
                    P.mode, P.selected, P.histOffset = 'history', self.entry, 0
                    FUI.Paint(P)
                end)
                P.recentRows[i] = row
            end
            row:SetSize(w - 20, 16); place(row, 'TOPLEFT', R, 'TOPLEFT', 10, -28 - (i - 1) * 17)
            try(row.k, 'SetWidth', w - 20 - 80 - 84); place(row.a, 'TOPRIGHT', row, 'TOPRIGHT', 0, -2)
            local e = list[i]
            row.entry = e
            if e then
                local tx = e.tx
                row.t:SetText(F.TimeLabel(tx.t, nil, false) .. ' ' .. F.DayLabel(tx.d))
                local what = tx.name and (' · ' .. tx.name) or ''
                row.k:SetText(F.KindLabel(tx) .. what)
                row.a:SetText(tx.a and tx.a > 0 and short(tx.a) or '')
                row:Show()
            else row:Hide() end
        elseif row then row:Hide() end
    end
end

local function statusText(tx)
    if tx.cls then return 'Marked by you' end
    if tx.k == 'ah_sale' and not (tx.item or tx.name) then return 'No item' end
    return ({invoice = 'Invoice', subject = 'AH subject', sender = 'Sender', flags = 'Mail flags', none = 'Unclassified'})[tx.src or 'none'] or '?'
end
FUI.StatusText = statusText

local function paintHistory(P, r, s, x, y, w, h)
    local H = P.hist
    H:SetSize(w, h); place(H, 'TOPLEFT', P, 'TOPLEFT', x, y); H:Show()
    local fx = 0
    for _, b in ipairs(P.histFilters) do
        place(b, 'TOPLEFT', H, 'TOPLEFT', fx, 0); fx = fx + b:GetWidth() + 4
        b:SetActive(P.filter.group == b.group)
    end
    if P.filter.item then
        P.itemChip:Show(); P.itemChip:SetLabel(('%s  ×'):format(P.filter.itemName or 'item')); P.itemChip:SetActive(true)
        place(P.itemChip, 'TOPLEFT', H, 'TOPLEFT', fx + 8, 0)
    else P.itemChip:Hide() end
    place(P.back, 'TOPRIGHT', H, 'TOPRIGHT', 0, 0)
    local narrow = w < NARROW
    local tw = narrow and w or floor(w * .65) - 4
    local dw = narrow and w or w - tw - 8
    local th = narrow and floor((h - 28) * .6) or h - 28
    local C = P.histCard
    C:SetSize(tw, th); place(C, 'TOPLEFT', H, 'TOPLEFT', 0, -28)
    local cols = {{'TAKEN', 10, 108}, {'TYPE', 120, 0}, {'ITEM', 0, 0}, {'QTY', 0, 34}, {'AMOUNT', 0, 78}, {'CHARACTER', 0, 0}, {'STATUS', 0, 76}}
    local realm = r.scope == 'realm'
    -- widths: type and item share what is left
    local fixed = 108 + 34 + 78 + 76 + (realm and 80 or 0) + 10 + 6 * 6
    local rest = math.max(120, tw - fixed - 12)
    cols[2][3], cols[3][3], cols[6][3] = floor(rest * .45), rest - floor(rest * .45), realm and 80 or 0
    local cx = 10
    for i, c in ipairs(cols) do
        c[2] = cx
        P.histHead[i]:SetText(c[3] > 0 and c[1] or ''); try(P.histHead[i], 'SetWidth', math.max(1, c[3]))
        try(P.histHead[i], 'SetJustifyH', (i == 4 or i == 5) and 'RIGHT' or 'LEFT')
        place(P.histHead[i], 'TOPLEFT', C, 'TOPLEFT', cx, -10)
        if c[3] > 0 then cx = cx + c[3] + 6 end
    end
    local list = F.History(opts(), P.filter)
    local n = math.max(1, floor((th - 48) / 18))
    P.histOffset = math.max(0, math.min(P.histOffset, #list - n))
    for i = 1, math.max(n, #P.histRows) do
        local row = P.histRows[i]
        if i <= n then
            if not row then
                row = CreateFrame('Button', nil, C)
                row.cells = {}
                for j = 1, 7 do row.cells[j] = label(row, '', 0, -2, 80, 11); try(row.cells[j], 'SetWordWrap', false) end
                row.sel = tex(row, 'BACKGROUND'); try(row.sel, 'SetAllPoints'); try(row.sel, 'SetColorTexture', 1, 1, 1, .07)
                try(row, 'SetHighlightTexture', WHITE)
                local hl = try(row, 'GetHighlightTexture'); if hl then try(hl, 'SetVertexColor', 1, 1, 1, .05) end
                row:SetScript('OnClick', function(self) P.selected = self.entry; FUI.Paint(P) end)
                P.histRows[i] = row
            end
            row:SetSize(tw - 12, 17); place(row, 'TOPLEFT', C, 'TOPLEFT', 6, -26 - (i - 1) * 18)
            local e = list[P.histOffset + i]
            row.entry = e
            if e then
                local tx = e.tx
                local cells = {F.TimeLabel(tx.t, nil, true), F.KindLabel(tx), tx.name or (tx.item and K.nameOf(tx.item)) or '|cff8f8f94—|r',
                    tx.qty and tostring(tx.qty) or '|cff8f8f94?|r', (tx.a or 0) > 0 and short(tx.a) or '|cff8f8f94—|r',
                    (e.key:gsub('%-.*$', '')), statusText(tx)}
                if tx.k ~= 'ah_sale' and tx.k ~= 'expired' and tx.k ~= 'cancelled' then cells[4] = '' end
                for j, c in ipairs(cols) do
                    local fs = row.cells[j]
                    fs:SetText(c[3] > 0 and cells[j] or ''); try(fs, 'SetWidth', math.max(1, c[3]))
                    try(fs, 'SetJustifyH', (j == 4 or j == 5) and 'RIGHT' or 'LEFT')
                    place(fs, 'TOPLEFT', row, 'TOPLEFT', c[2] - 6, -2)
                end
                local selected = P.selected and P.selected.tx == tx
                if selected then row.sel:Show() else row.sel:Hide() end
                row:Show()
            else row:Hide() end
        elseif row then row:Hide() end
    end
    local foot = #list == 0 and 'No operations for this filter and period.' or
        ('%d operation%s%s'):format(#list, #list == 1 and '' or 's',
            #list > n and ('  ·  %d-%d (mouse wheel)'):format(P.histOffset + 1, math.min(#list, P.histOffset + n)) or '')
    if not r.detailCovers then foot = foot .. '  ·  single operations are kept 90 days' end
    P.histFoot:SetText(foot); try(P.histFoot, 'SetWidth', tw - 20); place(P.histFoot, 'BOTTOMLEFT', C, 'BOTTOMLEFT', 10, 8)
    C:Show()
    -- details of the selected operation
    local D = P.detail
    D:SetSize(dw, narrow and (h - 28 - th - 8) or th)
    if narrow then place(D, 'TOPLEFT', H, 'TOPLEFT', 0, -28 - th - 8) else place(D, 'TOPLEFT', H, 'TOPLEFT', tw + 8, -28) end
    D:Show()
    try(P.detailText, 'SetWidth', dw - 20)
    local sel = P.selected
    if sel and sel.tx then
        local tx = sel.tx
        local src, conf = F.SourceText(tx)
        local L = {('|cff%s%s|r'):format(GOLD_HEX, F.KindLabel(tx)),
            'Taken: ' .. F.TimeLabel(tx.t, nil, true) .. ' (' .. r.timeKind .. ' time)',
            'Character: ' .. sel.key}
        if (tx.a or 0) > 0 then L[#L + 1] = 'Amount received: ' .. money(tx.a) end
        if tx.name or tx.item then L[#L + 1] = 'Item: ' .. (tx.name or K.nameOf(tx.item)) .. (tx.item and '' or ' (no item id: name only)') end
        if tx.k == 'ah_sale' or tx.k == 'expired' or tx.k == 'cancelled' then L[#L + 1] = 'Quantity: ' .. (tx.qty and tostring(tx.qty) or 'unknown') end
        if tx.sale then L[#L + 1] = 'Sale price: ' .. money(tx.sale) end
        if tx.cut then L[#L + 1] = 'AH cut (already taken off): ' .. money(tx.cut) end
        if tx.dep then L[#L + 1] = 'Deposit back (included in the amount): ' .. money(tx.dep) end
        if tx.from then L[#L + 1] = 'Sender: ' .. tx.from end
        if tx.cls then L[#L + 1] = ('Recognised as: %s; marked by you as %s.'):format((F.KINDS[tx.k] or F.KINDS.unknown).label, tx.cls == 'transfer' and 'transfer' or 'other income') end
        L[#L + 1] = ' '
        L[#L + 1] = ('|cff%s%s|r'):format(DIM_HEX, src)
        if conf then L[#L + 1] = ('|cff%s%s|r'):format(DIM_HEX, conf) end
        P.detailText:SetText(table.concat(L, '\n'))
        local markable = F.MARKABLE[tx.k]
        if markable then
            P.markTransfer:Show(); P.markOther:Show()
            P.markTransfer:SetActive(tx.cls == 'transfer'); P.markOther:SetActive(tx.cls == 'other')
            place(P.markTransfer, 'BOTTOMLEFT', D, 'BOTTOMLEFT', 10, 10); place(P.markOther, 'BOTTOMLEFT', D, 'BOTTOMLEFT', 134, 10)
            if tx.cls then P.markUndo:Show(); place(P.markUndo, 'BOTTOMLEFT', D, 'BOTTOMLEFT', 10, 36) else P.markUndo:Hide() end
        else
            P.markTransfer:Hide(); P.markOther:Hide(); P.markUndo:Hide()
        end
    else
        P.detailText:SetText(('|cff%sClick an operation for its details and where the data comes from.\n\nMail of unknown source, from a player or other system mail can be marked as a transfer or other income; the original record stays and the marking can be undone.|r'):format(DIM_HEX))
        P.markTransfer:Hide(); P.markOther:Hide(); P.markUndo:Hide()
    end
end

local function hideBody(P)
    for _, f in ipairs({P.chartCard, P.rankCard, P.sumCard, P.fcCard, P.goalCard, P.recentCard, P.hist}) do f:Hide() end
end

function FUI.Paint(P)
    if not P.w then return end
    P.paintedKey = paintKey(P)
    local r, o = report(P)
    local s = settings()
    local w, h = P.w, P.h
    P.narrow = w < NARROW
    P.head:SetSize(w, HEAD_H); place(P.head, 'TOPLEFT', P, 'TOPLEFT', 0, 0)
    paintHeader(P, r, s, w)
    local y = -HEAD_H
    if r.empty then
        for _, c in ipairs(P.tiles) do c:Hide() end
        hideBody(P)
        P.empty:SetText('Take mail to start collecting statistics.')
        try(P.empty, 'SetWidth', math.min(w - 20, 360)); place(P.empty, 'TOP', P, 'TOP', 0, -HEAD_H - 40); P.empty:Show()
        return
    end
    P.empty:Hide()
    paintTiles(P, r, 0, y, w)
    y = y - TILE_H - 10
    local bodyH = h + y
    hideBody(P)
    if P.mode == 'history' then
        paintHistory(P, r, s, 0, y, w, bodyH)
        return
    end
    local leftW, rightW, rightX
    if P.narrow then
        leftW, rightW, rightX = w, w, 0
    else
        leftW = floor((w - 10) * .65); rightW = w - 10 - leftW; rightX = leftW + 10
    end
    if not P.narrow or not P.narrowRight then
        -- chart
        local CC = P.chartCard
        local chartH = math.max(150, floor(bodyH * .48))
        CC:SetSize(leftW, chartH); place(CC, 'TOPLEFT', P, 'TOPLEFT', 0, y); CC:Show()
        CC.title:SetText(s.chart == 'all' and 'ALL MONEY TAKEN' or 'AH SALES')
        local bx = leftW - 8
        for i = #P.chartOpts, 1, -1 do
            local b = P.chartOpts[i]
            bx = bx - b:GetWidth()
            place(b, 'TOPLEFT', CC, 'TOPLEFT', bx, -6)
            bx = bx - (i == 5 and 10 or (i == 3 and 10 or 4))
            if b.value == nil then b:SetActive(s[b.key] and true or false)
            else b:SetActive((s[b.key] or false) == b.value) end
        end
        place(P.chart, 'TOPLEFT', CC, 'TOPLEFT', 6, -34)
        paintChart(P.chart, r, s, leftW - 16, chartH - 44)
        P.chartEmpty:SetText('')
        -- ranking
        paintRank(P, r, s, leftW, bodyH - chartH - 8)
        place(P.rankCard, 'TOPLEFT', P, 'TOPLEFT', 0, y - chartH - 8)
    end
    if not P.narrow or P.narrowRight then
        paintRight(P, r, s, rightX, y, rightW, bodyH)
    end
    local _ = o
end

---------------------------------------------------------------------------------------------
-- Tooltips (definitions of the numbers)
---------------------------------------------------------------------------------------------
function FUI.PeriodTooltip(owner, period)
    local today = F.Today()
    local a, b = F.PeriodDays(period, today, settings().from, settings().to)
    local lines = {
        today = 'The current calendar day, 00:00 until now, by hour.',
        ['7d'] = 'The last 7 days including today (rolling), by day.',
        ['30d'] = 'The last 30 days including today (rolling), by day.',
        custom = 'Your own range of days (by day; by week above 62 days). Enter dd.mm.yyyy and press Enter or Apply.',
    }
    tip(owner, ({today = 'Today', ['7d'] = '7 days', ['30d'] = '30 days', custom = 'Range'})[period],
        {lines[period], ('%s – %s'):format(F.DayLabel(a, true, true), F.DayLabel(b, true, true)),
            {('Days in %s time.'):format(select(2, F.Offset()) == 'realm' and 'realm (server)' or 'local'), r = .6, g = .6, b = .62}})
end

function FUI.TileTooltip(owner, r, key)
    if not r then return end
    local cmp = r.compare
    local t = {
        received = {'Gold taken from mail', {'All money you took from the mailbox in this period, whatever sent it: AH sales, transfers, other and unknown.',
            ('AH %s · transfers %s · other %s · unknown %s'):format(short(r.totals.ah), short(r.totals.tr), short(r.totals.ot), short(r.totals.un))}},
        ah = {'AH sales', {'Money from recognised "auction sold" mail: the sale price minus the AH cut plus your deposit back, as the game paid it.',
            'Revenue, not profit: what the items cost you is not known.'}},
        units = {'Units sold', {'Items in recognised sales whose quantity the game reported (auction invoice).',
            ('Quantity known for %d of %d sales.'):format(r.qtyKnown, r.ahCount)}},
        avg = {'AH per full day', {'AH sales of the full days in the period divided by their number.',
            'Full day: after the first (partial) day of collection and before today.',
            r.fullDays > 0 and plural(r.fullDays, 'full day') or 'No full day in this period yet.'}},
        cmp = {'Vs previous period', {}},
    }
    if key == 'cmp' then
        local L = t.cmp[2]
        if r.period == 'custom' then
            L[#L + 1] = ('AH sales %s – %s against %s – %s.'):format(F.DayLabel(r.from, true), F.DayLabel(r.to, true), F.DayLabel(cmp.from, true), F.DayLabel(cmp.to, true))
        else
            L[#L + 1] = 'AH sales from the start of the period until now, against the same span right before it, cut at the same time of day.'
            if cmp.cutT then L[#L + 1] = ('Previous: %s – %s.'):format(F.DayLabel(cmp.from, true), F.TimeLabel(cmp.cutT, r.offset, true)) end
        end
        if cmp.unavailable == 'before' then L[#L + 1] = {'The previous period lies before data collection started: no comparison.', r = 1, g = .82, b = .4}
        elseif cmp.unavailable == 'detail' then L[#L + 1] = {'Single operations are kept 90 days, so this comparison is not available.', r = 1, g = .82, b = .4}
        elseif cmp.value then
            L[#L + 1] = ('Now: %s · before: %s'):format(money(cmp.current), money(cmp.value))
            if cmp.fromZero then L[#L + 1] = 'No sales in the previous period: no percentage.' end
        end
    end
    tip(owner, t[key][1], t[key][2])
end

function FUI.SummaryTooltip(owner, r, i)
    if not r then return end
    local T = {
        {'Best day', 'The day with the most AH sales in this period (by when the mail was taken).'},
        {'Recognised sales', 'Mails recognised as sold auctions. One mail is one auction.'},
        {'Units sold (known)', ('Quantity known for %d of %d sales (auction invoice). Others are not guessed.'):format(r.qtyKnown, r.ahCount)},
        {'Assigned to items', 'AH sales whose item the game named (invoice, or a subject that is exactly an item name).'},
        {'Incomplete classification', ('Unknown source %s + AH sales without an item %s.'):format(short(r.totals.un), short(r.unassigned))},
    }
    tip(owner, T[i][1], {T[i][2]})
end

function FUI.ForecastTooltip(owner, f)
    if not f then return end
    local L = {'Simple average: AH sales of the last full days (up to 28) divided by their number, times 7 and 30.',
        'Days without sales count as 0; days before data collection, the first partial day and today do not count.',
        'Transfers, other inflows and unknown money are left out.',
        'Estimate from mail you took. How regularly you take mail and future sales change the result.'}
    if f.weekMin then L[#L + 1] = ('Whole weeks in the base (%d): the weakest and the best week.'):format(f.weeks) end
    if f.insufficient then L[#L + 1] = {('Needs %d full days; %d so far.'):format(f.need, f.days), r = 1, g = .82, b = .4} end
    tip(owner, 'Estimated AH sales', L)
end

function FUI.GoalTooltip(owner, g)
    if not g then
        tip(owner, 'Goal', {'An optional revenue goal for the calendar week (Mon–Sun) or month: AH sales of this character.',
            'Not profit, not the gold in your bags. Changing it never changes the history.'})
        return
    end
    tip(owner, 'Goal: AH sales', {
        ('%s %s – %s (calendar, not the rolling 7 / 30 days).'):format(g.period == 'month' and 'Month' or 'Week', F.DayLabel(g.first, true, true), F.DayLabel(g.last, true, true)),
        ('Done: %s of %s. Left: %s.'):format(money(g.done), money(g.amount), money(g.left)),
        g.left > 0 and ('Needed per day: %s for the %s left (today included).'):format(money(g.perDay), plural(g.daysLeft, 'day')) or 'Reached.',
        {'Revenue goal: AH sales as the game paid them, not profit.', r = .6, g = .6, b = .62}})
end

function FUI.ItemTooltip(owner, e, returns)
    if not (e and GameTooltip) then return end
    GameTooltip:SetOwner(owner, 'ANCHOR_RIGHT')
    if e.id then GameTooltip:SetHyperlink('item:' .. e.id) else GameTooltip:SetText(e.name or '?') end
    if returns then
        GameTooltip:AddLine(('Expired: %d · cancelled: %d (recognised, counted when taken)'):format(e.expired, e.cancelled), .85, .63, .42, true)
    else
        GameTooltip:AddLine(('Sales: %d · units: %d%s'):format(e.sales, e.units, e.unknownQty > 0 and (' (quantity unknown for %d)'):format(e.unknownQty) or ''), .85, .63, .42, true)
        GameTooltip:AddLine('Total received: ' .. money(e.total), 1, 1, 1)
        if e.avg then GameTooltip:AddLine(('Per unit: %s (from the sales with a known quantity)'):format(money(e.avg)), 1, 1, 1, true) end
        GameTooltip:AddLine(('Share of AH sales: %s'):format(pct(e.share)), 1, 1, 1)
        if not e.id then GameTooltip:AddLine('Name only: the client does not know this item yet.', .6, .6, .62, true) end
    end
    GameTooltip:AddLine('Click: its operations in the history.', .6, .6, .62)
    GameTooltip:Show()
end

function FUI.CompletenessTooltip(owner, r)
    if not r then return end
    local L = {}
    L[#L + 1] = ('Data since: %s (%s time).'):format(r.since and F.TimeLabel(r.since, r.offset, true) or '—', r.timeKind == 'realm' and 'realm (server)' or 'local')
    L[#L + 1] = 'Money you take from now on is recorded once it reaches your bags; older mail is not imported.'
    L[#L + 1] = 'Recorded: money taken with Mailer (Take All, Gold only), in the game\'s mail window and by addons that use the game\'s take functions, once it reached your bags.'
    L[#L + 1] = 'Not recorded: mail taken before that date, while the addon was off, or by characters without Mailer. Old mail is never imported.'
    L[#L + 1] = 'Auctions back count when their items are taken; with Gold only they stay in the mailbox.'
    L[#L + 1] = 'Charts use when the mail was taken; the game does not tell when an auction sold.'
    L[#L + 1] = 'Transfers: mail from your own characters that have used Mailer on this account.'
    if r.scope == 'realm' then
        local names = {}
        for _, c in ipairs(r.chars) do names[#names + 1] = ('%s (since %s)'):format(c.key:gsub('%-.*$', ''), c.c.since and F.DayLabel(F.DayOf(c.c.since, r.offset), true) or '?') end
        L[#L + 1] = 'Characters: ' .. table.concat(names, ', ')
    end
    if (F.dropped or 0) > 0 then L[#L + 1] = {('%d take(s) this session were not confirmed and were not recorded.'):format(F.dropped), r = 1, g = .82, b = .4} end
    tip(owner, 'About this data', L)
end
