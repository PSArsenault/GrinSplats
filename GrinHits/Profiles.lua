local _, H = ...

-- New boolean options append to the existing profile flag order.
local flags = {
    'enabled', 'player', 'friendly', 'healing', 'largeCrits', 'schoolColors', 'otherFights',
    'useSolo', 'useParty', 'useRaid', 'personalOnly', 'zeroAvoids', 'keepScrollingText',
    'useHealColor', 'useCritBorder', 'useHealCritBorder', 'largeHealCrits', 'damage', 'nativeFallback',
    'includePets',
}
local choices = {'target', 'selfAnchor', 'style', 'healStyle', 'damageFont', 'healFont'}
local ranges = {{'scale', .6, 2}, {'critScale', 1, 2}, {'healCritScale', 1, 2}, {'plateOffset', -150, 150}}
local groups = {'enemy', 'friendly', 'self'}
local colors = {1, 2, 4, 8, 16, 32, 64, 'heal', 'critBorder', 'healCritBorder'}
local legacyAnchors = {'player', 'target'}
local function numberText(value) return string.format('%.17g', value) end

function H.ExportSettings()
    local db = GrinHitsCharDB
    local bits = {}
    for i, key in ipairs(flags) do bits[i] = db[key] and '1' or '0' end
    -- GHS1-5 imply includePets=true. Keep those exports compatible with older builds.
    local excludePets = db.includePets == false
    if not excludePets then bits[#bits] = nil end
    local parts = {table.concat(bits)}
    for _, key in ipairs(choices) do parts[#parts + 1] = db[key] end
    for _, field in ipairs(ranges) do parts[#parts + 1] = numberText(db[field[1]]) end
    for _, group in ipairs(groups) do
        local offset = db.unitOffsets[group]
        parts[#parts + 1] = offset.x .. ',' .. offset.y
    end
    for _, key in ipairs(colors) do
        local rgb = db.palette[key]
        parts[#parts + 1] = rgb and table.concat({numberText(rgb[1]), numberText(rgb[2]), numberText(rgb[3])}, ',') or '-'
    end
    for _, key in ipairs(legacyAnchors) do
        local pos = db.positions[key]
        parts[#parts + 1] = type(pos) == 'table' and type(pos.x) == 'number' and type(pos.y) == 'number'
            and numberText(pos.x) .. ',' .. numberText(pos.y) or '-'
    end
    local visibility = {}
    for _, group in ipairs(groups) do
        local keys = H.unitVisibility[group]
        visibility[#visibility+1] = db[keys.damage] and '1' or '0'
        visibility[#visibility+1] = db[keys.healing] and '1' or '0'
    end
    local mask = table.concat(visibility)
    if excludePets or mask ~= '111111' or db.critThickness ~= 2 or db.healCritThickness ~= 2 then
        parts[#parts + 1] = db.critThickness
        parts[#parts + 1] = db.healCritThickness
        if excludePets or mask ~= '111111' then
            parts[#parts+1] = mask
            return (excludePets and 'GHS6:' or 'GHS5:') .. table.concat(parts, ';') .. ';end'
        end
        return 'GHS4:' .. table.concat(parts, ';') .. ';end'
    end
    return 'GHS3:' .. table.concat(parts, ';') .. ';end'
end

local function validChoice(key, value)
    if key == 'target' then return value == 'all' or value == 'off' end
    if key == 'selfAnchor' then return value == 'body' or value == 'portrait' end
    if key == 'damageFont' or key == 'healFont' then
        if value == 'damage' then return key == 'healFont' end
        -- Font identifiers are client font basenames. The renderer resolves them
        -- against its local font list and falls back to Grin Pixel when absent.
        return value == 'pixel' or value == 'wow' or (#value <= 96 and value:match('%.ttf$')
            and not value:find('[/\\;,%c|]'))
    end
    for _, entry in ipairs(key == 'style' and H.styles or H.healStyles) do
        if entry[1] == value then return true end
    end
end

local function bounded(text, low, high)
    local value = tonumber(text)
    if value and value >= low and value <= high then return value end
end

local function pair(text, limit)
    local a, b = text:match('^([^,]+),([^,]+)$')
    local x, y = bounded(a, -limit, limit), bounded(b, -limit, limit)
    if x and y then return {x=x, y=y} end
end

local function decode(text)
    if type(text) ~= 'string' or #text > 4096 then return end
    local version, payload = text:match('^%s*GHS([123456]):([^%c]+);end%s*$')
    if not payload then return end
    local parts = {}
    for token in (payload .. ';'):gmatch('(.-);') do parts[#parts + 1] = token end
    local hasMask = version == '5' or version == '6'
    local hasThickness = hasMask or version == '4'
    if #parts ~= 1 + #choices + #ranges + #groups + #colors + #legacyAnchors + (hasMask and 3 or hasThickness and 2 or 0) then return end
    local bits = parts[1]
    if version == '1' then bits = bits .. '1' end
    if version == '1' or version == '2' then bits = bits .. '1' end
    if version ~= '6' then bits = bits .. '1' end
    if #bits ~= #flags or bits:find('[^01]') then return end
    local db = {palette={}, unitOffsets={}, positions={}}
    for i, key in ipairs(flags) do db[key] = bits:sub(i, i) == '1' end
    local index = 1
    local function take() index = index + 1; return parts[index] end
    for _, key in ipairs(choices) do
        local value = take()
        if not validChoice(key, value) then return end
        db[key] = value
    end
    for _, field in ipairs(ranges) do
        local value = bounded(take(), field[2], field[3])
        if not value then return end
        db[field[1]] = value
    end
    for _, group in ipairs(groups) do
        local pos = pair(take(), 150)
        if not pos or pos.x % 1 ~= 0 or pos.y % 1 ~= 0 then return end
        db.unitOffsets[group] = pos
    end
    for _, key in ipairs(colors) do
        local value = take()
        if value ~= '-' then
            local r, g, b = value:match('^([^,]+),([^,]+),([^,]+)$')
            r, g, b = bounded(r, 0, 1), bounded(g, 0, 1), bounded(b, 0, 1)
            if not (r and g and b) then return end
            db.palette[key] = {r, g, b}
        end
    end
    for _, key in ipairs(legacyAnchors) do
        local value = take()
        if value ~= '-' then
            local pos = pair(value, 100000)
            if not pos then return end
            db.positions[key] = pos
        end
    end
    for _, key in ipairs({'critThickness', 'healCritThickness'}) do
        local value = hasThickness and take() or '2'
        if value ~= '1.5' and not value:match('^[123]$') then return end
        db[key] = math.min(tonumber(value), 2)
    end
    if hasMask then
        local mask = take()
        if #mask ~= 6 or mask:find('[^01]') then return end
        for i, group in ipairs(groups) do
            local keys = H.unitVisibility[group]
            db[keys.damage] = mask:sub(2*i-1,2*i-1) == '1'
            db[keys.healing] = mask:sub(2*i,2*i) == '1'
        end
    end
    return db
end

function H.InitializeProfiles(initializeSettings)
    if type(GrinHitsDB) ~= 'table' or type(GrinHitsDB.profiles) ~= 'table' then
        -- The old account-wide variable held live settings. Give the first
        -- character those settings, then keep a clean seed for other alts.
        if type(GrinHitsCharDB) ~= 'table' then
            GrinHitsCharDB = type(GrinHitsDB) == 'table' and GrinHitsDB or {}
        end
        initializeSettings()
        GrinHitsDB = {profiles={}, starter=H.ExportSettings()}
    else
        if type(GrinHitsCharDB) ~= 'table' then GrinHitsCharDB = decode(GrinHitsDB.starter) or {} end
        initializeSettings()
    end
end

function H.ImportSettings(text)
    local settings = decode(text)
    if not settings then return false, 'Invalid or unsupported settings string.' end
    H.ReplaceSettings(settings)
    return true
end

function H.ProfileNames()
    local names = {}
    for name in pairs(GrinHitsDB.profiles) do names[#names + 1] = name end
    table.sort(names, function(a, b) return a:lower() < b:lower() end)
    return names
end

function H.ProfileName(text)
    local name = type(text) == 'string' and text:match('^%s*(.-)%s*$')
    if not name or name == '' or #name > 64 or name:find('[%c|]') then return end
    for saved in pairs(GrinHitsDB.profiles) do
        if saved:lower() == name:lower() then return saved end
    end
    return name
end

function H.SaveProfile(text, overwrite)
    local name = H.ProfileName(text)
    if not name then return false, 'Enter a profile name (up to 64 bytes).' end
    if GrinHitsDB.profiles[name] and not overwrite then return false, 'This profile already exists.' end
    GrinHitsDB.profiles[name] = H.ExportSettings()
    return true, name
end

function H.LoadProfile(name)
    return H.ImportSettings(GrinHitsDB.profiles[name])
end
