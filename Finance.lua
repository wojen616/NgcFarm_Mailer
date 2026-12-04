local _, ns = ...
-- NgcFarm Mailer: Finances (data). What money this character really took out of the mailbox, what
-- of it came from Auction House sales, and what auctions came back.
--
-- Recording. Every take goes through the game's own functions (TakeInboxMoney, AutoLootMailItem,
-- TakeInboxItem): Mailer's Take All, Gold only, the game's mail window and other addons alike.
-- They are hooked (hooksecurefunc, after the call): the mail is read right then (or from the copy
-- made at the last inbox update, if the game has already emptied it) and kept as a pending take.
-- A pending money take is recorded only once it is confirmed:
--   * money: the character's money went up by at least its amount since the take (PLAYER_MONEY,
--     only increases count, shared in order between pending takes; never every money change);
--   * inbox: one mail fewer with exactly the same sender, subject, money, COD and attachments.
-- Both together confirm; money alone only while the inbox cannot be read (mailbox closed); no
-- confirmation within 30 s drops the take. A repeated click on the same mail never gets money of
-- its own, so it is dropped; two real sales that look alike each get their own money and their own
-- disappearing mail, so both count. No mail index is ever kept as an identity, nothing is recorded
-- from just reading the inbox, and old mail is never imported.
--
-- Classification (the client has no "this is AH mail" flag):
--   * ah_sale: an auction invoice of type "seller" (players cannot make one), or a system mail
--     (no Reply, not GM, not returned) from a known Auction House sender whose subject matches the
--     client's own (localised) "Auction successful" template;
--   * ah_refund (outbid: your bid back), cod (a COD payment), returned (your own mail back),
--     system (other system mail), player (a player you do not have): other inflows;
--   * transfer: player mail from one of your own characters (any character that ran Mailer on
--     this account, same realm);
--   * unknown: anything that does not fit; you can mark it as transfer or other income, undo
--     restores it (the original kind is kept);
--   * expired / cancelled auctions: counted when their items are taken (no money).
-- The amount of an AH sale is the money the mail paid: sale price minus the AH cut plus your deposit
-- back, all already settled by the game. With an invoice, price / cut / deposit are kept too.
-- Item and quantity come from the invoice (item name, count), the item id only when that exact
-- name resolves to an item; a subject is used for the item only when it is exactly an item name.
-- Otherwise the sale stays "not assigned to an item".
--
-- Time: realm (server) time, from GetGameTime against the server clock, rounded to 15 minutes;
-- local time only when the client does not tell. Days run from 00:00 to 24:00 realm time.
--
-- Saved: NgcFarmDB.modules.mailer.finance = {schema, chars = {["Name-Realm"] = {since, realm,
-- faction, seq, tx = {...}, days = {[day] = {...}}, goal}}, ahSenders, ui}. Amounts in copper.
-- Detailed operations 90 days, daily totals 400 days.
local Mailer = ns.Mailer
local F = {SCHEMA = 1, DETAIL_DAYS = 90, DAY_KEEP = 400, TX_MAX = 20000, FORECAST_MIN = 7, FORECAST_BASE = 28,
    DROP_AFTER = 30}
ns.Finance = F
Mailer.Finance = F
F.version = 0                                       -- bumps on every data change (UI caches by it)

local floor = math.floor
local function num(v)
    if issecretvalue and issecretvalue(v) then return nil end
    return type(v) == 'number' and v or tonumber(v)
end
local function str(v)
    if issecretvalue and issecretvalue(v) then return nil end
    return type(v) == 'string' and v or nil
end
local function trim(s) return type(s) == 'string' and (s:gsub('^%s+', ''):gsub('%s+$', '')) or '' end
local function now() return num(GetServerTime and GetServerTime()) or num(time and time()) or 0 end
local function clock() return num(GetTime and GetTime()) or now() end

---------------------------------------------------------------------------------------------
-- Calendar arithmetic on day numbers (days since 1970-01-01), no time zones involved.
---------------------------------------------------------------------------------------------
local function daysFromCivil(y, m, d)
    if m <= 2 then y = y - 1 end
    local era = floor(y / 400)
    local yoe = y - era * 400
    local mp = (m + 9) % 12
    local doy = floor((153 * mp + 2) / 5) + d - 1
    local doe = yoe * 365 + floor(yoe / 4) - floor(yoe / 100) + doy
    return era * 146097 + doe - 719468
end
local function civilFromDays(z)
    z = z + 719468
    local era = floor(z / 146097)
    local doe = z - era * 146097
    local yoe = floor((doe - floor(doe / 1460) + floor(doe / 36524) - floor(doe / 146096)) / 365)
    local y = yoe + era * 400
    local doy = doe - (365 * yoe + floor(yoe / 4) - floor(yoe / 100))
    local mp = floor((5 * doy + 2) / 153)
    local d = doy - floor((153 * mp + 2) / 5) + 1
    local m = mp < 10 and mp + 3 or mp - 9
    if m <= 2 then y = y + 1 end
    return y, m, d
end
F.DaysFromCivil, F.CivilFromDays = daysFromCivil, civilFromDays
function F.Weekday(day) return (day + 3) % 7 end   -- 0 = Monday (1970-01-01 was a Thursday)
function F.WeekStart(day) return day - F.Weekday(day) end
function F.MonthRange(day)
    local y, m = civilFromDays(day)
    local first = daysFromCivil(y, m, 1)
    local ny, nm = y, m + 1
    if nm > 12 then ny, nm = y + 1, 1 end
    return first, daysFromCivil(ny, nm, 1) - 1
end
local WEEKDAYS = {'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'}
function F.DayLabel(day, withYear, withWeekday)
    local y, m, d = civilFromDays(day)
    local s = withYear and ('%02d.%02d.%04d'):format(d, m, y) or ('%02d.%02d'):format(d, m)
    if withWeekday then s = WEEKDAYS[F.Weekday(day) + 1] .. ' ' .. s end
    return s
end
-- "29.11.2026" / "2026-11-29" / "29.11" (this year) -> day number, or nil.
function F.ParseDay(text, today)
    local s = trim(text)
    local y, m, d = s:match('^(%d%d%d%d)%-(%d%d?)%-(%d%d?)$')
    if not y then d, m, y = s:match('^(%d%d?)%.(%d%d?)%.(%d%d%d%d)$') end
    if not y then
        d, m = s:match('^(%d%d?)%.(%d%d?)%.?$')
        if d and today then y = civilFromDays(today) end
    end
    y, m, d = tonumber(y), tonumber(m), tonumber(d)
    if not (y and m and d) or m < 1 or m > 12 or d < 1 or d > 31 then return nil end
    local day = daysFromCivil(y, m, d)
    local cy, cm = civilFromDays(day)
    if cy ~= y or cm ~= m then return nil end           -- 31.02. and the like
    return day
