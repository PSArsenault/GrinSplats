local _, H = ...
local cvars={
    'floatingCombatTextCombatDamage_v2','floatingCombatTextCombatHealing_v2',
    'floatingCombatTextCombatLogPeriodicSpells_v2','floatingCombatTextCombatHealingAbsorbTarget_v2',
    'enableFloatingCombatText',
}
local function get(key)
    if not C_CVar or not C_CVar.GetCVar then return end
    local ok,v=pcall(C_CVar.GetCVar,key)
    if ok then return H.Plain(v) end
end
local damageCVar,periodicCVar=cvars[1],cvars[3]
local nativeRequested=false
H.usingNativeOutgoing=false
H.nativeOutgoingGeneration=0
local function nativeState(active)
    if H.usingNativeOutgoing~=active then
        H.usingNativeOutgoing=active
        H.nativeOutgoingGeneration=H.nativeOutgoingGeneration+1
    end
end
local function set(key,value)
    if not C_CVar or not C_CVar.SetCVar then return false end
    return pcall(C_CVar.SetCVar,key,value) and get(key)==value
end
local function releaseNativeDamage()
    if GrinHitsCharDB and GrinHitsCharDB.nativeDamageBackup then
        local current=get(damageCVar)
        if current==nil then return end
        if current=='1' then
            if not set(damageCVar,GrinHitsCharDB.nativeDamageBackup) then return end
        end
        GrinHitsCharDB.nativeDamageBackup=nil
    end
end
-- Older saves store a string for a suppressed CVar. An override records that
-- we set it to one, so a reload can still restore its original value.
local function readBackup(entry)
    if type(entry)=='table' then return entry.original,'1' end
    if entry~=nil then return entry,'0' end
end
local function applyActive(saved,key,wanted)
    local current=get(key)
    if current==nil then return false end
    local original,applied=readBackup(saved[key])
    if current~=applied then original=current end
    if current~=wanted and not set(key,wanted) then
        if current~=applied then saved[key]=nil end
        return false
    end
    if wanted=='1' then
        if current~=applied or applied~='1' then saved[key]={original=original} end
    else
        saved[key]=original
    end
    return true
end
local function releaseSuppression()
    local saved=GrinHitsCharDB and GrinHitsCharDB.blizzardTextBackup
    if not saved then return end
    for key,entry in pairs(saved) do
        local original,applied=readBackup(entry)
        local current=get(key)
        if current==applied then
            if current==original or set(key,original) then saved[key]=nil end
        elseif current~=nil then saved[key]=nil end -- respect subsequent user changes
    end
    if not next(saved) then GrinHitsCharDB.blizzardTextBackup=nil end
end
function H.RestoreBlizzardText()
    nativeRequested=false
    nativeState(false)
    releaseSuppression()
    releaseNativeDamage()
end
function H.SyncBlizzardText()
    local db=GrinHitsCharDB
    if not db or db.keepScrollingText then
        H.RestoreBlizzardText()
        return
    end
    if not H.IsActive() then
        nativeRequested=false
        nativeState(false)
        releaseSuppression()
        if not (db.blizzardTextBackup and db.blizzardTextBackup[damageCVar])
            and get(damageCVar)=='0' and set(damageCVar,'1') then
            db.nativeDamageBackup='0'
        end
        return
    end
    releaseNativeDamage()
    local group=H.groupKey or H.GroupKey()
    nativeRequested=nativeRequested and db.nativeFallback and db.personalOnly and db.damage and db.enemyDamage
        and db.target~='off' and (group=='useParty' or group=='useRaid') or false
    -- A player or another addon may have turned damage text off mid-fight.
    if H.usingNativeOutgoing and get(damageCVar)~='1' then nativeRequested=false end
    db.blizzardTextBackup=db.blizzardTextBackup or {}
    local saved=db.blizzardTextBackup
    local applied=not db.nativeDamageBackup and applyActive(saved,damageCVar,nativeRequested and '1' or '0')
    nativeState(nativeRequested and applied or false)
    if not H.usingNativeOutgoing then nativeRequested=false end
    for _,key in ipairs(cvars) do
        if key~=damageCVar then
            applyActive(saved,key,key==periodicCVar and H.usingNativeOutgoing and '1' or '0')
        end
    end
end
function H.SetNativeOutgoing(active)
    active=active==true
    if active~=nativeRequested then
        nativeRequested=active
        H.SyncBlizzardText()
    end
    return H.usingNativeOutgoing
end
-- Portrait feedback is separate from the floating-number CVars.
local hooked=false
function H.HookPortraitText()
    if hooked or type(CombatFeedback_OnCombatEvent)~='function' then return end
    hooked=true
    hooksecurefunc('CombatFeedback_OnCombatEvent',function(frame)
        if H.IsActive() and not GrinHitsCharDB.keepScrollingText and frame and frame.feedbackText then
            frame.feedbackText:Hide()
        end
    end)
end
