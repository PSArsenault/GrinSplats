local _, H = ...
local lanes,unlocked={},false
local defaults={enabled=true,player=true,target='all',friendly=true,selfAnchor='portrait',healing=true,scale=1,largeCrits=false,critScale=1.3,plateOffset=-32,style='Splat',schoolColors=false,otherFights=false,
    useSolo=true,useParty=false,useRaid=false,personalOnly=false,includePets=true,zeroAvoids=false,keepScrollingText=false,damage=true,nativeFallback=true,
    healStyle='Heal',useHealColor=true,useCritBorder=true,critThickness=1,healCritThickness=1}
H.unitVisibility={
    enemy={damage='enemyDamage',healing='enemyHealing'},
    friendly={damage='friendlyDamage',healing='friendlyHealing'},
    self={damage='selfDamage',healing='selfHealing'},
}
for _,keys in pairs(H.unitVisibility) do
    defaults[keys.damage],defaults[keys.healing]=true,true
end
local function visibleType(group,kind)
    local db=GrinHitsCharDB
    local key=kind=='heal' and 'healing' or 'damage'
    if not db[key] then return false end
    if group then return db[H.unitVisibility[group][key]] end
    return (db.player and db[H.unitVisibility.self[key]])
        or (db.target~='off' and db[H.unitVisibility.enemy[key]])
        or (db.friendly and db[H.unitVisibility.friendly[key]])
end
local neutralHeal={.56,.56,.56}
local colors={hit={.62,.045,.04},avoid={.08,.25,.72},heal={.55,.18,.72}}
H.schools={
    {mask=1, name='Physical', color=colors.hit},
    {mask=2, name='Holy', color={.76,.57,.08}},
    {mask=4, name='Fire', color={.94,.47,.04}},
    {mask=8, name='Nature', color={.16,.54,.10}},
    {mask=16, name='Frost', color={.10,.56,.67}},
    {mask=32, name='Shadow', color={.27,.13,.43}},
    {mask=64, name='Arcane', color={.69,.16,.48}},
}
H.critOptions={
    damage={thickness='critThickness',border='useCritBorder',color='critBorder',enlarge='largeCrits',scale='critScale'},
    healing={thickness='healCritThickness',border='useHealCritBorder',color='healCritBorder',enlarge='largeHealCrits',scale='healCritScale'},
}
local gold={1,.78,.18}
local defaultColors={heal=colors.heal,critBorder=gold,healCritBorder=gold}
for _,school in ipairs(H.schools) do defaultColors[school.mask]=school.color end
local palette={}
local function validChannel(value)
    return type(value)=='number' and value>=0 and value<=1
end
local function loadPalette()
    palette={}
    for key,default in pairs(defaultColors) do
        local custom=GrinHitsCharDB.palette[key]
        if type(custom)=='table' and validChannel(custom[1]) and validChannel(custom[2]) and validChannel(custom[3]) then
            palette[key]=custom
        else
            GrinHitsCharDB.palette[key]=nil
            palette[key]=default
        end
    end
end

local function damageColor(schoolMask)
    local mask=H.Plain(schoolMask)
    if type(mask)~='number' or mask<1 or mask>127 or mask%1~=0 then return colors.hit end
    if palette[mask] then return palette[mask] end
    local red,green,blue,count=0,0,0,0
    for _,school in ipairs(H.schools) do
        if math.floor(mask/school.mask)%2==1 then
            local color=palette[school.mask]
            red=red+color[1]
            green=green+color[2]
            blue=blue+color[3]
            count=count+1
        end
    end
    palette[mask]={red/count,green/count,blue/count}
    return palette[mask]
end
function H.GetPaletteColor(key)
    if defaultColors[key] then return palette[key] end
    return damageColor(key)
end

local artPath='Interface\\AddOns\\GrinHits\\'
local normalBorder={.04,.025,.025}
local function slotScale(s,scale)
    if s.drawScale~=scale then s:SetScale(scale); s.drawScale=scale end
end
local function paintSlot(s)
    local db=GrinHitsCharDB
    local healing=s.kind=='heal'
    local style=healing and db.healStyle or db.style
    local options=healing and H.critOptions.healing or H.critOptions.damage
    local trim=s.isCrit and db[options.border]
    local thickness=trim and db[options.thickness] or 0
    if style~=s.artStyle then
        s.border[1]:SetTexture(artPath..style..'Border.tga','CLAMP','CLAMP','NEAREST')
    end
    if style~=s.artStyle or thickness~=s.outlineThickness then
        local layer=thickness==2 and 'CritFill.tga' or thickness==1.5 and 'MediumFill.tga' or 'Fill.tga'
        s.fill[1]:SetTexture(artPath..style..layer,'CLAMP','CLAMP','NEAREST')
    end
    s.artStyle,s.outlineThickness=style,thickness
    local diameter=s.baseSize+(trim and 6 or 0)
    if style=='Spark' or style=='Classic' or (style=='Star' and trim) then diameter=diameter+4 end
    if s.diameter~=diameter then s:SetSize(diameter,diameter); s.diameter=diameter end
    slotScale(s,s.isCrit and db[options.enlarge] and db[options.scale] or 1)
    local color=colors[s.kind]
    if healing then color=db.useHealColor and palette.heal or neutralHeal
    elseif db.schoolColors and s.damageSchool then color=damageColor(s.damageSchool) end
    local border=trim and palette[options.color] or normalBorder
    -- Palette edits replace color tables. A reused slot can keep its tint.
    if s.drawBorder~=border then
        s.border[1]:SetVertexColor(border[1],border[2],border[3],1)
        s.drawBorder=border
    end
    if s.drawFill~=color then
        s.fill[1]:SetVertexColor(color[1],color[2],color[3],1)
        s.drawFill=color
    end
end
local function refreshPalette()
    loadPalette()
    for _,lane in pairs(lanes) do
        for _,slot in ipairs(lane.slots) do
            if slot.active then paintSlot(slot) end
        end
    end
end

function H.SetPaletteColor(key,r,g,b)
    if not defaultColors[key] or (type(key)=='number' and not GrinHitsCharDB.schoolColors) then return end
    if not (validChannel(r) and validChannel(g) and validChannel(b)) then return end
    local current=palette[key]
    if r==current[1] and g==current[2] and b==current[3] then return end
    local original=defaultColors[key]
    if r==original[1] and g==original[2] and b==original[3] then
        GrinHitsCharDB.palette[key]=nil
    else
        GrinHitsCharDB.palette[key]={r,g,b}
    end
    refreshPalette()
end

function H.ResetColors()
    GrinHitsCharDB.palette={}
    refreshPalette()
end
-- Tight diamond: silhouettes overlap while the number centres stay distinct.
local offsets={{0,16},{-21,0},{0,-16},{21,0}}
local clusterDrop=20
local numberFont=artPath..'GrinPixelNumbersFine.ttf'
-- Adding letters to the numeric font changes how its small digits rasterize.
local pixelTextPath=artPath..'GrinPixelText.ttf'
local fontProbe
local function checkPixelText()
    -- A hidden zero-size region can report unusable measurements during load.
    -- Measure only our own fixed lettering on a laid-out, transparent region.
    if not fontProbe then
        fontProbe=UIParent:CreateFontString(nil,'ARTWORK')
        fontProbe:SetPoint('CENTER',UIParent,'CENTER')
        fontProbe:SetSize(160,24)
        fontProbe:SetAlpha(0)
    end
    fontProbe:Show()
    if fontProbe:SetFont(pixelTextPath,14,'OUTLINE')==false then return end
    local path=fontProbe:GetFont()
    if not path or not path:lower():find('grinpixeltext.ttf',1,true) then return end
    fontProbe:SetText('iiii')
    local narrow=fontProbe:GetUnboundedStringWidth()
    fontProbe:SetText('mmmm')
    local wide=fontProbe:GetUnboundedStringWidth()
    if narrow>0 and wide>narrow*1.5 then return pixelTextPath end
end
function H.LoadPixelText()
    if H.pixelTextFont then return H.pixelTextFont end
    local ok,path=pcall(checkPixelText)
    if fontProbe then fontProbe:Hide() end
    if ok then H.pixelTextFont=path end
    return H.pixelTextFont
end
H.styles={{'Splat','Shaded'},{'Classic','Stepped'},{'Star','Starburst'},{'Round','Round'}}
H.healStyles={{'Heal','Plus'},{'Spark','Spark'},{'Heart','Heart'}}
H.fonts={{'pixel','Grin Pixel (Default)'}}
local fontFiles={pixel=numberFont}
function H.NumberFontSpec(id)
    return fontFiles[id],14,id=='pixel' and 'MONOCHROME' or 'OUTLINE'
