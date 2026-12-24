local _, H = ...
local panel, category
local resetDialog = 'GRINHITS_RESET_SETTINGS'

local function dismissPicker()
    local picker = ColorPickerFrame
    if picker and picker:IsShown() and picker:GetExtraInfo() == panel then
        picker.cancelFunc()
        picker:Hide()
    end
end

local function label(parent, value, x, y, font)
    local text = parent:CreateFontString(nil, 'OVERLAY', font or 'GameFontHighlight')
    text:SetPoint('TOPLEFT', x, y)
    text:SetText(value)
    return text
end

local function button(parent, title, x, y, width, onClick)
    local control = CreateFrame('Button', nil, parent, 'UIPanelButtonTemplate')
    control:SetPoint('TOPLEFT', x, y)
    control:SetSize(width, 26)
    control:SetText(title)
    control:SetScript('OnClick', onClick)
    return control
end

local function checkbox(parent, title, x, y, onChange)
    local control = CreateFrame('CheckButton', nil, parent, 'UICheckButtonTemplate')
    control:SetPoint('TOPLEFT', x, y)
    control:SetSize(28, 28)
    control.Text:SetFontObject(GameFontHighlight)
    control.Text:SetText(title)
    control:SetHitRectInsets(0, -math.ceil(control.Text:GetStringWidth()) - 4, 0, 0)
    control:SetScript('OnClick', function(self) onChange(self:GetChecked() and true or false) end)
    return control
end

local function percent(value)
    return ('%d%%'):format(math.floor(value * 100 + .5))
end

local function sizeSlider(parent, title, y, minimum, onChange, preview)
    local caption = label(parent, title, 4, y)
    local valueText = parent:CreateFontString(nil, 'OVERLAY', 'GameFontNormal')
    valueText:SetPoint('LEFT', caption, 'RIGHT', 8, 0)
    local slider = CreateFrame('Slider', nil, parent, 'OptionsSliderTemplate')
    slider:SetPoint('TOPLEFT', 6, y - 22)
    slider:SetSize(286, 16)
    slider:SetMinMaxValues(minimum, 2)
    slider:SetValueStep(.05)
    slider:SetObeyStepOnDrag(true)
    if slider.Low then slider.Low:SetText(percent(minimum)) end
    if slider.High then slider.High:SetText('200%') end
    slider:SetScript('OnValueChanged', function(_, value)
        onChange(value)
        valueText:SetText(percent(value))
    end)
    slider:HookScript('OnMouseUp', preview)
    return function(value, enabled)
        slider:SetValue(value)
        valueText:SetText(percent(value))
        slider:SetEnabled(enabled)
        local alpha = enabled and 1 or .5
        slider:SetAlpha(alpha)
        caption:SetAlpha(alpha)
        valueText:SetAlpha(alpha)
    end
end

local function choiceRow(page, key, choices, x, y, width, icons, choose)
    local buttons = {}
    local function refresh(enabled)
        for id, control in pairs(buttons) do
            local selected = GrinHitsCharDB[key] == id
            control:SetEnabled(enabled ~= false and not selected)
            control:SetAlpha(enabled == false and .45 or 1)
            control.caption:SetTextColor(1, selected and .82 or 1, selected and .3 or 1)
            if icons == 'healing' then
                local color = H.GetPaletteColor('heal')
                if GrinHitsCharDB.useHealColor then control.icon:SetVertexColor(color[1], color[2], color[3])
                else control.icon:SetVertexColor(.56, .56, .56) end
            end
        end
    end
    for index, entry in ipairs(choices) do
        local id = entry[1]
        local control = button(page, '', x + (index - 1) * (width + 2), y, width, function()
            choose(id)
            refresh()
        end)
        control.caption = control:CreateFontString(nil, 'OVERLAY', 'GameFontHighlightSmall')
        control.caption:SetText(entry[2])
        if icons then
            control:SetHeight(32)
            control.icon = control:CreateTexture(nil, 'ARTWORK')
            control.icon:SetTexture('Interface\\AddOns\\GrinHits\\' .. id .. 'Fill.tga', 'CLAMP', 'CLAMP', 'NEAREST')
            control.icon:SetVertexColor(.8, .08, .06)
            control.icon:SetSize(19, 19)
            control.icon:SetPoint('LEFT', 4, 0)
            control.caption:SetPoint('LEFT', 25, 0)
        else
            control.caption:SetPoint('CENTER')
        end
        buttons[id] = control
    end
    return refresh
end

-- Blizzard pools menu regions and allows SetFontObject, but not SetFont on them.
-- Share one font object per face between the menu and its collapsed caption.
local menuFonts, menuFontCount, pendingFonts = {}, 0, {}
local function menuFont(id)
    if menuFonts[id] then return menuFonts[id] end
    local path, size, flags
    if id == 'pixelText' then
        path, size, flags = H.LoadPixelText(), 14, 'OUTLINE'
    else
        path, size, flags = H.NumberFontSpec(id)
    end
    if not path then return end
    local face = pendingFonts[id]
    if not face then
        menuFontCount = menuFontCount + 1
        face = CreateFont('GrinSplatsMenuFont' .. menuFontCount)
        pendingFonts[id] = face
    end
    local ok, result = pcall(face.SetFont, face, path, size, flags)
    if ok and result ~= false and face:GetFont() then
        menuFonts[id], pendingFonts[id] = face, nil
        return face
    end
