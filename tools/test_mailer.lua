-- texlua tools/test_mailer.lua   (mocked WoW API; NgcFarmAPI stubbed)
local frames = {}
local F = {}; F.__index = F
function F:SetScript(k, v) self.scripts[k] = v end
function F:RegisterEvent(e) self.events[e] = true end
function F:SetSize(w, h) self.w, self.h = w, h end
function F:SetPoint(...) self.point = {...} end
function F:Show() self.shown = true end
function F:Hide() self.shown = false end
function F:IsShown() return self.shown end
function F:SetText(t) self.text = t end
function F:GetText() return self.text end
function F:SetTextColor() end
function F:SetTexture(t) self.texture = t end
function F:SetNormalTexture(t) self.normal = t end
function F:SetHighlightTexture() end
function F:SetCheckedTexture() end
function F:SetChecked(v) self.checked = v end
function F:CreateTexture() return CreateFrame('Texture') end
function F:SetOwner() end
function F:AddLine(t) self.lines = self.lines or {}; self.lines[#self.lines + 1] = t end
function CreateFrame(kind, name, parent)
    local f = setmetatable({kind = kind, parent = parent, scripts = {}, events = {}, shown = true}, F)
    frames[#frames + 1] = f
    if name then _G[name] = f end
    return f
end
GameTooltip = CreateFrame('GameTooltip')
local db, opened, registered = {}, nil, nil
NgcFarmAPI = {
    RegisterModule = function(info) registered = info end,
    DB = function(id) db[id] = db[id] or {}; return db[id] end,
    Open = function(id) opened = id; return true end,
    UI = {GOLD = {1, 1, 1}, THEME = {dim = {.5, .5, .5}}, label = function(parent, text) local l = CreateFrame('FontString', nil, parent); l.text = text; return l end},
}

local ns = {}
assert(loadfile('Mailer.lua'))('NgcFarm_Mailer', ns)
local failed = 0
local function check(name, fn)
    local ok, err = pcall(fn)
    print((ok and 'ok   ' or 'FAIL ') .. name .. (ok and '' or ('\n     ' .. tostring(err))))
    if not ok then failed = failed + 1 end
end

check('registers as the NgcFarm module "mailer"', function()
    assert(registered and registered.id == 'mailer' and registered.name == 'Mailer' and registered.Build and registered.OnShow)
end)

check('module page shows the banker and the mailbox state', function()
    local page = CreateFrame('Frame')
    registered.Build(page, NgcFarmAPI)
    assert(page.status:GetText():find('not set yet', 1, true) and page.status:GetText():find('closed', 1, true))
    NgcFarmAPI.DB('mailer').banker = 'Bankalt'
    registered.OnShow(page)
    assert(page.status:GetText():find('Banker: Bankalt', 1, true))
end)

check('the NgcFarm tab is pinned to the mailbox and opens the Mailer', function()
    MailFrame = CreateFrame('Frame', 'MailFrame')
    local ev = ns.Mailer._events
    assert(ev.events.MAIL_SHOW and ev.events.MAIL_CLOSED)
    ev.scripts.OnEvent(ev, 'MAIL_SHOW')
    local tab = NgcFarmMailerTab
    assert(tab and tab.parent == MailFrame and tab:IsShown(), 'a child of the mailbox (hides with it)')
    assert(tab.point[1] == 'TOPLEFT' and tab.point[2] == MailFrame and tab.point[3] == 'TOPRIGHT', 'outside its right edge')
    assert(tab.normal:find('NgcFarm\\icon', 1, true), 'the NgcFarm icon')
    tab.scripts.OnClick(tab)
    assert(opened == 'mailer')
    ev.scripts.OnEvent(ev, 'MAIL_SHOW')
    assert(NgcFarmMailerTab == tab, 'created once')
    assert(ns.Mailer.page.status:GetText():find('open', 1, true))
    ev.scripts.OnEvent(ev, 'MAIL_CLOSED')
    assert(ns.Mailer.page.status:GetText():find('closed', 1, true))
end)

print(failed == 0 and 'all tests passed' or (failed .. ' failed'))
if failed > 0 then os.exit(1) end