end

-- Seconds to add to the server clock (UTC) to get realm time; and what it is: 'realm' or 'local'.
function F.Offset()
    local t = now()
    if GetGameTime then
        local h, mi = GetGameTime()
        h, mi = num(h), num(mi)
        if h and mi then
            local diff = h * 60 + mi - floor(t / 60) % 1440
            while diff > 840 do diff = diff - 1440 end
            while diff <= -720 do diff = diff + 1440 end
            return floor(diff / 15 + .5) * 15 * 60, 'realm'
        end
    end
    local fmt = date or (os and os.date)
    local l, u = fmt and fmt('*t', t), fmt and fmt('!*t', t)
    if type(l) == 'table' and type(u) == 'table' then
        local diff = (daysFromCivil(l.year, l.month, l.day) - daysFromCivil(u.year, u.month, u.day)) * 1440
            + (l.hour - u.hour) * 60 + (l.min - u.min)
        return floor(diff / 15 + .5) * 15 * 60, 'local'
    end
    return 0, 'local'
end
-- Day number and hour (realm time) of a server timestamp.
function F.DayOf(t, offset)
    local s = t + (offset or F.Offset())
    return floor(s / 86400), floor(s % 86400 / 3600)
end
function F.Today() return (F.DayOf(now())) end
function F.DayStart(day, offset) return day * 86400 - (offset or F.Offset()) end
function F.TimeLabel(t, offset, withDate)
    local s = t + (offset or F.Offset())
    local day = floor(s / 86400)
    local hm = ('%02d:%02d'):format(floor(s % 86400 / 3600), floor(s % 3600 / 60))
    return withDate and (F.DayLabel(day, true) .. ' ' .. hm) or hm
end

---------------------------------------------------------------------------------------------
-- Saved data
---------------------------------------------------------------------------------------------
-- Records are kept per character under a stable key (Mailer.CharKey): "First-Surname" on WoW
-- Forever, "Name-Realm" on realm servers. Never per recipient profile.
local function charKey() return Mailer.CharKey() end
F.CharKey = charKey

local function migrate(f)
    if type(f.chars) ~= 'table' then f.chars = {} end
    if type(f.ahSenders) ~= 'table' then f.ahSenders = {} end
    if type(f.ui) ~= 'table' then f.ui = {} end
    if type(f.names) ~= 'table' then f.names = {} end
    local schema = num(f.schema) or 0
    F.newer = schema > F.SCHEMA                          -- written by a newer Mailer: read it, add nothing
    if schema < 1 then
        -- schema 1 is the first one: nothing older to convert, only broken parts dropped.
        for key, c in pairs(f.chars) do
            if type(c) ~= 'table' or type(key) ~= 'string' then f.chars[key] = nil end
        end
        f.schema = 1
    end
    for _, c in pairs(f.chars) do
        if type(c.tx) ~= 'table' then c.tx = {} end
        if type(c.days) ~= 'table' then c.days = {} end
        c.seq = num(c.seq) or 0
    end
end
function F.DB()
    local m = Mailer.ModuleDB()
    local f = m.finance
    if type(f) ~= 'table' then f = {schema = F.SCHEMA}; m.finance = f end
    if f ~= F._migrated then migrate(f); F._migrated = f end
    return f
end
-- This character's record (created on first use: collection starts then).
function F.Char(key)
    key = key or charKey()
    if not key then return nil end
    local f = F.DB()
    local c = f.chars[key]
    if type(c) ~= 'table' and key == charKey() then c = F.AdoptLegacy(f, key) end
    if type(c) ~= 'table' then
        c = {since = now(), seq = 0, tx = {}, days = {}}
        f.chars[key] = c
        F.version = F.version + 1
    end
    if type(c.tx) ~= 'table' then c.tx = {} end
    if type(c.days) ~= 'table' then c.days = {} end
    if key == charKey() then
        local me = Mailer.Identity()
        c.realm = Mailer.Realm()
        if me then c.id = Mailer.NameId(me.surname and (me.first .. me.surname) or me.first, me.realm); c.name = me.full end
        local faction = UnitFactionGroup and str(UnitFactionGroup('player'))
        if faction and faction ~= '' and faction ~= 'Neutral' then c.faction = faction end
    end
    return c, key
end