end

-- If a reload cannot see the new TTF, draw the two fixed names from the same
-- Grin Pixel glyphs. Each entry is advance followed by x,y,width,height runs.
-- These are only used in settings, never in the combat rendering loop.
local pixelGlyphs = {
    [' ']={3},
    ['(']={4,0,2,1,3,1,1,1,1,1,5,1,1,2,0,1,1,2,6,1,1},
    [')']={4,0,0,1,1,0,6,1,1,1,1,1,1,1,5,1,1,2,2,1,3},
    ['D']={6,0,0,1,7,1,0,3,1,1,6,3,1,4,1,1,5},
    ['G']={6,0,1,1,5,1,0,4,1,1,6,3,1,2,3,3,1,4,4,1,2},
    ['P']={6,0,0,1,7,1,0,3,1,1,3,3,1,4,1,1,2},
    ['S']={6,0,1,1,2,0,6,4,1,1,0,4,1,1,3,3,1,4,4,1,2},
    ['a']={5,0,5,1,1,1,2,2,1,1,4,3,1,1,6,3,1,3,3,1,1,3,5,1,1},
    ['e']={5,0,3,1,3,1,2,2,1,1,4,3,1,1,6,3,1,3,3,1,1},
    ['f']={5,0,2,3,1,1,1,1,1,1,3,1,4,2,0,2,1},
    ['g']={5,0,3,1,3,0,8,3,1,1,2,3,1,1,6,3,1,3,3,1,3,3,7,1,1},
    ['h']={5,0,0,1,7,1,2,2,1,3,3,1,4},
    ['i']={2,0,0,1,1,0,2,1,5},
    ['l']={3,0,0,1,6,1,6,1,1},
    ['m']={6,0,2,1,5,1,2,1,1,2,3,1,4,3,2,1,1,4,3,1,4},
    ['n']={5,0,2,1,5,1,2,2,1,3,3,1,4},
    ['p']={5,0,2,1,7,1,2,2,1,1,6,2,1,3,3,1,3},
    ['r']={5,0,2,1,5,1,3,1,1,2,2,2,1},
    ['s']={5,0,3,1,1,0,6,3,1,1,2,3,1,1,4,2,1,3,5,1,1},
    ['t']={4,0,2,3,1,1,1,1,1,1,3,1,3,2,6,1,1},
    ['u']={5,0,2,1,4,1,6,3,1,3,2,1,4},
    ['x']={6,0,2,1,1,0,6,1,1,1,3,1,1,1,5,1,1,2,4,1,1,3,3,1,1,3,5,1,1,4,2,1,1,4,6,1,1},
}
local function drawPixelLabel(owner, label, title, pool)
    local cell, x, used = 1.5, 0, 0
    if PixelUtil and PixelUtil.GetNearestPixelSize then
        local snapped = PixelUtil.GetNearestPixelSize(cell, owner:GetEffectiveScale(), 1)
        if snapped >= 1.25 and snapped <= 1.66 then cell = snapped end
    end
    local top = title == 'Grin Pixel (Default)' and 3.5 or 4.5
    for char in title:gmatch('.') do
        local glyph = pixelGlyphs[char]
        for i = 2, #glyph, 4 do
            used = used + 1
            local stroke
            if pool then
                stroke = pool[used] or owner:CreateTexture(nil, 'OVERLAY')
                pool[used] = stroke
            else
                stroke = owner:AttachTexture()
            end
            stroke:ClearAllPoints()
            stroke:SetPoint('TOPLEFT', label, 'LEFT', (x + glyph[i]) * cell, (top - glyph[i+1]) * cell)
            stroke:SetSize(glyph[i+2] * cell, glyph[i+3] * cell)
            stroke:SetColorTexture(1, 1, 1, 1)
            stroke:Show()
        end
        x = x + glyph[1]
    end
    label:SetAlpha(0)
    return (x - 1) * cell
end

local function selectedFont(id)
    return id == 'damage' and GrinHitsCharDB.damageFont or id
end

local function styleFontName(owner, label, id, title, pool)
    if pool then
        for _, stroke in ipairs(pool) do stroke:Hide() end
    end
    label:SetAlpha(1)
    if id == 'pixel' and (title == 'Grin Pixel (Default)' or title == 'Same as Damage hitsplats') then
        local face = menuFont('pixelText')
        if face then label:SetFontObject(face) end
        local applied = face and label:GetFont()
        if not applied or not applied:lower():find('grinpixeltext.ttf', 1, true) then
            return drawPixelLabel(owner, label, title, pool)
        end
    else
        label:SetFontObject(menuFont(id) or 'GameFontHighlightSmall')
    end
    if not pool then label:SetTextToFit(title) end
    return label:GetUnboundedStringWidth()
end

local function previewFontRow(row, description)
    local label = row.fontString
    if not label then return end
    local id = selectedFont(description:GetData())
    local face = menuFont(id)
    if not face then return end
    local width = styleFontName(row, label, id, label:GetText())
    local digits = row:AttachFontString()
    digits:SetFontObject(face)
    digits:SetPoint('RIGHT', row, 'RIGHT', -6, 0)
    digits:SetJustifyH('RIGHT')
    digits:SetHeight(20)
    digits:SetTextColor(1, .82, 0)
    digits:SetTextToFit('1234')
    -- Leave space for the radio, a gap and the right inset, even on long font names.
    return math.max(200, 44 + width + digits:GetUnboundedStringWidth()), 22
