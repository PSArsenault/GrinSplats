-- Beta only. Keep one voluntary capture in memory, with no automatic output.
local _, H = ...
local seconds, limit = 180, 600
local allowed = {
    cast=true, bound=true, estimated=true, unbound=true, swing=true, ambiguous=true,
    expired=true, native=true, recovered=true, channelStart=true, channelUpdate=true,
    channelStop=true, barMs=true, revisedMs=true, barRestricted=true, barMissing=true,
    barMismatch=true, tick=true, partialTick=true, auraRestricted=true, auraUnavailable=true, auraPlayer=true,
    auraOther=true, auraUnknown=true, auraAbsent=true, targetReport=true, selfReport=true,
    allyReport=true, shown=true, noAnchor=true, full=true, hidden=true, disabled=true,
    healShown=true, avoidShown=true, missedSchool=true,
}
local groups = {useSolo='solo', useParty='party', useRaid='raid'}
local function snapshot()
    local version = C_AddOns and C_AddOns.GetAddOnMetadata
        and H.Plain(C_AddOns.GetAddOnMetadata('GrinHits', 'Version'))
    if type(version) ~= 'string' or #version > 40 or not version:match('^%d+%.%d+%.%d+%-beta%.%d+$') then
        version = 'unknown'
    end
    local group = groups[H.Plain(H.groupKey)] or 'unknown'
    local db = GrinHitsCharDB or {}
    local flags = {
        'GrinSplats ' .. version .. '\ngroup=' .. group,
        'partyMatching=' .. (H.UsePartyMatching() and '1' or '0'),
        'enemy=' .. (H.Plain(db.target) == 'all' and '1' or '0'),
    }
    for _, key in ipairs({'enabled','useSolo','useParty','useRaid','personalOnly','nativeFallback',
        'otherFights','damage','healing','enemyDamage','enemyHealing','player','selfDamage',
        'selfHealing','friendly','friendlyDamage','friendlyHealing','zeroAvoids','keepScrollingText'}) do
        local value = H.Plain(db[key])
        if type(value) == 'boolean' then flags[#flags+1] = key .. (value and '=1' or '=0') end
    end
    return table.concat(flags, ' ')
end

local lines, header, started, state, repeats
local timer, generation = nil, 0
local function stop(reason)
    if H.SupportEvent then
        H.SupportEvent = nil
        if timer then timer:Cancel(); timer = nil end
        state = reason
    end
end
local function checkTime()
    if H.SupportEvent and GetTime() - started >= seconds then stop('time limit') end
end
local function start()
    lines, header, started, state, repeats = {}, snapshot(), GetTime(), 'recording', 0
    local auraReads = {}
    local function record(key, value)
        if H.SupportEvent ~= record then return end
        local elapsed = GetTime() - started
        if elapsed >= seconds then stop('time limit'); return end
        key, value = H.Plain(key), H.Plain(value)
        if not allowed[key] then return end
        local numeric = type(value) == 'number' and value >= 0 and value <= 2147483647 and value % 1 == 0
        -- One lookup can repeat on both aliases for every nearby impact.
        -- Keep changes immediately and sample unchanged results once a second.
        if numeric and key:sub(1,4) == 'aura' then
            local last = auraReads[value]
            if last and last.key == key and elapsed - last.at < 1 then
                repeats = repeats + 1
                return
            end
            auraReads[value] = {key=key, at=elapsed}
        end
        local line = ('%d %s'):format(math.floor(elapsed * 1000 + .5), key)
        if numeric then line = line .. (' %d'):format(value) end
        lines[#lines+1] = line
        if #lines == limit then stop('event limit') end
    end
    H.SupportEvent = record
    -- Avoid holding the recorder and its aura cache in a queued callback.
    generation = generation + 1
    local current = generation
    timer = C_Timer.NewTimer(seconds, function()
        if current ~= generation then return end
        timer = nil
        stop('time limit')
    end)
end

function H.SupportReport()
    if not lines then return nil end
    checkTime()
    return header .. '\n' .. state .. ' events=' .. #lines
        .. ' repeatedAuraReadsOmitted=' .. repeats
        .. '\nelapsedMs event [spellID or durationMs]\n' .. table.concat(lines, '\n')
end

-- Use a private dialog independent of the Settings panel.
local dialog, showReport
local function createDialog()
    dialog = CreateFrame('Frame', nil, UIParent, 'BackdropTemplate')
    dialog:SetSize(510, 330)
    dialog:SetPoint('CENTER', UIParent, 'CENTER')
    dialog:SetFrameStrata('DIALOG')
    dialog:EnableMouse(true)
    dialog:SetBackdrop({bgFile='Interface\\DialogFrame\\UI-DialogBox-Background',
        edgeFile='Interface\\DialogFrame\\UI-DialogBox-Border', edgeSize=22,
        insets={left=5, right=5, top=5, bottom=5}})
    local title = dialog:CreateFontString(nil, 'OVERLAY', 'GameFontNormalLarge')
    title:SetPoint('TOPLEFT', 22, -18)
    local note = dialog:CreateFontString(nil, 'OVERLAY', 'GameFontHighlightSmall')
    note:SetPoint('TOPLEFT', 22, -46)
    note:SetText('Copy the selected text before /reload. Review it before sharing.')
    local scroll = CreateFrame('ScrollFrame', nil, dialog, 'InputScrollFrameTemplate')
    scroll:SetPoint('TOPLEFT', 26, -72)
    scroll:SetSize(454, 190)
    scroll.CharCount:Hide()
    local field = scroll.EditBox
    field:SetWidth(scroll:GetWidth() - 18)
    field:SetMaxLetters(32767)
    field:SetAutoFocus(false)
    local function selectAll()
        field:SetFocus()
        field:SetCursorPosition(0)
        field:HighlightText()
        scroll:SetVerticalScroll(0)
    end
    local function close() dialog:Hide() end
    local function button(label, x, click)
        local control = CreateFrame('Button', nil, dialog, 'UIPanelButtonTemplate')
        control:SetPoint('TOPLEFT', x, -284)
        control:SetSize(105, 26)
        control:SetText(label)
        control:SetScript('OnClick', click)
    end
    button('Select all', 272, selectAll)
    button('Close', 382, close)
    field:SetScript('OnEscapePressed', close)
    field:HookScript('OnTextChanged', function(self, userInput)
        if userInput then self:SetText(H.SupportReport() or ''); selectAll() end
    end)
    dialog:SetScript('OnHide', function()
        field:ClearFocus()
        field:SetText('')
    end)
    showReport = function()
        title:SetText('GrinSplats support report (' .. #lines .. ' events)')
        field:SetText(H.SupportReport())
        dialog:Show()
        selectAll()
    end
end

function H.SupportCommand(arg)
    checkTime()
    if arg == '' then arg = H.SupportEvent and 'off' or 'on' end
    if arg == 'clear' then
        stop('cleared')
        if dialog then dialog:Hide() end
        lines, header, started, state, repeats = nil, nil, nil, nil, nil
        return 'Debug off. Report cleared.'
    elseif arg == 'on' then
        if not H.SupportEvent then
            if dialog then dialog:Hide() end
            start()
        end
    elseif arg == 'off' or arg == 'export' then
        stop('stopped')
        if arg == 'export' and lines then
            if not dialog then createDialog() end
            showReport()
            return 'Debug off. Copy the ' .. #lines .. ' events before /reload. Nothing is sent automatically.'
        end
    elseif arg ~= 'status' then
        return 'Use /grinsplats debug on, off, status, export or clear.'
    end
    if not lines then return 'Debug off. No report. Use /grinsplats debug on to start.' end
    local status = H.SupportEvent and ('Debug on for up to ' .. seconds .. 's.') or ('Debug off (' .. state .. ').')
    return status .. ' ' .. #lines .. '/' .. limit .. ' events. Use /grinsplats debug export before /reload.'
end