-- Before 0.9.0 the key was "Name-<realm>": on WoW Forever (no realms) "Ada-", the same for "Ada
-- Stone" and "Ada Bank". Such an old record moves to the new key of only one character: the one
-- that logs in first with that first name, unless a recipient profile names another character
-- with that first name (old records are mostly the banker's: then only that one takes it).
-- The others start their own record; old operations are never split or copied.
function F.AdoptLegacy(f, key)
    local me = Mailer.Identity()
    if not (me and me.legacyKey ~= key) then return nil end
    local old = f.chars[me.legacyKey]
    if type(old) ~= 'table' or old.adoptedBy then return nil end
    if me.surname then
        local first = me.first:lower()
        local mine = me.full:lower()
        for _, p in ipairs(Mailer.Profiles()) do
            local c = p.character and p.character:lower()
            if c and c ~= mine and c:match('^(%S+)') == first and c:find(' ') then return nil end   -- for that one
        end
    end
    f.chars[me.legacyKey] = nil
    old.adoptedFrom = me.legacyKey
    f.chars[key] = old
    F.version = F.version + 1
    return old
end
-- A character this account has a finance record for, by Mailer.NameId (faction, realm).
function Mailer.KnownCharacter(id)
    if not id then return nil end
    for _, c in pairs(F.DB().chars) do if type(c) == 'table' and c.id == id then return c end end
    return nil
end

-- Characters of the chosen scope: this one, or every character with data on this realm and
-- faction (each Auction House is a market of its own).
function F.ScopeChars(scope)
    local mine, myKey = F.Char()
    if not mine then return {} end
    local out = {{key = myKey, c = mine}}
    if scope ~= 'realm' then return out end
    for key, c in pairs(F.DB().chars) do
        if key ~= myKey and type(c) == 'table' and c.realm == mine.realm and (c.faction == nil or mine.faction == nil or c.faction == mine.faction)
            and (next(c.tx) ~= nil or next(c.days) ~= nil) then
            out[#out + 1] = {key = key, c = c}
        end
    end
    table.sort(out, function(a, b) return a.key == myKey or (b.key ~= myKey and a.key < b.key) end)
    return out
end
function F.RealmCharCount()
    return #F.ScopeChars('realm')
end

---------------------------------------------------------------------------------------------
-- Kinds and groups
---------------------------------------------------------------------------------------------
F.KINDS = {
    ah_sale = {group = 'ah', label = 'AH sale'},
    ah_refund = {group = 'other', label = 'AH bid refund'},
    cod = {group = 'other', label = 'COD payment'},
    returned = {group = 'other', label = 'Returned mail'},
    system = {group = 'other', label = 'System mail'},
    player = {group = 'other', label = 'Player mail'},
    transfer = {group = 'transfer', label = 'Transfer (own character)'},
    unknown = {group = 'unknown', label = 'Unknown source'},
    expired = {group = 'returns', label = 'Expired auction'},
    cancelled = {group = 'returns', label = 'Cancelled auction'},
}
F.GROUPS = {ah = 'AH sales', other = 'Other inflows', transfer = 'Transfers', unknown = 'Unknown source',
    returns = 'Auctions back'}
-- What you may mark a mail as (only these kinds can be marked).
F.MARKABLE = {unknown = true, player = true, system = true}
function F.Effective(tx) return tx.cls or tx.k end
function F.Group(tx)
    local k = F.Effective(tx)
    if k == 'other' then return 'other' end
    return (F.KINDS[k] or F.KINDS.unknown).group
end
function F.KindLabel(tx)
    if tx.cls == 'transfer' then return 'Transfer (marked by you)' end
    if tx.cls == 'other' then return 'Other income (marked by you)' end
    return (F.KINDS[tx.k] or F.KINDS.unknown).label
end

---------------------------------------------------------------------------------------------
-- Mail recognition (from the 0.6.0 Auction House filters)
---------------------------------------------------------------------------------------------
local AH_SUBJECTS = {           -- kind -> GlobalStrings name (read when used: the client's language)
    {'expired', 'AUCTION_EXPIRED_MAIL_SUBJECT'}, {'cancelled', 'AUCTION_REMOVED_MAIL_SUBJECT'},
    {'sold', 'AUCTION_SOLD_MAIL_SUBJECT'}, {'won', 'AUCTION_WON_MAIL_SUBJECT'},
    {'outbid', 'AUCTION_OUTBID_MAIL_SUBJECT'}, {'pending', 'AUCTION_INVOICE_MAIL_SUBJECT'},
    {'cod', 'COD_PAYMENT'},
}
local AH_SENDERS = {
    enUS = {['Alliance Auction House'] = true, ['Horde Auction House'] = true, ['Blackwater Auction House'] = true},
}
AH_SENDERS.enGB = AH_SENDERS.enUS
local INVOICE_KIND = {seller = 'sold', buyer = 'won', seller_temp_invoice = 'pending'}
local LEARNED_MAX = 12

local patternCache = {}
local function subjectPattern(fmt)
    if type(fmt) ~= 'string' or fmt == '' then return nil end
    local p = patternCache[fmt]
    if p == nil then
        local s = fmt:gsub('%%%d%$s', '\1'):gsub('%%s', '\1')
        if s:find('%%') or not s:find('\1') then
            p = false
        else
            p = '^' .. s:gsub('[%^%$%(%)%.%[%]%*%+%-%?]', '%%%0'):gsub('\1', '(.+)') .. '$'
        end
        patternCache[fmt] = p
    end
    return p or nil
end
-- Subject -> kind and the text in place of %s (the item name), or nil ('ambiguous' when two fit).
function F.SubjectKind(subject)
    if type(subject) ~= 'string' or subject == '' then return nil end
    local found, capture
    for _, t in ipairs(AH_SUBJECTS) do
        local p = subjectPattern(_G[t[2]])
        local c = p and subject:match(p)
        if c then
            if found then return nil, 'ambiguous' end
            found, capture = t[1], c
        end
    end
    return found, capture
end
function F.IsAuctionSender(sender)
    if type(sender) ~= 'string' or sender == '' then return false end
    local locale = GetLocale and GetLocale() or 'enUS'
    if (AH_SENDERS[locale] or {})[sender] or AH_SENDERS.enUS[sender] then return true end
    return F.DB().ahSenders[sender] == true
end
local function learnSender(sender)
    local learned = F.DB().ahSenders
    if learned[sender] then return end
    local n = 0
    for _ in pairs(learned) do n = n + 1 end
    if n < LEARNED_MAX then learned[sender] = true end
end

-- Own characters: everyone with Mailer data on this account (settings or finances).
function F.IsOwnCharacter(sender)
    if type(sender) ~= 'string' or sender == '' then return false end
    local me = charKey()
    local function check(key) return key ~= me and Mailer.SameCharacter(sender, key) end
    for key in pairs(Mailer.ModuleDB().chars or {}) do if check(key) then return true end end
    for key in pairs(F.DB().chars) do if check(key) then return true end end
    local id = Mailer.NameId(sender, not sender:find('%-') and Mailer.Realm() or nil)
    local known = Mailer.KnownCharacter(id)
    local me = Mailer.Identity()
    return known ~= nil and not (me and known.id == Mailer.NameId(me.full, me.realm))
end

-- Exact item name -> item id, only when the client knows an item with exactly that name.
local resolved = {}
-- Names the game has told us belong to an item id (bag slots, mail attachments, items sent to the
-- banker): an invoice only names the item, and GetItemInfo(name) works only for items in the cache.
local NAMES_MAX = 3000
local wanted = {}                   -- item ids asked from the server, to learn their names
function F.LearnName(name, id)
    id = num(id)
    if type(name) ~= 'string' or name == '' or not id or name:find('^item %d') then return end
    local names = F.DB().names
    if names[name] == id then resolved[name] = id; return end
    local n = 0
    if names[name] == nil then for _ in pairs(names) do n = n + 1 end end
    if n < NAMES_MAX then names[name] = id end
    if resolved[name] ~= id then
        resolved[name] = id
        F.version = F.version + 1                 -- a ranking row may now get its icon
        F.SoonChanged()
    end
end
local learnedHistory = false
-- Once per session: the items Mailer sent to the banker and the ignored items (account-wide).
function F.LearnKnownItems()
    if learnedHistory then return end
    learnedHistory = true
    local m = Mailer.ModuleDB()
    local ids = {}
    for _, e in ipairs(type(m.history) == 'table' and m.history or {}) do
        if type(e.items) == 'table' then for id in pairs(e.items) do ids[id] = true end end
    end
    for _, c in pairs(m.chars or {}) do
        if type(c) == 'table' and type(c.ignored) == 'table' then for id in pairs(c.ignored) do ids[id] = true end end
    end
    for _, p in ipairs(Mailer.Profiles()) do for id in pairs(p.ignored) do ids[id] = true end end
    for key in pairs(ids) do
        local id = num(key)
        local name = id and GetItemInfo and GetItemInfo(id)
        if name then F.LearnName(name, id)
        elseif id then
            wanted[id] = true
            if C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, id) end
        end
    end
end
function F.ItemInfoReceived(id)
    id = num(id)
    if not (id and wanted[id]) then return end
    local name = GetItemInfo and GetItemInfo(id)
    if name then wanted[id] = nil; F.LearnName(name, id) end
end
local soon = false
function F.SoonChanged()
    if soon then return end
    if not (C_Timer and C_Timer.After) then if F.OnChange then F.OnChange() end; return end
    soon = true
    C_Timer.After(.5, function() soon = false; if F.OnChange then F.OnChange() end end)
end

function F.ResolveItem(name)
    if type(name) ~= 'string' or name == '' then return nil end
    if resolved[name] then return resolved[name] end
    local known = num(F.DB().names[name])
    if known then resolved[name] = known; return known end
    if not GetItemInfo then return nil end
    local ok, n, link = pcall(GetItemInfo, name)
    if ok and n == name and type(link) == 'string' then
        local id = tonumber(link:match('item:(%d+)'))
        if id then resolved[name] = id end
        return id
    end
    return nil
end

local function readItems(i, count)
    local items = {}
    if count <= 0 or not GetInboxItem then return items end
    for a = 1, ATTACHMENTS_MAX_RECEIVE or 16 do
        local r = {pcall(GetInboxItem, i, a)}
        local name = r[1] and str(r[2])
        if name then
            -- name, itemID, texture, count, ... (current clients) or name, texture, count, ... (older)
            local link = GetInboxItemLink and str(select(2, pcall(GetInboxItemLink, i, a)))
            local linkID = link and tonumber(link:match('item:(%d+)'))
            local modern
            if linkID then modern = num(r[3]) == linkID else modern = num(r[3]) ~= nil and num(r[5]) ~= nil end
            local n = modern and num(r[5]) or (not modern and num(r[4])) or nil
            items[#items + 1] = {a = a, name = name, id = linkID or (modern and num(r[3])) or nil, count = n and n > 0 and n or nil}
            if linkID then F.LearnName(name, linkID) end
        end
    end
    return items
end

-- Everything Finances needs from mail i, read before the take can change it.
function F.ReadMail(i, withItems)
    if not GetInboxHeaderInfo then return nil end
    local r = {pcall(GetInboxHeaderInfo, i)}
    if not r[1] then return nil end
    local sender, subject = str(r[4]), str(r[5])
    if sender == nil and subject == nil and r[6] == nil then return nil end
    local canReply = r[13]                     -- true / false; anything else: the client does not say
    if canReply ~= true and canReply ~= false then canReply = nil end
    local mail = {sender = sender, subject = subject, money = num(r[6]) or 0, cod = num(r[7]) or 0,
        count = num(r[9]) or 0, returned = r[11] and true or false, canReply = canReply, gm = r[14] and true or false}
    if GetInboxInvoiceInfo then
        local v = {pcall(GetInboxInvoiceInfo, i)}
        local kind = v[1] and str(v[2])
        if kind then
            local count = num(v[12])
            mail.invoice = {type = kind, item = str(v[3]), bid = num(v[5]), buyout = num(v[6]), deposit = num(v[7]),
                cut = num(v[8]), count = count and count > 0 and count or nil}
        end
    end
    mail.fp = table.concat({sender or '?', subject or '?', mail.money, mail.cod, mail.count, tostring(mail.returned)}, '\031')
    if withItems then mail.items = readItems(i, mail.count) end
    return mail
end

-- Kind of a mail and how sure: kind, source ('invoice', 'subject', 'sender', 'flags', 'none'), item
-- name (from the invoice or an exact subject), quantity when known.
function F.Classify(mail)
    if not mail then return 'unknown', 'none' end
    local system = not mail.gm and not mail.returned and mail.canReply == false
    local inv = mail.invoice
    if inv and system and INVOICE_KIND[inv.type] and type(mail.sender) == 'string' then learnSender(mail.sender) end
    local subjectKind, capture = F.SubjectKind(mail.subject)
    if mail.returned then return 'returned', 'flags' end
    if mail.gm then return 'system', 'flags' end
    if inv and inv.type == 'seller' and mail.canReply ~= true then
        return 'ah_sale', 'invoice', inv.item, inv.count
    end
    if mail.canReply == true then
        if F.IsOwnCharacter(mail.sender) then return 'transfer', 'sender' end
        if subjectKind == 'cod' then return 'cod', 'subject', capture end
        return 'player', 'sender'
    end
    if system then
        local ah = F.IsAuctionSender(mail.sender)
        if ah and subjectKind == 'sold' then
            local id = F.ResolveItem(capture)
            return 'ah_sale', 'subject', id and capture or nil, nil
        end
        if ah and subjectKind == 'outbid' then return 'ah_refund', 'subject' end
        if ah and subjectKind == 'expired' then return 'expired', 'subject', capture end
        if ah and subjectKind == 'cancelled' then return 'cancelled', 'subject', capture end
        if subjectKind == 'cod' then return 'cod', 'subject', capture end
        if subjectKind then return 'unknown', 'none' end       -- an AH subject from an unknown sender
        if not ah then return 'system', 'flags' end
    end
    return 'unknown', 'none'
end

---------------------------------------------------------------------------------------------
-- Inbox copy (at each inbox update), pending takes, confirmation
---------------------------------------------------------------------------------------------
local copy = {}                 -- index -> mail, as of the last MAIL_INBOX_UPDATE
local pending = {}              -- takes waiting for their money / disappearing mail
local credit, lastMoney = 0, nil
local mailboxOpen = false
F._pending = pending

function F.CopyInbox()
    copy = {}
    if not (mailboxOpen and GetInboxNumItems) then return end
    for i = 1, num(GetInboxNumItems()) or 0 do
        local mail = F.ReadMail(i)
        if mail then
            local kind = F.Classify(mail)
            if kind == 'expired' or kind == 'cancelled' then mail.items = readItems(i, mail.count) end
            copy[i] = mail
        end
    end
end
local function fpCount(fp)
    if not (mailboxOpen and GetInboxNumItems) then return nil end
    local n = 0
    for i = 1, num(GetInboxNumItems()) or 0 do
        local m = F.ReadMail(i)
        if m and m.fp == fp then n = n + 1 end
    end
    return n
end

-- The mail the caller meant by index i: the copy from the last inbox update when it holds what was
-- asked for (the caller saw that inbox; the game may already have emptied or moved the mail),
-- otherwise the mail there now.
local function has(m, what) return m and (what == 'money' and m.money > 0 or what == 'items' and m.count > 0) or false end
local function mailAt(i, what)
    local old = copy[i]
    if has(old, what) then
        if old.items == nil then
            local live = F.ReadMail(i, true)
            if live and live.fp == old.fp then old.items = live.items end
        end
        return old, true
    end
    return F.ReadMail(i, true), false
end
local function copyCount(fp)
    local n = 0
    for _, m in pairs(copy) do if m.fp == fp then n = n + 1 end end
    return n
end

local function money() return num(GetMoney and GetMoney()) end

local function addPending(i, what, attachment)
    if not mailboxOpen then return end
    local mail, fromCopy = mailAt(i, what)
    if not mail or mail.cod > 0 then return end
    local kind, src, itemName, qty = F.Classify(mail)
    -- n0: mails that look exactly like it before the take (the copy when the game already emptied it)
    local p = {mail = mail, kind = kind, src = src, itemName = itemName, qty = qty, at = clock(), what = what,
        n0 = fromCopy and copyCount(mail.fp) or fpCount(mail.fp) or 1}
    if what == 'money' then
        if mail.money <= 0 then return end
        p.amount = mail.money
    else
        if kind ~= 'expired' and kind ~= 'cancelled' then return end      -- only auctions coming back count
        local items = mail.items or {}
        local it = items[1]
        if attachment then for _, x in ipairs(items) do if x.a == attachment then it = x end end end
        if not it then return end
        p.item = it
    end
    if #pending == 0 then credit, lastMoney = 0, money() end
    pending[#pending + 1] = p
    F.ScheduleCheck()
end

function F.OnTakeMoney(i) addPending(i, 'money') end
function F.OnTakeItem(i, a) addPending(i, 'items', a) end
function F.OnAutoLoot(i)
    local mail = mailAt(i, 'money')
    if mail and mail.money > 0 then addPending(i, 'money') end
    if mail and mail.count > 0 then addPending(i, 'items') end
end

function F.OnMoney()
    local m = money()
    if not m then return end
    if lastMoney and m > lastMoney and #pending > 0 then credit = credit + (m - lastMoney) end
    lastMoney = m
    F.Check()
end

local function record(p, how)
    if F.newer then return end
    local c = F.Char()
    if not c then return end
    local t = now()
    local offset = F.Offset()
    local day, hour = F.DayOf(t, offset)
    c.seq = (c.seq or 0) + 1
    local tx = {id = c.seq, t = t, d = day, h = hour, k = p.kind, src = p.src, conf = how}
    local mail = p.mail
    if p.what == 'money' then
        tx.a = p.amount
        if p.kind == 'ah_sale' then
            local name = p.itemName
            tx.name = name
            tx.item = F.ResolveItem(name)
            tx.qty = p.qty
            local inv = mail.invoice
            if inv and p.src == 'invoice' then tx.sale, tx.cut, tx.dep = inv.bid, inv.cut, inv.deposit end
        elseif p.kind ~= 'ah_refund' then
            tx.from = mail.sender                         -- who sent it (never the text of a mail)
        end
    else
        tx.a = 0
        tx.name = p.item.name or p.itemName
        tx.item = p.item.id or F.ResolveItem(tx.name)
        tx.qty = p.item.count
    end
    c.tx[#c.tx + 1] = tx
    F.RollDay(c, day)
    F.version = F.version + 1
    return tx
end

-- Pending takes: confirmed (money + inbox, or money alone after a while), dropped after 30 s.
function F.Check()
    if #pending == 0 then credit = 0; return end
    local t = clock()
    local counts = {}
    local function evidence(p)
        if not mailboxOpen then return nil end
        if counts[p.mail.fp] == nil then counts[p.mail.fp] = fpCount(p.mail.fp) or false end
        local n = counts[p.mail.fp]
        if n == false then return nil end
        return n < p.n0
    end
    local changed = false
    local i = 1
    while i <= #pending do
        local p = pending[i]
        local age = t - p.at
        local done, how
        if p.what == 'money' then
            if credit >= p.amount then
                local ev = evidence(p)
                if ev then done, how = true, 'mail'
                elseif ev == nil then done, how = true, 'money' end     -- inbox not readable (mailbox closed)
            end
        else
            if evidence(p) then done, how = true, 'mail' end
        end
        if done then
            table.remove(pending, i)
            if p.what == 'money' then credit = credit - p.amount end
            -- takes of a mail that looks the same: one such mail fewer is now spoken for; a take left with
            -- none (a second click on the same mail, a retry) can never be confirmed: gone at once
            for j = #pending, 1, -1 do
                local q = pending[j]
                if q.mail.fp == p.mail.fp then
                    q.n0 = q.n0 - 1
                    if q.n0 <= 0 then table.remove(pending, j); if j < i then i = i - 1 end end
                end
            end
            counts = {}
            record(p, how)
            changed = true
        elseif age >= F.DROP_AFTER then
            table.remove(pending, i)
            F.dropped = (F.dropped or 0) + 1
        else
            i = i + 1
        end
    end
    if #pending == 0 then credit = 0 end
    if changed and F.OnChange then F.OnChange() end
end

local ticking = false
function F.ScheduleCheck()
    if ticking or not (C_Timer and C_Timer.After) then return end
    ticking = true
    local function tick()
        F.Check()
        if #pending > 0 then C_Timer.After(1, tick) else ticking = false end
    end
    C_Timer.After(1, tick)
end

function F.MailShow() mailboxOpen = true; F.Char(); F.CopyInbox() end
function F.MailClosed() mailboxOpen = false; copy = {}; F.Check() end
function F.InboxUpdate() F.CopyInbox(); F.Check() end
function F.IsMailboxOpen() return mailboxOpen end

---------------------------------------------------------------------------------------------
-- Daily totals, retention, marking
---------------------------------------------------------------------------------------------
local function emptyDay() return {ah = 0, ahN = 0, ahQ = 0, tr = 0, ot = 0, un = 0, ex = 0, ca = 0} end
F.EmptyDay = emptyDay
local function addTo(d, tx)
    local g, a = F.Group(tx), tx.a or 0
    if g == 'ah' then d.ah, d.ahN, d.ahQ = d.ah + a, d.ahN + 1, d.ahQ + (tx.qty or 0)
    elseif g == 'transfer' then d.tr = d.tr + a
    elseif g == 'other' then d.ot = d.ot + a
    elseif g == 'returns' then if tx.k == 'cancelled' then d.ca = d.ca + 1 else d.ex = d.ex + 1 end
    else d.un = d.un + a end
end
-- A day's totals again from its operations (after a new one or a change of class).
function F.RollDay(c, day)
    local d = emptyDay()
    for _, tx in ipairs(c.tx) do if tx.d == day then addTo(d, tx) end end
    c.days[day] = d
end

function F.Prune(c, today)
    today = today or F.Today()
    local kept, cut = {}, today - F.DETAIL_DAYS
    for _, tx in ipairs(c.tx) do if tx.d >= cut then kept[#kept + 1] = tx end end
    -- safety cap: whole oldest days go first (a day keeps all its operations or none)
    while #kept > F.TX_MAX do
        local first = kept[1].d
        local rest = {}
        for _, tx in ipairs(kept) do if tx.d ~= first then rest[#rest + 1] = tx end end
        kept = rest
    end
    local changed = #kept ~= #c.tx
    c.tx = kept
    for day in pairs(c.days) do
        if type(day) ~= 'number' or day < today - F.DAY_KEEP then c.days[day] = nil; changed = true end
    end
    if changed then F.version = F.version + 1 end
end
function F.PruneAll()
    local today = F.Today()
    for _, c in pairs(F.DB().chars) do if type(c) == 'table' then F.Prune(c, today) end end
end

function F.FindTx(key, id)
    local c = F.DB().chars[key]
    if not c then return nil end
    for _, tx in ipairs(c.tx) do if tx.id == id then return tx, c end end
end
-- Mark an operation as 'transfer' or 'other' (nil: back to what it was recognised as).
function F.Mark(key, id, cls)
    local tx, c = F.FindTx(key, id)
    if not tx or not F.MARKABLE[tx.k] then return false end
    if cls ~= nil and cls ~= 'transfer' and cls ~= 'other' then return false end
    tx.cls = cls
    F.RollDay(c, tx.d)
    F.version = F.version + 1
    if F.OnChange then F.OnChange() end
    return true
end

---------------------------------------------------------------------------------------------
-- Reports
---------------------------------------------------------------------------------------------
local DAY_KEYS = {'ah', 'ahN', 'ahQ', 'tr', 'ot', 'un', 'ex', 'ca'}
local function addDay(a, b) for _, k in ipairs(DAY_KEYS) do a[k] = (a[k] or 0) + (b[k] or 0) end end
local function sumDay(chars, day)
    local d = emptyDay()
    for _, s in ipairs(chars) do
        local x = s.c.days[day]
        if x then addDay(d, x) end
    end
    return d
end

-- Period: 'today', '7d', '30d' or 'custom' (from / to day numbers) -> first and last day.
function F.PeriodDays(period, today, from, to)
    if period == 'today' then return today, today end
    if period == '30d' then return today - 29, today end
    if period == 'custom' and from and to then
        if from > to then from, to = to, from end
        return from, math.min(to, today)
    end
    return today - 6, today
end

-- AH sales in [t0, t1] (server time) from the detailed operations.
local function ahBetween(chars, t0, t1)
    local sum, n = 0, 0
    for _, s in ipairs(chars) do
        for _, tx in ipairs(s.c.tx) do
            if tx.t >= t0 and tx.t <= t1 and F.Group(tx) == 'ah' then sum, n = sum + (tx.a or 0), n + 1 end
        end
    end
    return sum, n
end

function F.Report(opts)
    opts = opts or {}
    F.LearnKnownItems()
    local chars = F.ScopeChars(opts.scope)
    local tNow = opts.now or now()
    local offset = F.Offset()
    local today, hourNow = F.DayOf(tNow, offset)
    local from, to = F.PeriodDays(opts.period, today, opts.from, opts.to)
    local r = {period = opts.period or '7d', from = from, to = to, today = today, offset = offset, chars = chars,
        scope = opts.scope == 'realm' and 'realm' or 'char'}
    r.timeKind = select(2, F.Offset())
    -- collection start: the earliest start in the scope (each character from its own)
    local sinceT
    for _, s in ipairs(chars) do if s.c.since and (not sinceT or s.c.since < sinceT) then sinceT = s.c.since end end
    r.since = sinceT
    r.sinceDay = sinceT and F.DayOf(sinceT, offset) or today
    local any = false
    for _, s in ipairs(chars) do if next(s.c.tx) or next(s.c.days) then any = true end end
    r.empty = not any

    -- buckets
    local buckets = {}
    local tot = emptyDay()
    if r.period == 'today' then
        r.unit = 'hour'
        local hours = {}
        for h = 0, 23 do hours[h] = emptyDay() end
        for _, s in ipairs(chars) do
            for _, tx in ipairs(s.c.tx) do if tx.d == today then addTo(hours[tx.h or 0], tx) end end
        end
        local sinceHour = r.sinceDay == today and select(2, F.DayOf(sinceT, offset)) or -1
        for h = 0, 23 do
            local b = hours[h]
            b.label = ('%02d:00'):format(h)
            b.hour, b.day = h, today
            if h > hourNow then b.future = true
            elseif h < sinceHour then b.nodata = true
            elseif h == hourNow then b.partial = true end
            buckets[#buckets + 1] = b
        end
        tot = sumDay(chars, today)
    else
        local span = to - from + 1
        local week = span > 62
        r.unit = week and 'week' or 'day'
        local d = from
        while d <= to do
            local last = week and math.min(to, F.WeekStart(d) + 6) or d
            local b = emptyDay()
            for x = d, last do addDay(b, sumDay(chars, x)) end
            b.day, b.last = d, last
            b.label = week and (F.DayLabel(d) .. '–' .. F.DayLabel(last)) or F.DayLabel(d, false, span <= 7)
            if last < r.sinceDay then b.nodata = true
            elseif d <= r.sinceDay and r.sinceDay <= last and r.sinceDay > from then b.partialStart = true end
            if last >= today then b.partial = true end
            addDay(tot, b)
            buckets[#buckets + 1] = b
            d = last + 1
        end
        -- nodata buckets carry nothing; drop the stray zeros so totals stay honest
    end
    r.buckets = buckets
    r.totals = tot
    r.received = tot.ah + tot.tr + tot.ot + tot.un
    r.detailFrom = today - F.DETAIL_DAYS
    r.detailCovers = from >= r.detailFrom

    -- full observed days in the period (after the first, partial day of collection, before today)
    local full = 0
    local fullAH = 0
    for day = math.max(from, r.sinceDay + 1), math.min(to, today - 1) do
        full = full + 1
        fullAH = fullAH + sumDay(chars, day).ah
    end
    r.fullDays = full
    r.avgDay = full > 0 and floor(fullAH / full + .5) or nil

    -- best day (by AH sales) among observed days
    local best
    for day = math.max(from, r.sinceDay), to do
        local v = sumDay(chars, day).ah
        if v > 0 and (not best or v > best.value) then best = {day = day, value = v} end
    end
    r.best = best

    -- comparison with the previous period of the same length, cut at the same time of day
    local n = to - from + 1
    local cmp = {}
    if r.period == 'custom' then
        local p0, p1 = from - n, from - 1
        cmp.from, cmp.to = p0, p1
        if p0 <= r.sinceDay then cmp.unavailable = 'before' else
            local prev = emptyDay()
            for day = p0, p1 do addDay(prev, sumDay(chars, day)) end
            cmp.value, cmp.current = prev.ah, tot.ah
        end
    else
        local t0 = F.DayStart(from, offset)
        local p0, p1 = t0 - n * 86400, tNow - n * 86400
        cmp.from, cmp.to, cmp.cutT = from - n, today - n, p1
        if not sinceT or p0 < sinceT then cmp.unavailable = 'before'
        elseif p0 < F.DayStart(r.detailFrom, offset) then cmp.unavailable = 'detail'
        else
            cmp.value = ahBetween(chars, p0, p1)
            cmp.current = ahBetween(chars, t0, tNow)
            cmp.partial = true
        end
    end
    if cmp.value then
        if cmp.value == 0 then cmp.pct = nil; cmp.fromZero = true
        else cmp.pct = (cmp.current - cmp.value) / cmp.value * 100 end
    end
    r.compare = cmp

    -- items, unassigned sales and auctions back (detailed operations)
    local items, byKey, returns, rByKey = {}, {}, {}, {}
    local unassigned, unassignedN, attributed, ahCount, qtyKnown = 0, 0, 0, 0, 0
    for _, s in ipairs(chars) do
        for _, tx in ipairs(s.c.tx) do
            if tx.d >= from and tx.d <= to then
                local g = F.Group(tx)
                if g == 'ah' then
                    ahCount = ahCount + 1
                    local id = tx.item or F.ResolveItem(tx.name)
                    if id and not tx.item then tx.item = id end
                    if id or tx.name then
                        local key = id and ('i' .. id) or ('n' .. tx.name)
                        local e = byKey[key]
                        if not e then
                            e = {id = id, name = tx.name, total = 0, sales = 0, units = 0, unitsAmount = 0, unknownQty = 0}
                            byKey[key] = e; items[#items + 1] = e
                        end
                        e.total, e.sales = e.total + (tx.a or 0), e.sales + 1
                        e.name = e.name or tx.name
                        if tx.qty then e.units, e.unitsAmount = e.units + tx.qty, e.unitsAmount + (tx.a or 0)
                        else e.unknownQty = e.unknownQty + 1 end
                        if tx.qty then qtyKnown = qtyKnown + 1 end
                        attributed = attributed + (tx.a or 0)
                    else
                        unassigned, unassignedN = unassigned + (tx.a or 0), unassignedN + 1
                    end
                elseif g == 'returns' then
                    local id = tx.item or F.ResolveItem(tx.name)
                    local key = id and ('i' .. id) or ('n' .. (tx.name or '?'))
                    local e = rByKey[key]
                    if not e then
                        e = {id = id, name = tx.name, expired = 0, cancelled = 0}
                        rByKey[key] = e; returns[#returns + 1] = e
                    end
                    if tx.k == 'cancelled' then e.cancelled = e.cancelled + 1 else e.expired = e.expired + 1 end
                end
            end
        end
    end
    local ahDetail = attributed + unassigned
    for _, e in ipairs(items) do
        e.avg = e.units > 0 and floor(e.unitsAmount / e.units + .5) or nil      -- weighted: sum / units
        e.share = ahDetail > 0 and e.total / ahDetail or 0
    end
    local sortBy = opts.sort == 'units' and 'units' or 'total'
    table.sort(items, function(a, b)
        if a[sortBy] ~= b[sortBy] then return a[sortBy] > b[sortBy] end
        if a.total ~= b.total then return a.total > b.total end
        return (a.name or '') < (b.name or '')
    end)
    table.sort(returns, function(a, b)
        local x, y = a.expired + a.cancelled, b.expired + b.cancelled
        if x ~= y then return x > y end
        return (a.name or '') < (b.name or '')
    end)
    r.items, r.returns = items, returns
    r.unassigned, r.unassignedN, r.attributed = unassigned, unassignedN, attributed
    r.incomplete = unassigned + tot.un
    r.qtyKnown, r.ahCount = qtyKnown, ahCount
    return r
end

-- The previous period, bucket by bucket (same length right before): value per bucket, nil where
-- that time lies before data collection. mode 'ah' (AH sales) or 'all' (all money taken).
function F.PreviousBuckets(r, mode)
    local function value(d) return mode == 'all' and (d.ah + d.tr + d.ot + d.un) or d.ah end
    local out = {}
    local chars = r.chars
    if r.unit == 'hour' then
        local hours = {}
        for h = 0, 23 do hours[h] = emptyDay() end
        local y = r.today - 1
        for _, s in ipairs(chars) do
            for _, tx in ipairs(s.c.tx) do if tx.d == y then addTo(hours[tx.h or 0], tx) end end
        end
        local sinceHour = r.sinceDay == y and select(2, F.DayOf(r.since, r.offset)) or (r.sinceDay < y and -1 or 24)
        if y < r.today - F.DETAIL_DAYS then sinceHour = 24 end
        for h = 0, 23 do out[h + 1] = h >= sinceHour and value(hours[h]) or nil end
        return out
    end
    local span = r.to - r.from + 1
    for i, b in ipairs(r.buckets) do
        local d0, d1 = b.day - span, (b.last or b.day) - span
        if d0 < r.sinceDay then out[i] = nil else
            local sum = emptyDay()
            for d = d0, d1 do addDay(sum, sumDay(chars, d)) end
            out[i] = value(sum)
        end
    end
    return out
end

-- Forecast of AH sales: the average of the last full days (up to 28, at least 7, days without
-- sales count as 0, days before collection do not), times 7 and 30.
function F.Forecast(opts)
    opts = opts or {}
    local chars = F.ScopeChars(opts.scope)
    local offset = F.Offset()
    local today = F.DayOf(opts.now or now(), offset)
    local sinceT
    for _, s in ipairs(chars) do if s.c.since and (not sinceT or s.c.since < sinceT) then sinceT = s.c.since end end
    local sinceDay = sinceT and F.DayOf(sinceT, offset) or today
    local first = math.max(today - F.FORECAST_BASE, sinceDay + 1)
    local last = today - 1
    local f = {days = math.max(0, last - first + 1), need = F.FORECAST_MIN, from = first, to = last}
    if f.days < F.FORECAST_MIN then f.insufficient = true; return f end
    local values, sum = {}, 0
    for day = first, last do
        local v = sumDay(chars, day).ah
        values[#values + 1] = v
        sum = sum + v
    end
    f.avg = sum / f.days
    f.next7, f.next30 = floor(f.avg * 7 + .5), floor(f.avg * 30 + .5)
    -- whole weeks (counted back from yesterday): the weakest and the best, from 2 weeks on
    local weeks = {}
    local i = #values
    while i >= 7 do
        local w = 0
        for j = i - 6, i do w = w + values[j] end
        weeks[#weeks + 1] = w
        i = i - 7
    end
    if #weeks >= 2 then
        f.weekMin, f.weekMax = math.huge, 0
        for _, w in ipairs(weeks) do f.weekMin, f.weekMax = math.min(f.weekMin, w), math.max(f.weekMax, w) end
        f.weeks = #weeks
    end
    return f
end

-- Goal: this character's AH sales in the calendar week (Mon-Sun) or month, realm time.
function F.Goal()
    local c = F.Char()
    return c and type(c.goal) == 'table' and c.goal or nil
end
function F.SetGoal(period, amount)
    local c = F.Char()
    if not c then return false end
    amount = num(amount)
    if not amount or amount <= 0 then c.goal = nil
    else c.goal = {period = period == 'month' and 'month' or 'week', amount = floor(amount)} end
    F.version = F.version + 1
    if F.OnChange then F.OnChange() end
    return true
end
function F.GoalProgress(opts)
    local g = F.Goal()
    if not g then return nil end
    local c, key = F.Char()
    local today = F.DayOf((opts and opts.now) or now())
    local first, last
    if g.period == 'month' then first, last = F.MonthRange(today) else first = F.WeekStart(today); last = first + 6 end
    local done = 0
    for day = first, today do local d = c.days[day]; if d then done = done + d.ah end end
    local left = math.max(0, g.amount - done)
    local daysLeft = last - today + 1
    local sinceDay = c.since and F.DayOf(c.since) or today
    return {period = g.period, amount = g.amount, done = done, left = left, first = first, last = last, key = key,
        daysLeft = daysLeft, perDay = left > 0 and math.ceil(left / daysLeft) or 0, pct = math.min(1, done / g.amount),
        partialStart = sinceDay > first}
end

-- Operations in the scope and period, newest first; filter: group ('ah', 'other', 'transfer',
-- 'unknown', 'expired', 'cancelled') and item key ('i<id>' / 'n<name>').
function F.History(opts, filter, limit)
    opts, filter = opts or {}, filter or {}
    local chars = F.ScopeChars(opts.scope)
    local today = F.Today()
    local from, to = F.PeriodDays(opts.period, today, opts.from, opts.to)
    if opts.all then from, to = -math.huge, math.huge end
    local out = {}
    for _, s in ipairs(chars) do
        for _, tx in ipairs(s.c.tx) do
            if tx.d >= from and tx.d <= to then
                local g = F.Group(tx)
                local ok = true
                if filter.group then
                    if filter.group == 'expired' or filter.group == 'cancelled' then ok = tx.k == filter.group
                    else ok = g == filter.group end
                end
                if ok and filter.item then
                    local key = (tx.item and ('i' .. tx.item)) or (tx.name and ('n' .. tx.name))
                    ok = key == filter.item
                end
                if ok then out[#out + 1] = {tx = tx, key = s.key} end
            end
        end
    end
    table.sort(out, function(a, b)
        if a.tx.t ~= b.tx.t then return a.tx.t > b.tx.t end
        return a.tx.id > b.tx.id
    end)
    if limit then for i = #out, limit + 1, -1 do out[i] = nil end end
    return out
end

-- Where a value comes from, in words (history details).
function F.SourceText(tx)
    local s = {
        invoice = 'Auction invoice from the game (item, price, AH cut and deposit as the game reports them).',
        subject = 'System mail from the Auction House; recognised by the client\'s own subject text.',
        sender = 'Player mail; the sender decides the kind (your own characters = transfer).',
        flags = 'Recognised from the mail flags (returned mail, GM or system mail).',
        none = 'The mail did not fit any rule, so its source stays unknown.',
    }
    local conf = tx.conf == 'mail' and 'Confirmed: your money went up and the mail left the inbox.'
        or tx.conf == 'money' and 'Confirmed by your money going up (the inbox could not be checked).' or nil
    return s[tx.src or 'none'] or s.none, conf
end

---------------------------------------------------------------------------------------------
-- Hooks and events
---------------------------------------------------------------------------------------------
if type(hooksecurefunc) == 'function' then
    pcall(hooksecurefunc, 'TakeInboxMoney', function(i) F.OnTakeMoney(i) end)
    pcall(hooksecurefunc, 'TakeInboxItem', function(i, a) F.OnTakeItem(i, a) end)
    pcall(hooksecurefunc, 'AutoLootMailItem', function(i) F.OnAutoLoot(i) end)
end
local events = CreateFrame('Frame')
for _, e in ipairs({'PLAYER_LOGIN', 'MAIL_SHOW', 'MAIL_CLOSED', 'MAIL_INBOX_UPDATE', 'MAIL_SUCCESS', 'PLAYER_MONEY',
    'BAG_UPDATE_DELAYED', 'GET_ITEM_INFO_RECEIVED'}) do
    pcall(events.RegisterEvent, events, e)
end
events:SetScript('OnEvent', function(_, event, arg1)
    if event == 'GET_ITEM_INFO_RECEIVED' then F.ItemInfoReceived(arg1); return end
    if event == 'PLAYER_LOGIN' then
        F.Char(); F.PruneAll(); lastMoney = money(); F.LearnKnownItems()
    elseif event == 'MAIL_SHOW' then F.MailShow()
    elseif event == 'MAIL_CLOSED' then F.MailClosed()
    elseif event == 'MAIL_INBOX_UPDATE' then F.InboxUpdate()
    elseif event == 'PLAYER_MONEY' then F.OnMoney()
    else F.Check() end
end)
F._events = events
