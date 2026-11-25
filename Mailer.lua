local _, ns = ...
-- NgcFarm Mailer: an NgcFarm module (sidebar -> Modules -> Mailer) for sending farmed
-- goods to a "banker" character. 0.1: the module page and the NgcFarm tab on the mailbox.
local Mailer = {VERSION = '0.1.0'}
ns.Mailer = Mailer
_G.NgcFarmMailer = Mailer

local ICON = 'Interface\\AddOns\\NgcFarm\\icon'
local API = _G.NgcFarmAPI

local function try(obj, method, ...)
    local fn = obj and obj[method]
    if type(fn) == 'function' then return fn(obj, ...) end
end

-- Module page in the NgcFarm main window.
function Mailer.Build(page, api)
    local UI = api.UI
    local gold = UI.GOLD
    local title = UI.label(page, 'MAILER', 22, -20, 600, 14); title:SetTextColor(gold[1], gold[2], gold[3])
    page.intro = UI.label(page, 'Sends your farmed goods to your banker character. More settings are coming.', 22, -46, 960, 13)
    page.intro:SetTextColor(UI.THEME.dim[1], UI.THEME.dim[2], UI.THEME.dim[3])
    page.status = UI.label(page, '', 22, -78, 960, 13)
    Mailer.page = page
    Mailer.Refresh()
end

function Mailer.Refresh()
    local page = Mailer.page
    if not page then return end
    local db = API and API.DB('mailer') or {}
    page.status:SetText('Banker: ' .. (type(db.banker) == 'string' and db.banker ~= '' and db.banker or '|cff8f8f94not set yet|r')
        .. '     Mailbox: ' .. (Mailer.mailboxOpen and '|cff8bd5abopen|r' or '|cff8f8f94closed|r'))
end

-- The NgcFarm tab pinned to the right edge of the mailbox (like the side tabs of the
-- spellbook / professions window); it opens the Mailer page.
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
    b:SetScript('OnClick', function(self)
        try(self, 'SetChecked', false)
        if API then API.Open('mailer') end
    end)
    b:SetScript('OnEnter', function(self)
        GameTooltip:SetOwner(self, 'ANCHOR_RIGHT'); GameTooltip:SetText('NgcFarm Mailer')
        GameTooltip:AddLine('Open the Mailer in NgcFarm.', 1, 1, 1, true)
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

local events = CreateFrame('Frame')
events:RegisterEvent('MAIL_SHOW')
events:RegisterEvent('MAIL_CLOSED')
events:SetScript('OnEvent', function(_, event)
    if event == 'MAIL_SHOW' then
        Mailer.mailboxOpen = true
        local tab = Mailer.MailboxTab()
        if tab then tab:Show() end
    else
        Mailer.mailboxOpen = false
    end
    Mailer.Refresh()
end)
Mailer._events = events
