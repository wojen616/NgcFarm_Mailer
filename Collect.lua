local _, ns = ...
-- NgcFarm Mailer: collecting mail (1.4.0), one queue for both modes.
--  * Collect All: items and gold from every mail that qualifies; Collect from Alts: only mail whose
--    sender is exactly one of My characters (name + realm). Gold only (option): just the money.
--  * Never: COD mail (it would be paid), GM mail (the game wants you to open it), deleting mail.
--  * One request at a time. A request counts only when the mailbox shows it done: the money of
--    that mail, or that attachment, is gone. Timers only re-check and give up; they never decide
--    that something was collected. Every step looks at the inbox afresh (indexes move when a mail
--    is emptied, new mail arrives or the server sends more), from the last mail down.
--  * Stop: no new request; a request already sent is waited for ("Stopping…"), then the result.
--  * The result counts what the game confirmed (gold of the mail, item and stack size of the
--    attachment), never the change of your money; kept until the next run (per character).
local Mailer = ns.Mailer
local H = Mailer._H

local CHECK = .15                  -- re-check the inbox this often while a request is open
local CONFIRM_TIMEOUT = 4          -- seconds without an answer (server idle) before a try counts as lost
local BUSY_LIMIT = 12              -- seconds the server may stay busy with one request
local MAX_TRIES = 3                -- lost tries in a row: the run ends ("the mailbox did not answer")
local STEP_DELAY = .05
local DAY_TOL = .05                -- days: the same mail seen again (its time left moves on)
local EXPIRY_DAYS = 3

local run                          -- the collection running now, if any

local function clock() return (GetTime and GetTime()) or (time and time()) or 0 end
local function serverBusy()
    return type(C_Mail) == 'table' and type(C_Mail.IsCommandPending) == 'function' and C_Mail.IsCommandPending() == true
end
local function attachMax() return ATTACHMENTS_MAX_RECEIVE or ATTACHMENTS_MAX or 16 end

-- One mail of the inbox as the game describes it now.
local function header(i)
    local _, _, sender, subject, money, cod, days, count, _, _, _, _, gm = GetInboxHeaderInfo(i)
    return {i = i, sender = sender, subject = subject or '', money = tonumber(money) or 0, cod = tonumber(cod) or 0,
        days = tonumber(days), count = tonumber(count) or 0, gm = gm == true}