end
local function loadFonts()
    if fontFiles.wow then return end
    local labels={['arialn.ttf']='Arial Narrow',['frizqt__.ttf']='Friz Quadrata',
        ['morpheus.ttf']='Morpheus',['skurri.ttf']='Skurri'}
    local native={}
    local function add(path)
        if type(path)~='string' then return end
        local name=path:lower():match('^fonts[/\\]([^/\\]+%.ttf)$')
        if not name then return end
        local id=name=='arialn.ttf' and 'wow' or name
        if fontFiles[id] then return end
        fontFiles[id]=path
        native[#native+1]={id,labels[name] or path:sub(7,-5)}
    end
    add('Fonts\\ARIALN.TTF') -- Existing WoW UI selections use this face.
    add(STANDARD_TEXT_FONT)
    add(UNIT_NAME_FONT)
    add(DAMAGE_TEXT_FONT)
    if GetFonts then
        for _,name in ipairs(GetFonts()) do
            local font=_G[name]
            if font and font.GetFont then add(H.Plain(font:GetFont())) end
        end
    end
    local locale=GetLocale and GetLocale() or 'enUS'
    if locale~='koKR' and locale~='zhCN' and locale~='zhTW' and locale~='ruRU' then
        add('Fonts\\FRIZQT__.TTF')
        add('Fonts\\MORPHEUS.TTF')
        add('Fonts\\SKURRI.TTF')
    end
    table.sort(native,function(a,b) return a[2]<b[2] end)
    for _,entry in ipairs(native) do H.fonts[#H.fonts+1]=entry end
end
local function selectChoice(key,choices,id)
    for _,entry in ipairs(choices) do
        if entry[1]==id then GrinHitsCharDB[key]=id; return end
    end
    GrinHitsCharDB[key]=choices[1][1]
end
function H.SetStyle(id)
    selectChoice('style',H.styles,id)
end
function H.SetHealStyle(id)
    selectChoice('healStyle',H.healStyles,id)
end
function H.SetNumberFont(key,id)
    if key=='healFont' and id=='damage' then
        GrinHitsCharDB.healFont=id
    elseif key=='damageFont' or key=='healFont' then
        selectChoice(key,H.fonts,id)
    end
end
local function text(parent,font)
    return parent:CreateFontString(nil,'OVERLAY',font or 'GameFontHighlightSmall')
end
local function clear(lane)
    if lane.updating then
        for _,s in ipairs(lane.slots) do
            if s.active then s:Hide(); s.active=false end
        end
        lane:SetScript('OnUpdate',nil)
        lane.updating=false
    end
    lane.preview=false; lane.plate=nil; lane.plateToken=nil; lane.lingering=false
    lane.position=nil; lane.finishing=false; lane.lastSlot=false
    lane.anchorGroup=nil; lane.portraitAnchor=false
    lane.next=1
    if not unlocked then lane.label:Hide() end
end
local function clearAll() for _,lane in pairs(lanes) do clear(lane) end end
local function getPlate(unit)
    if not (C_NamePlate and C_NamePlate.GetNamePlateForUnit) then return end
    local plate=H.Plain(C_NamePlate.GetNamePlateForUnit(unit))
    if plate and H.Plain(plate:IsForbidden())==false and H.Plain(plate:IsShown())==true then return plate end
end
local function visiblePlates()
    local plates=C_NamePlate and C_NamePlate.GetNamePlates and H.Plain(C_NamePlate.GetNamePlates())
    if type(plates)=='table' and (not canaccesstable or H.Plain(canaccesstable(plates))==true) then return plates end
end
local function playerPortrait()
    if not PlayerFrame or not PlayerFrame:IsVisible() then return end
    local container=PlayerFrame.PlayerFrameContainer
    local portrait=(container and container.PlayerPortrait) or PlayerFrame.portrait or PlayerPortrait
    if portrait and portrait:IsVisible() then return portrait end
end
local function plateUnit(plate)
    if not plate then return end
    if plate.GetUnit then return H.Plain(plate:GetUnit()) end
    return H.Plain(plate.namePlateUnitToken)
end
-- Only sample the original plate when both public security checks allow it.
local positionLifetime=.25
local function readablePlate(plate)
    return H.Plain(plate:IsForbidden())==false and plate.IsAnchoringRestricted
        and H.Plain(plate:IsAnchoringRestricted())==false and plate.IsAnchoringSecret
        and H.Plain(plate:IsAnchoringSecret())==false
end
local function samplePosition(plate,position)
    if not readablePlate(plate) or H.Plain(plate:IsShown())~=true then return end
    local x,y=plate:GetCenter()
    x,y=H.Plain(x),H.Plain(y)
    local scale=H.Plain(plate:GetEffectiveScale())
    if type(x)~='number' or type(y)~='number' or type(scale)~='number' or scale<=0 then return end
    position=position or {}
    position.x,position.y,position.at,position.plate=x*scale,y*scale,GetTime(),plate
    return position
end
local function anchorOffsets(group,portrait)
    local shift=GrinHitsCharDB.unitOffsets[group]
    local baseY=portrait and clusterDrop or GrinHitsCharDB.plateOffset
    if group=='enemy' then baseY=baseY-18 end  -- Leave room below the default cast bar.
    return shift.x,shift.y+baseY
end
local function limitOffset(value)
    return math.max(-150,math.min(150,math.floor((tonumber(value) or 0)+.5)))
end
local function positionOnUnit(lane)
    local x,y=anchorOffsets(lane.anchorGroup,lane.portraitAnchor)
    lane:ClearAllPoints()
    lane:SetPoint('CENTER',lane.plate,'CENTER',x,y)
end
function H.SetUnitOffset(group,axis,value)
    local shift=GrinHitsCharDB.unitOffsets[group]
    if not shift or (axis~='x' and axis~='y') then return end
    value=limitOffset(value)
    if shift[axis]==value then return end
    shift[axis]=value
    for _,lane in pairs(lanes) do
        if lane.anchorGroup==group and lane.plate and not lane.lingering
            and (lane.portraitAnchor or getPlate(lane.unit)==lane.plate) then
            positionOnUnit(lane)
        end
    end
end
local function placeAtPosition(lane,position,group)
    if not position or GetTime()-position.at>positionLifetime or not readablePlate(position.plate) then return false end
    -- SetPoint offsets use the moving frame's units. Both live lanes and the
    -- final-hit lane inherit UIParent's scale and use the same group offsets.
    local scale=UIParent:GetEffectiveScale()*GrinHitsCharDB.scale
    lane:ClearAllPoints()
    local x,y=anchorOffsets(group,false)
    lane:SetPoint('CENTER',UIParent,'BOTTOMLEFT',position.x/scale+x,position.y/scale+y)
    lane.position=nil; lane.plate=nil; lane.plateToken=nil; lane.lingering=true
    return true
end
local function liveAnchor(unit)
    if unit=='player' then
        local plate=GrinHitsCharDB.selfAnchor=='body' and getPlate(unit)
        if plate then return plate,false end
        local portrait=playerPortrait()
        if portrait then return portrait,true end
    end
    return getPlate(unit),false
end
local function anchor(lane,preview,group,visiblePlate)
    if lane.fixedAnchor then
        lane.preview=preview or false
        return true
    end
    -- A synchronous combat callback may already have validated this plate.
    -- Never reuse that lookup across callbacks or for the player portrait.
    local plate,isPortrait
    if visiblePlate and lane.unit~='player' then plate,isPortrait=visiblePlate,false
    else plate,isPortrait=liveAnchor(lane.unit) end
    if not plate then return false end
    if lane.lingering or (lane.plate and lane.plate~=plate) then clear(lane) end
    lane.preview=preview or false
    local reposition=lane.plate~=plate or lane.anchorGroup~=group or lane.portraitAnchor~=isPortrait
    lane.anchorGroup=group
    lane.portraitAnchor=isPortrait
    lane.plate=plate
    lane.plateToken=not isPortrait and plateUnit(plate) or nil
    if reposition then positionOnUnit(lane) end
    return true
end
local function finishLane(lane)
    if lane.finishing then return end
    local last=lane.lastSlot
    if lane.preview or lane.unit=='player' or not last or not last.active or GetTime()-last.started>=1.25 then
        clear(lane); return
    end
    if not placeAtPosition(lane,lane.position,lane.anchorGroup) then
        -- A UIParent-owned splat can keep its existing anchor after the plate
        -- hides. Never measure that anchor. Plate reassignment cancels it.
        if not lane.plate or not lane.plateToken or H.Plain(lane.plate:IsForbidden())~=false then
            clear(lane); return
        end
        lane.lingering=true; lane.position=nil
    end
    lane.finishing=true
    last.fadeAt=math.max(last.started+1,GetTime()+.9)
end
-- Fade every frame but leave fully opaque slots alone between fades.
local function slotAlpha(s,alpha)
    if s.drawAlpha~=alpha then s:SetAlpha(alpha); s.drawAlpha=alpha end
end
local function tick(lane)
    if not lane.finishing and lane.lingering and lane.plate and lane.plateToken and getPlate(lane.plateToken)~=lane.plate then
        finishLane(lane)
    end
    if not lane.fixedAnchor and not lane.lingering and liveAnchor(lane.unit)~=lane.plate then
        if lane==lanes.target and lane.plateToken and getPlate(lane.plateToken)==lane.plate then
            lane.lingering=true
        else
            finishLane(lane)
        end
    end
    local now,active=GetTime(),false
    if lane.position and lane.plate and now-lane.position.at>=.08
        and lane.plateToken and getPlate(lane.plateToken)==lane.plate then
        -- A transient missing sample must not erase the last readable one.
        -- placeAtPosition still enforces age and current restrictions.
        samplePosition(lane.plate,lane.position)
    end
    for _,s in ipairs(lane.slots) do
        if s.active then
            local age=now-s.started
            if s.fadeAt and now<s.fadeAt+.4 then
                slotAlpha(s,math.min(1,(s.fadeAt+.4-now)/.4)); active=true
            elseif age>=1.25 then s.active=false; s:Hide()
            else
                if age>=1 or s.drawAlpha~=1 then slotAlpha(s,H.Alpha(age,s.instant)) end
                active=true
            end
        end
    end
    if not active then clear(lane) end
end
local function slotFont(s,path,size,flags)
    if s.drawFont==path and s.drawSize==size and s.drawFlags==flags then return end
    if s.number:SetFont(path,size,flags)~=false then
        s.drawFont,s.drawSize,s.drawFlags=path,size,flags
    else
        s.drawFont=nil
    end
end
local function splat(parent)
    local s=CreateFrame('Frame',nil,parent)
    s:SetSize(42,42); s:EnableMouse(false)
    s.fill={}; s.border={}
    -- Two authored pixel textures replace the horizontal geometry strips.
    local asset='Interface\\AddOns\\GrinHits\\'
    local border=s:CreateTexture(nil,'BACKGROUND')
    border:SetTexture(asset..'SplatBorder.tga','CLAMP','CLAMP','NEAREST')
    border:SetAllPoints(s)
    border:SetVertexColor(.04,.025,.025,1); s.border[1]=border
    local fill=s:CreateTexture(nil,'ARTWORK')
    fill:SetTexture(asset..'SplatFill.tga','CLAMP','CLAMP','NEAREST')
    fill:SetAllPoints(s); s.fill[1]=fill
    s.number=text(s); slotFont(s,numberFont,14,'MONOCHROME')
    s.number:SetPoint('CENTER'); s.number:SetTextColor(1,1,1)
    s.number:SetShadowColor(0,0,0,1); s.number:SetShadowOffset(1,-1)
    s.active=false; s:Hide(); return s
end
local function createLane(unit,x,y,title,fixedAnchor)
    local lane=CreateFrame('Frame',nil,fixedAnchor or UIParent,'BackdropTemplate')
    lane.fixedAnchor=fixedAnchor or false
    lane.unit=unit; lane.preview=false; lane.lingering=false; lane.finishing=false; lane.lastSlot=false
    lane.updating=false
    lane:SetSize(150,105)
    if not fixedAnchor or fixedAnchor==UIParent then lane:SetFrameStrata('HIGH') end
    lane:SetClampedToScreen(false)
    lane:SetMovable(true); lane:RegisterForDrag('LeftButton'); lane:EnableMouse(false)
    lane:SetBackdrop({bgFile='Interface\\Buttons\\WHITE8X8'})
    lane:SetBackdropColor(0,0,0,0)
    local pos=GrinHitsCharDB.positions[unit]
    lane:SetPoint('CENTER',fixedAnchor or UIParent,'CENTER',pos and pos.x or x,pos and pos.y or y)
    lane:SetScale(GrinHitsCharDB.scale)
    lane.label=text(lane); lane.label:SetPoint('TOP',0,0); lane.label:SetText(title); lane.label:Hide()
    lane.slots={}; lane.next=1
    for i,offset in ipairs(offsets) do
        local s=splat(lane); s:SetPoint('CENTER',offset[1],offset[2]-clusterDrop); lane.slots[i]=s
    end
    lanes[unit]=lane
end
local function show(unit,kind,amount,crit,preview,schoolMask,personalHit,alreadyPlaced,group,visiblePlate)
    group=personalHit and 'enemy' or group
    if not visibleType(group,kind) then
        if H.SupportEvent and not preview then H.SupportEvent('hidden') end -- beta-only
        return 'hidden type'
    end
    local lane=lanes[unit]; if not lane then return 'no lane' end
    -- Preserve a finishing target splat when the player immediately hits the
    -- next mob. Reuse at most four spare lanes across rapid target changes.
    if lane.finishing and not alreadyPlaced and not lane.fixedAnchor
        and lane.lastSlot and GetTime()<lane.lastSlot.fadeAt+.4 then
        local spare=1
        while spare<4 and lanes[spare] and lanes[spare].finishing do spare=spare+1 end
        local replacement=lanes[spare]
        if replacement then clear(replacement); replacement.unit=unit; lanes[unit]=replacement
        else createLane(unit,0,0,'') end
        lanes[spare],lane=lane,lanes[unit]
    end
    if not alreadyPlaced and not anchor(lane,preview,group,visiblePlate) then
        if H.SupportEvent and not preview then H.SupportEvent('noAnchor') end -- beta-only
        return 'no visible anchor'
    end
    local index=H.ChooseSlot(lane.slots,amount,GetTime(),lane.next)
    if not index then
        if H.SupportEvent and not preview then H.SupportEvent('full') end -- beta-only
        return 'four larger hits visible'
    end
    local s=lane.slots[index]; lane.next=index%4+1
    local readable=H.Plain(amount)
    local numericAvoid=kind=='avoid' and (GrinHitsCharDB.zeroAvoids or readable=='0')
    s.rank=type(readable)=='number' and readable or nil
    -- Restricted amounts get enough space for four digits without inspecting them.
    local diameter=numericAvoid and 26 or 42
    if type(readable)=='number' then
        if readable<100 then diameter=26 elseif readable<1000 then diameter=34 end
    end
    s.kind=kind
    s.isCrit=crit and kind~='avoid' or false
    s.baseSize=diameter
    s.damageSchool=kind=='hit' and H.Plain(schoolMask) or false
    paintSlot(s)
    local level=crit and 30 or 20
    if s.drawLevel~=level then s:SetFrameLevel(level); s.drawLevel=level end
    local font=GrinHitsCharDB.damageFont
    if kind=='heal' and GrinHitsCharDB.healFont~='damage' then font=GrinHitsCharDB.healFont end
    if kind=='avoid' and not numericAvoid then
        if font=='pixel' and H.pixelTextFont and type(readable)=='string' then
            -- Longer labels such as Reflect need the narrower 10-unit grid.
            slotFont(s,H.pixelTextFont,#readable>=6 and 10 or 11,'OUTLINE')
        else
            slotFont(s,font=='pixel' and fontFiles.wow or fontFiles[font],11,'OUTLINE, MONOCHROME')
        end
    else
        slotFont(s,H.NumberFontSpec(font))
    end
    -- SetText is the sole sink for potentially secret combat amounts.
    s.number:SetText(numericAvoid and '0' or amount)
    if not preview and lane.plateToken and unit~='player' then
        lane.position=samplePosition(lane.plate,lane.position) or lane.position or (personalHit and personalHit.position)
    end
    lane.lastSlot=s; s.fadeAt=false
    s.instant=personalHit~=nil
    s.started=personalHit and (personalHit.displayAt or personalHit.at) or GetTime()
    slotAlpha(s,H.Alpha(GetTime()-s.started,s.instant))
    if not s.active then s.active=true; s:Show() end
    if not lane.updating then
        lane.updating=true
        lane.label:Hide(); lane:SetScript('OnUpdate',tick)
    end
    if H.SupportEvent and not preview then H.SupportEvent(kind=='heal' and 'healShown' or kind=='avoid' and 'avoidShown' or 'shown') end -- beta-only
    return 'shown'
end
local function lock(value)
    unlocked=value
    for _,lane in pairs(lanes) do
        lane:EnableMouse(value); lane:SetBackdropColor(0,0,0,value and .35 or 0)
        lane.label:SetShown(value)
    end
end
function H.PreviewMode(requested)
    local damage=requested~='healing' and GrinHitsCharDB.damage
    local healing=requested~='damage' and GrinHitsCharDB.healing
    if damage and healing then return 'both' end
    if damage then return 'damage' end
    if healing then return 'healing' end
end
-- Shuffle a complete set so every school gets a turn before the next round.
local function sampleDeck(mode,loop)
    if mode=='healing' then
        return GrinHitsCharDB.healing and {'heal','heal','heal','heal'} or {}
    end
    local cards={1,2,4,8,16,32,64,'avoid'}
    if mode~='damage' and GrinHitsCharDB.healing then
        for i=1,(loop and 4 or 1) do cards[#cards+1]='heal' end
    end
    for i=#cards,2,-1 do
        local j=math.random(i)
        cards[i],cards[j]=cards[j],cards[i]
    end
    return cards
end
local outcomes=H.avoidLabels
local function drawSample(key,card,crit,group,burstHit)
    if card=='avoid' and not burstHit then
        show(key,'avoid',outcomes[math.random(#outcomes)],false,true,nil,nil,nil,group)
        return
    end
    if card=='avoid' then card=2^math.random(0,6) end
    local healing=card=='heal'
    local amount
    if burstHit==1 then
        amount=math.random(8,24)
        crit=false
    elseif crit then amount=math.random(1000,2999)
    elseif burstHit==5 then amount=math.random(480,950)
    elseif healing then amount=math.random(25,460)
    else amount=math.random(burstHit and 25 or 8,260) end
    show(key,healing and 'heal' or 'hit',amount,crit,true,card,nil,nil,group)
end
local function sameUnit(a,b)
    if C_Secrets and C_Secrets.CanCompareUnitTokens
        and H.Plain(C_Secrets.CanCompareUnitTokens(a,b))~=true then return nil end
    return H.Plain(UnitIsUnit(a,b))
end
local function unitCategory(unit)
    if unit=='player' then return GrinHitsCharDB.player and 'self' end
    if H.Plain(UnitCanAttack('player',unit)) then
        return GrinHitsCharDB.target~='off' and 'enemy'
    end
    return GrinHitsCharDB.friendly and H.Plain(UnitCanAssist('player',unit))==true
        and sameUnit(unit,'player')==false and 'friendly'
end
local function eligible(unit)
    return H.IsActive() and unitCategory(unit)
end

local panelTest={generation=0}
local worldTest={generation=0}
local function sampleDelay(rhythm)
    if rhythm then
        if rhythm.burstHit then
            if rhythm.burstHit<5 then
                rhythm.burstHit=rhythm.burstHit+1
                return math.random(11,18)/100
            end
            rhythm.burstHit=nil
            return 1.25
        end
        rhythm.singles=(rhythm.singles or math.random(5,8))-1
        if rhythm.singles==0 then
            rhythm.singles=nil
            rhythm.burstHit=1
            return 1.3 -- let previous hits expire before demonstrating the four-slot limit
        end
    end
    return math.random(30,85)/100
end
local function sampleLocations(card,crit,nextSample)
    local used,now,delay=0,GetTime(),.75
    local function emit(unit,group)
        used=used+1
        local key='demo'..used
        if not lanes[key] then createLane(key,0,0,'') end
        local lane=lanes[key]
        if lane.unit~=unit then
            clear(lane)
            lane.unit=unit
            lane.sampleRhythm={}
            lane.nextSample=now+(used==1 and 0 or math.random(6,28)/100)
        end
        if nextSample then
            if lane.nextSample<=now then
                local sample,critical=nextSample()
                if sample and (sample~='heal' or GrinHitsCharDB.healing) then
                    drawSample(key,sample,critical,group,lane.sampleRhythm.burstHit)
                end
                lane.nextSample=now+sampleDelay(lane.sampleRhythm)
            end
            delay=math.min(delay,math.max(.1,lane.nextSample-now))
        else
            drawSample(key,card,crit,group)
        end
    end
    if card=='heal' and not GrinHitsCharDB.healing then return 0,delay end
    if eligible('player') and liveAnchor('player') then emit('player','self') end
    local playerPlate=getPlate('player')
    local enemies,friends=0,0
    for _,frame in ipairs(visiblePlates() or {}) do
        local plate=H.Plain(frame)
        if plate and plate~=playerPlate and H.Plain(plate:IsForbidden())==false and H.Plain(plate:IsShown())==true then
            local unit=plateUnit(plate)
            local category=unit and eligible(unit)
            if category=='enemy' and enemies<4 then emit(unit,category); enemies=enemies+1
            elseif category=='friendly' and friends<4 then emit(unit,category); friends=friends+1 end
            if enemies==4 and friends==4 then break end
        end
    end
    for i=used+1,9 do
        local lane=lanes['demo'..i]
        if lane then clear(lane); lane.unit=false end
    end
    return used,delay
end
local function stopPreview(state)
    state.generation=state.generation+1
    if state.timer then state.timer:Cancel(); state.timer=nil end
    if state==panelTest then
        if lanes.panelSample then clear(lanes.panelSample) end
    else
        H.testMode=false
        for i=1,9 do
            local lane=lanes['demo'..i]
            if lane then clear(lane); lane.unit=false end
        end
    end
end
function H.StopStaticTest() stopPreview(panelTest) end
function H.StopQuickPreview()
    stopPreview(panelTest)
    stopPreview(worldTest)
end
local function moveCard(cards,index,wanted)
    for i=index,#cards do
        if cards[i]==wanted or (wanted=='school' and type(cards[i])=='number') then
            cards[index],cards[i]=cards[i],cards[index]
            return
        end
    end
end
local function preview(sampleAnchor,firstSchool,requestedMode,loop)
    local state=sampleAnchor and panelTest or worldTest
    stopPreview(state)
    local mode=H.PreviewMode(requestedMode)
    if not mode then return end
    if not sampleAnchor and not H.IsActive() then return end
    local cards=sampleDeck(mode,loop)
    if #cards==0 then return end
    if sampleAnchor and not lanes.panelSample then
        createLane('panelSample',0,clusterDrop,'',sampleAnchor)
    end
    local generation=state.generation
    local function current() return generation==state.generation end
    if loop and not sampleAnchor then
        H.testMode=true
        local function nextSample()
            if #cards==0 then cards=sampleDeck(mode,true) end
            return table.remove(cards),math.random(4)==1
        end
        local function pulse()
            if not current() then return end
            local effective=H.PreviewMode(requestedMode)
            if not H.IsActive() or not effective then stopPreview(state); return end
            if effective~=mode then
                mode=effective
                cards=sampleDeck(mode,true)
            end
            local _,delay=sampleLocations(nil,nil,nextSample)
            state.timer=C_Timer.NewTimer(delay,pulse)
        end
        pulse()
        return
    end
    local critSchool=2^math.random(0,6)
    local focusCrit=firstSchool=='critBorder' or firstSchool=='healCritBorder'
    local critIndex=focusCrit and 1 or 2
    local extraCritIndex
    if sampleAnchor then
        local firstCard=firstSchool=='healCritBorder' and 'heal' or (focusCrit and 'school' or firstSchool)
        moveCard(cards,1,firstCard or 'school')
        local mixHeal=mode~='damage' and GrinHitsCharDB.healing and cards[1]~='heal'
        moveCard(cards,2,mixHeal and 'heal' or 'school')
        if mixHeal then
            -- A mixed replay shows normal and critical examples of both kinds.
            cards[#cards+1]='heal'
            moveCard(cards,3,'school')
            moveCard(cards,4,'heal')
            extraCritIndex=critIndex==1 and 4 or 3
        end
    end
    local shuffledRound=false
    local rhythm=loop and {} or nil
    local index=0
    local function step()
        if not current() then return end
        index=index+1
        if index>#cards then
            cards=sampleDeck(mode,loop)
            if #cards==0 then stopPreview(state); return end
            shuffledRound=true
            index=1
        end
        local i=index
        local card=cards[i]
        if sampleAnchor then
            local db=GrinHitsCharDB
            if db.enabled and (db.player or db.friendly or db.target~='off') and (card~='heal' or db.healing) then
                local critical=(not shuffledRound and (i==critIndex or i==extraCritIndex)) or (shuffledRound and math.random(4)==1)
                drawSample('panelSample',card,critical,nil,rhythm and rhythm.burstHit)
            end
        else
            local count=sampleLocations(card,card==critSchool or (mode=='healing' and i==critIndex))
            if i==1 and count==0 then
                print('|cffffcc55GrinSplats:|r No visible preview anchors match your current settings.')
            end
        end
        if loop then state.timer=C_Timer.NewTimer(sampleDelay(rhythm),step)
        elseif i<#cards then C_Timer.After(sampleDelay(),step) end
    end
    step()
end
H.PlayPreview=preview
local function say(msg) print('|cffffcc55GrinSplats:|r '..msg) end
function H.SetScale(value)
    GrinHitsCharDB.scale=math.max(.6,math.min(2,tonumber(value) or 1))
    for _,lane in pairs(lanes) do lane:SetScale(GrinHitsCharDB.scale) end
end
function H.SetCritSize(enabled,value,mode)
    local options=H.critOptions[mode or 'damage']
    local scale=math.max(1,math.min(2,tonumber(value) or 1.3))
    GrinHitsCharDB[options.enlarge]=enabled or false
    GrinHitsCharDB[options.scale]=scale
    for _,lane in pairs(lanes) do
        for _,s in ipairs(lane.slots) do
            if s.active and s.isCrit and (s.kind=='heal')==(mode=='healing') then
                slotScale(s,enabled and scale or 1)
            end
        end
    end
end
function H.SetTestMode(enabled,mode)
    if enabled then preview(nil,nil,mode,true)
    else stopPreview(worldTest) end
end
-- UNIT_COMBAT has no attacker. Keep only the two latest target impacts and
-- accept an isolated impact near one observable player action, in either order.
local matchWindow=.15
-- Auto-attacks can report on contact, or well after PLAYER_SWING.
-- The Dec 18 physical reports arrived 362-624 ms later. Keep this
-- second interval separate from spells, ranged autos and the fast path.
local contactWindow,meleeStart,meleeEnd=.04,.30,.65
local estimatedWindow=.08
local estimatedLead=.055
local partySpellWindow=.65
-- Two-person party captures include paired projectile echoes up to 1.147 s.
-- Keep the normal deadline for the first reply and for every estimate.
local flightWindow=1.20
-- Recorded ranged ability impacts arrived up to 900 ms after cast success.
-- Keep their wider deadline separate from melee, instant spells and autos.
local partyShotWindow=.95
local soloProjectileWindow=2.25
local maxSoloRangedWindow=3
local latestHit,previousHitAt,previousSchool,lastActionAt,pending,departing,settledStrike
-- A single settled strike can still acquire a life-steal report on the
-- following frame. This never delays the primary or extends its cast slot.
local leechTail
-- One launch and at most one clean predecessor. Never persist item or cast IDs.
local shots={}
local singleSchool={[1]=true,[2]=true,[4]=true,[8]=true,[16]=true,[32]=true,[64]=true}
function shots.clear()
    shots.seed,shots.at,shots.id,shots.spell,shots.item=nil,nil,nil,nil,nil
    shots.groupAt,shots.groupPlate,shots.groupSpell=nil,nil,nil
    shots.cachedItem,shots.cachedSchool,shots.retryAt=nil,nil,nil
    if pending and pending.shot then pending.shot.invalid=true end
end
local leechWindow=.050001 -- 50 ms, including floating-point clock rounding
local targetChangedAt
local areaCast,lastAreaAction,groundField
-- SENT and SUCCEEDED can interleave when the player queues a second spell.
local sentCasts={}
local function findSentCast(id,spell,consume)
    if type(id)~='string' or type(spell)~='number' then return end
    local now=GetTime()
    for i=#sentCasts,1,-1 do
        local entry=sentCasts[i]
        if now-entry.at>60 then table.remove(sentCasts,i)
        elseif entry.id==id then
            if consume then table.remove(sentCasts,i) end
            if entry.spell==spell then return entry end
            return
        end
    end
end
local function forgetSentPlate(unit,plate)
    for i=#sentCasts,1,-1 do
        local entry=sentCasts[i]
        if (unit and entry.observedToken==unit) or (plate and entry.observed==plate) then
            entry.observed,entry.observedToken=nil,nil
        end
        if (unit and entry.token==unit) or (plate and entry.plate==plate) then table.remove(sentCasts,i) end
    end
end
local aliasTime,aliasPlate,targetReports,plateReports
local kills={reports={}}
local function clearMatches(keepDeparting,keepSentCasts)
    shots.clear()
    kills.opener=nil
    if not keepDeparting then
        kills.credit,kills.petAction=nil,nil
        kills.reports={}
        departing=nil; aliasTime=nil; aliasPlate=nil
        if not keepSentCasts then sentCasts={} end
        areaCast,lastAreaAction,groundField=nil,nil,nil
    end
    latestHit,previousHitAt,previousSchool,lastActionAt,pending=nil,nil,nil,nil,nil
    settledStrike,leechTail=nil,nil
end
-- Some nameplates can be anchored to, but never measured. Prepare a normal
-- UIParent-owned lane *while the recipient is visible*. Nothing is drawn
-- until the matcher confirms a real impact. Each unit token reuses its lane.
local function prepareImpact(plate)
    local position=samplePosition(plate)
    if position then return position end
    local token=plateUnit(plate)
    if type(token)~='string' or not token:match('^nameplate%d+$') or getPlate(token)~=plate then return end
    if not lanes[token] then createLane(token,0,0,'') end
    local lane=lanes[token]
    if not lane.updating and not lane.preview then anchor(lane,false,'enemy',plate) end
end
local function originalLane(lane,hit)
    return lane and not lane.preview and lane.anchorGroup=='enemy' and hit.token
        and lane.plate==hit.plate and lane.plateToken==hit.token and lane
end
local function showFinalAtPosition(hit,lane)
    if not lane then
        local target=originalLane(lanes.target,hit)
        local other=originalLane(lanes[hit.token],hit)
        lane=target or other
        local position=hit.position
        if target and target.position and (not position or target.position.at>position.at) then
            position=target.position
        end
        if other and other.position and (not position or other.position.at>position.at) then
            position=other.position
        end
        if not lane and position then
            if not lanes.lastTargetHit then createLane('lastTargetHit',0,0,'',UIParent) end
            lane=lanes.lastTargetHit
        end
        if lane and placeAtPosition(lane,position,'enemy') then
            if lane==lanes.lastTargetHit then clear(lane) end
        elseif H.groupKey~='useSolo' and not hit.established and not kills.confirmed(hit) then
            if H.SupportEvent then H.SupportEvent('noAnchor') end -- beta-only
            return
        elseif lane and lane.plate==hit.plate and hit.token and lane.plateToken==hit.token
            and GetTime()-hit.at<1 and H.Plain(hit.plate:IsForbidden())==false then
            local current=plateUnit(hit.plate)
            if current and current~=hit.token then return end
            lane.lingering=true
        else
            if H.SupportEvent then H.SupportEvent('noAnchor') end -- beta-only
            return
        end
    end
    local result=show(lane.unit,hit.kind,hit.amount,hit.crit,false,hit.school,hit,true)
    if result=='shown' then
        lane.finishing=true
        lane.lastSlot.fadeAt=math.max(lane.lastSlot.started+1,GetTime()+.9)
    end
    return lane
end
local function renderPersonalHit(hit,removed,finalLane)
    -- A credited kill and a pending cast may both refer to this one wound.
    if hit.presented then
        return
    end
    local selected=getPlate('target')
    if H.usingNativeOutgoing or not GrinHitsCharDB.personalOnly or not H.IsActive()
        or GrinHitsCharDB.target=='off' then
        return
    end
    hit.presented=true
    if removed then
        return showFinalAtPosition(hit,finalLane)
    elseif selected==hit.plate then
        show('target',hit.kind,hit.amount,hit.crit,false,hit.school,hit,nil,nil,selected)
    elseif hit.token and getPlate(hit.token)==hit.plate then
        -- The selected target can change while the struck mob's own plate is still visible.
        local key=hit.token
        local attached=lanes.target.plate==hit.plate
        if attached then
            key='target'
            lanes.target.plateToken=hit.token
            lanes.target.lingering=true
        elseif not lanes[key] then
            createLane(key,0,0,'')
        end
        show(key,hit.kind,hit.amount,hit.crit,false,hit.school,hit,attached,nil,hit.plate)
    else
        return showFinalAtPosition(hit,finalLane)
    end
end
local periodic=H.NewPeriodicTracker(plateUnit,prepareImpact,renderPersonalHit)
-- A passive effect may have no cast event. Only accept an otherwise
-- unclaimed WOUND when the public kill event credits this exact victim to
-- the player in the same frame. A death, a heal or a selected mob alone
-- never qualifies. GUIDs stay in memory for this batch only.
local function publicIdentity(unit)
    if not UnitGUID or (C_Secrets and C_Secrets.ShouldUnitIdentityBeSecret
        and H.Plain(C_Secrets.ShouldUnitIdentityBeSecret(unit))~=false) then return end
    local id=H.Plain(UnitGUID(unit))
    if type(id)=='string' and id~='' and id~='0000000000000000' then return id end
end
function kills.confirmed(hit)
    local r=kills.reports[hit.token]
    return r and r.at==hit.at and r.plate==hit.plate and r.credit and not r.conflict and not r.credit.invalid
end
-- A single same-frame wound can look exactly like our scheduled tick
-- even when the game publicly credits the kill to another player.
-- Multiple wounds make credit ambiguous. Strict estimates must reject
-- the whole batch when it includes a publicly credited foreign kill.
function periodic.foreignKill(hit,strict)
    local r=kills.reports[hit.token]
    -- A later impact reuses this token's report while an earlier one
    -- may still be waiting for a collision window to close.
    if strict and r and r.foreignAt==hit.at and r.foreignPlate==hit.plate then return true end
    return r and r.foreign and (strict or not r.conflict) and r.at==hit.at and r.plate==hit.plate
end
function periodic.uncertainDeath(hit)
    return kills.unknownKillAt==hit.at and hit.token and getPlate('target')~=hit.plate
        and UnitIsDead and H.Plain(UnitIsDead(hit.token))==true
end
function periodic.claimExpiry(a)
    local r=kills.reports[a.token]
    local hit=r and r.hit
    if not hit or hit.used or hit.presented or r.conflict or r.credit or r.foreign or r.at~=a.at
        or hit.at~=a.at or hit.plate~=a.plate or hit.school~=a.school or kills.unknownKillAt==a.at then return false end
    hit.used=true
    return true
end
function kills.bind(batch,report)
    if not report or report.at~=batch.at or report.credit then return end
    if getPlate(report.token)~=report.plate then return end
    local id=publicIdentity(report.token)
    if not id then
        return
    end
    local credit=batch[id]
    if not credit then return end
    if credit.foreign then
        report.foreign,report.foreignAt,report.foreignPlate=true,report.at,report.plate
        return
    end
    if credit.report and credit.report~=report then credit.invalid=true; return end
    report.credit=credit
    credit.report=report
    if report.hit and not report.hit.position then report.hit.position=prepareImpact(report.plate) end
end
function kills.finish(credit,removed)
    if credit.done then return end
    credit.done=true
    if credit.companion and not GrinHitsCharDB.includePets then return end
    local r=credit.report
    if not r then return end
    if credit.invalid or r.conflict or r.credit~=credit then return end
    local hit=r.hit
    if not hit or hit.presented then return end
    if not removed and getPlate(r.token)~=r.plate then return end
    hit.used=true
    renderPersonalHit(hit,removed)
end
-- Only a public kill credit and an exact, currently owned unit can
-- identify a companion. A summoned name or an attack timer proves neither.
-- A guardian tanking a mob can be its target even with friendly plates off.
-- Check only current tokens. Never cache owners across token or pet changes.
kills.guardianUnits={'targettarget','target','mouseover'}
function kills.owned(token)
    if not UnitIsOwnerOrControllerOfUnit or type(token)~='string'
        or (C_Secrets and C_Secrets.ShouldUnitIdentityBeSecret
            and H.Plain(C_Secrets.ShouldUnitIdentityBeSecret(token))~=false)
        or (C_Secrets and C_Secrets.CanCompareUnitTokens
            and H.Plain(C_Secrets.CanCompareUnitTokens('player',token))~=true) then return end
    return H.Plain(UnitIsOwnerOrControllerOfUnit('player',token))
end
function kills.companion(id,victim)
    if not (id:match('^Pet%-') or id:match('^Creature%-')) then return end
    if UnitExists and H.Plain(UnitExists('pet'))==true and publicIdentity('pet')==id then
        return 'killPet'
    end
    if not UnitIsOwnerOrControllerOfUnit then return end
    for _,token in ipairs(kills.guardianUnits) do
        if UnitExists and H.Plain(UnitExists(token))==true and publicIdentity(token)==id then
            if kills.owned(token)==true then return 'killGuardian' end
            return
        end
    end
    local plates=visiblePlates()
    if not plates then return end
    for _,item in ipairs(plates) do
        local frame=H.Plain(item)
        if frame and H.Plain(frame:IsForbidden())==false and H.Plain(frame:IsShown())==true then
            local token=plateUnit(frame)
            if type(token)=='string' and token:match('^nameplate%d+$') then
                local guid=publicIdentity(token)
                if guid==id and UnitExists and H.Plain(UnitExists(token))==true and getPlate(token)==frame
                    and kills.owned(token)==true then return 'killGuardian' end
                -- Friendly plates can be hidden. Follow only the exact
                -- victim's target, requiring a live, owned attacker.
                if guid==victim and getPlate(token)==frame then
                    local target=token..'target'
                    if H.Plain(UnitExists(target))==true and publicIdentity(target)==id
                        and kills.owned(target)==true then return 'killGuardian' end
                end
            end
        end
    end
end
function kills.notify(attacker,victim)
    if not H.IsActive() or not GrinHitsCharDB.personalOnly or H.usingNativeOutgoing
        or GrinHitsCharDB.target=='off' or not visibleType('enemy','hit') then return end
    attacker,victim=H.Plain(attacker),H.Plain(victim)
    local me=publicIdentity('player')
    if not me or type(attacker)~='string' or type(victim)~='string' or victim==''
        or victim=='0000000000000000' then
        if pending and (pending.earlyCombo or pending.directEcho or (pending.rangedAuto and pending.partySpell)) then
            pending.unknownKillAt=GetTime()
        end
        kills.petBlockedAt=GetTime()
        kills.unknownKillAt=kills.petBlockedAt
        return
    end
    if victim==me or attacker==victim or victim=='at' then return end
    local companion=attacker~=me and GrinHitsCharDB.includePets and kills.companion(attacker,victim)
    local sameFrame=kills.credit and kills.credit.at==GetTime() and kills.credit[victim]
    if sameFrame then
        if sameFrame.source~=attacker then
            sameFrame.invalid=true
        end
        return
    end
    if attacker~=me and not companion then
        -- A foreign or excluded companion can also land the last wound.
        -- Apply the same veto as for another player, tied to the victim.
        if not (attacker:match('^Player%-') or attacker:match('^Pet%-') or attacker:match('^Creature%-')) then return end
        local m=pending
        if m and m.partySpell and m.token and not m.ambiguous
            and ((m.rangedAuto and not m.shot and not m.combo) or (m.flightUntil and m.combo and m.limit==2))
            and GetTime()<=(m.flightUntil or m.expires) and getPlate('target')==m.plate
            and getPlate(m.token)==m.plate and publicIdentity(m.token)==victim then
            m.otherKillAt=GetTime()
        end
    end
    local now=GetTime()
    local batch=kills.credit
    if not batch or batch.at~=now then
        batch={at=now}
        kills.credit=batch
        C_Timer.After(0,function()
            if kills.credit~=batch then return end
            kills.credit=nil
            for id,credit in pairs(batch) do
                if id~='at' and not credit.foreign then kills.finish(credit,false) end
            end
        end)
    end
    if attacker~=me and not companion then
        batch[victim]={foreign=true,source=attacker}
        for _,r in pairs(kills.reports) do kills.bind(batch,r) end
        return
    end
    batch[victim]={companion=companion,source=attacker}
    for _,r in pairs(kills.reports) do kills.bind(batch,r) end
    if companion then return end -- Never borrow a later player projectile.
    -- Credit can precede target loss and the last plate-only wound by a
    -- frame. Keep it on this one outstanding action, never on a global
    -- victim queue. Passive and off-target effects remain same-frame only.
    local m=pending
    if not batch[victim].report and m and m.partySpell and not m.estimated and not m.ambiguous
        and m.count==0 and not m.blockedUntil and now<=m.expires and m.token
        and getPlate('target')==m.plate and getPlate(m.token)==m.plate and publicIdentity(m.token)==victim then
        m.killAt,m.victim=now,victim
    end
end
function kills.observe(plate,unit,mask)
    local token=unit=='target' and plateUnit(plate) or unit
    if type(token)~='string' or not token:match('^nameplate%d+$') then return end
    local now=GetTime()
    local r=kills.reports[token]
    if not r then r={}; kills.reports[token]=r end
    local alias=unit=='target' and 'target' or 'nameplate'
    if r.at~=now then
        r.at,r.plate,r.token,r.mask=now,plate,token,mask
        r.hit,r.credit,r.conflict,r.target,r.nameplate,r.foreign=nil,nil,nil,nil,nil,nil
    elseif r[alias] or r.plate~=plate or r.mask~=mask then
        r.conflict=true
    end
    r[alias]=true
    -- Only one alias may nominate this hit. Count competing reports even
    -- when they later take a different path (periodic, area or direct).
    if r.conflict or (r.target and r.nameplate) then return end
    if kills.credit then kills.bind(kills.credit,r) end
    return r
end
function kills.offer(report,hit,match)
    if not report or not hit or hit.kind~='hit' then return end
    report.hit=hit
    if match and match.killAt and match==departing and not pending and not report.credit
        and report.nameplate and not report.target and report.token==match.token
        and hit==match.hit and match.count==1 and not match.ambiguous
        and hit.at>match.killAt and hit.at-match.killAt<=.08 and hit.at<=match.expires
        and singleSchool[hit.school] and (match.rangedAuto or match.expectedSchool==hit.school)
        and not getPlate('target') and getPlate(match.token)==match.plate
        and publicIdentity(match.token)==match.victim then
        local credit={report=report}
        report.credit=credit
        match.killAt,match.victim=nil,nil
        -- Settle before the short attachment expires. An additional wound
        -- in this batch invalidates credit, and presented prevents repeats.
        C_Timer.After(0,function()
            if departing==match and not pending and not match.ambiguous and match.count==1 then
                kills.finish(credit,false)
            end
        end)
    end
    if report.credit and not hit.position then hit.position=prepareImpact(report.plate) end
end
function kills.release(token,removed)
    if kills.petAction and kills.petAction.token==token then kills.petAction=nil end
    local r=kills.reports[token]
    if not r then return end
    if r.credit then
        if removed then kills.finish(r.credit,true) else r.credit.invalid=true end
    end
    kills.reports[token]=nil
end
function shots.itemID()
    if not GetInventoryItemID or not INVSLOT_RANGED then return end
    local id=H.Plain(GetInventoryItemID('player',INVSLOT_RANGED))
    if type(id)=='number' and id>0 then return id end
end
-- Shoot's spell school can be Physical while the equipped wand deals
-- elemental damage. Only use an explicit school on a single base damage
-- line. Untyped, localized, hidden or extra damage ranges are inconclusive.
shots.labels={Physical=1,Holy=2,Fire=4,Nature=8,Frost=16,Shadow=32,Arcane=64}
function shots.readTable(value)
    value=H.Plain(value)
    if type(value)=='table' and (not canaccesstable or H.Plain(canaccesstable(value))==true) then return value end
end
function shots.weaponSchool(item)
    if not item or not C_TooltipInfo or not C_TooltipInfo.GetInventoryItem then return end
    -- A failed or incomplete item load can recover. Avoid querying the
    -- same unavailable tooltip on every auto attack while it does.
    local now=GetTime()
    if shots.cachedItem==item and (shots.cachedSchool or now<shots.retryAt) then return shots.cachedSchool end
    shots.cachedItem,shots.cachedSchool,shots.retryAt=item,nil,now+5
    local ok,data=pcall(C_TooltipInfo.GetInventoryItem,'player',INVSLOT_RANGED)
    data=ok and shots.readTable(data)
    local lines=data and shots.readTable(data.lines)
    if not lines then return end
    local school
    for _,entry in ipairs(lines) do
        local line=shots.readTable(entry)
        if not line then return end
        local text=line.leftText
        if issecretvalue and issecretvalue(text) then return end
        if type(text)=='string' and text:find('^%s*%+?%d+%s*%-%s*%d+') then
            if school then return end
            school=shots.labels[text:match('^%s*%d+%s*%-%s*%d+%s+(%a+)%s+Damage%s*$')]
            if not school then return end
        end
    end
    shots.cachedSchool=school
    return school
end
-- A foreign wound just before launch can have been queued as the
-- cast's first candidate before PLAYER_SWING supplied the weapon school.
-- Recover only one later weapon wound, with both aliases for each.
function shots.prior(match,hit)
    if hit.kind~='hit' or hit.at>=match.at or hit.presented or hit.token~=match.token
        or not singleSchool[hit.school] or hit.school==match.shot.school then return end
    local r=kills.reports[match.token]
    return r and r.hit==hit and r.at==hit.at and r.plate==match.plate and r.target and r.nameplate
        and not r.conflict and not r.foreign and not r.credit
end
function shots.armGroup(match)
    if not match or not match.partySpell or not match.rangedAuto or match.count>1 or match.ambiguous
        or match.at~=shots.groupAt or match.plate~=shots.groupPlate or not match.token
        or match.blockedUntil or match.combo or match.shot or getPlate(match.token)~=match.plate then return end
    match.autoSpell=shots.groupSpell
    if match.count==1 and (not match.hit or match.hit.at>=match.at) then return end
    local item=shots.itemID()
    local school=shots.weaponSchool(item)
    if not school then return end
    match.shot={item=item,school=school}
    if match.hit then match.shot.prior=shots.prior(match,match.hit) end
end
-- A contested auto needs consecutive target/plate aliases for every
-- wound. Two different non-weapon schools can share a frame. Never
-- merge two weapon wounds or interleaved or mismatched aliases.
function shots.observe(match,unit,kind,school,now)
    local shot=match.shot
    if kind~='hit' or not singleSchool[school] or now<=match.at
        or (unit~='target' and unit~=match.token) then shot.invalid=true; return end
    if shot.at==now and shot.echo and not shot.sharedFrame and shot.mask~=school
        and shot.mask~=shot.school and (school~=shot.school or (match.count==1
            and match.hit and match.hit.at==now and now>match.at+partySpellWindow)) then
        -- A late cross-school pair may arrive in a single client frame.
        shot.sharedFrame=true
        shot.unit,shot.mask,shot.echo=unit,school,false
    elseif shot.at==now then
        if shot.echo or shot.unit==unit or shot.mask~=school then shot.invalid=true end
        shot.echo=true
    else
        if (shot.at and not shot.echo) or (school==shot.school and shot.hit) then shot.invalid=true end
        if shot.at and not shot.hit and shot.mask~=school and shot.mask~=shot.school and school~=shot.school then
            shot.distinct=true
        end
        shot.at,shot.unit,shot.mask,shot.echo=now,unit,school,false
    end
end
function shots.groupHit(match)
    local shot=match.shot
    if shot.invalid or not shot.echo or not shot.hit or shot.hit.presented or match.combo
        or not match.hit or (match.hit.at<=match.at and not (shot.prior and match.count==2))
        or (shot.extended and not shot.distinct) or periodic.foreignKill(shot.hit,true)
        or match.blockedUntil or GetTime()<match.expires or shots.itemID()~=shot.item
        or getPlate('target')~=match.plate or getPlate(match.token)~=match.plate
        or plateUnit(match.plate)~=match.token then return end
    pending=nil
    renderPersonalHit(shot.hit,false)
end
-- The old target normally expires after 250 ms, shorter than the ranged
-- collision check. Keep one already witnessed impact, never an empty slot.
-- The item, paired launch, paired impact and original unit must all agree.
function shots.canKeep(m)
    local s,h=m.shot,m.hit
    return s and not s.contested and not s.invalid and s.echo and s.hit==h and h
        and h.kind=='hit' and h.school==s.school and h.at==s.at and h.at>m.at
        and h.plate==m.plate and h.token==m.token and not h.presented
        and m.count==1 and not m.combo and not m.blockedUntil and not m.ambiguous
        and s.item==shots.itemID() and getPlate(m.token)==m.plate and plateUnit(m.plate)==m.token
        and not periodic.foreignKill(h,true)
end
function shots.launch(id,spell)
    local now,item=GetTime(),shots.itemID()
    if not item or type(id)~='string' or id=='' or id==shots.id or now==shots.at then
        shots.clear()
        return
    end
    if shots.seed and (shots.seed.at~=shots.at or spell~=shots.spell or item~=shots.item
        or now-shots.at>maxSoloRangedWindow) then shots.seed=nil end
    shots.at,shots.id,shots.spell,shots.item=now,id,spell,item
end
-- A single paired hit from the previous auto shot can identify the weapon
-- school. Never learn from a recovered pair or a speculative cast.
function shots.learn(match)
    shots.seed=nil
    local hit=match.hit
    if shots.at~=match.at or match.healAt or match.blockedUntil or not hit.presented or hit.kind~='hit'
        or not singleSchool[hit.school]
        or hit.at<=match.at or hit.school~=match.primaryTarget or hit.school~=match.primaryPlate
        or plateUnit(match.plate)~=match.token or getPlate('target')~=match.plate
        or shots.itemID()~=shots.item or not periodic.uncontested(match.plate,match.token) then return end
    shots.seed=match
end
-- Without independent heal evidence we can keep the matching weapon hit
-- only. The adjacent clean shot must be on this NPC with the same item,
-- auto spell and similar flight time (the observed difference was 184 ms).
function shots.recover(match)
    local last=shots.seed
    shots.seed=nil
    local a,b=match.hit,match.leech
    if not last or shots.at~=match.at or last.at>=match.at or last.plate~=match.plate
        or last.token~=match.token or last.frameConflict or last.extraAt or last.healAt
        or match.frameConflict or match.combo or match.blockedUntil
        or not a or not b or a.presented or b.presented or a.kind~='hit' or b.kind~='hit'
        or a.at~=b.at or a.at<=match.at or a.at~=match.primaryAt or b.at~=match.extraAt
        or a.school~=match.primaryTarget or a.school~=match.primaryPlate
        or b.school~=match.extraTarget or b.school~=match.extraPlate
        or math.abs((a.at-match.at)-(last.hit.at-last.at))>.250001 then return end
    local school=last.hit.school
    if not singleSchool[a.school] or not singleSchool[b.school]
        or a.school==b.school or (a.school~=school and b.school~=school)
        or shots.itemID()~=shots.item or plateUnit(match.plate)~=match.token
        or getPlate('target')~=match.plate or not periodic.uncontested(match.plate,match.token) then return end
    renderPersonalHit(a.school==school and a or b,false)
    return true
end
-- Compound targets such as pettarget can be rejected by the nameplate
-- API. Compare units against the recipient's existing nameplate token.
-- A missing target is harmless. A restricted comparison is inconclusive.
local function targetsUnit(alias,token)
    local exists=UnitExists(alias)
    if issecretvalue and issecretvalue(exists) then return nil end
    if not exists then return false end
    return sameUnit(alias,token)
end
-- This is still an estimate. A visible second attacker rules out widening
-- the normal window, even when both units reported the expected school.
local function sharedRecipient(token,size,checkMembers)
    local pet=targetsUnit('pettarget',token)
    if pet~=false then return true end
    local hidden
    for i=1,size-1 do
        local member=targetsUnit('party'..i..'target',token)
        if member or (member==nil and not checkMembers) then return true end
        pet=targetsUnit('partypet'..i..'target',token)
        if pet~=false then return true end
        if member==nil then hidden=(hidden or 0)+2^(i-1) end
    end
    return false,hidden
end
-- An opening leech in a solo dungeon and a repeated one with hidden
-- party targets need the same short, uncontested interval.
function kills.isolatedLeech(cast)
    local t=cast.woundAt
    if t-cast.appliedAt>.055001 or not H.DungeonID('useParty')
        or periodic.spreads or areaCast or groundField
        or kills.unknownKillAt==t or kills.avoidAt==t then
        return false
    end
    -- Another dot's scheduled tick and heal are not independent evidence.
    for _,list in pairs(periodic.plates) do
        for _,dot in pairs(list) do
            if dot.rule.school==32 and dot.period and dot.period>0 and t>dot.start
                and t<=dot.expires+.15 then
                local n=math.floor((t-dot.start)/dot.period+.5)
                if n>0 and math.abs(t-dot.start-n*dot.period)<.15 then
                    return false
                end
            end
        end
    end
    return true
end
-- With hidden party targets, require repeated independent witnesses.
-- A visible rival or an unknown pet is still a veto.
function kills.repeatLeech(cast)
    if not kills.isolatedLeech(cast) then return false end
    local t=cast.woundAt
    local prev=kills.lastLeech
    local age=prev and t-prev.at
    -- The shortest separation in the Stratholme sample was 15.2 s.
    -- Close repetitions break the chain, including the next witness.
    local count=1
    if age and age<15 then count=0
    elseif age and age<=120 and prev.school==cast.healSchool and prev.size==cast.size
        and (cast.healSchool==1 or (prev.members==cast.hiddenMembers and t-prev.since<=120)) then
        -- Generic heals require three independent pairs, each 15-120 s
        -- from the last. A different set of unreadable targets on a later
        -- cast is not a roster change. Each pair still needs stable checks
        -- at impact and settlement. Roster changes and rivals clear history.
        count=math.min(prev.count+1,3)
    end
    kills.lastLeech={at=t,school=cast.healSchool,size=cast.size,count=count,
        members=cast.hiddenMembers,since=count>1 and (cast.healSchool==1 and prev.at or prev.since) or t}
    -- A generic self-heal needs an extra witness. No backfilling.
    return count>=(cast.healSchool==32 and 2 or 3)
end
-- A successful application without an initial hit, or a previously
-- confirmed strike, can trigger a separate life steal. Only consider
-- the brief gap after the action, before the first scheduled tick.
-- The target and plate must agree on a single, otherwise unclaimed wound
-- in exactly the frame of a single player heal. A heal by itself, a generic
-- combat amount, or a matching school is never ownership evidence.
function kills.checkOpener(cast)
    if not cast.healAt or not cast.woundAt or cast.queued then return end
    if cast.healAt~=cast.woundAt then
        kills.opener=nil; return
    end
    cast.queued=true
    C_Timer.After(0,function()
        if kills.opener~=cast then return end
        kills.opener=nil
        local r=kills.reports[cast.token]
        local hit=r and r.hit
        if not hit or r.at~=cast.woundAt or r.plate~=cast.plate or not r.target or not r.nameplate
            or r.conflict or r.foreign or r.credit or hit~=latestHit or hit.used or hit.presented
            or hit.school~=r.mask or hit.token~=cast.token or hit.at~=r.at or hit.kind~='hit'
            or hit.school~=32 or (cast.healSchool~=32 and cast.healSchool~=1)
            or getPlate('target')~=cast.plate or getPlate(cast.token)~=cast.plate
            or plateUnit(cast.plate)~=cast.token or H.groupKey~=(cast.solo and 'useSolo' or 'useParty')
            or not visibleType('enemy','hit') or H.usingNativeOutgoing then
            return
        end
        if cast.strike then
            if not cast.strike.presented or hit.school==cast.strike.school
                or cast.woundAt-cast.appliedAt>leechWindow or pending or departing
                or periodic:HasCandidates(cast.plate) then
                return
            end
        else
            local list=periodic.plates[cast.plate]
            local rule=H.periodicSpells[cast.spell]
            local dot=list and rule and list[H.painRanks[cast.spell] and 589 or rule.family or cast.spell]
            if not dot or dot.spell~=cast.spell or dot.stop or dot.token~=cast.token
                or math.abs(dot.start-cast.appliedAt)>.05 or dot.hit or dot.index
                or (rule.channel and (not periodic.channel or periodic.channel.dot~=dot)) then
                return
            end
        end
        local size=H.GroupSize()
        if size~=cast.size then return end
        local rival,hidden=sharedRecipient(cast.token,size,true)
        if rival or hidden~=cast.hiddenMembers then
            kills.lastLeech=nil
            return
        end
        if cast.solo then
            -- A generic self heal or an unverified opener is not enough.
            if cast.strike or cast.healSchool~=32 or not periodic.uncontested(cast.plate,cast.token) then
                return
            end
            if not kills.isolatedLeech(cast) then return end
        end
        if hidden and not kills.repeatLeech(cast) then
            return
        end
        hit.used=true
        renderPersonalHit(hit,false)
    end)
end
function kills.afterStrike(m)
    local hit=m.hit
    if not kills.enabled or pending or departing or areaCast or groundField or kills.opener
        or m.blockedUntil or m.combo or m.estimated or m.rangedAuto or m.secondHandAt
        or not (m.hand or m.castID) or m.count~=1 or not m.token or not hit.presented
        or hit.kind~='hit' or not singleSchool[hit.school] or hit.at~=m.at
        or (m.hand and hit.school~=1) or (not m.hand and hit.school~=m.expectedSchool)
        or GetTime()-hit.at>leechWindow or periodic:HasCandidates(m.plate) then return end
    local r=kills.reports[m.token]
    if r and r.hit==hit and r.target and r.nameplate and not r.conflict and not r.credit
        and not r.foreign and getPlate('target')==m.plate then
        kills.opener={strike=hit,appliedAt=hit.at,token=m.token,plate=m.plate,spell=m.spell or 0}
    end
end
function kills.openerEvent(unit,plate,action,flags,amount,school)
    local cast=kills.opener
    local now=GetTime()
    if now-cast.appliedAt>.090001 then
        kills.opener=nil; return
    end
    if unit=='player' and action=='HEAL' then
        if cast.healAt or (school~=32 and school~=1) or H.Feedback(action,flags,amount,true)~='heal' then
            kills.opener=nil; return
        end
        cast.healAt,cast.healSchool=now,school
    elseif plate==cast.plate and action~='HEAL' then
        -- Only the Shadow leech has corroborating group captures. The
        -- triggering player ability can be from any school or class.
        if action~='WOUND' or school~=32 or now-cast.appliedAt<.015
            or (cast.woundAt and cast.woundAt~=now) then
            kills.opener=nil; return
        end
        if not cast.woundAt then
            local size=H.GroupSize()
            if not size or size>5 then
                kills.opener=nil; return
            end
            local rival,hidden=sharedRecipient(cast.token,size,true)
            if rival then
                kills.lastLeech=nil
                kills.opener=nil; return
            end
            cast.hiddenMembers=hidden
            cast.size=size
        end
        cast.woundAt=now
    else return end
    kills.checkOpener(cast)
end
-- Only called for the small set of possible recipients of a death spread.
-- A competing action can begin between the wound and its timer settling.
function periodic.spreadAllowed(plate,token,overlap,s)
    if not H.IsActive() or not GrinHitsCharDB.personalOnly or H.usingNativeOutgoing
        or GrinHitsCharDB.target=='off' or not visibleType('enemy','hit') then return false,'disabled' end
    if areaCast or groundField then return false,'area' end
    if getPlate(token)~=plate or plateUnit(plate)~=token then return false,'plateChanged' end
    if H.Plain(UnitCanAttack('player',token))~=true then return false,'notAttackable' end
    local now=GetTime()
    if departing and departing.plate==plate and now<=departing.departureDeadline then return false,'pendingCast' end
    local m=pending
    if m and m.plate==plate and now<=(m.flightUntil or m.expires) then
        -- A later pair of distinct direct casts can finish on the other
        -- recipient before the spread timer settles. Both need their own
        -- target and plate reports outside the earlier wound's lead time.
        local a,b=m.hit,m.extraHits and m.extraHits[1]
        -- A separate solo cast can land after a clean repeated leech pair,
        -- before the pair's timer fires. Keep both plates and both heals
        -- mandatory on both cycles. The cast must have its own two reports.
        local laterDirect=s and s.source and s.splitSchool==s.school and s.precise and not s.terminal and not s.chained
            and not s.unknown and not s.targeted and not s.busy and not s.overlap and s.first and s.second
            and s.first.report and s.second.report and s.first.at==s.second.at and s.heals==2 and s.healSchool==s.school
            and s.healAt==s.first.at and not s.healConflict and math.abs(s.first.at-s.at)<=.025001
            and H.groupKey=='useSolo' and H.DungeonID('useParty')
            and kills.unknownKillAt~=s.first.at and kills.unknownKillAt~=m.at
            and m.directEcho and m.count==1 and not m.combo and not m.ambiguous
            and not m.periodicPair and not m.blockedUntil and not m.unknownKillAt and not m.otherKillAt
            and m.expectedSchool==s.school and m.at-s.first.at>=.059999 and m.token==token and getPlate('target')==plate
            and a and a.kind=='hit' and a.echo and a.at==m.at and a.school==s.school and a.plate==plate
            and ((s.first.plate==plate and s.first.alias and not s.second.alias)
                or (s.second.plate==plate and s.second.alias and not s.first.alias))
            and not periodic.foreignKill(a,true) and not periodic.foreignKill(s.first,true)
            and not periodic.foreignKill(s.second,true)
            and periodic.uncontested(s.first.plate,s.first.token) and periodic.uncontested(s.second.plate,s.second.token)
        if not laterDirect and not (overlap and overlap.plate~=plate and m.sameFrameCasts and m.expectedSchool==overlap.school
            and m.at-overlap.at>estimatedLead+.000001 and m.token==token and getPlate('target')==plate
            and not m.flightUntil and not m.ambiguous and not m.periodicPair and not m.blockedUntil
            and m.count==2 and a and b and a.echo and b.echo and a.kind=='hit' and b.kind=='hit'
            and a.at==m.at and b.at==m.at and a.school==m.expectedSchool and b.school==m.expectedSchool
            and a.plate==plate and b.plate==plate) then return false,'pendingCast' end
    end
    local ownPet=targetsUnit('pettarget',token)
    if ownPet then return false,'ownPet' end
    -- Never let a hidden comparison short-circuit a later, readable rival.
    -- Keep pet uncertainty distinct, since pets can keep attacking a single
    -- recipient even when their owner has changed targets.
    local unknown=ownPet==nil and 'unknownOwnPet' or nil
    local size=H.GroupSize()
    if not size or size>10 then return false,'groupSize' end
    local raid=H.groupKey=='useRaid'
    local targeted=false
    for i=1,raid and size or size-1 do
        local member=(raid and 'raid' or 'party')..i
        local pet=targetsUnit((raid and 'raidpet' or 'partypet')..i..'target',token)
        if pet then return false,'groupPet' end
        if pet==nil and unknown~='unknownOwnPet' then unknown='unknownGroupPet' end
        if not raid or sameUnit(member,'player')~=true then
            local same=targetsUnit(member..'target',token)
            if same==nil and not unknown then unknown='unknownMember' end
            if same then targeted=true end
        end
    end
    if unknown then return false,unknown,targeted end
    if targeted then return false,'groupTarget' end
    return true
end
local function confirmCandidate(match,removed,finish)
    if pending~=match and departing~=match then return end
    if match.ambiguous or match.count==0 then
        if H.SupportEvent then H.SupportEvent((match.ambiguous or match.count>0) and 'ambiguous' or 'expired',match.spell) end -- beta-only
        return
    end
    if match.soloItem and (match.weaponChanged or shots.itemID()~=match.soloItem) then return end
    if match.keepShot and not (removed and GetTime()<=match.keepShot)
        and (match~=departing or removed or GetTime()<match.expires
        or not shots.canKeep(match) or (pending and pending.plate==match.plate)) then return end
    if match.staggered then
        local a,b=match.hit,match.extraHits and match.extraHits[1]
        if match.count~=2 or not a or not b or not a.echo or not b.echo or a.at<match.staggered
            or a.at>match.at+partySpellWindow or b.at-a.at>partySpellWindow or b.at-a.at<.040
            or a.school~=match.expectedSchool or b.school~=a.school or a.kind~='hit' or b.kind~='hit'
            or getPlate('target')~=match.plate or plateUnit(match.plate)~=match.token
            or periodic.plates[match.plate] or targetsUnit('pettarget',match.token)~=false
            or not periodic.uncontested(match.plate,match.token)
            or periodic.foreignKill(a,true) or periodic.foreignKill(b,true) then return end
    end
    if match.count==1 and match.hit and match.hit.kind=='hit' and periodic.foreignKill(match.hit) then
        return
    end
    if match.otherKillAt and match.flightUntil and match.combo then
        local second=match.extraHits and match.extraHits[1]
        if (match.hit and match.hit.at==match.otherKillAt) or (second and second.at==match.otherKillAt) then
            return
        end
    end
    if match.otherKillAt and match.count==1 and match.hit and match.hit.kind=='hit'
        and match.hit.at==match.otherKillAt then
        local r=kills.reports[match.token]
        if r and not r.conflict and not r.credit and r.hit==match.hit and r.plate==match.plate
            and r.at==match.otherKillAt then
            return
        end
    end
    -- Only the first impact can belong to this cast. Require an independent
    -- plate and target report for each wound, then wait out the whole window
    -- in case another cast, tick or third wound contradicts the estimate.
    if match.later and match.count==2 and match.later.echo and not removed and pending==match
        and not periodic.foreignKill(match.hit,true) and not periodic.foreignKill(match.later,true)
        and (H.groupKey=='useParty' or (match.hit.at==match.at
            and not match.unknownKillAt and UnitIsDead and H.Plain(UnitIsDead(match.token))==false
            and (H.UsePartyMatching() or (H.groupKey=='useSolo' and H.DungeonID('useParty')
                and targetsUnit('pettarget',match.token)==false and periodic.uncontested(match.plate,match.token)))))
        and not match.combo and not match.periodicPair and not match.blockedUntil and not match.triggerSchool
        and GetTime()>=match.expires and not H.usingNativeOutgoing
        and getPlate('target')==match.plate and getPlate(match.token)==match.plate
        and plateUnit(match.plate)==match.token then
        match.count=1
    end
    -- Ranged swings don't announce their school. Normally two different
    -- impacts invalidate one shot. Only a complete life-steal pair can
    -- account for the second one, with either wound arriving first.
    if match.count>(match.limit or 1) then
        if match.shot and not removed and pending==match then shots.groupHit(match); return end
        if match.rangedLeech and match.count==2 and not removed and pending==match then
            pending=nil
            if match.leech and match.hit and periodic.validLeech(match) then
                renderPersonalHit(match.hit,false)
                renderPersonalHit(match.leech,false)
                shots.seed=nil
            else
                shots.recover(match)
            end
        end
        return
    end
    if match.shot and match.hit and match.hit.kind=='hit' and singleSchool[match.hit.school]
        and match.hit.school~=match.shot.school then return end
    if match.partySpell and match.rangedAuto and not match.combo and match.hit and match.hit.kind=='hit'
        and not kills.confirmed(match.hit) then
        local hit=match.hit
        -- A same-school killing shot can belong to a different shooter.
        -- With no readable credit do not award a coincident party kill.
        if (match.unknownKillAt==hit.at or kills.unknownKillAt==hit.at)
            and (removed or not hit.token or getPlate(hit.token)~=hit.plate or not UnitIsDead
                or H.Plain(UnitIsDead(hit.token))~=false) then
            return
        end
        -- A wand launch without a readable tooltip cannot vouch for a
        -- nearby physical swing. Leave physical Auto Shot and any weapon
        -- with an explicit school alone, including at point blank range.
        if not match.shot and (match.autoSpell or match.spell)==5019 and hit.school==1 then
            return
        end
    end
    -- A short flight is legitimate at close range. Exclude an untyped
    -- immediate impact only when the recipient already had a burst of
    -- competing reports, or the shot would borrow a prior contested hit.
    if match.nearbyBurst and not match.shot and match.hit and match.hit.kind=='hit'
        and match.hit.at<match.at+matchWindow and not kills.confirmed(match.hit)
        and (match.hit.at<match.at or match.hit.school==match.burstFirst or match.hit.school==match.burstLast) then
        return
    end
    if match.secondHandAt and match.count~=2 then return end
    if match.flightUntil and (match.extended or match.count==2) then
        -- An extra slot or extra travel time requires two reporters for
        -- each actual wound. Never turn two aliases into two hits.
        local first,second=match.hit,match.extraHits and match.extraHits[1]
        if pending~=match or removed or not first.echo or first.at<=match.at
            or (second and (not second.echo or second.at<=first.at))
            or getPlate('target')~=match.plate or getPlate(match.token)~=match.plate
            or H.groupKey~='useParty' or H.GroupSize()~=match.flightSize
            or plateUnit(match.plate)~=match.token or match.flightConflict
            or sharedRecipient(match.token,match.flightSize) then
            -- The cleanup timer can run after an attacker changes target.
            -- Never retry a pair that already failed its final checks.
            match.flightConflict=true
            return
        end
    end
    if match.hand and not removed and match.delayed then
        if GetTime()<match.expires or plateUnit(match.plate)~=match.token then return end
    end
    -- Solo casts can finish together while their projectiles land apart. Flush
    -- observed hits promptly, retaining only the unused confirmed cast slots.
    local waiting=match.combo and (match.limit or 1)>match.count
        and not removed and not finish and GetTime()<(match.flightUntil or match.expires)
    if not waiting then
        if pending==match then pending=nil end
        if departing==match then departing=nil end
    end
    local rendered=match.rendered or 0
    if rendered==0 and not removed and not match.combo and H.projectileSpells[match.spell] then
        periodic:Land(match.plate,match.spell,match.castID,match.hit)
    end
    local finalLane
    if rendered<1 then
        -- Two direct spells can complete together as the recipient dies.
        -- A provisional wound from an earlier frame can belong to another
        -- attacker. Keep the on-frame impact and require an independent
        -- death check on the original plate before dropping the lead.
        local second=match.earlyCombo and match.count==2 and match.extraHits and match.extraHits[1]
        if not (second and second.at==match.at and second.kind=='hit' and second.school==match.expectedSchool
            and second.token==match.token and second.plate==match.plate and match.unknownKillAt==match.at
            and getPlate(match.token)==match.plate and UnitIsDead and H.Plain(UnitIsDead(match.token))==true) then
            finalLane=renderPersonalHit(match.hit,removed)
        end
    end
    if rendered==0 and match.triggerSchool and not removed then
        if match.leech then
            if match.hit.presented and periodic.validLeech(match) then renderPersonalHit(match.leech,false) end
        elseif not match.frameConflict and not match.combo and not match.secondHandAt and not match.extraAt
            and match.primaryTarget and match.primaryTarget==match.primaryPlate and match.primaryAt==match.hit.at
            and GetTime()-match.hit.at<=leechWindow then
            leechTail=match
            if match.rangedLeech then shots.learn(match) end
        end
    end
    if rendered==0 and not removed and H.groupKey=='useParty' then kills.afterStrike(match) end
    if match.extraHits then
        for i=math.max(1,rendered),#match.extraHits do
            finalLane=renderPersonalHit(match.extraHits[i],removed,finalLane)
        end
    end
    match.rendered=match.count
    -- A single settled same-school impact can close a short cast window
    -- before the general overlap guard expires. Never carry a pending pair,
    -- an early impact, or a departing recipient into the next strike.
    if match.hand and not match.secondHandAt and not removed and match.at==lastActionAt
        and match.hit.school==1 and match.token and match.token==plateUnit(match.plate) then
        settledStrike=match
    elseif match.estimated and match.partySpell and not removed and not match.combo
        and match.at==lastActionAt and match.count==1 and match.hit.kind=='hit'
        and match.hit.at>=match.at and match.hit.at<=match.expires and GetTime()>=match.expires
        and match.hit.school==match.expectedSchool and match.castID and match.token
        and match.token==plateUnit(match.plate) then
        settledStrike=match
    end
end

-- A timer can run just before its deadline in the frame clock. Never
-- shorten the competition window or wait for the much later cleanup timer.
local function settleMelee(match)
    if not match or not match.hand or not match.delayed or (pending~=match and departing~=match) then return end
    local wait=match.expires-GetTime()
    if wait>0 then
        if not match.retry then
            match.retry=true
            C_Timer.After(math.max(.01,wait),function()
                match.retry=nil
                if pending==match or departing==match then confirmCandidate(match) end
            end)
        end
        return
    end
    confirmCandidate(match)
end
local function directAreaSchool(spell)
    return spell and H.areaDamageSpells and H.areaDamageSpells[spell]
end
local function groundRule(spell)
    return spell and H.groundDamageSpells and H.groundDamageSpells[spell]
end
local function isAreaSpell(spell)
    return directAreaSchool(spell) or groundRule(spell)
end
local function finishArea(area)
    for token,hit in pairs(area.recipients) do
        if hit then
            local plate=getPlate(token)
            if plate==hit.plate then renderPersonalHit(hit,false)
            elseif not plate then renderPersonalHit(hit,true) end
        end
    end
    -- Only a selected recipient with both aliases can corroborate a proc.
    -- Other members of the pack never inherit the selected unit's heal.
    local proc=area.proc
    if proc and proc.leech then
        local hit=area.recipients[proc.token]
        if hit and hit.paired and not hit.mixedSchool and hit.plate==proc.plate and hit.presented then
            proc.hit,proc.count=hit,1
            proc.primaryTarget,proc.primaryPlate,proc.primaryAt=hit.school,hit.school,hit.at
            if not proc.leech.used and periodic.validLeech(proc) then
                proc.leech.used=true
                renderPersonalHit(proc.leech,false)
            end
        end
    end
end
local function beginAreaCast(spell,id,primary)
    if H.groupKey~='useSolo' or not H.areaDamageSpells then return end
    local now=GetTime()
    if areaCast and areaCast.id==id then return end
    local overlapping=lastAreaAction and now-lastAreaAction<=matchWindow
    lastAreaAction=now
    areaCast=nil
    local school=directAreaSchool(spell)
    if not school or type(id)~='string' or overlapping then return end
    leechTail=nil
    local area={id=id,school=school,primary=primary,expires=now+matchWindow,recipients={},invalid={}}
    areaCast=area
    C_Timer.After(matchWindow,function()
        if areaCast~=area then return end
        areaCast=nil
        finishArea(area)
    end)
end
local function areaPlateChanged(area,unit,removed)
    if not area or not unit then return end
    local hit=area.recipients[unit]
    area.invalid[unit]=true
    area.recipients[unit]=nil
    if removed and hit then renderPersonalHit(hit,true) end
end
local function otherPlayersTargets()
    local plates=visiblePlates()
    if not plates then return false end
    local contested={}
    for _,frame in ipairs(plates) do
        local other=H.Plain(frame)
        if not other then return false end
        local unit=other and H.Plain(other:IsForbidden())==false and plateUnit(other)
        if type(unit)=='string' and H.Plain(UnitPlayerControlled(unit))~=false
            and sameUnit(unit,'player')~=true and sameUnit(unit,'pet')~=true
            and H.Plain(UnitAffectingCombat(unit))~=false then
            contested[#contested+1]=unit..'target'
        end
    end
    return contested
end
-- Reuse the same solo ownership checks for secondary effects. Checking
-- threat or the selected target alone cannot rule out a competing player.
function periodic.uncontested(plate,token,batch)
    if H.groupKey~='useSolo' or not token or getPlate(token)~=plate
        or not UnitIsTapDenied or H.Plain(UnitIsTapDenied(token))~=false
        or not UnitPlayerControlled or H.Plain(UnitPlayerControlled(token))~=false then
        return false
    end
    local threat=UnitThreatSituation('player',token)
    if issecretvalue and issecretvalue(threat) then return false end
    if type(threat)=='number' then
        if threat~=3 then return false end
    elseif sameUnit(token..'target','player')~=true then return false end
    local contested=batch and batch.contested
    if contested==nil then
        contested=otherPlayersTargets()
        if batch then batch.contested=contested end
    end
    if not contested then return false end
    for _,alias in ipairs(contested) do
        if targetsUnit(alias,token)~=false then
            return false
        end
    end
    return true
end

-- Instant, single-effect pet attacks from the Forever class cards. A cast
-- success gives no ownership of delayed missiles, autos, ticks or cleaves.
-- In parties require the actual pet spell, reciprocal targets and uncontested
-- pet threat. A summon timer, mere control or a swing cadence never qualifies.
kills.instant={
    [17253]=1,[17255]=1,[17256]=1,[17257]=1,[17258]=1,[17259]=1,[17260]=1,[17261]=1, -- Bite
    [3009]=1,[3010]=1,[16827]=1,[16828]=1,[16829]=1,[16830]=1,[16831]=1,[16832]=1, -- Claw
    [7814]=32,[7815]=32,[7816]=32,[11778]=32,[11779]=32,[11780]=32, -- Lash of Pain
}
function kills.soloPet()
    return GrinHitsCharDB.includePets and GrinHitsCharDB.personalOnly and kills.enabled
        and H.groupKey=='useSolo' and H.IsActive() and not H.usingNativeOutgoing
        and GrinHitsCharDB.target~='off' and visibleType('enemy','hit')
        and H.Plain(IsInGroup())==false and H.Plain(IsInRaid())==false
        and GetNumGroupMembers and H.Plain(GetNumGroupMembers())==0 and H.DungeonID('useParty')
end
function kills.partyPet()
    if not GrinHitsCharDB.includePets or not GrinHitsCharDB.personalOnly or not kills.enabled
        or H.groupKey~='useParty' or not H.IsActive() or H.usingNativeOutgoing
        or GrinHitsCharDB.target=='off' or not visibleType('enemy','hit')
        or not H.DungeonID('useParty') or H.Plain(IsInRaid())~=false then return end
    local size=H.GroupSize()
    if size and size>=2 and size<=5 then return size end
end
function kills.petTanking(token,size)
    if not UnitIsTapDenied or H.Plain(UnitIsTapDenied(token))~=false
        or not UnitPlayerControlled or H.Plain(UnitPlayerControlled(token))~=false
        or kills.owned('pet')~=true or targetsUnit(token..'target','pet')~=true
        or H.Plain(UnitThreatSituation('pet',token))~=3 then return false end
    for i=1,size-1 do
        local ally,pet='party'..i,'partypet'..i
        if targetsUnit(ally..'target',token)~=false or targetsUnit(pet..'target',token)~=false then return false end
        for _,other in ipairs({ally,pet}) do
            local exists=H.Plain(UnitExists(other))
            if exists==nil then return false end
            if exists then
                local threat=UnitThreatSituation(other,token)
                if (issecretvalue and issecretvalue(threat)) or threat~=nil then return false end
            end
        end
    end
    return true
end
function kills.petTarget(plate,token,id)
    return plate and token and id and getPlate('target')==plate and getPlate(token)==plate
        and plateUnit(plate)==token and publicIdentity('pet')==id
        and targetsUnit('pettarget',token)==true and eligible(token)=='enemy'
end
function kills.finishPet(a)
    if kills.petAction~=a then return end
    kills.petAction=nil
    local r=kills.reports[a.token]
    if not r or r.at~=a.at or r.plate~=a.plate or not r.hit then return end
    if kills.petBlockedAt==a.at or kills.avoidAt==a.at or r.conflict or r.credit or r.foreign or r.mask~=a.school or not r.nameplate or not r.target
        or r.hit.kind~='hit' or r.hit.used or r.hit.presented or pending or departing or areaCast or groundField
        or periodic:HasCandidates(a.plate)
        or not kills.petTarget(a.plate,a.token,a.id)
        or (a.size and (kills.partyPet()~=a.size or not kills.petTanking(a.token,a.size)))
        or (not a.size and (not kills.soloPet() or not periodic.uncontested(a.plate,a.token))) then
        return
    end
    r.hit.used=true
    renderPersonalHit(r.hit,false)
end
function kills.petCast(spell)
    local now=GetTime()
    if kills.petCastAt==now then kills.petBlockedAt=now end
    kills.petCastAt=now
    local mask=kills.instant[spell]
    local size=mask and kills.partyPet()
    local active=mask and (size or kills.soloPet())
    if not active then return end
    local plate=getPlate('target')
    local token=plateUnit(plate)
    local valid=type(token)=='string' and token:match('^nameplate%d+$')
    if not valid or kills.petAction or kills.petBlockedAt==now or H.Plain(UnitExists('pet'))~=true then return end
    local id=publicIdentity('pet')
    if not kills.petTarget(plate,token,id) then return end
    local prior=kills.reports[token]
    if size and ((prior and prior.at==now) or not kills.petTanking(token,size)) then
        return
    end
    local action={at=now,plate=plate,token=token,school=mask,id=id,size=size}
    kills.petAction=action
    C_Timer.After(0,function() kills.finishPet(action) end)
end

-- Life-steal has no SENT cast. Each wound needs both unit reports together,
-- but the two wounds need not arrive in the same frame. No amounts are read.
local function observeLeech(match,unit,now,kind,school)
    if not match.frameAt or now-match.frameAt>leechWindow then
        match.frameAt,match.primaryTarget,match.primaryPlate,match.primaryAt,match.extraAt=now,nil,nil,nil,nil
        match.extraTarget,match.extraPlate,match.leech,match.frameConflict=nil,nil,nil,nil
    end
    if kind~='hit' or type(school)~='number' or school<1 or school>127 or school%1~=0
        or (unit~='target' and unit~=match.token) then match.frameConflict=true; return end
    if match.rangedLeech and not match.soloSchool and not match.primaryAt then match.triggerSchool=school end
    local key
    if H.SchoolMatches(match.triggerSchool,school) then
        if match.primaryAt and match.primaryAt~=now then match.frameConflict=true end
        match.primaryAt=now
        key=unit=='target' and 'primaryTarget' or 'primaryPlate'
    else
        if match.extraAt and match.extraAt~=now then match.frameConflict=true end
        match.extraAt=now
        key=unit=='target' and 'extraTarget' or 'extraPlate'
    end
    if match[key] then match.frameConflict=true end
    match[key]=school
    -- The two units can report the two schools in opposite orders.
    -- Pair by school only for this unambiguous two-school batch.
    if not match.frameConflict and not match.combo and not match.secondHandAt
        and match.primaryAt==now and match.extraAt==now then
        return (match.primaryTarget==school and match.primaryPlate==school)
            or (match.extraTarget==school and match.extraPlate==school)
    end
end
function periodic.validLeech(match)
    local hit,extra=match.hit,match.leech
    local wound=extra
    if match.rangedLeech and not match.soloSchool and hit.at==match.healAt and hit.school~=1
        and (hit.school==match.healSchool or (match.healSchool==1 and hit.school==32)) then
        wound=hit
    end
    -- The client can report a Shadow life-steal heal as physical (1).
    -- This exception is specific to that school pair, never an unknown mask.
    local generic=match.healSchool==1 and wound.school==32
    if match.frameConflict or match.combo or match.secondHandAt or match.periodicPair
        or hit.kind~='hit' or hit.at~=match.primaryAt or extra.at~=match.extraAt
        or math.abs(hit.at-extra.at)>leechWindow or wound.at~=match.healAt
        or hit.school~=match.primaryTarget or hit.school~=match.primaryPlate
        or extra.school~=match.extraTarget or extra.school~=match.extraPlate
        or (wound.school~=match.healSchool and not generic) or wound.school==1
        or extra.presented or plateUnit(match.plate)~=match.token
        or getPlate('target')~=match.plate or not periodic.uncontested(match.plate,match.token) then
        return
    end
    return true
end
-- Reuse the settled match, or a single selected direct-area recipient.
-- Ground pulses and off-target wounds have no reliable link to a self heal.
local function secondaryMatch(now,plate)
    if (pending and now<=pending.expires) or H.groupKey~='useSolo' then return end
    if leechTail then
        if now-leechTail.hit.at<=leechWindow then
            if not plate or leechTail.plate==plate then return leechTail end
            return
        end
        leechTail=nil
    end
    local area=areaCast
    if not area or area.primary or now>area.expires or area.procLost then return end
    local selected=getPlate('target')
    if not selected or (plate and selected~=plate) then return end
    if not area.proc then
        area.proc={triggerSchool=area.school,plate=selected,token=plateUnit(selected)}
    end
    if area.proc.plate==selected then return area.proc end
end
local function areaImpact(area,plate,unit,kind,amount,crit,school)
    if not area or kind~='hit' or not H.SchoolMatches(area.school,school) or plate==area.primary or GetTime()>area.expires then return end
    -- A compatible impact inside this window must not also seed the reverse
    -- direct-cast matcher, even when its ownership is too uncertain to draw.
    local token=plateUnit(plate)
    if type(token)~='string' or not token:match('^nameplate%d+$') or area.invalid[token] then return true end
    local hit=area.recipients[token]
    if hit==false then return true end
    local alias=unit=='target' and 'target' or 'nameplate'
    if hit then
        -- New recipients validate the binding in uncontested below.
        if getPlate(token)~=plate then return true end
        -- target/nameplate describe the same hit only when delivered in one frame.
        if hit.report~=alias and hit.at==GetTime() and not hit.paired then
            hit.paired=true
            if hit.school~=school then hit.mixedSchool=true end
        else area.recipients[token]=false end
        return true
    end
    if not periodic.uncontested(plate,token,area) then return true end
    area.recipients[token]={plate=plate,token=token,at=GetTime(),kind=kind,amount=amount,crit=crit,
        school=school,position=prepareImpact(plate),report=alias}
    return true
end

-- Ground fields have no recipient aura. Narrow the solo heuristic to the actual
-- cast lifetime and tick cadence. Create a batch only after seeing an impact.
local function startGround(rule,id,spell,start,stop,period,barID)
    if H.groupKey~='useSolo' or type(id)~='string' or (period and period<.2) or stop<=start then return end
    if groundField and groundField.id==id then return end
    local blocked=groundField and math.max(groundField.stop,groundField.blockedUntil or 0)
    groundField={id=id,spell=spell,start=start,stop=stop,period=period,school=rule.school,
        ticks=math.floor(rule.duration/rule.period+.5),blockedUntil=blocked,channel=rule.channel,barID=barID}
    return groundField
end
local function groundChannel(event,id,spell,barID)
    if H.groupKey~='useSolo' then return end
    local rule=groundRule(spell)
    if not rule or not rule.channel then return end
    local now=GetTime()
    local field=groundField and groundField.spell==spell and groundField
    if field and barID and field.barID then
        if field.barID~=barID then field=nil end
    elseif field and id and field.id~=id then field=nil end
    if event=='UNIT_SPELLCAST_CHANNEL_STOP' then
        if field and (not field.period or now<field.stop-matchWindow) then
            field.stop=now; field.stopped=true
        end
        return
    end
    if type(id)~='string' and not (field and barID and barID==field.barID) then return end
    if event=='UNIT_SPELLCAST_CHANNEL_UPDATE' then
        if not field or not field.period or field.stopped then return end
        local start,stop,observed=H.PlayerChannelBar(spell,field.barID or barID)
        if not start or (start~=field.start and not (observed and observed==field.barID)) then
            field.stop=now; field.stopped=true
        else
            field.stop=math.min(stop,field.stop)
            field.barStart=start
        end
        return
    end
    -- SUCCEEDED can be the only readable event. Reserve the cast briefly,
    -- without a pulse schedule, until the player's own live bar confirms it.
    field=field or startGround(rule,id,spell,now,now+matchWindow,nil,barID)
    if not field or field.period or field.stopped then return end
    field.barID=field.barID or barID
    local function observe()
        if groundField~=field or field.period or field.stopped or GetTime()>field.stop then return end
        local start,stop,observed=H.PlayerChannelBar(spell,field.barID)
        if start and math.abs(start-field.start)<=matchWindow and stop>GetTime() and field.ticks>0 then
            local period=(stop-start)/field.ticks
            if period<.2 then return end
            field.start,field.stop,field.period=start,stop,period
            field.barID=observed or field.barID
            field.recovered=event=='UNIT_SPELLCAST_SUCCEEDED' or type(id)~='string'
        elseif event=='UNIT_SPELLCAST_SUCCEEDED' and not field.retried then
            field.retried=true
            C_Timer.After(.05,observe)
        end
    end
    if event=='UNIT_SPELLCAST_CHANNEL_START' then observe()
    elseif not field.queued then
        field.queued=true
        C_Timer.After(0,observe)
    end
end
local function groundPulse(school)
    local field=groundField
    local now=GetTime()
    if field and now>math.max(field.stop,field.blockedUntil or 0)+matchWindow then groundField=nil; return end
    if not field or not field.period or field.stopped or not H.SchoolMatches(field.school,school) then return end
    local tolerance=math.min(matchWindow,field.period*.2)
    local index=math.floor((now-field.start)/field.period+.5)
    local center=field.start+index*field.period
    if index<1 or index>field.ticks or center>field.stop+.01 or now>field.stop+tolerance
        or math.abs(now-center)>tolerance then return end
    if field.blockedUntil and now<=field.blockedUntil+tolerance then return false end
    if field.index~=index then
        -- If START was missing or unreadable, STOP may be too. Confirm the same
        -- player bar once per pulse before collecting any recipients.
        if field.recovered then
            -- The same pulse can report dozens of recipients in one frame.
            -- Never carry a failed observation into the next frame or bar event.
            if field.failedAt==now then return end
            local start,stop=H.PlayerChannelBar(field.spell,field.barID)
            if start~=(field.barStart or field.start) or stop<center-.01 then
                field.failedAt=now
                return
            end
        end
        local pulse={pulse=true,school=field.school,expires=center+tolerance,recipients={},invalid={}}
        field.index,field.window=index,pulse
        C_Timer.After(math.max(0,pulse.expires-now),function()
            if groundField==field and field.window==pulse then finishArea(pulse); field.window=nil end
        end)
    end
    return field.window or false
end
local function directNonProjectile(spell)
    return H.directSpellSchools[spell] and not H.projectileSpells[spell]
        and not H.periodicSpells[spell] and not H.weaponSpellSchools[spell] and not isAreaSpell(spell)
end
function periodic.contestedShot(dot,firstAt,lastAt)
    local match=pending
    if match and match.shot and match.plate==dot.plate and match.token==dot.token
        and match.shot.school==dot.rule.school and firstAt>match.at and lastAt<=match.expires
        and not match.combo and not match.ambiguous and match.count==0 then
        -- Two earlier wounds could already include our shot. Do not
        -- silently award a later party member's shot the vacant slot.
        match.shot.contested=true
    end
end
-- Only short, school-identified strikes can share a periodic window.
-- An applicable but contested cast (false) vetoes a two-debuff match.
function periodic.directAction(dot,firstAt,lastAt,batch)
    local match=pending
    if (not match or match.plate~=dot.plate) and departing and departing.periodicPair==batch
        and GetTime()<=departing.departureDeadline then match=departing end
    if not match or match.plate~=dot.plate or match.token~=dot.token
        or match.source~='cast' or match.rangedAuto
        or (match.expectedSchool or H.weaponSpellSchools[match.spell])~=dot.rule.school
        or firstAt>math.min(match.expires,(match.secondCastAt or match.at)+estimatedWindow)
        or lastAt<match.at-math.min(estimatedLead,match.lead) then return end
    -- A pre-success wound can be provisionally held for a short cast.
    -- If two separate impacts then compete for the cast and a periodic
    -- slot, rejecting only the periodic batch leaves that early wound
    -- free to render when the direct timer fires.
    if batch and batch[2] and match.count==1 and match.estimated and match.partySpell
        and match.castID and not match.ambiguous and not match.combo and not H.usingNativeOutgoing
        and firstAt>=match.at and match.hit and match.hit.at<match.at
        and match.hit.kind=='hit' and match.hit.school==dot.rule.school
        and directNonProjectile(match.spell) and not batch.invalid
        and batch[1].target and batch[1][dot.token] and batch[2].target and batch[2][dot.token] then
        match.ambiguous=true
    end
    if not match.castID or match.ambiguous or match.count~=0 or H.usingNativeOutgoing
        or (match.periodicPair and match.periodicPair~=batch)
        or (match.combo and (not match.secondCastAt or match.limit~=2))
        or (match.blockedUntil and firstAt<=match.blockedUntil) then return false end
    local spell=match.spell
    if not directNonProjectile(spell) and not (H.weaponSpellSchools[spell]
        and not H.projectileSpells[spell] and not H.periodicSpells[spell] and not isAreaSpell(spell)) then return false end
    local function slot(at)
        return {low=at-math.min(estimatedLead,match.lead),high=math.min(match.expires,at+estimatedWindow)}
    end
    if not match.first then match.first=slot(match.at) end
    if match.secondCastAt and not match.second then match.second=slot(match.secondCastAt) end
    return match
end
function periodic.confirmDirect(match)
    match.hit,match.count=match.first.hit,1
    if match.second then match.extraHits,match.count={match.second.hit},2 end
    confirmCandidate(match,nil,true)
end
local function meleeSlot(at,time)
    return time>=at-matchWindow and (time<=at+matchWindow or (time>=at+meleeStart and time<=at+meleeEnd))
end
local function addCandidate(match,hit)
    -- A readable hit of a different school cannot explain this direct spell.
    -- Keep unknown schools ambiguous and keep weapon swings school-agnostic.
    local school=hit.school
    if match.hand then
        -- Ignore a known spell proc (including a same-frame one). Its
        -- report must never consume the only slot for the actual swing.
        local known=type(school)=='number' and school>=1 and school<=127 and school%1==0
        if known and school~=1 then
            -- A new target can have missed the actual swing report. Don't
            -- replace a rejected proc with the next bystander's attack.
            if not match.longMelee then match.ambiguous=true end
            return
        end
        local due=match.count==1 and match.secondHandAt or match.at
        if match.secondHandAt or hit.at>match.at+matchWindow then
            if not known or not meleeSlot(due,hit.at) or not match.token
                or hit.token~=match.token or plateUnit(match.plate)~=match.token then
                match.ambiguous=true
                return
            end
            match.delayed=true
        elseif match.longMelee and pending==match and math.abs(hit.at-match.at)>contactWindow then
            -- Preserve immediate contact in either event order. A less
            -- precise report must wait for competing physical outcomes.
            match.delayed=true
        end
    end
    -- Solo dungeon NPCs can strike the selected mob during a shot's
    -- flight. A different school cannot spend the shot. The separate
    -- life-steal check still requires the heal and both wound aliases.
    if match.soloSchool and hit.kind=='hit' and not H.SchoolMatches(match.soloSchool,school) then
        return
    end
    if match.estimated or match.weaponProjectile then
        if hit.at<match.at-match.lead then
            return
        end
        if not H.SchoolMatches(match.expectedSchool,school) then
            return
        end
    end
    local late=match.partySpell and hit.at-match.at>matchWindow
    if late and ((not match.expectedSchool and not match.rangedAuto) or hit.kind~='hit' or type(school)~='number'
        or school<1 or school>127 or school%1~=0) then
        match.ambiguous=true
        return
    end
    if match.expectedSchool and hit.kind=='hit' and type(school)=='number' and school>=1 and school<=127
        and not H.SchoolMatches(match.expectedSchool,school) then
        return
    end
    if match.periodicPair then
        match.periodicPair.invalid=true
        match.ambiguous=true
        return
    end
    -- Both successes must precede both matching reports in a single
    -- frame. A third hit in that frame still invalidates the whole pair.
    if match.sameFrameCasts and match.count==2 and hit.at>match.at
        and match.hit and match.hit.at==match.at and match.hit.kind=='hit'
        and match.extraHits and match.extraHits[1].at==match.at and match.extraHits[1].kind=='hit'
        and hit.kind=='hit' then
        return
    end
    -- The first success can be one frame earlier than a double strike.
    -- Both wounds must have landed in the second success frame with two
    -- independent echoes. A later proc cannot consume either cast slot.
    if match.splitCasts and match.count==2 and hit.kind=='hit' and hit.school==match.expectedSchool
        and match.hit and match.hit.at==match.secondCastAt and match.hit.echo
        and match.extraHits and match.extraHits[1].echo
        and match.extraHits[1].at-match.secondCastAt<=.005
        and hit.at-match.extraHits[1].at>=.025 and plateUnit(match.plate)==match.token
        and getPlate('target')==match.plate then
        return
    end
    if match.flightSize and match.flightSize>2 and match.flightUntil and match.count<2
        and (H.groupKey~='useParty' or H.GroupSize()~=match.flightSize
            or getPlate('target')~=match.plate or plateUnit(match.plate)~=match.token
            or sharedRecipient(match.token,match.flightSize)) then
        match.flightConflict=true
    end
    match.count=match.count+1
    if match.count>(match.limit or 1) then
        if match.count==2 and match.directEcho and not match.combo and hit.kind=='hit'
            and hit.school==match.expectedSchool and match.hit and match.hit.kind=='hit'
            and match.hit.school==hit.school and match.hit.echo
            -- A solo Shadow proc can follow a direct cast on the next frame.
            -- Preserve only the wound on the cast frame, never the proc.
            and (hit.at-match.hit.at>=.025 or (H.groupKey=='useSolo' and hit.school==32
                and match.hit.at==match.at and hit.at-match.hit.at>=.015999))
            and match.hit.at>=match.at and match.hit.at-match.at<=.005 then
            match.later=hit
            return
        end
        return
    end
    if not hit.position then hit.position=prepareImpact(hit.plate) end
    if match.count>1 then
        if not match.extraHits then match.extraHits={} end
        table.insert(match.extraHits,hit)
    else
        match.hit=hit
    end
    -- A short settle catches ambiguous same-batch impacts. Confirmed solo
    -- casts keep their original projectile deadline for later observed hits.
    local settle=match.combo and matchWindow or 0
    if match.combo and ((match.limit or 1)==1 or (match.flightUntil and departing==match)) then
        match.expires=math.min(match.expires,hit.at+settle)
    end
    if late or match.delayed or match.estimated or match.weaponProjectile or (match.rangedAuto and match.partySpell)
        or (match.flightUntil and match.flightSize>2) then
        settle=math.max(0,match.expires-GetTime())
    end
    local deadline=match.expires
    C_Timer.After(settle,function()
        if (match.estimated or match.hand) and deadline~=match.expires then return end
        if match.hand and match.delayed then settleMelee(match) else confirmCandidate(match) end
    end)
end
local function recordImpact(unit,kind,amount,crit,school,plate,match)
    if not plate then return end
    local now=GetTime()
    -- A late cross-school pair can fit the ranged window. With earlier
    -- reports, require two distinct, paired non-weapon schools before a
    -- weapon hit. Never reopen after a possible shot or a disputed tick.
    if match and match.shot and pending==match and not match.ambiguous
        and not match.combo and match.partySpell and match.rangedAuto and now>match.expires
        and now<=match.at+partyShotWindow and match.expires==match.at+partySpellWindow then
        local shot=match.shot
        if not shot.invalid and not shot.contested and not shot.hit and kind=='hit' and singleSchool[school]
            and (match.count==0 or (shot.echo and match.hit and match.hit.at>match.at))
            and (school~=shot.school or shot.distinct)
            and getPlate('target')==match.plate and getPlate(match.token)==match.plate then
            shot.extended=match.count>0
            match.expires=match.at+partyShotWindow
        else
            match.shot.invalid=true
        end
    end
    if match and match.shot and now<=match.expires then
        if match.shot.contested and kind=='hit' and school==match.shot.school then
            match.ambiguous=true
        end
        shots.observe(match,unit,kind,school,now)
    end
    if match and match.flightUntil and pending==match and now<=match.flightUntil then
        if now>match.expires and (match.count==0 or match.count==1 and match.combo) then
            if kind~='hit' or not singleSchool[school] then
                match.ambiguous=true
            elseif school==match.expectedSchool and match.plate==plate
                and getPlate('target')==plate and getPlate(match.token)==plate then
                match.extended,match.expires=true,match.flightUntil
            end
        end
    end
    if match and (match.staggered or match.flightUntil or match.splitCasts or match.directEcho) and pending==match and now<=match.expires
        and kind=='hit' and school==match.expectedSchool and (unit=='target' or unit==match.token)
        and latestHit and latestHit.at==now and latestHit.plate==plate and latestHit.school==school
        and latestHit.reporter and latestHit.reporter~=unit then
        latestHit.echo=true
    end
    if shots.seed and (not match or match.at~=shots.at or shots.seed==match) then shots.seed=nil end
    local proc
    if match and now<=match.expires then
        if match.triggerSchool then proc=match end
    elseif leechTail or areaCast then
        proc=secondaryMatch(now,plate)
    end
    local paired
    if proc then paired=observeLeech(proc,unit,now,kind,school) end
    -- Pair same-frame notifications from the target and its nameplate by
    -- occurrence. Either unit can be the only reporter; amounts stay opaque.
    if aliasTime~=now or aliasPlate~=plate then aliasTime,aliasPlate,targetReports,plateReports=now,plate,0,0 end
    if unit=='target' then
        targetReports=targetReports+1
        if paired or (paired==nil and targetReports<=plateReports) then return end
    else
        plateReports=plateReports+1
        if paired or (paired==nil and plateReports<=targetReports) then
            if latestHit and latestHit.plate==plate then latestHit.token=unit end
            return
        end
    end
    previousHitAt=latestHit and latestHit.at
    previousSchool=latestHit and latestHit.school
    local token=unit
    if unit=='target' then token=plateUnit(plate) or (match and match.token) end
    latestHit={at=now,kind=kind,amount=amount,crit=crit,school=school,plate=plate,
        token=token,position=samplePosition(plate) or (match and match.position)}
    if proc and proc~=match and not proc.frameConflict and proc.extraAt==now then
        proc.leech=latestHit
        -- A subsequent direct action may still claim this earlier impact.
        -- Only consume it once the primary, both aliases and heal agree.
        if proc==leechTail then
            C_Timer.After(0,function()
                if leechTail~=proc then return end
                leechTail=nil
                if proc.leech and not proc.leech.used and proc.hit.presented and periodic.validLeech(proc) then
                    proc.leech.used=true
                    renderPersonalHit(proc.leech,false)
                end
            end)
        end
        return latestHit
    end
    if match and now<=match.expires and match.plate==plate then
        if (match.staggered or match.flightUntil or match.splitCasts or match.directEcho) and kind=='hit' and school==match.expectedSchool
            and (unit=='target' or unit==match.token) then latestHit.reporter=unit end
        if match.blockedUntil and now<=match.blockedUntil then
            latestHit.used=true
            return
        end
        latestHit.used=true
        if match.shot and school==match.shot.school then match.shot.hit=latestHit end
        if match.triggerSchool and not match.frameConflict and (school==match.extraTarget or school==match.extraPlate) then
            match.leech=latestHit
        end
        addCandidate(match,latestHit)
    end
    return latestHit
end
local function recordAction(plate,source,projectileWindow,rangedAuto,hand,castID,expectedSchool,estimated,spell)
    leechTail=nil
    if areaCast and not areaCast.primary then areaCast.proc,areaCast.procLost=nil,true end
    local now=GetTime()
    local pulse=groundField and groundField.window
    local token=pulse and plateUnit(plate)
    if token and now<=pulse.expires then
        pulse.invalid[token]=true
        pulse.recipients[token]=nil
    end
    if pending and pending.hand and now>=pending.expires then settleMelee(pending) end
    local previous=pending
    local solo=H.groupKey=='useSolo'
    local partySpell=H.UsePartyMatching() and (rangedAuto or (source=='cast' and expectedSchool))
    local flight=partySpell and castID and not estimated and not rangedAuto and singleSchool[expectedSchool]
        and H.projectileSpells[spell] and H.directSpellSchools[spell]==expectedSchool
        and not H.periodicSpells[spell] and not H.weaponSpellSchools[spell] and not isAreaSpell(spell)
        and H.groupKey=='useParty' and getPlate('target')==plate and H.GroupSize()
    local weaponProjectile=(partySpell or estimated) and H.weaponSpellSchools[spell] and H.projectileSpells[spell] and not rangedAuto
    local window=solo and projectileWindow or (partySpell and partySpellWindow or matchWindow)
    local lead=estimatedLead
    if hand then
        -- Target acquisition and the swing can arrive in the same frame.
        -- In a group, earlier feedback may already have been missed.
        if solo or (H.UsePartyMatching() and targetChangedAt~=now) then window=meleeEnd end
    end
    -- In a dungeon raid a wand can land after another player's effect.
    -- Leave room for competing impacts before attributing an untyped shot.
    if weaponProjectile or (rangedAuto and H.dungeonRaidID) then window=partyShotWindow
    elseif estimated and H.projectileSpells[spell] then window=partySpellWindow
    elseif estimated then
        -- One visible player action plus one compatible impact in either
        -- event order. Never extend the timing tolerance for a shared party.
        if solo or (H.groupKey=='useParty' and H.GroupSize()==1) then window,lead=matchWindow,matchWindow
        else window=estimatedWindow end
    end
    -- Shoot can emit both a ranged swing and an auto-attack cast in one frame.
    -- In groups, require the client to identify both as ranged auto-attacks.
    if previous and previous.plate==plate and previous.at==now and previous.source~=source
        and previous.source~='paired' and not estimated and not previous.estimated
        and (solo or (previous.rangedAuto and rangedAuto)) then
        previous.expectedSchool,previous.hand,previous.longMelee=nil,nil,nil
        if solo and previous.rangedAuto and rangedAuto and previous.count==0 then
            previous.rangedLeech,previous.triggerSchool=true,previous.soloSchool or 0
        else
            previous.rangedLeech,previous.triggerSchool=nil,nil
        end
        previous.source='paired'
        if not solo and rangedAuto then shots.armGroup(previous) end
        previous.expires=math.max(previous.expires,now+window)
        return
    end
    -- For dual wield, two overlapping swings need two real physical
    -- outcomes. UNIT_COMBAT does not label hands. Never infer a second
    -- result from the target and nameplate echoes of one impact.
    if hand and previous and previous.hand and previous.plate==plate and now<=previous.expires then
        if previous.hand==hand or previous.secondHandAt or previous.ambiguous
            or previous.count>1 or window~=meleeEnd or not previous.longMelee
            or not previous.token or previous.token~=plateUnit(plate)
            or (previous.hit and previous.hit.school~=1) then
            previous.ambiguous=true
            return
        end
        previous.secondHandAt,previous.delayed,previous.limit=now,true,2
        previous.expires=now+meleeEnd
        lastActionAt=now
        C_Timer.After(meleeEnd+matchWindow,function()
            if pending==previous then confirmCandidate(previous,nil,true); pending=nil end
        end)
        return
    end
    -- A second projectile can launch before the first lands. Outside
    -- the usual batch require two distinct, named casts on the same
    -- uncontested solo recipient and corroborate both wounds at settlement.
    local staggered=solo and castID and source=='cast' and not estimated and not rangedAuto
        and previous and previous.castID and previous.source=='cast' and previous.plate==plate
        and now-previous.at>matchWindow and now-previous.at<=partySpellWindow
        and not previous.estimated and not previous.rangedAuto and not previous.combo
        and not previous.ambiguous and not previous.blockedUntil and previous.count==0
        and previous.spell~=spell and singleSchool[expectedSchool] and previous.expectedSchool==expectedSchool
        and H.projectileSpells[spell] and H.projectileSpells[previous.spell]
        and not H.periodicSpells[spell] and not H.periodicSpells[previous.spell]
        and not isAreaSpell(spell) and not isAreaSpell(previous.spell)
        and previous.token and previous.token==plateUnit(plate) and getPlate('target')==plate
        and not periodic.plates[plate] and targetsUnit('pettarget',previous.token)==false
        and periodic.uncontested(plate,previous.token)
    -- Two verified harmful casts on the same target can finish in one frame.
    -- Preserve the first match even if only one spell hits (e.g. a killing blow).
    if castID and previous and previous.castID and previous.source=='cast' and previous.plate==plate
        and (not previous.blockedUntil or now>previous.blockedUntil) and (now-previous.at<=matchWindow or staggered)
        and previous.count<=(previous.limit or 1) then
        local ids=previous.castIDs or {[previous.castID]=true}
        if ids[castID] then return end
        if previous.flightSize then
            if flight==previous.flightSize and previous.at==now and not previous.combo and previous.count==0
                and previous.spell~=spell and previous.expectedSchool==expectedSchool
                and previous.token==plateUnit(plate) and not previous.ambiguous
                and (flight==2 or not sharedRecipient(previous.token,flight)) then
                -- Larger parties get an extra slot only for two named projectiles
                -- launched together. Keep the normal deadline and check every
                -- party member and pet again at both wounds and settlement.
                if flight>2 then previous.flightUntil=previous.expires end
                previous.limit=2
            else
                previous.flightUntil,previous.flightSize=nil,nil
                if previous.limit==2 then previous.ambiguous=true end
            end
        end
        if previous.estimated or estimated then
            -- Mind Blast followed immediately by Death can land in one batch.
            -- Never loosen the school check to merge a speculative pair.
            if not (previous.estimated and estimated and previous.expectedSchool==expectedSchool
                and previous.spell~=spell and not previous.combo and now<=previous.expires) then
                previous.ambiguous=true
                return
            end
            local distinct=previous.partySpell and partySpell and now-previous.at<=.016001
                and previous.count==0 and not previous.ambiguous
                and previous.token and previous.token==plateUnit(plate)
                and directNonProjectile(previous.spell) and directNonProjectile(spell)
            previous.sameFrameCasts=distinct and previous.at==now
            previous.splitCasts=distinct and previous.at<now
            if previous.token and previous.token==plateUnit(plate) and directNonProjectile(spell) then
                previous.secondCastAt=now
                if previous.partySpell and partySpell and previous.at==now and previous.count==1
                    and directNonProjectile(previous.spell) and previous.hit and previous.hit.at<now
                    and previous.hit.kind=='hit' and previous.hit.school==expectedSchool then
                    previous.earlyCombo=true
                end
            end
            previous.limit,previous.expires=2,math.max(previous.expires,now+window)
            -- A previous timer may have been scheduled before the second
            -- successful cast. Settle the pair even if only one impact arrives.
            C_Timer.After(previous.expires-now,function() confirmCandidate(previous) end)
        end
        if staggered then previous.staggered=now; previous.triggerSchool=nil end
        previous.castIDs=ids
        if previous.expectedSchool~=expectedSchool then previous.expectedSchool=nil end
        previous.combo=true
        ids[castID]=true
        -- On a shared target a burst of multiple impacts remains ambiguous.
        if solo and not previous.estimated then previous.limit=math.min(4,(previous.limit or 1)+1) end
        lastActionAt=now
        return
    end
    local overlaps=lastActionAt and now-lastActionAt<=2*matchWindow
        or previous and previous.hit and now-previous.hit.at<=matchWindow
    local last=settledStrike
    settledStrike=nil
    if overlaps and not previous and hand and last and last.hand and last.hand~=hand
        and last.at==lastActionAt and last.plate==plate and last.token==plateUnit(plate) then
        overlaps=false
    elseif overlaps and not previous and last and not last.hand and last.at==lastActionAt and now>last.expires
        and last.plate==plate and last.token==plateUnit(plate)
        and estimated and partySpell and castID and last.castID~=castID
        and last.spell~=spell and last.expectedSchool==expectedSchool
        and directNonProjectile(last.spell) and directNonProjectile(spell) then
        -- Distinct casts must have separate reports. Do not borrow an
        -- earlier impact, including when a DoT shares the new window.
        overlaps,lead=false,0
    end
    lastActionAt=now
    if overlaps then pending=nil; return end
    -- The new action is too late to explain the prior impact. Finish that
    -- hit before replacing its pending record, even if its timer has not run.
    if solo and previous and previous.count>0 then confirmCandidate(previous,nil,true) end
    local match={count=0,plate=plate,token=plateUnit(plate),position=samplePosition(plate),estimated=estimated,spell=spell,
        partySpell=partySpell,weaponProjectile=weaponProjectile,expires=now+window,at=now,source=source,
        rangedAuto=rangedAuto,castID=castID,expectedSchool=expectedSchool,lead=lead,hand=hand}
    if solo and rangedAuto then
        local item=shots.itemID()
        match.soloSchool=shots.weaponSchool(item)
        if match.soloSchool then match.soloItem=item end
    end
    if partySpell and rangedAuto and previousHitAt and latestHit and latestHit.plate==plate
        and now-previousHitAt<=partySpellWindow and latestHit.at<now then
        match.nearbyBurst=latestHit.at-previousHitAt<=matchWindow or now-latestHit.at<=matchWindow
        if match.nearbyBurst then match.burstFirst,match.burstLast=previousSchool,latestHit.school end
    end
    if estimated and (partySpell or solo) and castID and singleSchool[expectedSchool] and directNonProjectile(spell)
        and match.token and getPlate('target')==plate then match.directEcho=true end
    if hand and window==meleeEnd then match.longMelee=true end
    if solo and not estimated and not rangedAuto and (hand or castID) then
        match.triggerSchool=hand and 1 or expectedSchool
    elseif solo and source=='swing' and rangedAuto then
        match.rangedLeech,match.triggerSchool=true,match.soloSchool or 0
    end
    if previous and previous.count==0 and not (previous.hand and expectedSchool
        and not H.SchoolMatches(expectedSchool,1)) then match.blockedUntil=previous.expires end
    if partySpell and rangedAuto and source=='swing' then shots.armGroup(match) end
    if flight and flight>=2 and flight<=5 and match.token and not match.blockedUntil
        and not sharedRecipient(match.token,flight) then
        match.flightSize=flight
        if flight==2 then match.flightUntil=now+flightWindow end
    end
    pending,leechTail=match,nil
    -- A shot cannot have landed in a previous frame. Same-frame reports
    -- can still precede the launch event, especially at point-blank range.
    if not weaponProjectile and latestHit and not latestHit.used and latestHit.plate==plate and now-latestHit.at<=matchWindow then
        latestHit.used=true
        local beforeShot=solo and rangedAuto and latestHit.at<now
        local competing=previousHitAt and now-previousHitAt<=matchWindow
        if estimated then
            competing=competing and now-previousHitAt<=lead
                and H.SchoolMatches(expectedSchool,previousSchool) and H.SchoolMatches(expectedSchool,latestHit.school)
        end
        if beforeShot then
            -- Without weapon evidence a second wound could be another
            -- bystander's hit. Don't promote it in place of the first.
            if not match.soloSchool then match.ambiguous=true end
        elseif competing then
            match.count=2
            match.ambiguous=true
        else
            if match.shot then match.shot.prior=shots.prior(match,latestHit) end
            addCandidate(match,latestHit)
        end
    end
    -- A same-frame cast can extend a solo swing's window after this timer is set.
    C_Timer.After((solo and maxSoloRangedWindow or (match.flightUntil and flightWindow)
        or (estimated and partyShotWindow or window))+2*matchWindow,function()
        if pending==match and not match.secondHandAt then
            confirmCandidate(match,nil,true)
            pending=nil
        end
    end)
end
local isOurFight
local secondaryCastUnits={'focus','mouseover'}
-- A public, named focus or mouseover cast can hit a different enemy while
-- another target stays selected. Use an existing unit token to anchor it.
local function namedCastPlate(name,selected)
    if type(name)~='string' or name=='' then return end
    local found=selected and H.Plain(UnitName('target'))==name and selected or nil
    for _,unit in ipairs(secondaryCastUnits) do
        local plate=getPlate(unit)
        if plate and plate~=found and eligible(unit)=='enemy' and H.Plain(UnitName(unit))==name then
            if found then return nil,true end
            found=plate
        end
    end
    return found
end
local fallbackDot
local unknownSchools=0
local function recoverOutgoing()
    if H.SetNativeOutgoing(false) then return false end
    fallbackDot=nil
    if H.SupportEvent then H.SupportEvent('recovered') end -- beta-only
    return true
end
local function recoverPeriodicTarget()
    if not H.usingNativeOutgoing or not fallbackDot or unknownSchools>=2 then return end
    if GetTime()-fallbackDot.at>1 then fallbackDot=nil; return end
    local plate=eligible('target')=='enemy' and getPlate('target')
    if plate and periodic:BindRecentOwnedAura('target',plate,fallbackDot.spell,fallbackDot.at) then
        recoverOutgoing()
    end
end
local function stillBound(cast,selected)
    return cast and cast.plate and (selected==cast.plate or (cast.token and getPlate(cast.token)==cast.plate))
end
-- Only a hypothesis. The selected hostile plate must survive from SENT
-- through the action, and the actual impact must independently match it.
local function selectedCandidate(cast,selected)
    return unknownSchools<2 and cast and selected and selected==cast.observed and cast.observedToken
        and getPlate(cast.observedToken)==selected and plateUnit(selected)==cast.observedToken
end
local function rangedSpell(spell)
    return spell==5019 or spell==75 or (C_Spell and C_Spell.IsRangedAutoAttackSpell
        and H.Plain(C_Spell.IsRangedAutoAttackSpell(spell))==true)
end
local function personalAction(event,unitOrDuration,a,b,c)
    if not visibleType('enemy','hit') or not GrinHitsCharDB.personalOnly then return end
    if not H.IsActive() or GrinHitsCharDB.target=='off' then return end
    kills.opener=nil
    if event~='PLAYER_SWING' then
        if H.Plain(unitOrDuration)~='player' then return end
        local spell
        if event=='UNIT_SPELLCAST_SENT' then spell=H.Plain(c) else spell=H.Plain(b) end
        if H.utilitySpells[spell] then
            if event=='UNIT_SPELLCAST_SUCCEEDED' then shots.clear() end
            return
        end
    end
    if event=='UNIT_SPELLCAST_SUCCEEDED' and type(H.Plain(b))=='number' then
        if not groundRule(H.Plain(b)) then periodic:Remember(H.Plain(b)) end
    end
    local plate=eligible('target')=='enemy' and getPlate('target') or nil
    if event=='PLAYER_SWING' then
        if not plate then
            return
        end
        local duration=H.Plain(unitOrDuration)
        if type(duration)=='number' and duration>0 then
            local window,hand
            local swingType=H.Plain(a)
            if swingType~=2 then shots.clear() end
            if swingType==2 then -- PlayerSwingType.Ranged
                window=math.min(maxSoloRangedWindow,math.max(soloProjectileWindow,duration+matchWindow))
            elseif swingType==0 or swingType==1 then
                hand=swingType
            end
            if H.usingNativeOutgoing and not recoverOutgoing() then return end
            recordAction(plate,'swing',window,window~=nil,hand)
        end
        return
    end
    if event=='UNIT_SPELLCAST_SENT' then
        local name,id,spell=H.Plain(a),H.Plain(b),H.Plain(c)
        if type(id)~='string' or type(spell)~='number' then return end
        findSentCast(id,spell,true)
        if not isAreaSpell(spell) and not (C_Spell and C_Spell.IsSpellHarmful and H.Plain(C_Spell.IsSpellHarmful(spell))) then
            return
        end
        local recipient,ambiguous=namedCastPlate(name,plate)
        if not recipient and plate and name=='' and H.groupKey=='useSolo' and not isAreaSpell(spell) and isOurFight('target','enemy') then
            recipient=plate
        end
        if #sentCasts>=8 then table.remove(sentCasts,1) end
        local sent={id=id,spell=spell,at=GetTime(),plate=recipient,
            token=plateUnit(recipient),noRecipient=name==nil or name=='' or ambiguous or (not recipient and isAreaSpell(spell)~=nil)}
        local rule=H.periodicSpells[spell]
        -- On a solo opener there may be no threat yet. Treat a missing
        -- recipient as a hypothesis only, never override a different name.
        if (H.UsePartyMatching() or H.groupKey=='useSolo') and not recipient and plate
            and (name==nil or name=='') and not isAreaSpell(spell)
            and ((rule and not rule.auraOnly) or H.directSpellSchools[spell] or H.weaponSpellSchools[spell]
                or rangedSpell(spell)) then
            sent.observed,sent.observedToken=plate,plateUnit(plate)
        end
        sentCasts[#sentCasts+1]=sent
        return
    end
    local cast=findSentCast(H.Plain(a),H.Plain(b),true)
    if selectedCandidate(cast,plate) then
        cast.plate,cast.token,cast.estimated=plate,cast.observedToken,true
    end
    local bound=stillBound(cast,plate)
    local succeeded=H.Plain(b)
    local auto=type(succeeded)=='number' and rangedSpell(succeeded)
    if H.groupKey=='useSolo' then
        if plate and auto
            and (not cast or (bound and cast.plate==plate and not cast.estimated)) then
            shots.launch(H.Plain(a),succeeded)
        else shots.clear() end
    elseif auto and plate and H.UsePartyMatching() and (not cast or (bound and cast.plate==plate))
        and type(H.Plain(a))=='string' and H.Plain(a)~='' then
        shots.groupAt,shots.groupPlate,shots.groupSpell=GetTime(),plate,succeeded
        if pending and pending.source=='swing' then shots.armGroup(pending) end
    else
        shots.groupAt,shots.groupPlate,shots.groupSpell=nil,nil,nil
    end
    if H.SupportEvent then H.SupportEvent(not bound and 'unbound' or cast.estimated and 'estimated' or 'bound',H.Plain(b)) end -- beta-only
    if H.usingNativeOutgoing and bound and not isAreaSpell(cast.spell) then
        if not recoverOutgoing() then return end
    end
    if not H.usingNativeOutgoing then beginAreaCast(H.Plain(b),H.Plain(a),cast and cast.plate) end
    local ground=groundRule(H.Plain(b))
    if not H.usingNativeOutgoing and ground and ground.channel then
        groundChannel(event,H.Plain(a),H.Plain(b),H.Plain(c))
    elseif not H.usingNativeOutgoing and ground then
        local now=GetTime()
        startGround(ground,H.Plain(a),H.Plain(b),now,now+ground.duration,ground.period)
    end
    if cast and ((cast.noRecipient and not cast.plate) or ground) and GrinHitsCharDB.nativeFallback and H.groupKey~='useSolo' then
        if not H.usingNativeOutgoing and H.UsePartyMatching() and unknownSchools<2 and periodic:HasActive() then
            return
        end
        local alreadyNative=H.usingNativeOutgoing
        H.SetNativeOutgoing(true)
        if H.usingNativeOutgoing then
            if H.SupportEvent and not alreadyNative then H.SupportEvent('native') end -- beta-only
            if not alreadyNative then
                -- Queued SENT events can still identify subsequent successful casts.
                clearMatches(false,true)
                periodic:Pause()
            end
            fallbackDot={spell=cast.spell,at=GetTime()}
            recoverPeriodicTarget()
            if alreadyNative or not H.usingNativeOutgoing then return end
            local context=H.nativeOutgoingGeneration
            C_Timer.After(2,function()
                if H.usingNativeOutgoing and H.nativeOutgoingGeneration==context and not InCombatLockdown() then
                    H.SetNativeOutgoing(false)
                end
            end)
        end
    elseif bound and not H.usingNativeOutgoing then
        plate=cast.plate
        local spell,id=cast.spell,cast.id
        local boundTick=not ground and periodic:Bind(plate,spell,id,cast.estimated,H.Plain(c))
        if boundTick and kills.enabled and not areaCast and not groundField
            and (H.groupKey=='useParty' or (H.groupKey=='useSolo' and H.DungeonID('useParty')))
            and cast.token and plate==getPlate('target') and not (pending and GetTime()<=pending.expires)
            and not (departing and GetTime()<=departing.departureDeadline) then
            local rule=H.periodicSpells[spell]
            if rule and not rule.direct and not rule.auraOnly and rule.period>=.5 then
                cast.solo=H.groupKey=='useSolo'
                cast.appliedAt=GetTime()
                kills.opener=cast
            end
        end
        if not boundTick and (not ground or directAreaSchool(spell)) then
            local rangedAuto=auto
            local rule=H.periodicSpells[spell]
            local school=H.directSpellSchools[spell] or (rule and rule.school)
                or ((H.groupKey=='useSolo' or cast.estimated or (H.UsePartyMatching() and H.projectileSpells[spell]))
                    and H.weaponSpellSchools[spell])
            recordAction(plate,'cast',soloProjectileWindow,rangedAuto,nil,id,not rangedAuto and school,cast.estimated and not rangedAuto,spell)
        end
    elseif ground or (areaCast and areaCast.id==H.Plain(a)) then return
    elseif not cast and not H.usingNativeOutgoing and periodic:Launch(H.Plain(b)) then
        return
    end
end
-- Corpse feedback may arrive after threat and hostility have already cleared.
local recentEnemies={}
local finalHitWindow=6
-- With the personal filter off, a main/off-hand swing can be our first
-- evidence of engagement. The very first hit can kill before threat exists.
local function rememberOpener(duration,hand)
    if GrinHitsCharDB.personalOnly or GrinHitsCharDB.otherFights or not visibleType('enemy','hit')
        or type(duration)~='number' or duration<=0 or (hand~=0 and hand~=1)
        or eligible('target')~='enemy' then return end
    local plate=getPlate('target')
    local token=plateUnit(plate)
    if not token then return end
    local fight=recentEnemies[token] or {}
    fight.plate,fight.swing=plate,GetTime()
    recentEnemies[token]=fight
end
-- Match echoes by occurrence within the same school, without reading a
-- damage value. A plate-only proc can share a frame with a target swing.
local function normalEcho(plate,token,unit,kind,mask)
    local fight=recentEnemies[token] or {}
    recentEnemies[token]=fight
    local key=type(mask)=='number' and mask>=1 and mask<=127 and mask%1==0 and mask or 0
    if kind=='avoid' then key=key+128 end
    local slot=fight[key] or {}
    fight[key]=slot
    local now=GetTime()
    if slot.at~=now or slot.plate~=plate then
        slot.at,slot.plate,slot.balance=now,plate,0
    end
    local direction=unit=='target' and 1 or -1
    local echo=slot.balance*direction<0
    slot.balance=slot.balance+direction
    return echo
end
local function updateContext()
    fallbackDot=nil
    unknownSchools=0
    if H.usingNativeOutgoing then H.SetNativeOutgoing(false) end
    recentEnemies={}
    H.groupKey=H.GroupKey()
    H.dungeonRaidID=H.groupKey=='useRaid' and H.DungeonID(H.groupKey) or nil
    periodic:Clear()
    clearMatches()
    H.SetTestMode(false)
    clearAll()
    H.SyncBlizzardText()
end
function H.SetDisplayOption(key,value)
    if key=='schoolColors' or key=='useHealColor' or key=='useCritBorder' or key=='useHealCritBorder' or key=='critThickness' or key=='healCritThickness' then
        GrinHitsCharDB[key]=value
        refreshPalette()
        return
    elseif key=='keepScrollingText' then
        GrinHitsCharDB.keepScrollingText=value
        H.SyncBlizzardText()
        return
    elseif key=='enemy' then
        GrinHitsCharDB.target=value and 'all' or 'off'
    elseif key=='body' then
        GrinHitsCharDB.selfAnchor=value and 'body' or 'portrait'
    else
        GrinHitsCharDB[key]=value
    end
    if H.usingNativeOutgoing and (key=='personalOnly' or key=='damage' or key=='enemy' or key=='enemyDamage' or key=='nativeFallback') then
        H.SetNativeOutgoing(false)
    end
    if key=='enabled' or key==H.groupKey then
        updateContext()
    else
        recentEnemies={}
        if key=='enemy' or key=='enemyDamage' or key=='personalOnly' or key=='damage' or key=='includePets' then
            periodic:Clear()
        end
        clearMatches()
        clearAll()
    end
end
-- UNIT_COMBAT identifies the recipient. A selected target alone is not evidence
-- of participation: the player can target somebody else's fight from a distance.
isOurFight=function(unit,category)
    if category~='enemy' then
        return sameUnit(unit,'pet')==true
            or H.Plain(UnitPlayerOrPetInParty(unit))==true
            or H.Plain(UnitPlayerOrPetInRaid(unit))==true
    end
    if type(H.Plain(UnitThreatSituation('player',unit)))=='number' then return true end
    local pet=H.Plain(UnitExists('pet'))==true
    if pet and type(H.Plain(UnitThreatSituation('pet',unit)))=='number' then return true end
    if H.Plain(UnitAffectingCombat(unit))~=true then return false end
    local victim=unit..'target'
    return sameUnit(victim,'player')==true
        or (pet and sameUnit(victim,'pet')==true)
end

local function combatEvent(_,event,unit,action,flags,amount,schoolMask)
    unit=H.Plain(unit)
    if event=='UNIT_AURA' then
        if unit and GrinHitsCharDB.personalOnly and GrinHitsCharDB.enemyDamage and GrinHitsCharDB.damage
            and not H.usingNativeOutgoing and GrinHitsCharDB.target~='off' and H.IsActive() then
            periodic:AddedAuras(action,unit)
        end
        return
    end
    local publicAction=H.Plain(action)
    if not unit or (not GrinHitsCharDB.damage and publicAction~='HEAL') then
        return
    end
    if H.SupportEvent and (unit=='target' or unit=='player') then H.SupportEvent(unit=='target' and 'targetReport' or 'selfReport') end -- beta-only
    if not H.IsActive() then
        if H.SupportEvent and (unit=='target' or unit=='player') then H.SupportEvent('disabled') end -- beta-only
        return
    end
    -- Self healing visibility must not change the ownership evidence.
    if unit=='player' and (pending or leechTail or areaCast or periodic.spreads) and publicAction=='HEAL' then
        local now=GetTime()
        if periodic.spreads then
            periodic:SpreadHeal(now,H.Feedback(action,flags,amount,true)=='heal' and H.Plain(schoolMask))
        end
        local proc=(pending and now<=pending.expires and pending) or secondaryMatch(now)
        if proc and proc.triggerSchool then
            local school=H.Plain(schoolMask)
            if (proc.healAt and now-proc.healAt<=leechWindow) or H.Feedback(action,flags,amount,true)~='heal' then school=nil end
            proc.healAt,proc.healSchool=now,school
        end
    end
    local category=unitCategory(unit)
    if H.SupportEvent and not category and (unit=='target' or unit=='player') then H.SupportEvent('hidden') end -- beta-only
    local plate,match,originalRecipient
    -- An estimate needs a readable school. If the client consistently omits
    -- it, defer subsequent unknown casts to the user's configured fallback.
    -- Keep observing availability while Blizzard numbers are active.
    if H.UsePartyMatching() and GrinHitsCharDB.personalOnly and unit=='target'
        and category=='enemy' and publicAction=='WOUND' then
        local mask=H.Plain(schoolMask)
        if type(mask)=='number' and mask>=1 and mask<=127 and mask%1==0 then unknownSchools=0
        else
            unknownSchools=math.min(2,unknownSchools+1)
            if H.SupportEvent then H.SupportEvent('missedSchool') end -- beta-only
        end
    end
    if H.usingNativeOutgoing and category=='enemy' and publicAction~='HEAL' then
        return
    end
    if unit~='player' then plate=getPlate(unit) end
    if kills.opener then kills.openerEvent(unit,plate,publicAction,flags,amount,H.Plain(schoolMask)) end
    if GrinHitsCharDB.personalOnly and GrinHitsCharDB.enemyDamage and plate then
        if pending and plate==pending.plate then match=pending
        elseif departing and plate==departing.plate and GetTime()<=departing.departureDeadline then match=departing end
        -- A killing blow can be delivered on the original token after the target
        -- alias or hostility flag clears. Only a still-identifiable player action qualifies.
        originalRecipient=match and GetTime()<=match.expires
            and (unit=='target' or unit==match.token or plate==getPlate('target'))
        if originalRecipient then category='enemy' end
    end
    local track=plate and GrinHitsCharDB.enemyDamage and GrinHitsCharDB.personalOnly
        and not H.usingNativeOutgoing and GrinHitsCharDB.target~='off'
    local report
    if track and category=='enemy' and publicAction~='HEAL' and publicAction~='WOUND'
        and (unit=='target' or plate==getPlate('target')) then kills.avoidAt=GetTime() end
    if track and kills.enabled and category=='enemy' and publicAction=='WOUND' then
        local pet=kills.petAction
        if pet and pet.size and plate==pet.plate and not kills.petTanking(pet.token,pet.size) then
            kills.petBlockedAt=pet.at
        end
        report=kills.observe(plate,unit,H.Plain(schoolMask))
    end
    local hasPeriodic=track and periodic:HasCandidates(plate)
    -- A rejected opener can precede the first successful-cast event.
    -- Let the tracker see the public outcome before it creates a clock.
    if track and not hasPeriodic and category=='enemy' and H.UsePartyMatching() then
        local outcome=publicAction
        if outcome=='WOUND' then outcome=H.Plain(flags) end
        hasPeriodic=outcome=='IMMUNE' or outcome=='RESIST'
    end
    local kind,display,crit
    if hasPeriodic or (track and groundField) then
        kind,display,crit=H.Feedback(action,flags,amount,GrinHitsCharDB.healing)
        local school=H.Plain(schoolMask)
        local pulse
        if category=='enemy' and kind=='hit' and groundField then pulse=groundPulse(school) end
        if pulse~=nil and (not pulse or originalRecipient or
            (areaCast and GetTime()<=areaCast.expires and H.SchoolMatches(areaCast.school,school))) then
            local token=plateUnit(plate)
            if pulse and token then pulse.invalid[token]=true; pulse.recipients[token]=nil end
            if areaCast and token then areaCast.invalid[token]=true; areaCast.recipients[token]=nil end
            if match and originalRecipient then match.count=(match.limit or 1)+1 end
            return
        end
        if hasPeriodic then
            local used,flight=periodic:Impact(plate,unit,category=='enemy',kind,display,crit,school)
            if used then
                if flight then kills.offer(report,flight) end
                return
            end
        end
        if pulse and areaImpact(pulse,plate,unit,kind,display,crit,school) then
            return
        end
    end
    local token,finalFight
    if plate and not GrinHitsCharDB.personalOnly and GrinHitsCharDB.target~='off'
        and publicAction=='WOUND' then
        token=plateUnit(plate)
        local fight=recentEnemies[token]
        if fight and fight.plate==plate and ((fight.at and GetTime()-fight.at<=finalHitWindow)
            or (fight.swing and GetTime()-fight.swing<=meleeEnd))
            and UnitIsDead and H.Plain(UnitIsDead(unit))==true then
            category,finalFight='enemy',fight
        end
    end
    if not category then
        return
    end
    -- Periodic and ground effects already consumed their own reports above.
    -- Only the remaining nameplate reports need a target-alias lookup.
    local alias=unit~='target' and plate and plate==getPlate('target')
    if alias and category~='enemy' then
        return
    end
    if not kind then kind,display,crit=H.Feedback(action,flags,amount,GrinHitsCharDB.healing) end
    if not kind then
        return
    end
    if H.SupportEvent and category=='friendly' and unit~='target' then H.SupportEvent('allyReport') end -- beta-only
    if not visibleType(category,kind) then
        if H.SupportEvent then H.SupportEvent('hidden') end -- beta-only
        return
    end
    if category=='enemy' and kind~='heal' and GrinHitsCharDB.personalOnly then
        if plate and GrinHitsCharDB.target~='off' and not originalRecipient
            and areaImpact(areaCast,plate,unit,kind,display,crit,H.Plain(schoolMask)) then
            return
        end
        if unit=='target' or alias or originalRecipient then
            local mask=H.Plain(schoolMask)
            local hit=recordImpact(unit,kind,display,crit,mask,plate,match)
            kills.offer(report,hit,match)
        elseif report and kind=='hit' then
            -- Off-target damage never enters the selected-target matcher.
            -- Reuse the per-token slot instead of allocating on every wound.
            local hit=report.off or {}
            report.off=hit
            hit.plate,hit.token,hit.at,hit.kind=plate,report.token,report.at,kind
            hit.amount,hit.crit,hit.school,hit.used,hit.position,hit.presented=display,crit,report.mask,nil,nil,nil
            kills.offer(report,hit)
        end
        return
    end
    if alias and kind=='heal' then return end
    if not finalFight and unit~='player' and kind~='heal' and not GrinHitsCharDB.otherFights then
        if not isOurFight(alias and 'target' or unit,category) then
            return
        end
        if token and category=='enemy' then
            local fight=recentEnemies[token] or {}
            fight.plate,fight.at=plate,GetTime()
            recentEnemies[token]=fight
        end
    end
    if category=='enemy' and kind~='heal' and not GrinHitsCharDB.personalOnly then
        token=token or plateUnit(plate)
        local mask=H.Plain(schoolMask)
        if token and normalEcho(plate,token,unit,kind,mask) then
            return
        end
        if alias then unit='target' end
    end
    if not lanes[unit] then createLane(unit,0,0,'') end
    show(unit,kind,display,crit,false,schoolMask,nil,nil,category,plate)
end
local listeners={}
local function watchPlate(unit)
    if not unit or not unit:match('^nameplate%d+$') then return end
    if not listeners[unit] then
        listeners[unit]=CreateFrame('Frame')
        listeners[unit]:SetScript('OnEvent',combatEvent)
    end
    listeners[unit]:RegisterUnitEvent('UNIT_COMBAT',unit)
    listeners[unit]:RegisterUnitEvent('UNIT_AURA',unit)
end
local events=CreateFrame('Frame')
local function initializeSettings()
    GrinHitsCharDB=GrinHitsCharDB or {}
    -- An existing grouped enemy profile opted in to both party and raid feedback.
    if GrinHitsCharDB.useParty==nil and GrinHitsCharDB.useRaid==nil and GrinHitsCharDB.target then
        local grouped=GrinHitsCharDB.target~='solo'
        GrinHitsCharDB.useParty,GrinHitsCharDB.useRaid=grouped,grouped
        if not grouped then GrinHitsCharDB.target='all' end
    end
    for _,options in pairs(H.critOptions) do
        if GrinHitsCharDB[options.thickness]==3 then GrinHitsCharDB[options.thickness]=2 end
    end
    for key,value in pairs(defaults) do
        if GrinHitsCharDB[key]==nil then GrinHitsCharDB[key]=value end
    end
    if GrinHitsCharDB.target=='solo' then GrinHitsCharDB.target='all' end
    GrinHitsCharDB.enemyMode=nil
    if type(GrinHitsCharDB.positions)~='table' then GrinHitsCharDB.positions={} end
    if type(GrinHitsCharDB.unitOffsets)~='table' then GrinHitsCharDB.unitOffsets={} end
    for _,group in ipairs({'enemy','friendly','self'}) do
        local shift=GrinHitsCharDB.unitOffsets[group]
        if type(shift)~='table' then shift={}; GrinHitsCharDB.unitOffsets[group]=shift end
        shift.x,shift.y=limitOffset(shift.x),limitOffset(shift.y)
    end
    if type(GrinHitsCharDB.palette)~='table' then GrinHitsCharDB.palette={} end
    -- Seed healing once from the former shared crit settings, including a disabled border.
    if GrinHitsCharDB.useHealCritBorder==nil then
        GrinHitsCharDB.useHealCritBorder=GrinHitsCharDB.useCritBorder
        local previous=GrinHitsCharDB.palette.critBorder
        if type(previous)=='table' and GrinHitsCharDB.palette.healCritBorder==nil then
            GrinHitsCharDB.palette.healCritBorder={previous[1],previous[2],previous[3]}
        end
    end
    if GrinHitsCharDB.largeHealCrits==nil then GrinHitsCharDB.largeHealCrits=GrinHitsCharDB.largeCrits end
    if GrinHitsCharDB.healCritScale==nil then GrinHitsCharDB.healCritScale=GrinHitsCharDB.critScale end
    loadPalette()
    H.SetStyle(GrinHitsCharDB.style)
    H.SetHealStyle(GrinHitsCharDB.healStyle)
    loadFonts()
    local previousFont=GrinHitsCharDB.style=='Classic' and 'wow' or 'pixel'
    H.SetNumberFont('damageFont',GrinHitsCharDB.damageFont or previousFont)
    H.SetNumberFont('healFont',GrinHitsCharDB.healFont or 'damage')
    H.SetScale(GrinHitsCharDB.scale)
    H.SetCritSize(GrinHitsCharDB.largeCrits,GrinHitsCharDB.critScale)
    H.SetCritSize(GrinHitsCharDB.largeHealCrits,GrinHitsCharDB.healCritScale,'healing')
end

function H.ReplaceSettings(settings)
    H.StopQuickPreview()
    lock(false)
    clearAll()
    settings.blizzardTextBackup=GrinHitsCharDB.blizzardTextBackup
    settings.nativeDamageBackup=GrinHitsCharDB.nativeDamageBackup
    GrinHitsCharDB=settings
    initializeSettings()
    local sample=lanes.panelSample
    if sample then
        sample:ClearAllPoints()
        sample:SetPoint('CENTER',sample.fixedAnchor,'CENTER',0,clusterDrop)
    end
    updateContext()
end

function H.ResetSettings()
    H.ReplaceSettings({})
end

events:RegisterEvent('ADDON_LOADED')
events:SetScript('OnEvent',function(self,event,...)
    if event=='ADDON_LOADED' then
        if ...~='GrinHits' then H.HookPortraitText(); return end
        H.InitializeProfiles(initializeSettings)
        H.groupKey=H.GroupKey()
        H.dungeonRaidID=H.groupKey=='useRaid' and H.DungeonID(H.groupKey) or nil
        createLane('player',-130,-90,'Preview · incoming')
        createLane('target',130,60,'Preview · target, all sources')
        self:RegisterUnitEvent('UNIT_COMBAT','player','target')
        self:RegisterUnitEvent('UNIT_AURA','target')
        self:RegisterEvent('PLAYER_SWING')
        if UnitGUID and (not C_EventUtils or not C_EventUtils.IsEventValid
            or H.Plain(C_EventUtils.IsEventValid('PARTY_KILL'))==true) then
            kills.enabled=pcall(self.RegisterEvent,self,'PARTY_KILL')
        end
        self:RegisterUnitEvent('UNIT_SPELLCAST_SENT','player')
        self:RegisterUnitEvent('UNIT_SPELLCAST_SUCCEEDED','player','pet')
        self:RegisterUnitEvent('UNIT_PET','player')
        self:RegisterUnitEvent('UNIT_TARGET','pet')
        for _,name in ipairs({'PET_ATTACK_START','PET_ATTACK_STOP'}) do
            if C_EventUtils and C_EventUtils.IsEventValid and H.Plain(C_EventUtils.IsEventValid(name))==true then
                pcall(self.RegisterEvent,self,name)
            end
        end
        self:RegisterUnitEvent('UNIT_SPELLCAST_CHANNEL_START','player')
        self:RegisterUnitEvent('UNIT_SPELLCAST_CHANNEL_UPDATE','player')
        self:RegisterUnitEvent('UNIT_SPELLCAST_CHANNEL_STOP','player')
        self:RegisterEvent('PLAYER_TARGET_CHANGED'); self:RegisterEvent('GROUP_ROSTER_UPDATE')
        self:RegisterEvent('PLAYER_ENTERING_WORLD')
        self:RegisterEvent('NAME_PLATE_UNIT_REMOVED')
        self:RegisterEvent('NAME_PLATE_UNIT_ADDED')
        self:RegisterEvent('PLAYER_LOGOUT')
        self:RegisterEvent('PLAYER_REGEN_ENABLED')
        self:RegisterEvent('PLAYER_EQUIPMENT_CHANGED')
        self:RegisterEvent('PLAYER_LEAVING_WORLD')
        self:RegisterEvent('ZONE_CHANGED_NEW_AREA')
        H.HookPortraitText()
        if H.CreateSettings then H.CreateSettings() end
    elseif event=='PARTY_KILL' then
        kills.notify(...)
    elseif event=='UNIT_PET' or event=='UNIT_TARGET' or event=='PET_ATTACK_START' or event=='PET_ATTACK_STOP' then
        kills.petAction,kills.petBlockedAt=nil,GetTime()
    elseif event=='UNIT_AURA' then
        recoverPeriodicTarget()
    elseif event=='UNIT_COMBAT' then
        combatEvent(self,event,...)
    elseif event=='PLAYER_SWING' or event=='UNIT_SPELLCAST_SENT' or event=='UNIT_SPELLCAST_SUCCEEDED' then
        if event=='UNIT_SPELLCAST_SUCCEEDED' then
            local unit,_,spell=...
            unit,spell=H.Plain(unit),H.Plain(spell)
            if unit=='pet' then
                kills.petCast(spell)
                return
            elseif unit~='player' then return end
        end
        if H.SupportEvent and event=='PLAYER_SWING' then H.SupportEvent('swing') end -- beta-only
        if H.SupportEvent and event=='UNIT_SPELLCAST_SUCCEEDED' and H.Plain((...))=='player' then H.SupportEvent('cast',H.Plain(select(3,...))) end -- beta-only
        if event=='PLAYER_SWING' and not GrinHitsCharDB.personalOnly then
            local duration,hand=...
            rememberOpener(H.Plain(duration),H.Plain(hand))
        end
        personalAction(event,...)
    elseif event=='UNIT_SPELLCAST_CHANNEL_START' or event=='UNIT_SPELLCAST_CHANNEL_UPDATE' or event=='UNIT_SPELLCAST_CHANNEL_STOP' then
        local unit,id,spell,fourth,fifth=...
        if event=='UNIT_SPELLCAST_CHANNEL_START' then shots.clear() end
        local barID
        if event=='UNIT_SPELLCAST_CHANNEL_STOP' then barID=H.Plain(fifth) else barID=H.Plain(fourth) end
        id,spell=H.Plain(id),H.Plain(spell)
        if H.SupportEvent and H.Plain(unit)=='player' then H.SupportEvent(event=='UNIT_SPELLCAST_CHANNEL_UPDATE' and 'channelUpdate' or event=='UNIT_SPELLCAST_CHANNEL_START' and 'channelStart' or 'channelStop',spell) end -- beta-only
        if H.Plain(unit)=='player' then
            if groundField then groundField.failedAt=nil end
        end
        if H.Plain(unit)=='player' and GrinHitsCharDB.personalOnly and visibleType('enemy','hit') and H.IsActive()
            and GrinHitsCharDB.target~='off' then
            local sent=findSentCast(id,spell)
            local selected=getPlate('target')
            local estimated=event=='UNIT_SPELLCAST_CHANNEL_START' and selectedCandidate(sent,selected)
            local recipient=estimated and selected or (sent and sent.plate)
            if not spell and groundField and groundField.channel and event=='UNIT_SPELLCAST_CHANNEL_STOP' then
                groundChannel(event,id,groundField.spell,barID)
            end
            if H.usingNativeOutgoing then
                if event=='UNIT_SPELLCAST_CHANNEL_STOP' then periodic:Channel(event,id,spell,nil,nil,barID)
                elseif event=='UNIT_SPELLCAST_CHANNEL_START' and (estimated or stillBound(sent,selected))
                    and not isAreaSpell(spell) and periodic:Channel(event,id,spell,recipient,estimated,barID) then
                    recoverOutgoing()
                end
            elseif groundRule(spell) then groundChannel(event,id,spell,barID)
            else periodic:Channel(event,id,spell,recipient,estimated,barID) end
        end
    elseif event=='PLAYER_EQUIPMENT_CHANGED' then
        local slot=H.Plain((...))
        if not slot or slot==INVSLOT_RANGED then
            if pending and pending.soloItem then pending.weaponChanged=true end
            if departing and departing.soloItem then departing.weaponChanged=true end
        end
        if departing and departing.keepShot then departing=nil end
        shots.clear()
    elseif event=='PLAYER_LOGOUT' then
        periodic:Clear()
        clearMatches(); H.StopQuickPreview(); H.RestoreBlizzardText()
    elseif event=='PLAYER_LEAVING_WORLD' then
        kills.lastLeech,kills.opener=nil,nil
        kills.petAction=nil
        groundField=nil
    elseif event=='ZONE_CHANGED_NEW_AREA' then
        kills.lastLeech,kills.opener=nil,nil
    elseif event=='PLAYER_REGEN_ENABLED' then
        shots.clear()
        periodic:CancelSpread()
        unknownSchools=0
        if groundField and groundField.window then finishArea(groundField.window) end
        groundField=nil
        if H.usingNativeOutgoing then H.SetNativeOutgoing(false); clearMatches() end
    elseif event=='GROUP_ROSTER_UPDATE' then
        kills.lastLeech,kills.opener=nil,nil
        local group=H.GroupKey()
        local dungeon=group=='useRaid' and H.DungeonID(group) or nil
        if group~=H.groupKey or dungeon~=H.dungeonRaidID then
            updateContext()
            if H.RefreshGroupSettings then H.RefreshGroupSettings() end
        end
    elseif event=='PLAYER_ENTERING_WORLD' then
        H.LoadPixelText()
        updateContext(); H.HookPortraitText()
        if H.RefreshGroupSettings then H.RefreshGroupSettings() end
        for _,frame in ipairs(visiblePlates() or {}) do
            local plate=H.Plain(frame)
            if plate and H.Plain(plate:IsForbidden())==false then watchPlate(plateUnit(plate)) end
        end
    elseif event=='NAME_PLATE_UNIT_REMOVED' then
        local removed=H.Plain(...)
        if removed then
            if kills.opener and kills.opener.token==removed then kills.opener=nil end
            areaPlateChanged(areaCast,removed,true)
            areaPlateChanged(groundField and groundField.window,removed,true)
            recentEnemies[removed]=nil
            forgetSentPlate(removed)
            if settledStrike and settledStrike.token==removed then settledStrike=nil end
            periodic:Remove(removed,nil,true)
            if departing and (departing.token==removed or (departing.hit and departing.hit.token==removed)) then
                confirmCandidate(departing,true); departing=nil
            end
            if pending and (pending.token==removed or (pending.hit and pending.hit.token==removed)) then
                confirmCandidate(pending,true); clearMatches(true)
            elseif latestHit and latestHit.token==removed then
                clearMatches(true)
            end
            kills.release(removed,true)
        end
        if removed and listeners[removed] then
            listeners[removed]:UnregisterEvent('UNIT_COMBAT')
            listeners[removed]:UnregisterEvent('UNIT_AURA')
        end
        for _,lane in pairs(lanes) do
            if lane.plate and removed and lane.plateToken==removed then
                finishLane(lane)
            end
        end
    elseif event=='NAME_PLATE_UNIT_ADDED' then
        local unit=H.Plain(...)
        if unit then kills.release(unit,false) end
        areaPlateChanged(areaCast,unit,false)
        areaPlateChanged(groundField and groundField.window,unit,false)
        watchPlate(unit)
        if unit then recentEnemies[unit]=nil end
        local plate=unit and C_NamePlate.GetNamePlateForUnit(unit)
        if kills.opener and (kills.opener.token==unit or kills.opener.plate==H.Plain(plate)) then kills.opener=nil end
        forgetSentPlate(unit,plate)
        if settledStrike and (settledStrike.token==unit or settledStrike.plate==plate) then settledStrike=nil end
        periodic:Remove(unit,plate,false)
        if departing and (plate==departing.plate or unit==departing.token
            or (departing.hit and unit==departing.hit.token)) then departing=nil end
        for _,activeLane in pairs(lanes) do
            if activeLane.plate and (activeLane.plate==plate or activeLane.plateToken==unit) then clear(activeLane) end
        end
        if plate and ((pending and (pending.plate==plate or pending.token==unit))
            or (latestHit and (latestHit.plate==plate or latestHit.token==unit))) then clearMatches(true) end
    elseif event=='PLAYER_TARGET_CHANGED' then
        if areaCast then areaCast.proc,areaCast.procLost=nil,true end
        targetChangedAt=GetTime()
        if pending and pending.hand and targetChangedAt>=pending.expires then settleMelee(pending) end
        for _,cast in ipairs(sentCasts) do cast.observed,cast.observedToken=nil,nil end
        if pending and ((pending.count>0 and pending.count<=(pending.limit or 1)) or (pending.count==0 and pending.token and (pending.estimated or not getPlate('target'))
            and GetTime()<=pending.expires)) then
            departing=pending
            local lifetime=positionLifetime
            if departing.longMelee then lifetime=math.max(lifetime,departing.expires-GetTime()+.01) end
            if departing.shot and departing.expires>targetChangedAt+lifetime and shots.canKeep(departing) then
                lifetime=departing.expires-targetChangedAt+.05
                departing.keepShot=targetChangedAt+positionLifetime
                -- clearMatches resets the launch cache. The retained hit
                -- still belongs to the previous plate until the timer fires.
                pending=nil
            end
            departing.departureDeadline=GetTime()+lifetime
            local original=departing
            C_Timer.After(lifetime,function() if departing==original then departing=nil end end)
        end
        clearMatches(true)
        if lanes.target.plate then lanes.target.lingering=true end
    else clearAll() end
end)
SLASH_GRINHITS1='/grinhitsplats'
SLASH_GRINHITS2='/grinhits'
SLASH_GRINHITS3='/grinsplats'
SlashCmdList.GRINHITS=function(input)
    local cmd,arg=input:lower():match('^%s*(%S*)%s*(.-)%s*$')
    if cmd=='' or cmd=='settings' then H.OpenSettings()
    elseif cmd=='debug' and H.SupportCommand then say(H.SupportCommand(arg)) -- beta-only
    elseif cmd=='test' and (arg=='on' or arg=='off') then H.SetTestMode(arg=='on')
    elseif cmd=='test' then preview()
    elseif cmd=='unlock' then say('Live hits follow nameplates now. Use /grinhitsplats offset -32 to adjust height.')
    elseif cmd=='lock' then lock(false)
    elseif cmd=='on' or cmd=='off' then H.SetDisplayOption('enabled',cmd=='on'); if H.RefreshGroupSettings then H.RefreshGroupSettings() end; say(cmd)
    elseif cmd=='scale' and tonumber(arg) then
        H.SetScale(arg)
        preview()
    elseif cmd=='offset' and tonumber(arg) then
        GrinHitsCharDB.plateOffset=math.max(-150,math.min(150,tonumber(arg))); clearAll()
        say('Nameplate vertical offset: '..GrinHitsCharDB.plateOffset)
    elseif cmd=='target' and (arg=='on' or arg=='all' or arg=='off' or arg=='solo') then
        H.SetDisplayOption('enemy',arg~='off')
        say(arg=='off' and 'Enemy hitsplats off.' or 'Enemy hitsplats on in every enabled mode.')
    elseif (cmd=='player' or cmd=='damage' or cmd=='healing') and (arg=='on' or arg=='off') then
        H.SetDisplayOption(cmd,arg=='on')
        if H.RefreshGroupSettings then H.RefreshGroupSettings() end
        say(cmd..': '..arg)
    else
        say('test | scale 0.6–2 | offset -32 | on | off')
        say('target on/off | player on/off | damage on/off | healing on/off')
        if H.SupportCommand then say('/grinsplats debug on | off | status | export | clear') end -- beta-only
        say('Visibility controls damage in other players\' fights. Shared enemies can show hits from any attacker.')
        say('Enable enemy nameplates and Personal Resource Display. No visible plate means no live splat.')
    end
end
