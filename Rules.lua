local _, ns = ...
-- NgcFarm Mailer: send rules (1.4.0). Optional rules that put items or item categories into a
-- package for one of your characters (or anyone): herbs -> alt A, ore -> alt B.
--  rule = {id, enabled, kind = 'item' | 'class', itemID | classID [+ subclassID], to = {name, realm}, keep}
--  * keep: units of each item left in your bags. Only whole stacks are mailed (no splitting), so
--    at least `keep` stay; the preview shows exactly what goes.
--  * conflicts: every stack goes to one rule only. The most specific rule wins (an item rule before
--    a subcategory, a subcategory before a whole category), then the higher rule in the list.
--  * the preview (packages: recipient, items, units, stacks, mails, postage) is only a plan; mail is
--    prepared when you click Prepare mail, and goes when you press Send (Fill Mail's safety checks).
--  * mailable only: bound, quest, conjured and locked items are never planned (the same checks as Items).
local Mailer = ns.Mailer
local H = Mailer._H

local RULES_VERSION = 1
local MAX_RULES = 40
local POSTAGE = 30                       -- copper per attached item (estimate; the game shows the real price)
local PER_MAIL = function() return ATTACHMENTS_MAX_SEND or 12 end
Mailer.POSTAGE_PER_ITEM = POSTAGE

local function store()
    local m = Mailer.ModuleDB()
    local r = m.sendRules
    if type(r) ~= 'table' then r = {}; m.sendRules = r end
    if type(r.list) ~= 'table' then r.list = {} end
    r.nextId = math.max(tonumber(r.nextId) or 1, 1)
    r.version = math.max(tonumber(r.version) or 0, RULES_VERSION)
    local kept = {}
    for _, rule in ipairs(r.list) do
        if type(rule) == 'table' and type(rule.to) == 'table' and type(rule.to.name) == 'string'
            and ((rule.kind == 'item' and tonumber(rule.itemID)) or (rule.kind == 'class' and tonumber(rule.classID))) then
            rule.keep = math.max(0, math.floor(tonumber(rule.keep) or 0))
            rule.enabled = rule.enabled ~= false
            kept[#kept + 1] = rule
        end
    end
    r.list = kept
    return r
end
Mailer.RuleStore = store
function Mailer.SendRules() return store().list end
function Mailer.SendRule(id) for _, r in ipairs(store().list) do if r.id == id then return r end end end

-- Item class and subclass of an item id (nil while the client has no data; then it is requested).
function Mailer.ItemClassOf(id)
    local r = H.infoInstant(id)                      -- itemID, type, subType, equipLoc, icon, classID, subClassID
    if r and r[1] and type(r[6]) == 'number' then return r[6], tonumber(r[7]) end
    r = H.infoFull(id)                               -- ..., [12] classID, [13] subclassID
    if r and r[1] and type(r[12]) == 'number' then return r[12], tonumber(r[13]) end
    H.requestItem(id)
    return nil
end
local function subclassName(classID, sub)
    local fn = C_Item and C_Item.GetItemSubClassInfo or _G.GetItemSubClassInfo
    if type(fn) ~= 'function' then return nil end
    local ok, n = pcall(fn, classID, sub)
    return ok and type(n) == 'string' and n ~= '' and n or nil
end
Mailer.SubclassName = subclassName
function Mailer.RuleCondLabel(rule)
    if rule.kind == 'item' then return H.nameOf(rule.itemID, rule.link) end
    local cls = H.className(rule.classID) or ('Class ' .. tostring(rule.classID))
    if rule.subclassID then return cls .. ': ' .. (subclassName(rule.classID, rule.subclassID) or ('#' .. rule.subclassID)) end
    return cls .. ' (all)'
end
function Mailer.RuleRecipientLabel(rule) return Mailer.CharLabel(rule.to, false) end
local function priority(rule)
    if rule.kind == 'item' then return 1 end
    return rule.subclassID and 2 or 3
end

-- A condition: an item (link, id, table with id) or {classID, subclassID}.
local function condition(c)
    if type(c) == 'table' and c.classID then
        return {kind = 'class', classID = tonumber(c.classID), subclassID = tonumber(c.subclassID)}
    end
    local id = Mailer.ItemId(c)
    if not id then return nil end
    return {kind = 'item', itemID = id, link = type(c) == 'string' and c:find('|H') and c or (type(c) == 'table' and c.link) or nil}
end
local function sameCondition(a, b)
    if a.kind ~= b.kind then return false end
    if a.kind == 'item' then return a.itemID == b.itemID end
    return a.classID == b.classID and a.subclassID == b.subclassID
end
function Mailer.AddSendRule(cond, toText, keep)
    local c = condition(cond)
    if not c then return false, 'Choose an item (drop it, or paste a link / ID) or a category.' end
    local ch, err
    if type(toText) == 'table' then ch = {name = toText.name, realm = toText.realm} else ch, err = Mailer.ParseCharacter(toText) end
    if not ch then return false, err or 'Choose a recipient.' end
    local r = store()
    if #r.list >= MAX_RULES then return false, ('Up to %d rules.'):format(MAX_RULES) end
    for _, old in ipairs(r.list) do
        if sameCondition(old, c) then return false, ('There is a rule for %s already.'):format(Mailer.RuleCondLabel(old)) end
    end
    local rule = {id = 'r' .. r.nextId, enabled = true, kind = c.kind, itemID = c.itemID, link = c.link, classID = c.classID,
        subclassID = c.subclassID, to = {name = ch.name, realm = ch.realm or ''},
        keep = math.max(0, math.floor(tonumber(keep) or 0))}
    r.nextId = r.nextId + 1
    r.list[#r.list + 1] = rule
    Mailer.RulesChanged()
    return true, rule
end
local function indexOf(id)
    for i, rule in ipairs(store().list) do if rule.id == id then return i, rule end end
end
function Mailer.RemoveSendRule(id)
    local i = indexOf(id)
    if not i then return false end
    table.remove(store().list, i)
    Mailer.RulesChanged()
    return true
end
function Mailer.ToggleSendRule(id, on)
    local _, rule = indexOf(id)
    if not rule then return false end
    if on == nil then on = not rule.enabled end
    rule.enabled = on and true or false
    Mailer.RulesChanged()
    return true
end
function Mailer.MoveSendRule(id, delta)
    local i = indexOf(id)
    local list = store().list
    local j = i and i + (delta or 0)
    if not (i and j >= 1 and j <= #list and j ~= i) then return false end
    list[i], list[j] = list[j], list[i]
    Mailer.RulesChanged()
    return true
end
function Mailer.SetRuleKeep(id, n)
    local _, rule = indexOf(id)
    n = tonumber(n)
    if not rule then return false end
    if not n or n < 0 then return false, 'Keep: a number, 0 or more.' end
    rule.keep = math.floor(n)
    Mailer.RulesChanged()
    return true
end
-- Rules changed: a package being filled is made again from the new plan.
function Mailer.RulesChanged()
    Mailer.planRev = (Mailer.planRev or 0) + 1
    if Mailer._fill and Mailer._fill.package and Mailer.RequeueFill then Mailer.RequeueFill() end
    if Mailer.RefreshAll then Mailer.RefreshAll() end
end

-- Can mail go from here to this character? (yourself, faction, realm: the profile checks)
local function blockedFor(to)
    local ok, why = Mailer.CanMail({character = to.name, realm = to.realm or ''})
    if ok then return nil end
    return why
end

local function bagStacks()
    local out, loading = {}, 0
    for _, bag in ipairs(Mailer.Bags()) do
        for slot = 1, H.numSlots(bag) do
            local it = H.slotInfo(bag, slot)
            if it and it.itemID and not it.locked then
                local ok = H.mailable(bag, slot, it)
                if ok == nil then loading = loading + 1
                elseif ok then out[#out + 1] = {bag = bag, slot = slot, id = it.itemID, count = it.count or 1, link = it.link} end
            end
        end
    end
    return out, loading
end

-- The plan: packages by recipient. Each package: {id, to, address, label, stacks (in order),
-- items = {{id, name, units, stacks}}, units, mails, postage, blocked, rules}. Also loading (items
-- whose data is not there yet) and the rule each stack went to.
function Mailer.SendPlan()
    local rules = {}
    for i, rule in ipairs(store().list) do
        if rule.enabled then rules[#rules + 1] = {rule = rule, at = i, pr = priority(rule)} end
    end
    table.sort(rules, function(a, b) if a.pr ~= b.pr then return a.pr < b.pr end; return a.at < b.at end)
    local stacks, loading = bagStacks()
    local needClass = false
    for _, r in ipairs(rules) do if r.rule.kind == 'class' then needClass = true end end
    local claimed = {}                               -- [rule] = {[itemID] = {stacks}}
    for _, st in ipairs(stacks) do
        local cls, sub
        if needClass then cls, sub = Mailer.ItemClassOf(st.id) end
        local hitAny = false
        for _, r in ipairs(rules) do
            local rule = r.rule
            local hit
            if rule.kind == 'item' then hit = rule.itemID == st.id
            else hit = cls ~= nil and cls == rule.classID and (rule.subclassID == nil or rule.subclassID == sub) end
            if hit then
                local byItem = claimed[rule] or {}
                claimed[rule] = byItem
                byItem[st.id] = byItem[st.id] or {}
                table.insert(byItem[st.id], st)
                hitAny = true
                break                                -- one rule per stack: never in two packages
            end
        end
        -- no item data yet: a category rule may want it once the data arrives (the preview says so)
        if needClass and cls == nil and not hitAny then loading = loading + 1 end
    end
    local packages, byTo = {}, {}
    for _, r in ipairs(rules) do
        local rule = r.rule
        local byItem = claimed[rule]
        if byItem then
            local toId = Mailer.CharId(rule.to.name, rule.to.realm)
            local pkg = byTo[toId]
            if not pkg then
                pkg = {id = toId, to = rule.to, address = Mailer.CharAddress(rule.to), label = Mailer.CharLabel(rule.to, false),
                    stacks = {}, items = {}, units = 0, rules = {}, blocked = blockedFor(rule.to)}
                byTo[toId] = pkg; packages[#packages + 1] = pkg
            end
            pkg.rules[#pkg.rules + 1] = rule
            local ids = {}
            for id in pairs(byItem) do ids[#ids + 1] = id end
            table.sort(ids)
            for _, id in ipairs(ids) do
                local list = byItem[id]
                local total = 0
                for _, st in ipairs(list) do total = total + st.count end
                local allowed = total - rule.keep
                -- the biggest stacks first, as long as at least `keep` units stay
                table.sort(list, function(a, b)
                    if a.count ~= b.count then return a.count > b.count end
                    if a.bag ~= b.bag then return a.bag < b.bag end
                    return a.slot < b.slot
                end)
                local sent, n, link = 0, 0, nil
                for _, st in ipairs(list) do
                    if sent + st.count <= allowed then
                        sent, n = sent + st.count, n + 1
                        link = link or st.link
                        pkg.stacks[#pkg.stacks + 1] = {bag = st.bag, slot = st.slot, id = st.id, count = st.count}
                    end
                end
                if n > 0 then
                    pkg.items[#pkg.items + 1] = {id = id, name = H.nameOf(id, link), units = sent, stacks = n,
                        kept = total - sent, rule = rule.id}
                    pkg.units = pkg.units + sent
                end
            end
        end
    end
    local kept = {}
    for _, pkg in ipairs(packages) do
        local n = #pkg.stacks
        pkg.mails = math.ceil(n / PER_MAIL())
        pkg.postage = n * POSTAGE
        if n > 0 then kept[#kept + 1] = pkg end
    end
    return {packages = kept, loading = loading, rules = #rules}
end
function Mailer.SendPackage(toId)
    for _, pkg in ipairs(Mailer.SendPlan().packages) do if pkg.id == toId then return pkg end end
    return nil
end

-- Categories you can pick for a rule: the classes / subclasses of the mailable items in your bags,
-- then every Trade Goods subcategory the client knows (herbs, ore, cloth...). {label, classID, subclassID, count}.
function Mailer.RuleCategories()
    local out, seen = {}, {}
    local function add(classID, sub, count)
        local key = classID .. ':' .. tostring(sub)
        if seen[key] then seen[key].count = seen[key].count + (count or 0); return end
        local cls = H.className(classID)
        if not cls then return end
        local e = {classID = classID, subclassID = sub, count = count or 0,
            label = sub and (cls .. ': ' .. (subclassName(classID, sub) or ('#' .. sub))) or (cls .. ' (all)')}
        seen[key] = e; out[#out + 1] = e
    end
    local stacks = bagStacks()
    for _, st in ipairs(stacks) do
        local cls, sub = Mailer.ItemClassOf(st.id)
        if cls then add(cls, nil, st.count); if sub then add(cls, sub, st.count) end end
    end
    table.sort(out, function(a, b) return a.label < b.label end)
    local TRADE_GOODS = 7
    if H.className(TRADE_GOODS) then
        add(TRADE_GOODS, nil, 0)
        for sub = 0, 20 do if subclassName(TRADE_GOODS, sub) then add(TRADE_GOODS, sub, 0) end end
    end
    return out
end