end
Mailer.InboxHeader = header
-- Its attachments: {slot, id, name, count}; a slot may be empty (the game keeps slot numbers).
local function attachments(i)
    local out = {}
    for a = 1, attachMax() do
        local name, id, _, n = GetInboxItem(i, a)
        if name or id then out[#out + 1] = {slot = a, id = tonumber(id), name = name, count = tonumber(n) or 1} end
    end
    return out
end
local function inboxSize()
    if not GetInboxNumItems then return 0, 0 end
    local n, total = GetInboxNumItems()
    n = tonumber(n) or 0
    return n, math.max(n, tonumber(total) or n)
end

function Mailer.GoldOnly() return Mailer.ModuleDB().goldOnly == true end
function Mailer.SetGoldOnly(on)
    if run then return false, 'Collecting is running: Gold only changes when it is done.' end
    Mailer.ModuleDB().goldOnly = on and true or false
    Mailer.RefreshAll()
    return true
end

-- What a mail is for a run: 'take' (something to collect), 'skip' (COD, GM: counted as skipped),
-- 'unknown' (alts: the sender is not loaded yet), or nil (nothing for this mode).
local function classify(m, mode, goldOnly)
    if not (m.money > 0 or (not goldOnly and m.count > 0)) then return nil end
    if mode == 'alts' then
        if type(m.sender) ~= 'string' or m.sender == '' then return 'unknown' end
        if not Mailer.SenderAlt(m.sender) then return nil end
    end
    if m.cod > 0 then return 'skip', 'cod' end
    if m.gm then return 'skip', 'gm' end
    return 'take'
end
Mailer.ClassifyMail = classify

-- Has the inbox been read since the mailbox opened? (Blizzard asks the server when it opens.)
local function inboxReady()
    if not Mailer.mailboxOpen then return false end
    return Mailer.inboxReady == true or (inboxSize()) > 0
end

-- What a run of this mode would collect now: mails, gold, items as units (stack sizes added up) and
-- stacks; COD / GM counted apart (never collected); loading = the data is not complete yet.
function Mailer.InboxSummary(mode, goldOnly)
    mode = mode == 'alts' and 'alts' or 'all'
    if goldOnly == nil then goldOnly = Mailer.GoldOnly() end
    local s = {mode = mode, goldOnly = goldOnly, mails = 0, gold = 0, units = 0, stacks = 0, skipped = {}, loading = false, more = 0}
    if not (GetInboxNumItems and GetInboxHeaderInfo) or not inboxReady() then s.loading = true; return s end
    local n, total = inboxSize()
    for i = 1, n do
        local m = header(i)
        local kind, why = classify(m, mode, goldOnly)
        if kind == 'unknown' then s.loading = true
        elseif kind == 'skip' then s.skipped[why] = (s.skipped[why] or 0) + 1
        elseif kind == 'take' then
            s.mails, s.gold = s.mails + 1, s.gold + m.money
            if not goldOnly and m.count > 0 then
                local list = attachments(i)
                if #list < m.count then s.loading = true end
                for _, a in ipairs(list) do s.stacks, s.units = s.stacks + 1, s.units + a.count end
            end
        end
    end
    s.more = total - n
    return s
end
function Mailer.InboxCount() return Mailer.InboxSummary('all').mails end

-- "125g 42s 10c" (plain text: the panel and the chat line).
function Mailer.MoneyText(c)
    c = math.floor((tonumber(c) or 0) + .5)
    local g, s, cc = math.floor(c / 10000), math.floor(c / 100) % 100, c % 100
    if g > 0 then return ('%dg %ds %dc'):format(g, s, cc) end
    if s > 0 then return ('%ds %dc'):format(s, cc) end
    return ('%dc'):format(cc)
end
local function plural(n, word) return ('%d %s%s'):format(n, word, n == 1 and '' or 's') end
local SKIP_WORDS = {cod = {'COD message', 'COD messages'}, gm = {'GM message', 'GM messages'},
    unique = {'message with a unique item you already carry', 'messages with a unique item you already carry'},
    failed = {'message the game refused', 'messages the game refused'}}
local SKIP_ORDER = {'cod', 'gm', 'unique', 'failed'}
local function skippedText(t)
    local parts = {}
    for _, k in ipairs(SKIP_ORDER) do
        local n = t[k] or 0
        if n > 0 then parts[#parts + 1] = ('%d %s'):format(n, SKIP_WORDS[k][n == 1 and 1 or 2]) end
    end
    return table.concat(parts, ', ')
end
Mailer.SkippedText = skippedText

-- One line for a button tooltip: "12 messages · 34 items · 18g" (or the loading state).
function Mailer.SummaryLine(s)
    if s.loading and s.mails == 0 then return 'Loading the mailbox…' end
    if s.mails == 0 then return 'Nothing to collect.' end
    local parts = {plural(s.mails, 'message')}
    if not s.goldOnly then parts[#parts + 1] = plural(s.units, 'item') end
    if s.gold > 0 or s.goldOnly then parts[#parts + 1] = Mailer.MoneyText(s.gold) end
    local line = table.concat(parts, ' · ')
    if s.loading then line = line .. ' (still loading…)' end
    return line
end
-- The tooltip of Collect All / Collect from Alts.
function Mailer.CollectTooltip(mode)
    local s = Mailer.InboxSummary(mode)
    local lines = {}
    if mode == 'alts' then
        lines[1] = 'Items and gold from mail sent by your other characters (My characters).'
        if s.goldOnly then lines[1] = 'Gold from mail sent by your other characters (My characters). Items stay.' end
    else
        lines[1] = 'Items and gold from every mail that can be collected.'
        if s.goldOnly then lines[1] = 'Gold from every mail with money. Items stay in the mailbox.' end
    end
    local sum = {Mailer.SummaryLine(s)}
    if not s.goldOnly and s.mails > 0 then
        sum[2] = ('Items = units (stack sizes added up): %d in %s.'):format(s.units, plural(s.stacks, 'stack'))
    end
    local sk = skippedText(s.skipped)
    local notes = {}
    if sk ~= '' then notes[#notes + 1] = 'Never collected or counted: ' .. sk .. '.' end
    if s.more > 0 then notes[#notes + 1] = ('%d more on the server: they load as the mailbox empties.'):format(s.more) end
    if mode == 'alts' then
        local n = Mailer.AltCount()
        notes[#notes + 1] = n == 0 and 'No other characters on My characters yet.'
            or ('%s on My characters. A character is added when you log in to it with the addon.'):format(plural(n, 'other character'))
    end
    return lines, sum, notes, s
end

---------------------------------------------------------------------------------------------
-- The run.
---------------------------------------------------------------------------------------------
function Mailer.Collecting() return run ~= nil end
function Mailer.Taking() return run ~= nil end                -- 1.3 name
function Mailer.CollectMode() return run and run.mode or nil end
function Mailer.CollectStopping() return run ~= nil and run.stopping == true end

-- The same mail seen again: sender, subject and (moving on with the clock) its time left.
local function daysNow(rec) return rec.days and (rec.days - (clock() - rec.t) / 86400) or nil end
local function sameMail(rec, m)
    if rec.sender ~= m.sender or rec.subject ~= m.subject then return false end
    local d = daysNow(rec)
    if d and m.days then return math.abs(d - m.days) < DAY_TOL end
    return true
end
local function recordFor(r, m)
    for _, rec in ipairs(r.records) do
        if not rec.done and sameMail(rec, m) then return rec end
    end
    local rec = {sender = m.sender, subject = m.subject, days = m.days, t = clock(), gold = 0, units = 0, stacks = 0}
    r.records[#r.records + 1] = rec
    return rec
end
-- Money, or copies of one attachment (item + stack size), in the mails that look like this one.
local function measure(rec, kind, key, count)
    local total = 0
    for i = 1, (inboxSize()) do
        local m = header(i)
        if sameMail(rec, m) then
            if kind == 'money' then total = total + m.money
            else
                for _, a in ipairs(attachments(i)) do
                    if (a.id or a.name) == key and a.count == count then total = total + 1 end
                end
            end
        end
    end
    return total
end

-- Room in the bags for this stack: a free general slot, or a stack of the same item it fits on.
local function roomFor(id, count)
    if H.freeBagSlots() > 0 then return true end
    if not id then return false end
    local info = H.infoFull(id)
    local maxStack = info and tonumber(info[8]) or 1
    if maxStack <= 1 then return false end
    for _, bag in ipairs(Mailer.Bags()) do
        for slot = 1, H.numSlots(bag) do
            local it = H.slotInfo(bag, slot)
            if it and it.itemID == id and not it.locked and (it.count or 1) + count <= maxStack then return true end
        end
    end
    return false
end

local function progressCount(r)
    local done = r.full
    for _, n in pairs(r.midSkip) do done = done + n end
    return done, math.max(r.total, done)
end
function Mailer.CollectProgress()
    local r = run
    if not r then return nil end
    local done, total = progressCount(r)
    local what = r.mode == 'alts' and 'Collecting from alts' or 'Collecting all mail'
    if r.goldOnly then what = what .. ' (gold only)' end
    if r.stopping then return ('Stopping… %s: %d/%d, waiting for the mailbox.'):format(what:lower():gsub('^collecting', 'collected'), done, total) end
    return ('%s: %d/%d'):format(what, done, total)
end

local function nextStep(r)
    if run ~= r then return end
    if r.stopping then return Mailer.FinishCollect('stopped') end
    if not H.after(STEP_DELAY, function() Mailer.CollectStep(r.token) end) then Mailer.CollectStep(r.token) end
end

local function arm(r, w)
    r.token = r.token + 1
    w.token, w.waited = r.token, 0
    r.wait = w
    local function check()
        if run ~= r or r.wait ~= w then return end
        w.waited = w.waited + CHECK
        if not Mailer.CollectConfirm(w.waited) then H.after(CHECK, check) end
    end
    H.after(CHECK, check)
end

function Mailer.Collect(mode)
    mode = mode == 'alts' and 'alts' or 'all'
    if run then return false, 'Collecting is already running.' end
    if Mailer.Filling() then return false, 'Fill Mail is still attaching items.' end
    if not Mailer.mailboxOpen then return false, 'Open a mailbox first.' end
    if CursorHasItem and CursorHasItem() then return false, 'Put down the item on your cursor first.' end
    if mode == 'alts' and Mailer.AltCount() == 0 then
        return false, 'No other characters on My characters yet: log in to them with the addon, or add them under Mailer → My characters.'
    end
    local goldOnly = Mailer.GoldOnly()           -- fixed for the whole run (the switch is locked)
    local s = Mailer.InboxSummary(mode, goldOnly)
    if s.mails == 0 then
        if s.loading then return false, 'The mailbox is still loading. Try again in a moment.' end
        local msg = mode == 'alts' and 'No mail from your characters to collect.' or 'No mail to collect.'
        local sk = skippedText(s.skipped)
        if sk ~= '' then msg = msg .. ' Skipped: ' .. sk .. '.' end
        return true, msg
    end
    run = {mode = mode, goldOnly = goldOnly, token = 0, tries = 0, total = s.mails, records = {}, items = {},
        gold = 0, units = 0, stacks = 0, full = 0, midSkip = {}, startSkip = s.skipped}
    Mailer._collect = run
    Mailer.message = nil
    if Mailer.CloseMenu then Mailer.CloseMenu() end
    if Mailer.frame and Mailer.SetView then Mailer.SetView('inbox') end   -- progress and result are shown there
    Mailer.RefreshAll()
    Mailer.CollectStep(run.token)
    return true, nil, 'started'
end
function Mailer.TakeAll() return Mailer.Collect('all') end      -- 1.3 name

-- Stop: no new request. With one on its way: "Stopping…" until the mailbox answers (or gives up).
function Mailer.StopCollect()
    local r = run
    if not r or r.stopping then return false end
    r.stopping = true
    if not r.wait then Mailer.FinishCollect('stopped') else Mailer.RefreshAll() end
    return true
end
-- The Collect All button: start, or (while any run is going) Stop.
function Mailer.CollectAllClicked()
    if run then return Mailer.StopCollect() end
    local _, msg = Mailer.Collect('all')
    if msg then H.say(msg) end
end
function Mailer.CollectAltsClicked()
    if run then return false end
    local _, msg = Mailer.Collect('alts')
    if msg then H.say(msg) end
end

function Mailer.CollectStep(token)
    local r = run
    if not r or (token ~= nil and r.token ~= token) or r.wait then return end
    if r.stopping then return Mailer.FinishCollect('stopped') end
    if not Mailer.mailboxOpen then return Mailer.FinishCollect('closed') end
    if serverBusy() then                          -- another mail command (yours or the game's) is still open
        r.token = r.token + 1
        local tk = r.token
        r.busy = (r.busy or 0) + 1
        if r.busy * .2 > BUSY_LIMIT then return Mailer.FinishCollect('stuck') end
        if not H.after(.2, function() Mailer.CollectStep(tk) end) then return Mailer.FinishCollect('stuck') end
        return
    end
    r.busy = 0
    local target, rec
    for i = (inboxSize()), 1, -1 do
        local m = header(i)
        if classify(m, r.mode, r.goldOnly) == 'take' then
            local rc = recordFor(r, m)
            if not rc.skip then target, rec = m, rc; break end
        end
    end
    if not target then return Mailer.FinishCollect() end
    if target.money > 0 then
        -- the money only (never AutoLootMailItem); the last thing to take when the mail has no items
        arm(r, {kind = 'money', rec = rec, amount = target.money, last = r.goldOnly or target.count == 0,
            before = measure(rec, 'money')})
        TakeInboxMoney(target.i)
    else
        local list = attachments(target.i)
        local a = list[1]
        if not a then                             -- the header has items the inbox has not listed yet
            r.tries = r.tries + 1
            if r.tries > MAX_TRIES * 4 then return Mailer.FinishCollect('stuck') end
            local tk = r.token
            if not H.after(CHECK * 2, function() Mailer.CollectStep(tk) end) then return Mailer.FinishCollect('stuck') end
            return
        end
        if not roomFor(a.id, a.count) then return Mailer.FinishCollect('full') end
        local key = a.id or a.name
        arm(r, {kind = 'item', rec = rec, key = key, id = a.id, name = a.name, count = a.count,
            last = target.count <= 1 and #list <= 1, before = measure(rec, 'item', key, a.count)})
        TakeInboxItem(target.i, a.slot)
    end
    if Mailer.RefreshFrame then Mailer.RefreshFrame() end
end

local function credit(r, w)
    local rec = w.rec
    if w.kind == 'money' then
        r.gold, rec.gold = r.gold + w.amount, rec.gold + w.amount
    else
        r.units, r.stacks = r.units + w.count, r.stacks + 1
        rec.units, rec.stacks = rec.units + w.count, rec.stacks + 1
        r.items[w.key] = (r.items[w.key] or 0) + w.count
    end
    rec.got = true
    if w.last then rec.done = true; r.full = r.full + 1 end
end

-- Inbox / bag / money events (waited = nil) and the re-check timer (waited = seconds so far).
-- Returns true when this request is settled (confirmed, failed or given up).
function Mailer.CollectConfirm(waited)
    local r = run
    local w = r and r.wait
    if not w then return true end
    local now = measure(w.rec, w.kind, w.key, w.count)
    local taken
    if w.kind == 'money' then taken = now <= w.before - w.amount else taken = now < w.before end
    if taken then
        credit(r, w)                              -- once: the request is closed right here
        r.wait, r.tries = nil, 0
        nextStep(r)
        return true
    end
    if not waited then return false end
    local busy = serverBusy()
    if waited >= CONFIRM_TIMEOUT and (not busy or waited >= BUSY_LIMIT) then
        r.wait = nil
        r.tries = r.tries + 1
        if r.stopping then Mailer.FinishCollect('stopped')
        elseif r.tries >= MAX_TRIES then Mailer.FinishCollect('stuck')
        else nextStep(r) end
        return true
    end
    return false
end

-- A request the game refused: full bags end the run; a unique item or another refusal leaves that
-- mail (counted as skipped) and goes on; a mailbox error ends the run.
local function refused(kind)
    local r = run
    local w = r and r.wait
    if not w then return false end
    r.wait = nil
    if kind == 'full' then Mailer.FinishCollect('full'); return true end
    if kind == 'error' then Mailer.FinishCollect('error'); return true end
    w.rec.skip = kind
    r.midSkip[kind] = (r.midSkip[kind] or 0) + 1
    nextStep(r)
    return true
end
local function errIs(msg, ...)
    for i = 1, select('#', ...) do
        local g = _G[select(i, ...)]
        if type(g) == 'string' and g ~= '' and msg == g then return true end
    end
    return false
end
function Mailer.CollectEvent(event, ...)
    if not run then return end
    if event == 'UI_ERROR_MESSAGE' then
        local a, b = ...
        local msg = type(b) == 'string' and b or (type(a) == 'string' and a) or nil
        if not (msg and run.wait) then return end
        if errIs(msg, 'ERR_INV_FULL', 'ERR_BAG_FULL') then refused('full')
        elseif errIs(msg, 'ERR_ITEM_MAX_COUNT', 'ERR_ITEM_UNIQUE_EQUIPPABLE', 'ERR_TOO_MANY_SPECIAL_BAGS') then refused('unique')
        elseif errIs(msg, 'ERR_MAIL_DATABASE_ERROR') then refused('error') end
    elseif event == 'MAIL_FAILED' then
        local w = run.wait
        if not w then return end
        if w.kind == 'item' and H.freeBagSlots() == 0 then refused('full') else refused('failed') end
    elseif event == 'MAIL_INBOX_UPDATE' or event == 'MAIL_SUCCESS' or event == 'BAG_UPDATE' or event == 'BAG_UPDATE_DELAYED'
        or event == 'PLAYER_MONEY' then
        Mailer.CollectConfirm(nil)
    end
end

---------------------------------------------------------------------------------------------
-- The result: what the game confirmed, shown in the Mailer panel (Inbox) and once in the chat.
---------------------------------------------------------------------------------------------
local REASONS = {stopped = 'you pressed Stop', full = 'your bags are full', closed = 'the mailbox was closed',
    error = 'the mailbox reported an error', stuck = 'the mailbox did not answer'}
Mailer.COLLECT_REASONS = REASONS

function Mailer.FinishCollect(reason)
    local r = run
    if not r then return end
    run = nil
    Mailer._collect = nil
    local partial = 0
    for _, rec in ipairs(r.records) do if rec.got and not rec.done then partial = partial + 1 end end
    local skipped = {}
    for k, n in pairs(r.startSkip or {}) do skipped[k] = (skipped[k] or 0) + n end
    for k, n in pairs(r.midSkip) do skipped[k] = (skipped[k] or 0) + n end
    local _, total = inboxSize()
    local shown = inboxSize()
    local res = {mode = r.mode, goldOnly = r.goldOnly, reason = reason, gold = r.gold, units = r.units, stacks = r.stacks,
        full = r.full, partial = partial, skipped = skipped, more = Mailer.mailboxOpen and math.max(0, total - shown) or 0,
        t = time and time() or 0}
    Mailer.lastCollect = res
    if Mailer.WinState then Mailer.WinState().lastCollect = res end
    H.chat(Mailer.CollectChatLine(res))
    Mailer.message = Mailer.CollectStatus(res)
    Mailer.RefreshAll()
    return res
end
function Mailer.LastCollect()
    if Mailer.lastCollect then return Mailer.lastCollect end
    local w = Mailer.WinState and Mailer.WinState()
    return w and type(w.lastCollect) == 'table' and w.lastCollect or nil
end

local function modeName(res) return res.mode == 'alts' and 'Collect from Alts' or 'Collect All' end
-- The panel: title, then only the lines that have something.
function Mailer.CollectLines(res)
    if not res then return {} end
    local lines = {}
    local title = res.mode == 'alts' and 'Collected from alts' or 'Collected from all mail'
    if res.goldOnly then title = title .. ' (gold only)' end
    if res.reason then title = modeName(res) .. ': interrupted' end
    lines[#lines + 1] = title
    if res.reason then lines[#lines + 1] = ('Stopped early: %s. Partial result below.'):format(REASONS[res.reason] or res.reason) end
    if res.gold > 0 then lines[#lines + 1] = 'Gold received: ' .. Mailer.MoneyText(res.gold) end
    if res.units > 0 then
        lines[#lines + 1] = ('Items received: %s across %s'):format(plural(res.units, 'unit'), plural(res.stacks, 'stack'))
    end
    if res.full > 0 then lines[#lines + 1] = 'Messages fully collected: ' .. res.full end
    if res.partial > 0 then lines[#lines + 1] = 'Messages partly collected: ' .. res.partial end
    local sk = skippedText(res.skipped or {})
    if sk ~= '' then lines[#lines + 1] = 'Skipped: ' .. sk end
    if res.gold == 0 and res.units == 0 then lines[#lines + 1] = 'Nothing was collected.' end
    if res.goldOnly and res.gold > 0 then lines[#lines + 1] = 'Items stay in the mailbox (Gold only).' end
    if (res.more or 0) > 0 then lines[#lines + 1] = ('%d more on the server: they load as the mailbox empties.'):format(res.more) end
    return lines
end
local function gotText(res)
    local parts = {}
    if res.gold > 0 then parts[#parts + 1] = Mailer.MoneyText(res.gold) end
    if res.units > 0 then parts[#parts + 1] = plural(res.units, 'item') end
    return table.concat(parts, ', ')
end
function Mailer.CollectChatLine(res)
    local got = gotText(res)
    local line
    if got == '' then line = 'Mailer: nothing collected.'
    else line = ('Mailer: collected %s from %s.'):format(got, plural(res.full + res.partial, 'message')) end
    if res.reason then line = line .. (' %s stopped: %s.'):format(modeName(res), REASONS[res.reason] or res.reason) end
    return line
end
-- One line for the status of the Mailer frame.
function Mailer.CollectStatus(res)
    local got = gotText(res)
    local line = got == '' and ('%s: nothing collected.'):format(modeName(res)) or ('%s: %s.'):format(modeName(res), got)
    if res.reason then line = line .. ' Stopped: ' .. (REASONS[res.reason] or res.reason) .. '.' end
    return line
end

---------------------------------------------------------------------------------------------
-- Expiring mail: less than 3 days left. Shown in the Mailer panel and marked in the inbox list
-- (option, on by default). No popups.
---------------------------------------------------------------------------------------------
function Mailer.ExpiryOn() return Mailer.ModuleDB().expiryHighlight ~= false end
function Mailer.SetExpiryOn(on)
    Mailer.ModuleDB().expiryHighlight = on and true or false
    if Mailer.PaintInboxHighlight then Mailer.PaintInboxHighlight() end
    Mailer.RefreshAll()
    return true
end
function Mailer.TimeLeft(days)
    days = tonumber(days) or 0
    local mins = math.max(0, math.floor(days * 1440))
    if mins >= 1440 then return ('%dd %dh'):format(math.floor(mins / 1440), math.floor(mins % 1440 / 60)) end
    if mins >= 60 then return ('%dh %dm'):format(math.floor(mins / 60), mins % 60) end
    if mins >= 1 then return ('%dm'):format(mins) end
    return '<1m'
end
-- Mail with less than `limit` days left (all of it: COD and text mail too), soonest first.
function Mailer.ExpiringMail(limit)
    limit = limit or EXPIRY_DAYS
    local out = {}
    if not (GetInboxHeaderInfo and Mailer.mailboxOpen) then return out end
    for i = 1, (inboxSize()) do
        local m = header(i)
        if m.days and m.days < limit then
            m.deletes = InboxItemCanDelete and InboxItemCanDelete(i) and true or false
            out[#out + 1] = m
        end
    end
    table.sort(out, function(a, b) return a.days < b.days end)
    return out
end
Mailer.EXPIRY_DAYS = EXPIRY_DAYS
