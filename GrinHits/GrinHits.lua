local _, H = ...
local lanes,unlocked={},false
local defaults={enabled=true,player=true,target='all',friendly=true,selfAnchor='portrait',healing=true,scale=1,largeCrits=false,critScale=1.3,plateOffset=-32,style='Splat',schoolColors=false,otherFights=false,
    useSolo=true,useParty=false,useRaid=false,personalOnly=false,zeroAvoids=false,keepScrollingText=false,damage=true,nativeFallback=true,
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
    s:SetSize(diameter,diameter)
    s:SetScale(s.isCrit and db[options.enlarge] and db[options.scale] or 1)
    local color=colors[s.kind]
    if healing then color=db.useHealColor and palette.heal or neutralHeal
    elseif db.schoolColors and s.damageSchool then color=damageColor(s.damageSchool) end
    local border=trim and palette[options.color] or normalBorder
    s.border[1]:SetVertexColor(border[1],border[2],border[3],1)
    s.fill[1]:SetVertexColor(color[1],color[2],color[3],1)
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
    for _,s in ipairs(lane.slots) do s:Hide(); s.active=false end
    lane:SetScript('OnUpdate',nil)
    lane.preview=false; lane.plate=nil; lane.plateToken=nil; lane.lingering=false
    lane.position=nil; lane.finishing=false; lane.lastSlot=false
    lane.anchorGroup=nil; lane.portraitAnchor=false
    lane.next=1
    if not unlocked then lane.label:Hide() end
end
local function clearAll() for _,lane in pairs(lanes) do clear(lane) end end
local function getPlate(unit)
    if not (C_NamePlate and C_NamePlate.GetNamePlateForUnit) then return end
    local plate=C_NamePlate.GetNamePlateForUnit(unit)
    if plate and H.Plain(plate:IsForbidden())==false and H.Plain(plate:IsShown())==true then return plate end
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
local function anchor(lane,preview,group)
    if lane.fixedAnchor then
        lane.preview=preview or false
        return true
    end
    local plate,isPortrait=liveAnchor(lane.unit)
    if not plate then return false end
    if lane.lingering or (lane.plate and lane.plate~=plate) then clear(lane) end
    lane.preview=preview or false
    lane.anchorGroup=group
    lane.portraitAnchor=isPortrait
    lane.plate=plate
    lane.plateToken=not isPortrait and plateUnit(plate) or nil
    positionOnUnit(lane)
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
        lane.position=samplePosition(lane.plate,lane.position)
    end
    for _,s in ipairs(lane.slots) do
        if s.active then
            local age=now-s.started
            if s.fadeAt and now<s.fadeAt+.4 then
                s:SetAlpha(math.min(1,(s.fadeAt+.4-now)/.4)); active=true
            elseif age>=1.25 then s.active=false; s:Hide()
            else s:SetAlpha(H.Alpha(age,s.instant)); active=true end
        end
    end
    if not active then clear(lane) end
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
    s.number=text(s); s.number:SetFont(numberFont,14,'MONOCHROME')
    s.number:SetPoint('CENTER'); s.number:SetTextColor(1,1,1)
    s.number:SetShadowColor(0,0,0,1); s.number:SetShadowOffset(1,-1)
    s.active=false; s:Hide(); return s
end
local function createLane(unit,x,y,title,fixedAnchor)
    local lane=CreateFrame('Frame',nil,fixedAnchor or UIParent,'BackdropTemplate')
    lane.fixedAnchor=fixedAnchor or false
    lane.unit=unit; lane.preview=false; lane.lingering=false; lane.finishing=false; lane.lastSlot=false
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
local function show(unit,kind,amount,crit,preview,schoolMask,personalHit,alreadyPlaced,group)
    group=personalHit and 'enemy' or group
    if not visibleType(group,kind) then return 'hidden type' end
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
    if not alreadyPlaced and not anchor(lane,preview,group) then return 'no visible anchor' end
    local index=H.ChooseSlot(lane.slots,amount,GetTime(),lane.next)
    if not index then return 'four larger hits visible' end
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
    s:SetFrameLevel(crit and 30 or 20)
    local font=GrinHitsCharDB.damageFont
    if kind=='heal' and GrinHitsCharDB.healFont~='damage' then font=GrinHitsCharDB.healFont end
    if kind=='avoid' and not numericAvoid then
        if font=='pixel' and H.pixelTextFont and type(readable)=='string' then
            -- Longer labels such as Reflect need the narrower 10-unit grid.
            s.number:SetFont(H.pixelTextFont,#readable>=6 and 10 or 11,'OUTLINE')
        else
            s.number:SetFont(font=='pixel' and fontFiles.wow or fontFiles[font],11,'OUTLINE, MONOCHROME')
        end
    else
        s.number:SetFont(H.NumberFontSpec(font))
    end
    -- SetText is the sole sink for potentially secret combat amounts.
    s.number:SetText(numericAvoid and '0' or amount)
    if not preview and lane.plateToken and unit~='player' then
        lane.position=samplePosition(lane.plate,lane.position) or (personalHit and personalHit.position)
    end
    lane.lastSlot=s; s.fadeAt=false
    s.instant=personalHit~=nil
    s.started=personalHit and personalHit.at or GetTime()
    s.active=true; s:SetAlpha(H.Alpha(GetTime()-s.started,s.instant)); s:Show()
    lane.label:Hide(); lane:SetScript('OnUpdate',tick)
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
local function eligible(unit)
    if not H.IsActive() then return false end
    if unit=='player' then return GrinHitsCharDB.player and 'self' end
    if H.Plain(UnitCanAttack('player',unit)) then
        return GrinHitsCharDB.target~='off' and 'enemy'
    end
    return GrinHitsCharDB.friendly and H.Plain(UnitCanAssist('player',unit))==true
        and H.Plain(UnitIsUnit(unit,'player'))==false and 'friendly'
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
    for _,plate in ipairs(C_NamePlate.GetNamePlates() or {}) do
        if plate~=playerPlate and H.Plain(plate:IsForbidden())==false and H.Plain(plate:IsShown())==true then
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
                s:SetScale(enabled and scale or 1)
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
local estimatedWindow=.08
local estimatedLead=.055
local partySpellWindow=.65
-- Recorded ranged ability impacts arrived up to 900 ms after cast success.
-- Keep their wider deadline separate from melee, instant spells and autos.
local partyShotWindow=.95
local soloProjectileWindow=2.25
local maxSoloRangedWindow=3
local latestHit,previousHitAt,previousSchool,lastActionAt,pending,departing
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
local function clearMatches(keepDeparting,keepSentCasts)
    if not keepDeparting then
        departing=nil; aliasTime=nil; aliasPlate=nil
        if not keepSentCasts then sentCasts={} end
        areaCast,lastAreaAction,groundField=nil,nil,nil
    end
    latestHit,previousHitAt,previousSchool,lastActionAt,pending=nil,nil,nil,nil,nil
end
local function showFinalAtPosition(hit,lane)
    if not lane then
        lane=lanes.target
        local position=hit.position
        if lane.plate==hit.plate and lane.position and (not position or lane.position.at>position.at) then
            position=lane.position
        end
        if not position then return end
        if lane.plate~=hit.plate then
            if not lanes.lastTargetHit then createLane('lastTargetHit',0,0,'',UIParent) end
            lane=lanes.lastTargetHit
        end
        if not placeAtPosition(lane,position,'enemy') then return end
        if lane==lanes.lastTargetHit then clear(lane) end
    end
    local result=show(lane.unit,hit.kind,hit.amount,hit.crit,false,hit.school,hit,true)
    if result=='shown' then
        lane.finishing=true
        lane.lastSlot.fadeAt=math.max(lane.lastSlot.started+1,GetTime()+.9)
    end
    return lane
end
local function renderPersonalHit(hit,removed,finalLane)
    local selected=getPlate('target')
    if H.usingNativeOutgoing or not GrinHitsCharDB.personalOnly or not H.IsActive()
        or GrinHitsCharDB.target=='off' then return end
    if removed then
        return showFinalAtPosition(hit,finalLane)
    elseif selected==hit.plate then
        show('target',hit.kind,hit.amount,hit.crit,false,hit.school,hit)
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
        show(key,hit.kind,hit.amount,hit.crit,false,hit.school,hit,attached)
    else
        return showFinalAtPosition(hit,finalLane)
    end
end
local periodic=H.NewPeriodicTracker(plateUnit,samplePosition,renderPersonalHit)
local function confirmCandidate(match,removed,finish)
    if pending~=match and departing~=match then return end
    if match.ambiguous or match.count==0 or match.count>(match.limit or 1) then return end
    -- Solo casts can finish together while their projectiles land apart. Flush
    -- observed hits promptly, retaining only the unused confirmed cast slots.
    local waiting=match.combo and (match.limit or 1)>match.count
        and not removed and not finish and GetTime()<match.expires
    if not waiting then
        if pending==match then pending=nil end
        if departing==match then departing=nil end
    end
    local rendered=match.rendered or 0
    if rendered==0 and not removed and not match.combo and H.projectileSpells[match.spell] then
        periodic:Land(match.plate,match.spell,match.castID,match.hit)
    end
    local finalLane
    if rendered<1 then finalLane=renderPersonalHit(match.hit,removed) end
    if match.extraHits then
        for i=math.max(1,rendered),#match.extraHits do
            finalLane=renderPersonalHit(match.extraHits[i],removed,finalLane)
        end
    end
    match.rendered=match.count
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
    local contested={}
    local plates=C_NamePlate.GetNamePlates and H.Plain(C_NamePlate.GetNamePlates())
    if type(plates)~='table' or (canaccesstable and not canaccesstable(plates)) then return false end
    for _,frame in ipairs(plates) do
        local other=H.Plain(frame)
        local unit=other and H.Plain(other:IsForbidden())==false and plateUnit(other)
        if type(unit)=='string' and H.Plain(UnitPlayerControlled(unit))~=false
            and H.Plain(UnitIsUnit(unit,'player'))~=true and H.Plain(UnitIsUnit(unit,'pet'))~=true
            and H.Plain(UnitAffectingCombat(unit))~=false then
            local target=getPlate(unit..'target')
            if target then contested[target]=true end
        end
    end
    return contested
end
local function areaImpact(area,plate,unit,kind,amount,crit,school)
    if not area or kind~='hit' or not H.SchoolMatches(area.school,school) or plate==area.primary or GetTime()>area.expires then return end
    -- A compatible impact inside this window must not also seed the reverse
    -- direct-cast matcher, even when its ownership is too uncertain to draw.
    local token=plateUnit(plate)
    if type(token)~='string' or not token:match('^nameplate%d+$') or area.invalid[token] or getPlate(token)~=plate then return true end
    local hit=area.recipients[token]
    if hit==false then return true end
    local alias=unit=='target' and 'target' or 'nameplate'
    if hit then
        -- target/nameplate describe the same hit only when delivered in one frame.
        if hit.report~=alias and hit.at==GetTime() and not hit.paired then hit.paired=true
        else area.recipients[token]=false end
        return true
    end
    if not UnitIsTapDenied or H.Plain(UnitIsTapDenied(token))~=false
        or not UnitPlayerControlled or H.Plain(UnitPlayerControlled(token))~=false then return true end
    local threat=UnitThreatSituation('player',token)
    if issecretvalue and issecretvalue(threat) then return true end
    if type(threat)=='number' then
        if threat~=3 then return true end -- insecure tanking also indicates a contest
    elseif H.Plain(UnitIsUnit(token..'target','player'))~=true then return true end
    if area.contested==nil then area.contested=otherPlayersTargets() end
    if not area.contested or area.contested[plate] then return true end
    area.recipients[token]={plate=plate,token=token,at=GetTime(),kind=kind,amount=amount,crit=crit,
        school=school,position=samplePosition(plate),report=alias}
    return true
end

-- Ground fields have no recipient aura. Narrow the solo heuristic to the actual
-- cast lifetime and tick cadence. Create a batch only after seeing an impact.
local function startGround(rule,id,spell,start,stop,period)
    if H.groupKey~='useSolo' or type(id)~='string' or period<.2 or stop<=start then return end
    if groundField and groundField.id==id then return end
    local blocked=groundField and math.max(groundField.stop,groundField.blockedUntil or 0)
    groundField={id=id,spell=spell,start=start,stop=stop,period=period,school=rule.school,
        ticks=math.floor(rule.duration/rule.period+.5),blockedUntil=blocked,channel=rule.channel}
end
local function groundChannel(event,id,spell)
    if H.groupKey~='useSolo' or type(id)~='string' then return end
    local rule=groundRule(spell)
    if not rule or not rule.channel then return end
    local previous=groundField and groundField.id==id and groundField
    if event=='UNIT_SPELLCAST_CHANNEL_STOP' then
        if previous and GetTime()<previous.stop-matchWindow then
            previous.stop=GetTime(); previous.stopped=true
        end
        return
    end
    if not UnitChannelInfo then return end
    local _,_,_,startMS,endMS,_,_,current=UnitChannelInfo('player')
    startMS,endMS=H.Plain(startMS),H.Plain(endMS)
    if H.Plain(current)~=spell or type(startMS)~='number' or type(endMS)~='number' or endMS<=startMS then
        if previous then previous.stopped=true; previous.stop=GetTime() end
        return
    end
    local start,stop=startMS/1000,endMS/1000
    if previous then
        previous.stop=stop
    elseif event=='UNIT_SPELLCAST_CHANNEL_START' and start<=GetTime()+matchWindow and stop>GetTime() then
        local ticks=math.floor(rule.duration/rule.period+.5)
        if ticks>0 then startGround(rule,id,spell,start,stop,(stop-start)/ticks) end
    end
end
local function groundPulse(school)
    local field=groundField
    local now=GetTime()
    if field and now>math.max(field.stop,field.blockedUntil or 0)+matchWindow then groundField=nil; return end
    if not field or field.stopped or not H.SchoolMatches(field.school,school) then return end
    local tolerance=math.min(matchWindow,field.period*.2)
    local index=math.floor((now-field.start)/field.period+.5)
    local center=field.start+index*field.period
    if index<1 or index>field.ticks or center>field.stop+.01 or now>field.stop+tolerance
        or math.abs(now-center)>tolerance then return end
    if field.blockedUntil and now<=field.blockedUntil+tolerance then return false end
    if field.index~=index then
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
local function addCandidate(match,hit)
    -- A readable hit of a different school cannot explain this direct spell.
    -- Keep unknown schools ambiguous and keep weapon swings school-agnostic.
    local school=hit.school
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
    -- Both successes must precede both matching reports in a single
    -- frame. A third hit in that frame still invalidates the whole pair.
    if match.sameFrameCasts and match.count==2 and hit.at>match.at
        and match.hit and match.hit.at==match.at and match.hit.kind=='hit'
        and match.extraHits and match.extraHits[1].at==match.at and match.extraHits[1].kind=='hit'
        and hit.kind=='hit' then
        return
    end
    match.count=match.count+1
    if match.count>(match.limit or 1) then return end
    if match.count>1 then
        if not match.extraHits then match.extraHits={} end
        table.insert(match.extraHits,hit)
    else
        match.hit=hit
    end
    -- A short settle catches ambiguous same-batch impacts. Confirmed solo
    -- casts keep their original projectile deadline for later observed hits.
    local settle=match.combo and matchWindow or 0
    if match.combo and (match.limit or 1)==1 then match.expires=math.min(match.expires,hit.at+settle) end
    if late or match.estimated or match.weaponProjectile or (match.rangedAuto and match.partySpell) then
        settle=math.max(0,match.expires-GetTime())
    end
    local deadline=match.expires
    C_Timer.After(settle,function()
        if match.estimated and deadline~=match.expires then return end
        confirmCandidate(match)
    end)
end
local function recordImpact(unit,kind,amount,crit,school,plate,match)
    if not plate then return end
    local now=GetTime()
    -- Pair same-frame notifications from the target and its nameplate by
    -- occurrence. Either unit can be the only reporter; amounts stay opaque.
    if aliasTime~=now or aliasPlate~=plate then aliasTime,aliasPlate,targetReports,plateReports=now,plate,0,0 end
    if unit=='target' then
        targetReports=targetReports+1
        if targetReports<=plateReports then return end
    else
        plateReports=plateReports+1
        if plateReports<=targetReports then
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
    if match and now<=match.expires and match.plate==plate then
        if match.blockedUntil and now<=match.blockedUntil then
            latestHit.used=true
            return
        end
        latestHit.used=true
        addCandidate(match,latestHit)
    end
end
local function recordAction(plate,source,projectileWindow,rangedAuto,castID,expectedSchool,estimated,spell)
    local now=GetTime()
    local pulse=groundField and groundField.window
    local token=pulse and plateUnit(plate)
    if token and now<=pulse.expires then
        pulse.invalid[token]=true
        pulse.recipients[token]=nil
    end
    local previous=pending
    local solo=H.groupKey=='useSolo'
    local partySpell=H.UsePartyMatching() and (rangedAuto or (source=='cast' and expectedSchool))
    local weaponProjectile=(partySpell or estimated) and H.weaponSpellSchools[spell] and H.projectileSpells[spell] and not rangedAuto
    local window=solo and projectileWindow or (partySpell and partySpellWindow or matchWindow)
    local lead=estimatedLead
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
        previous.expectedSchool=nil
        previous.source='paired'
        previous.expires=math.max(previous.expires,now+window)
        return
    end
    -- Two verified harmful casts on the same target can finish in one frame.
    -- Preserve the first match even if only one spell hits (e.g. a killing blow).
    if castID and previous and previous.castID and previous.source=='cast' and previous.plate==plate
        and (not previous.blockedUntil or now>previous.blockedUntil) and now-previous.at<=matchWindow
        and previous.count<=(previous.limit or 1) then
        local ids=previous.castIDs or {[previous.castID]=true}
        if ids[castID] then return end
        if previous.estimated or estimated then
            -- Mind Blast followed immediately by Death can land in one batch.
            -- Never loosen the school check to merge a speculative pair.
            if not (previous.estimated and estimated and previous.expectedSchool==expectedSchool
                and previous.spell~=spell and not previous.combo and now<=previous.expires) then
                previous.ambiguous=true
                return
            end
            previous.sameFrameCasts=previous.partySpell and partySpell and previous.at==now
                and previous.count==0 and not previous.ambiguous
                and previous.token and previous.token==plateUnit(plate)
                and directNonProjectile(previous.spell) and directNonProjectile(spell)
            previous.limit,previous.expires=2,math.max(previous.expires,now+window)
            -- A previous timer may have been scheduled before the second
            -- successful cast. Settle the pair even if only one impact arrives.
            C_Timer.After(previous.expires-now,function() confirmCandidate(previous) end)
        end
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
    lastActionAt=now
    if overlaps then pending=nil; return end
    -- The new action is too late to explain the prior impact. Finish that
    -- hit before replacing its pending record, even if its timer has not run.
    if solo and previous and previous.count>0 then confirmCandidate(previous,nil,true) end
    local match={count=0,plate=plate,token=plateUnit(plate),position=samplePosition(plate),estimated=estimated,spell=spell,
        partySpell=partySpell,weaponProjectile=weaponProjectile,expires=now+window,at=now,source=source,
        rangedAuto=rangedAuto,castID=castID,expectedSchool=expectedSchool,lead=lead}
    if previous and previous.count==0 then match.blockedUntil=previous.expires end
    pending=match
    if not weaponProjectile and latestHit and not latestHit.used and latestHit.plate==plate and now-latestHit.at<=matchWindow then
        latestHit.used=true
        local competing=previousHitAt and now-previousHitAt<=matchWindow
        if estimated then
            competing=competing and now-previousHitAt<=lead
                and H.SchoolMatches(expectedSchool,previousSchool) and H.SchoolMatches(expectedSchool,latestHit.school)
        end
        if competing then
            match.count=2
            match.ambiguous=true
        else
            addCandidate(match,latestHit)
        end
    end
    -- A same-frame cast can extend a solo swing's window after this timer is set.
    C_Timer.After((solo and maxSoloRangedWindow or (estimated and partyShotWindow or window))+2*matchWindow,function()
        if pending==match then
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
    if event~='PLAYER_SWING' then
        if H.Plain(unitOrDuration)~='player' then return end
        local spell
        if event=='UNIT_SPELLCAST_SENT' then spell=H.Plain(c) else spell=H.Plain(b) end
        if H.utilitySpells[spell] then
            return
        end
    end
    if event=='UNIT_SPELLCAST_SUCCEEDED' and type(H.Plain(b))=='number' then
        if not groundRule(H.Plain(b)) then periodic:Remember(H.Plain(b)) end
    end
    local plate=eligible('target')=='enemy' and getPlate('target') or nil
    if event=='PLAYER_SWING' then
        if not plate then return end
        local duration=H.Plain(unitOrDuration)
        if type(duration)=='number' and duration>0 then
            local window
            if H.Plain(a)==2 then -- PlayerSwingType.Ranged
                window=math.min(maxSoloRangedWindow,math.max(soloProjectileWindow,duration+matchWindow))
            end
            if H.usingNativeOutgoing and not recoverOutgoing() then return end
            recordAction(plate,'swing',window,window~=nil)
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
    if H.usingNativeOutgoing and bound and not isAreaSpell(cast.spell) then
        if not recoverOutgoing() then return end
    end
    if not H.usingNativeOutgoing then beginAreaCast(H.Plain(b),H.Plain(a),cast and cast.plate) end
    local ground=groundRule(H.Plain(b))
    if not H.usingNativeOutgoing and ground and not ground.channel then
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
        if (ground or not periodic:Bind(plate,spell,id,cast.estimated,H.Plain(c))) and (not ground or directAreaSchool(spell)) then
            local rangedAuto=rangedSpell(spell)
            local rule=H.periodicSpells[spell]
            local school=H.directSpellSchools[spell] or (rule and rule.school)
                or ((cast.estimated or (H.UsePartyMatching() and H.projectileSpells[spell])) and H.weaponSpellSchools[spell])
            recordAction(plate,'cast',soloProjectileWindow,rangedAuto,id,not rangedAuto and school,cast.estimated and not rangedAuto,spell)
        end
    end
end
-- Corpse feedback may arrive after threat and hostility have already cleared.
local recentEnemies={}
local finalHitWindow=6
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
        if key=='enemy' or key=='enemyDamage' or key=='personalOnly' or key=='damage' then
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
        return H.Plain(UnitIsUnit(unit,'pet'))==true
            or H.Plain(UnitPlayerOrPetInParty(unit))==true
            or H.Plain(UnitPlayerOrPetInRaid(unit))==true
    end
    if type(H.Plain(UnitThreatSituation('player',unit)))=='number' then return true end
    local pet=H.Plain(UnitExists('pet'))==true
    if pet and type(H.Plain(UnitThreatSituation('pet',unit)))=='number' then return true end
    if H.Plain(UnitAffectingCombat(unit))~=true then return false end
    local victim=unit..'target'
    return H.Plain(UnitIsUnit(victim,'player'))==true
        or (pet and H.Plain(UnitIsUnit(victim,'pet'))==true)
end

local function combatEvent(_,_,unit,action,flags,amount,schoolMask)
    unit=H.Plain(unit)
    if not unit or (not GrinHitsCharDB.damage and H.Plain(action)~='HEAL') then return end
    local category=eligible(unit)
    local selected,plate,match,originalRecipient
    if unit~='player' and unit~='target' then
        plate=getPlate(unit)
        selected=getPlate('target')
    elseif unit=='target' then
        plate=getPlate(unit)
        selected=plate
    end
    local alias=unit~='target' and plate and plate==selected
    -- An estimate needs a readable school. If the client consistently omits
    -- it, defer subsequent unknown casts to the user's configured fallback.
    -- Keep observing availability while Blizzard numbers are active.
    if H.UsePartyMatching() and GrinHitsCharDB.personalOnly and unit=='target'
        and category=='enemy' and H.Plain(action)=='WOUND' then
        local mask=H.Plain(schoolMask)
        if type(mask)=='number' and mask>=1 and mask<=127 and mask%1==0 then unknownSchools=0
        else
            unknownSchools=math.min(2,unknownSchools+1)
        end
    end
    if H.usingNativeOutgoing and category=='enemy' and H.Plain(action)~='HEAL' then return end
    if GrinHitsCharDB.personalOnly and GrinHitsCharDB.enemyDamage and plate then
        if pending and plate==pending.plate then match=pending
        elseif departing and plate==departing.plate and GetTime()<=departing.departureDeadline then match=departing end
        -- A killing blow can be delivered on the original token after the target
        -- alias or hostility flag clears. Only a still-identifiable player action qualifies.
        originalRecipient=match and GetTime()<=match.expires
            and (unit=='target' or alias or unit==match.token)
        if originalRecipient then category='enemy' end
    end
    if plate and GrinHitsCharDB.enemyDamage and GrinHitsCharDB.personalOnly and not H.usingNativeOutgoing and H.IsActive()
        and GrinHitsCharDB.target~='off' and (groundField or periodic:HasCandidates(plate)) then
        local kind,display,crit=H.Feedback(action,flags,amount,GrinHitsCharDB.healing)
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
        if periodic:HasCandidates(plate) and periodic:Impact(plate,unit,category=='enemy',kind,display,crit,school) then return end
        if pulse and areaImpact(pulse,plate,unit,kind,display,crit,school) then return end
    end
    local token,finalFight
    if plate and not GrinHitsCharDB.personalOnly and H.IsActive() and GrinHitsCharDB.target~='off'
        and H.Plain(action)=='WOUND' then
        token=plateUnit(plate)
        local fight=recentEnemies[token]
        if fight and fight.plate==plate and GetTime()-fight.at<=finalHitWindow
            and UnitIsDead and H.Plain(UnitIsDead(unit))==true then
            category,finalFight='enemy',fight
        end
    end
    if not category then return end
    if alias and not finalFight and not (category=='enemy' and GrinHitsCharDB.personalOnly) then return end
    local kind,display,crit=H.Feedback(action,flags,amount,GrinHitsCharDB.healing)
    if not kind then return end
    if not visibleType(category,kind) then return end
    if category=='enemy' and kind~='heal' and GrinHitsCharDB.personalOnly then
        if plate and H.IsActive() and GrinHitsCharDB.target~='off' and not originalRecipient
            and areaImpact(areaCast,plate,unit,kind,display,crit,H.Plain(schoolMask)) then return end
        if unit=='target' or alias or originalRecipient then
            local mask=H.Plain(schoolMask)
            recordImpact(unit,kind,display,crit,mask,plate,match)
        end
        return
    end
    if finalFight then
        -- Either the target or its plate may report the killing hit first.
        local now=GetTime()
        if finalFight.batch==now and finalFight.source~=unit then return end
        finalFight.batch,finalFight.source=now,unit
        if alias then unit='target' end
    elseif alias then return
    elseif unit~='player' and kind~='heal' and not GrinHitsCharDB.otherFights then
        if not isOurFight(unit,category) then
            return
        end
        if token and category=='enemy' then
            local fight=recentEnemies[token] or {}
            fight.plate,fight.at=plate,GetTime()
            recentEnemies[token]=fight
        end
    end
    if not lanes[unit] then createLane(unit,0,0,'') end
    show(unit,kind,display,crit,false,schoolMask,nil,nil,category)
end
local listeners={}
local function watchPlate(unit)
    if not unit or not unit:match('^nameplate%d+$') then return end
    if not listeners[unit] then
        listeners[unit]=CreateFrame('Frame')
        listeners[unit]:SetScript('OnEvent',combatEvent)
    end
    listeners[unit]:RegisterUnitEvent('UNIT_COMBAT',unit)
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
        self:RegisterUnitEvent('UNIT_SPELLCAST_SENT','player')
        self:RegisterUnitEvent('UNIT_SPELLCAST_SUCCEEDED','player')
        self:RegisterUnitEvent('UNIT_SPELLCAST_CHANNEL_START','player')
        self:RegisterUnitEvent('UNIT_SPELLCAST_CHANNEL_UPDATE','player')
        self:RegisterUnitEvent('UNIT_SPELLCAST_CHANNEL_STOP','player')
        self:RegisterEvent('PLAYER_TARGET_CHANGED'); self:RegisterEvent('GROUP_ROSTER_UPDATE')
        self:RegisterEvent('PLAYER_ENTERING_WORLD')
        self:RegisterEvent('NAME_PLATE_UNIT_REMOVED')
        self:RegisterEvent('NAME_PLATE_UNIT_ADDED')
        self:RegisterEvent('PLAYER_LOGOUT')
        self:RegisterEvent('PLAYER_REGEN_ENABLED')
        self:RegisterEvent('PLAYER_LEAVING_WORLD')
        H.HookPortraitText()
        if H.CreateSettings then H.CreateSettings() end
    elseif event=='UNIT_AURA' then
        recoverPeriodicTarget()
    elseif event=='UNIT_COMBAT' then
        combatEvent(self,event,...)
    elseif event=='PLAYER_SWING' or event=='UNIT_SPELLCAST_SENT' or event=='UNIT_SPELLCAST_SUCCEEDED' then
        personalAction(event,...)
    elseif event=='UNIT_SPELLCAST_CHANNEL_START' or event=='UNIT_SPELLCAST_CHANNEL_UPDATE' or event=='UNIT_SPELLCAST_CHANNEL_STOP' then
        local unit,id,spell,fourth,fifth=...
        local barID
        if event=='UNIT_SPELLCAST_CHANNEL_STOP' then barID=H.Plain(fifth) else barID=H.Plain(fourth) end
        id,spell=H.Plain(id),H.Plain(spell)
        if H.Plain(unit)=='player' and GrinHitsCharDB.personalOnly and visibleType('enemy','hit') and H.IsActive()
            and GrinHitsCharDB.target~='off' then
            local sent=findSentCast(id,spell)
            local selected=getPlate('target')
            local estimated=event=='UNIT_SPELLCAST_CHANNEL_START' and selectedCandidate(sent,selected)
            local recipient=estimated and selected or (sent and sent.plate)
            if H.usingNativeOutgoing then
                if event=='UNIT_SPELLCAST_CHANNEL_STOP' then periodic:Channel(event,id,spell,nil,nil,barID)
                elseif event=='UNIT_SPELLCAST_CHANNEL_START' and (estimated or stillBound(sent,selected))
                    and not isAreaSpell(spell) and periodic:Channel(event,id,spell,recipient,estimated,barID) then
                    recoverOutgoing()
                end
            elseif groundRule(spell) then groundChannel(event,id,spell)
            else periodic:Channel(event,id,spell,recipient,estimated,barID) end
        end
    elseif event=='PLAYER_LOGOUT' then
        periodic:Clear()
        clearMatches(); H.StopQuickPreview(); H.RestoreBlizzardText()
    elseif event=='PLAYER_LEAVING_WORLD' then
        groundField=nil
    elseif event=='PLAYER_REGEN_ENABLED' then
        unknownSchools=0
        if groundField and groundField.window then finishArea(groundField.window) end
        groundField=nil
        if H.usingNativeOutgoing then H.SetNativeOutgoing(false); clearMatches() end
    elseif event=='GROUP_ROSTER_UPDATE' then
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
        if C_NamePlate and C_NamePlate.GetNamePlates then
            for _,plate in ipairs(C_NamePlate.GetNamePlates()) do
                if not plate:IsForbidden() then watchPlate(plateUnit(plate)) end
            end
        end
    elseif event=='NAME_PLATE_UNIT_REMOVED' then
        local removed=H.Plain(...)
        if removed then
            areaPlateChanged(areaCast,removed,true)
            areaPlateChanged(groundField and groundField.window,removed,true)
            recentEnemies[removed]=nil
            forgetSentPlate(removed)
            periodic:Remove(removed,nil,true)
            if departing and (departing.token==removed or (departing.hit and departing.hit.token==removed)) then
                confirmCandidate(departing,true); departing=nil
            end
            if pending and (pending.token==removed or (pending.hit and pending.hit.token==removed)) then
                confirmCandidate(pending,true); clearMatches(true)
            elseif latestHit and latestHit.token==removed then
                clearMatches(true)
            end
        end
        if removed and listeners[removed] then listeners[removed]:UnregisterEvent('UNIT_COMBAT') end
        for _,lane in pairs(lanes) do
            if lane.plate and removed and lane.plateToken==removed then
                finishLane(lane)
            end
        end
    elseif event=='NAME_PLATE_UNIT_ADDED' then
        local unit=H.Plain(...)
        areaPlateChanged(areaCast,unit,false)
        areaPlateChanged(groundField and groundField.window,unit,false)
        watchPlate(unit)
        if unit then recentEnemies[unit]=nil end
        local plate=unit and C_NamePlate.GetNamePlateForUnit(unit)
        forgetSentPlate(unit,plate)
        periodic:Remove(unit,plate,false)
        if departing and (plate==departing.plate or unit==departing.token
            or (departing.hit and unit==departing.hit.token)) then departing=nil end
        for _,activeLane in pairs(lanes) do
            if activeLane.plate and (activeLane.plate==plate or (not plate and activeLane.plateToken==unit)) then clear(activeLane) end
        end
        if plate and ((pending and (pending.plate==plate or pending.token==unit))
            or (latestHit and (latestHit.plate==plate or latestHit.token==unit))) then clearMatches(true) end
    elseif event=='PLAYER_TARGET_CHANGED' then
        for _,cast in ipairs(sentCasts) do cast.observed,cast.observedToken=nil,nil end
        if pending and ((pending.count>0 and pending.count<=(pending.limit or 1)) or (pending.count==0 and pending.token and (pending.estimated or not getPlate('target'))
            and GetTime()<=pending.expires)) then
            departing=pending
            departing.departureDeadline=GetTime()+positionLifetime
            local original=departing
            C_Timer.After(positionLifetime,function() if departing==original then departing=nil end end)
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
        say('Visibility controls damage in other players\' fights. Shared enemies can show hits from any attacker.')
        say('Enable enemy nameplates and Personal Resource Display. No visible plate means no live splat.')
    end
end