end

local function appearanceControls(damage, heals, general, preview)
    label(damage, 'Hitsplat style', 0, -40, 'GameFontNormal')
    local damageStyle = choiceRow(damage, 'style', H.styles, 0, -61, 80, 'damage', function(id)
        H.SetStyle(id)
        preview(nil, 'damage')
    end)
    local captions = {}
    local function refreshCaptions()
        for _, refresh in ipairs(captions) do refresh() end
    end
    local function fontRow(page, key, y, mode)
        label(page, 'Number font', 4, y - 6)
        local dropdown = CreateFrame('DropdownButton', nil, page, 'WowStyle1DropdownTemplate')
        dropdown:SetPoint('TOPLEFT', 95, y)
        dropdown:SetSize(224, 26)
        local caption, strokes = dropdown.Text, {}
        caption:ClearAllPoints()
        caption:SetPoint('LEFT', dropdown, 'LEFT', 9, 0)
        caption:SetPoint('RIGHT', dropdown.Arrow, 'LEFT', -2, 0)
        caption:SetHeight(20)
        caption:SetJustifyH('LEFT')
        captions[#captions+1] = function()
            local choice = GrinHitsCharDB[key]
            local title = choice == 'damage' and 'Same as Damage hitsplats' or H.fonts[1][2]
            styleFontName(dropdown, caption, selectedFont(choice), title, strokes)
        end
        dropdown:SetupMenu(function(_, menu)
            local function selected(id) return GrinHitsCharDB[key] == id end
            local function choose(id)
                H.SetNumberFont(key, id)
                refreshCaptions()
                preview(nil, mode)
            end
            local function addFont(id, name)
                menu:CreateRadio(name, selected, choose, id):AddInitializer(previewFontRow)
            end
            if key == 'healFont' then addFont('damage', 'Same as Damage hitsplats') end
            for _, entry in ipairs(H.fonts) do addFont(entry[1], entry[2]) end
        end)
        return function() dropdown:GenerateMenu() end
    end
    local damageFont = fontRow(damage, 'damageFont', -104, 'damage')
    local swatches = {}
    local function refreshSwatches()
        for key, swatch in pairs(swatches) do
            local enabled = type(key) ~= 'number' or GrinHitsCharDB.schoolColors
            local color = H.GetPaletteColor(key)
            swatch:SetEnabled(enabled)
            swatch:SetAlpha(enabled and 1 or .4)
            swatch:SetColorRGB(color[1], color[2], color[3])
        end
    end
    local function toggle(page, key, title, y, mode, sample)
        return checkbox(page, title, 0, y, function(value)
            dismissPicker()
            H.SetDisplayOption(key, value)
            refreshSwatches()
            preview(sample, mode)
        end)
    end
    local showDamage = toggle(damage, 'damage', 'Show damage', 0, 'damage')
    local schoolCheck = toggle(damage, 'schoolColors', 'Color all damage by spell school', -143, 'damage')
    local healStyle
    local function swatchAt(page, key, title, x, y, mode)
        local swatch = CreateFrame('Button', nil, page, 'ColorSwatchTemplate')
        swatch:SetPoint('TOPLEFT', x, y)
        swatch.Text = label(swatch, title, 19, -2, 'GameFontHighlightSmall')
        swatch:SetHitRectInsets(0, -math.ceil(swatch.Text:GetStringWidth()) - 4, 0, 0)
        swatches[key] = swatch
        swatch:SetScript('OnClick', function()
            if type(key) == 'number' and not GrinHitsCharDB.schoolColors then return end
            dismissPicker()
            local original = H.GetPaletteColor(key)
            local function apply(r, g, b)
                H.SetPaletteColor(key, r, g, b)
                swatch:SetColorRGB(r, g, b)
                if key == 'heal' then healStyle() end
            end
            preview(key, mode)
            local nextReplay = GetTime() + 1
            ColorPickerFrame:SetupColorPickerAndShow({
                r=original[1], g=original[2], b=original[3], hasOpacity=false, extraInfo=panel,
                swatchFunc=function()
                    apply(ColorPickerFrame:GetColorRGB())
                    local now = GetTime()
                    if now >= nextReplay then
                        nextReplay = now + 1
                        preview(key, mode)
                    end
                end,
                cancelFunc=function() apply(original[1], original[2], original[3]) end,
            })
        end)
    end
    for index, school in ipairs(H.schools) do
        swatchAt(damage, school.mask, school.name, 4 + (index - 1) % 4 * 82, -177 - math.floor((index - 1) / 4) * 21, 'damage')
    end
    local zeroAvoids = checkbox(damage, 'Show 0 for misses and avoids', 0, -227, function(value)
        H.SetDisplayOption('zeroAvoids', value)
        preview('avoid', 'damage')
    end)
    label(damage, 'Off shows the outcome, such as Miss, Resist or Dodge.', 4, -256, 'GameFontHighlightSmall')

    local refreshSize = sizeSlider(general, 'Normal size', -39, .6, H.SetScale, function() preview() end)
    local function critControls(page, mode, y, borderLabel, colorLabel, enlargeLabel)
        local keys = H.critOptions[mode]
        local function playCrit() preview(keys.color, mode) end
        local choices = {{1, 'Thin'}, {1.5, 'Medium'}, {2, 'Thick'}}
        label(page, 'Outline thickness', 4, y - 34, 'GameFontNormal')
        local refreshThickness = choiceRow(page, keys.thickness, choices, 4, y - 53, 75, nil, function(value)
            H.SetDisplayOption(keys.thickness, value)
            playCrit()
        end)
        local border = checkbox(page, borderLabel, 0, y, function(value)
            H.SetDisplayOption(keys.border, value)
            refreshThickness(value)
            playCrit()
        end)
        swatchAt(page, keys.color, colorLabel, 182, y - 7, mode)
        local refreshScale = sizeSlider(page, 'Critical size relative to normal', y - 124, 1, function(value)
            H.SetCritSize(GrinHitsCharDB[keys.enlarge], value, mode)
        end, playCrit)
        local larger = checkbox(page, enlargeLabel, 0, y - 91, function(value)
            H.SetCritSize(value, GrinHitsCharDB[keys.scale], mode)
            refreshScale(GrinHitsCharDB[keys.scale], value)
            playCrit()
        end)
        return function()
            border:SetChecked(GrinHitsCharDB[keys.border])
            refreshThickness(GrinHitsCharDB[keys.border])
            larger:SetChecked(GrinHitsCharDB[keys.enlarge])
            refreshScale(GrinHitsCharDB[keys.scale], GrinHitsCharDB[keys.enlarge])
        end
    end
    local refreshDamageCrit = critControls(damage, 'damage', -287, 'Outline damage crits', 'Damage crit color', 'Enlarge critical hits')

    local healing = toggle(heals, 'healing', 'Show healing', 0, 'healing')
    label(heals, 'Healing shape', 0, -40, 'GameFontNormal')
    healStyle = choiceRow(heals, 'healStyle', H.healStyles, 0, -61, 106, 'healing', function(id)
        H.SetHealStyle(id)
        preview(nil, 'healing')
    end)
    local healFont = fontRow(heals, 'healFont', -104, 'healing')
    local healColor = checkbox(heals, 'Use healing color', 0, -147, function(value)
        H.SetDisplayOption('useHealColor', value)
        healStyle()
        preview('heal', 'healing')
    end)
    swatchAt(heals, 'heal', 'Healing color', 182, -154, 'healing')
    local refreshHealCrit = critControls(heals, 'healing', -191, 'Outline healing crits', 'Healing crit color', 'Enlarge critical heals')

    label(general, 'Shared appearance', 0, 0, 'GameFontNormal')
    local reset = button(general, 'Reset colors', 228, 0, 99, function()
        dismissPicker()
        H.ResetColors()
        refreshSwatches()
        healStyle()
        preview()
    end)
    reset:SetHeight(22)
    return function()
        damageStyle()
        healStyle()
        damageFont()
        healFont()
        refreshCaptions()
        zeroAvoids:SetChecked(GrinHitsCharDB.zeroAvoids)
        schoolCheck:SetChecked(GrinHitsCharDB.schoolColors)
        showDamage:SetChecked(GrinHitsCharDB.damage)
        healing:SetChecked(GrinHitsCharDB.healing)
        healColor:SetChecked(GrinHitsCharDB.useHealColor)
        refreshDamageCrit()
        refreshHealCrit()
        refreshSwatches()
        refreshSize(GrinHitsCharDB.scale, true)
    end
end

local function visibilityControls(page, updatePreview)
    local controls = {}
    local rows = {{'enemy','Enemies','enemy'}, {'friendly','Friendly units','friendly'}, {'player','My character','self'}}
    local function refresh()
        local db = GrinHitsCharDB
        local enemies = db.target ~= 'off'
        controls.enemy:SetChecked(enemies)
        controls.friendly:SetChecked(db.friendly)
        controls.player:SetChecked(db.player)
        for _,row in ipairs(rows) do
            local enabled = controls[row[1]]:GetChecked()
            for kind,key in pairs(H.unitVisibility[row[3]]) do
                local control=controls[key]
                control:SetChecked(db[key])
                control:SetEnabled(enabled and db[kind])
                control:SetAlpha(control:IsEnabled() and 1 or .5)
            end
        end
        controls.body:SetChecked(db.selfAnchor == 'body')
        controls.body:SetEnabled(db.player)
        controls.body:SetAlpha(db.player and 1 or .5)
        controls.otherFights:SetChecked(db.otherFights)
        controls.personalOnly:SetChecked(db.personalOnly)
        controls.personalOnly:SetEnabled(enemies)
        controls.personalOnly:SetAlpha(enemies and 1 or .5)
        local personalDamage = enemies and db.damage and db.enemyDamage and db.personalOnly
        controls.includePets:SetChecked(db.includePets)
        controls.includePets:SetEnabled(personalDamage)
        controls.includePets:SetAlpha(personalDamage and 1 or .5)
        controls.nativeFallback:SetChecked(db.nativeFallback)
        controls.nativeFallback:SetEnabled(personalDamage and not db.keepScrollingText)
        controls.nativeFallback:SetAlpha(controls.nativeFallback:IsEnabled() and 1 or .5)
        controls.keepScrollingText:SetChecked(db.keepScrollingText)
        controls.useSolo:SetChecked(db.useSolo)
        controls.useParty:SetChecked(db.useParty)
        controls.useRaid:SetChecked(db.useRaid)
    end
    local function option(key, title, x, y)
        controls[key] = checkbox(page, title, x, y, function(value)
            H.SetDisplayOption(key, value)
            refresh()
            updatePreview()
        end)
    end
    label(page, 'Visibility', 0, 0, 'GameFontNormal')
    label(page, 'Damage', 166, 0, 'GameFontNormalSmall')
    label(page, 'Healing', 244, 0, 'GameFontNormalSmall')
    for i,row in ipairs(rows) do
        local y = -21 - (i-1)*30
        local keys = H.unitVisibility[row[3]]
        option(row[1], row[2], 0, y)
        option(keys.damage, '', 175, y)
        option(keys.healing, '', 253, y)
    end
    option('body', 'Prefer my nameplate over my portrait', 15, -113)
    option('otherFights', "Show damage in other players' fights", 0, -149)
    option('personalOnly', 'Only my outgoing damage (experimental)', 0, -178)
    label(page, 'Party estimates can miss hits or include others’ damage.', 4, -209, 'GameFontHighlightSmall')
    option('includePets', 'Include my pets and minions', 15, -233)
    local petHelp = label(page, 'Requires confirmed ownership. Can show killing blows and estimate some instant pet attacks in solo and party dungeons.', 19, -263, 'GameFontHighlightSmall')
    petHelp:SetWidth(305)
    petHelp:SetJustifyH('LEFT')
    option('nativeFallback', 'Use Blizzard damage as a fallback in groups', 0, -317)
    local fallbackHelp = label(page, 'Uses Blizzard numbers when tracking is lost. A new cast, swing or owned effect can restore hitsplats.', 4, -347, 'GameFontHighlightSmall')
    fallbackHelp:SetWidth(320)
    fallbackHelp:SetJustifyH('LEFT')
    option('keepScrollingText', 'Keep scrolling combat text', 0, -391)
    local help = label(page, 'Check this if you use a scrolling combat text addon and want its messages alongside hitsplats.', 4, -421, 'GameFontHighlightSmall')
    help:SetWidth(320)
    help:SetJustifyH('LEFT')
    label(page, 'Enable GrinSplats in', 0, -474, 'GameFontNormal')
    option('useSolo', 'Solo', 0, -496)
    option('useParty', 'Party', 100, -496)
    option('useRaid', 'Raid', 202, -496)
    label(page, 'Unchecked modes turn hitsplats off.', 4, -528, 'GameFontHighlightSmall')
    return refresh
end

local function positionControls(page)
    label(page, 'Hitsplat position', 0, 0, 'GameFontNormal')
    local group = 'enemy'
    local refresh
    local buttons, sliders = {}, {}
    for i, entry in ipairs({{'enemy','Enemy'}, {'friendly','Friendly'}, {'self','Self'}}) do
        local id = entry[1]
        buttons[id] = button(page, entry[2], (i - 1) * 82, -24, 78, function()
            group = id
            refresh()
        end)
    end
    local syncing = false
    for i, entry in ipairs({{'x','Horizontal (X)'}, {'y','Vertical (Y)'}}) do
        local axis, title = entry[1], entry[2]
        local y = -72 - (i - 1) * 56
        local caption = label(page, title, 2, y, 'GameFontHighlightSmall')
        local slider = CreateFrame('Slider', nil, page, 'OptionsSliderTemplate')
        slider:SetPoint('TOPLEFT', 7, y - 18)
        slider:SetPoint('TOPRIGHT', -8, y - 18)
        slider:SetHeight(16)
        slider:SetMinMaxValues(-150, 150)
        slider:SetValueStep(1)
        slider:SetObeyStepOnDrag(true)
        if slider.Low then slider.Low:SetText('') end
        if slider.High then slider.High:SetText('') end
        local function display(value) caption:SetFormattedText('%s  %+d', title, value) end
        slider:SetScript('OnValueChanged', function(_, value)
            if not syncing then H.SetUnitOffset(group, axis, value) end
            display(GrinHitsCharDB.unitOffsets[group][axis])
        end)
        sliders[axis] = function(value)
            slider:SetValue(value)
            display(value)
        end
    end
    refresh = function()
        syncing = true
        for axis, update in pairs(sliders) do update(GrinHitsCharDB.unitOffsets[group][axis]) end
        syncing = false
        for id, control in pairs(buttons) do
            if id == group then control:LockHighlight() else control:UnlockHighlight() end
        end
    end
    button(page, 'Reset position', 0, -190, 122, function()
        H.SetUnitOffset(group, 'x', 0)
        H.SetUnitOffset(group, 'y', 0)
        refresh()
    end)
    return refresh
end

local function previewControls(page)
    label(page, 'Preview', 0, 0, 'GameFontNormal')
    local canvas = CreateFrame('Frame', nil, page, 'BackdropTemplate')
    canvas:SetPoint('TOPLEFT', 0, -22)
    canvas:SetPoint('TOPRIGHT', 0, -22)
    canvas:SetHeight(176)
    canvas:SetClipsChildren(true)
    canvas:SetBackdrop({bgFile='Interface\\Buttons\\WHITE8X8'})
    canvas:SetBackdropColor(.06, .055, .05, .9)
    local hint = canvas:CreateFontString(nil, 'OVERLAY', 'GameFontHighlightSmall')
    hint:SetPoint('CENTER')
    local mode, static, world = 'both', true, false
    local update
    local buttons = {}
    for index, entry in ipairs({{'damage','Damage'}, {'healing','Healing'}, {'both','Both'}}) do
        local id = entry[1]
        buttons[id] = button(page, entry[2], (index - 1) * 70, -205, 69, function()
            mode = id
            update()
        end)
    end
    local staticCheck = checkbox(page, 'Static test', 0, -235, function(value)
        static = value
        update()
    end)
    local worldCheck = checkbox(page, 'Nameplates and portrait', 0, -264, function(value)
        world = value
        update(nil, nil, true)
    end)
    local runningWorldMode
    update = function(firstSchool, editMode, worldOnly)
        local db = GrinHitsCharDB
        local units = db.enabled and (db.player or db.friendly or db.target ~= 'off')
        if not H.PreviewMode(mode) then mode = H.PreviewMode('both') or 'both' end
        local effectiveMode = H.PreviewMode(mode)
        local canPlay = units and effectiveMode ~= nil
        local canWorld = canPlay and H.IsActive()
        for id, control in pairs(buttons) do
            control:SetEnabled(units and H.PreviewMode(id) ~= nil)
            if id == mode then control:LockHighlight() else control:UnlockHighlight() end
        end
        staticCheck:SetEnabled(canPlay)
        staticCheck:SetChecked(static)
        worldCheck:SetEnabled(canWorld)
        worldCheck:SetChecked(world and canWorld)
        if world and canWorld then
            if not H.testMode or runningWorldMode ~= effectiveMode then H.SetTestMode(true, effectiveMode) end
            runningWorldMode = effectiveMode
        else
            if H.testMode then H.SetTestMode(false) end
            runningWorldMode = nil
        end
        if static and canPlay then
            hint:Hide()
            if not worldOnly then
                if editMode and (mode == 'both' or mode == editMode) then
                    firstSchool = firstSchool or (editMode == 'healing' and 'heal' or 'school')
                elseif editMode then firstSchool = nil end
                H.PlayPreview(canvas, firstSchool, mode, true)
            end
        else
            H.StopStaticTest()
            local message = 'Check Static test to preview here.'
            if not db.enabled then message = 'GrinSplats is turned off.'
            elseif not units then message = 'Enable a unit to preview hitsplats.'
            elseif not canPlay then message = 'Enable damage or healing to preview hitsplats.' end
            hint:SetText(message)
            hint:Show()
        end
    end
    local function close()
        world = false
        runningWorldMode = nil
        H.StopQuickPreview()
    end
    return update, close
end

local profileDialog = 'GRINHITS_CONFIRM_PROFILE'

local function createTransferDialog(page, onImported)
    local name = 'GrinSplatsTransferDialog'
    local shield = CreateFrame('Frame', name, UIParent)
    shield:SetAllPoints(UIParent)
    shield:SetFrameStrata('FULLSCREEN_DIALOG')
    shield:EnableMouse(true)
    shield:EnableMouseWheel(true)
    shield:SetScript('OnMouseWheel', function() end)
    local dimmer = shield:CreateTexture(nil, 'BACKGROUND')
    dimmer:SetAllPoints()
    dimmer:SetColorTexture(0, 0, 0, .55)
    local dialog = CreateFrame('Frame', nil, shield, 'BackdropTemplate')
    dialog:SetSize(500, 320)
    dialog:SetPoint('CENTER', UIParent, 'CENTER')
    dialog:SetBackdrop({bgFile='Interface\\DialogFrame\\UI-DialogBox-Background',
        edgeFile='Interface\\DialogFrame\\UI-DialogBox-Border', edgeSize=22,
        insets={left=5, right=5, top=5, bottom=5}})
    dialog:EnableMouse(true)
    local title = label(dialog, '', 22, -18, 'GameFontNormalLarge')
    local instructions = label(dialog, '', 22, -50, 'GameFontHighlightSmall')
    local scroll = CreateFrame('ScrollFrame', nil, dialog, 'InputScrollFrameTemplate')
    scroll:SetPoint('TOPLEFT', 26, -80)
    scroll:SetSize(448, 154)
    scroll.CharCount:Hide()
    local field = scroll.EditBox
    field:SetWidth(scroll:GetWidth() - 18)
    field:SetMaxLetters(4097) -- Keep an extra character so oversized paste is rejected.
    local status = label(dialog, '', 22, -249, 'GameFontHighlightSmall')
    status:SetTextColor(1, .34, .25)
    local exported
    local function close() shield:Hide() end
    local function selectAll()
        field:SetFocus()
        field:SetCursorPosition(0)
        field:HighlightText()
        scroll:SetVerticalScroll(0)
    end
    local function apply()
        if exported then selectAll(); return end
        local ok, message = H.ImportSettings(field:GetText())
        if not ok then
            status:SetText(message)
            selectAll()
            return
        end
        close()
        onImported()
    end
    local action = button(dialog, 'Apply settings', 211, -276, 150, apply)
    local dismiss = button(dialog, 'Cancel', 372, -276, 105, close)
    field:SetScript('OnEscapePressed', close)
    field:HookScript('OnTextChanged', function(self, userInput)
        if exported and userInput then
            self:SetText(exported)
            selectAll()
        end
        status:SetText('')
        action:SetEnabled(exported ~= nil or self:GetText():find('%S') ~= nil)
    end)
    shield:SetScript('OnHide', function()
        exported = nil
        field:ClearFocus()
        field:SetText('')
    end)
    shield:Hide()
    table.insert(UISpecialFrames, name)
    page:HookScript('OnHide', close)
    return function(exporting)
        exported = exporting and H.ExportSettings() or nil
        title:SetText(exporting and 'Export settings' or 'Import settings')
        instructions:SetText(exporting and 'Copy the selected GrinSplats settings string.'
            or 'Paste a settings string to apply it to this character.')
        status:SetText('')
        action:SetText(exporting and 'Select all' or 'Apply settings')
        dismiss:SetText(exporting and 'Close' or 'Cancel')
        field:SetText(exported or '')
        action:SetEnabled(exporting)
        shield:Show()
        if exporting then
            selectAll()
        else
            scroll:SetVerticalScroll(0)
            field:SetFocus()
        end
    end
end

local function profileControls(page, settingsChanged)
    local function editBox(y, width)
        local box = CreateFrame('EditBox', nil, page, 'InputBoxTemplate')
        box:SetPoint('TOPLEFT', 6, y)
        box:SetSize(width, 26)
        box:SetAutoFocus(false)
        box:SetScript('OnEscapePressed', box.ClearFocus)
        box:SetScript('OnEnterPressed', box.ClearFocus)
        return box
    end
    label(page, 'Saved profiles', 0, 0, 'GameFontNormalLarge')
    local function helpText(value, y)
        local text = label(page, value, 0, y, 'GameFontHighlightSmall')
        text:SetWidth(318)
        text:SetJustifyH('LEFT')
        return text
    end
    helpText('Save a setup for your alts. Load it to apply a copy to this character.', -26)
    local status = helpText('', -260)
    local function report(ok, message)
        status:SetTextColor(1, ok and .82 or .34, ok and .32 or .25)
        status:SetText(message)
    end
    StaticPopupDialogs[profileDialog] = {
        text='%s', button1=ACCEPT, button2=CANCEL, timeout=0, whileDead=true, hideOnEscape=true,
        OnAccept=function(_, action) if action then action() end end,
    }

    local selected
    local dropdown = CreateFrame('DropdownButton', nil, page, 'WowStyle1DropdownTemplate')
    dropdown:SetPoint('TOPLEFT', 0, -65)
    dropdown:SetSize(177, 26)
    label(page, 'Profile name', 0, -100, 'GameFontNormal')
    local nameBox = editBox(-120, 154)
    local load = button(page, 'Load', 182, -65, 66, function()
        local ok, message = H.LoadProfile(selected)
        if ok then settingsChanged() end
        report(ok, ok and ('Loaded ' .. selected .. ' on this character.') or message)
    end)
    local remove, save
    local function refresh()
        local names = H.ProfileNames()
        if selected and not GrinHitsDB.profiles[selected] then selected = nil end
        dropdown:SetDefaultText(#names > 0 and 'Choose a profile' or 'No saved profiles')
        dropdown:SetEnabled(#names > 0)
        dropdown:GenerateMenu()
        load:SetEnabled(selected ~= nil)
        remove:SetEnabled(selected ~= nil)
    end
    dropdown:SetupMenu(function(_, menu)
        local function choose(name)
            selected = name
            nameBox:SetText(name)
            status:SetText('')
            refresh()
        end
        for _, name in ipairs(H.ProfileNames()) do
            menu:CreateRadio(name, function(id) return selected == id end, choose, name)
        end
    end)
    remove = button(page, 'Delete', 252, -65, 70, function()
        local name = selected
        if not name then return end
        StaticPopup_Show(profileDialog, 'Delete the saved profile "' .. name .. '" for all characters?', nil, function()
            GrinHitsDB.profiles[name] = nil
            nameBox:SetText('')
            refresh()
            report(true, 'Deleted ' .. name .. '.')
        end)
    end)
    save = button(page, 'Save current settings', 167, -120, 155, function()
        local name = H.ProfileName(nameBox:GetText())
        local function write()
            local ok, result = H.SaveProfile(name, true)
            if ok then
                selected = result
                nameBox:SetText(result)
                nameBox:ClearFocus()
                refresh()
            end
            report(ok, ok and ('Saved ' .. result .. '.') or result)
        end
        if name and GrinHitsDB.profiles[name] then
            StaticPopup_Show(profileDialog, 'Replace "' .. name .. '" with this character’s current settings?', nil, write)
        else
            write()
        end
    end)
    nameBox:SetScript('OnTextChanged', function(self) save:SetEnabled(H.ProfileName(self:GetText()) ~= nil) end)
    save:SetEnabled(false)

    label(page, 'Share settings', 0, -192, 'GameFontNormalLarge')
    local openTransfer = createTransferDialog(page, function()
        settingsChanged()
        report(true, 'Imported settings on this character.')
    end)
    button(page, 'Export', 0, -220, 100, function() openTransfer(true) end)
    button(page, 'Import', 106, -220, 100, function() openTransfer(false) end)
    refresh()
end

local function buildControls()
    label(panel, 'GrinSplats', 16, -16, 'GameFontNormalLarge')
    local sidebar = CreateFrame('Frame', nil, panel)
    sidebar:SetPoint('TOPLEFT', 374, -54)
    sidebar:SetPoint('BOTTOMRIGHT', -16, 12)
    local updatePreview, closePreview = previewControls(sidebar)
    local tabBar = CreateFrame('Frame', nil, panel)
    tabBar:SetPoint('TOPLEFT', 16, -54)
    tabBar:SetSize(332, 26)
    local rule = tabBar:CreateTexture(nil, 'BACKGROUND')
    rule:SetPoint('BOTTOMLEFT')
    rule:SetPoint('BOTTOMRIGHT')
    rule:SetHeight(1)
    rule:SetColorTexture(.46, .36, .2, .7)
    local scroll = CreateFrame('ScrollFrame', nil, panel, 'ScrollFrameTemplate')
    scroll:SetPoint('TOPLEFT', 16, -94)
    scroll:SetPoint('BOTTOMLEFT', 16, 12)
    scroll:SetWidth(332)
    scroll.ScrollBar:SetHideIfUnscrollable(true)
    local options = CreateFrame('Frame', nil, scroll)
    options:SetSize(332, 380)
    scroll:SetScrollChild(options)
    local sections = {{'General',671}, {'Damage',485}, {'Healing',394}, {'Position',234}, {'Profiles',315}}
    local pages, tabs = {}, {}
    for _, section in ipairs(sections) do
        local page = CreateFrame('Frame', nil, options)
        page:SetPoint('TOPLEFT')
        page:SetSize(332, section[2])
        pages[section[1]] = page
    end
    local refreshOffsets = positionControls(pages.Position)
    local refreshAppearance = appearanceControls(pages.Damage, pages.Healing, pages.General, updatePreview)
    local visibility = CreateFrame('Frame', nil, pages.General)
    visibility:SetPoint('TOPLEFT', 0, -113)
    visibility:SetSize(332, 552)
    local refreshVisibility = visibilityControls(visibility, updatePreview)
    local function refresh()
        refreshAppearance()
        refreshVisibility()
        refreshOffsets()
        updatePreview()
    end
    StaticPopupDialogs[resetDialog] = {
        text='Restore all GrinSplats settings and colors to their defaults?',
        button1='Reset settings', button2=CANCEL, timeout=0, whileDead=true, hideOnEscape=true,
        OnAccept=function()
            dismissPicker()
            closePreview()
            H.ResetSettings()
            refresh()
        end,
    }
    local reset = button(panel, 'Reset settings', 0, 0, 118, function()
        dismissPicker()
        StaticPopup_Show(resetDialog)
    end)
    reset:ClearAllPoints()
    reset:SetPoint('TOPRIGHT', -16, -12)
    local profilesBuilt = false
    local function selectSection(name, height)
        dismissPicker()
        if name == 'General' then refreshVisibility() end
        if profilesBuilt then StaticPopup_Hide(profileDialog) end
        if name == 'Profiles' and not profilesBuilt then
            profileControls(pages.Profiles, refresh)
            profilesBuilt = true
        end
        for id, page in pairs(pages) do
            page:SetShown(id == name)
            tabs[id]:SetEnabled(id ~= name)
            tabs[id].indicator:SetShown(id == name)
        end
        options:SetHeight(height)
        scroll:SetVerticalScroll(0)
    end
    for i, section in ipairs(sections) do
        local name, height = section[1], section[2]
        local tab = CreateFrame('Button', nil, tabBar)
        tab:SetPoint('TOPLEFT', (i - 1) * 66, 0)
        tab:SetSize(65, 26)
        tab:SetNormalFontObject('GameFontHighlightSmall')
        tab:SetHighlightFontObject('GameFontNormalSmall')
        tab:SetDisabledFontObject('GameFontNormalSmall')
        tab:SetText(name)
        tab.indicator = tab:CreateTexture(nil, 'ARTWORK')
        tab.indicator:SetPoint('BOTTOMLEFT', 3, 0)
        tab.indicator:SetPoint('BOTTOMRIGHT', -3, 0)
        tab.indicator:SetHeight(2)
        tab.indicator:SetColorTexture(1, .8, .25, 1)
        tab:SetScript('OnClick', function() selectSection(name, height) end)
        tabs[name] = tab
    end
    selectSection(sections[1][1], sections[1][2])
    H.RefreshGroupSettings = function()
        if panel:IsVisible() then refresh() end
    end
    panel:SetScript('OnHide', function()
        dismissPicker()
        StaticPopup_Hide(resetDialog)
        if profilesBuilt then StaticPopup_Hide(profileDialog) end
        closePreview()
    end)
    return refresh
end

function H.CreateSettings()
    if panel then return end
    panel = CreateFrame('Frame', nil, UIParent)
    panel:Hide()
    -- The category must exist at login. Both entry points show this same panel.
    local refresh
    panel:SetScript('OnShow', function()
        if not refresh then refresh = buildControls() end
        refresh()
    end)
    if Settings and Settings.RegisterCanvasLayoutCategory then
        category = Settings.RegisterCanvasLayoutCategory(panel, 'GrinSplats')
        Settings.RegisterAddOnCategory(category)
    end
end

function H.OpenSettings()
    H.CreateSettings()
    if category then Settings.OpenToCategory(category:GetID()) end
end
