local _, H = ...
local tolerance=.25
local estimateTolerance=.08
local warmupTolerance=.15
-- Crowded dungeon raids produce more incidental same-school ticks.
-- Keep the first match tighter while allowing a batch of latency.
local dungeonRaidWarmup=.11
-- Learn only from isolated, same-school reports. Keep channel and debuff
-- timing separate. No amounts or identities are used or retained.
local function clockKey(dot)
    return dot.rule.channel and 'channel' or 'debuff'
end
local function tickWindow(self,dot,now)
    -- No matching START means weaker evidence. Require a report within
    -- one short frame of the public bar's cadence, even on a named cast.
    if dot.observedOnly then return .04,0 end
    if dot.estimated then
        local clock=self.cadence and self.cadence[clockKey(dot)]
        if clock and clock.offset and now-clock.last<=12 then return estimateTolerance,clock.offset end
        return H.dungeonRaidID and dungeonRaidWarmup or warmupTolerance,0
    end
    if dot.owned and H.UsePartyMatching() then return .13,0 end
    return tolerance,0
end
local function learnTiming(self,dot,at)
    local errorTime=at-(dot.start+dot.index*dot.period)
    if dot.index<=0 or math.abs(errorTime)>warmupTolerance then return end
    local key=clockKey(dot)
    self.cadence=self.cadence or {}
    local clock=self.cadence[key]
    if not clock or at-clock.last>12 then
        clock={samples={},cursor=1,sorted={}}
        self.cadence[key]=clock
    end
    clock.last=at
    local samples,sorted=clock.samples,clock.sorted
    samples[clock.cursor]=errorTime
    clock.cursor=clock.cursor%9+1
    if #samples<5 then return end
    for i,v in ipairs(samples) do sorted[i]=v end
    table.sort(sorted)
    local median=sorted[math.ceil(#samples/2)]
    local close=0
    for _,v in ipairs(samples) do
        if math.abs(v-median)<=.045 then close=close+1 end
    end
    clock.offset=close>=5 and math.max(-.12,math.min(.12,median)) or nil
end

-- Some new spells state an explicit school and tick interval in their public
-- description before they are present in the build data. For these, require an
-- actual player-owned debuff with an expiration time on each struck recipient.
local schools={physical=1,holy=2,fire=4,nature=8,frost=16,shadow=32,arcane=64,
    physique=1,['sacré']=2,feu=4,givre=16,ombre=32,arcanes=64}
local described,descriptionOrder,nextSlot={},{},1
local function cacheDescription(spell,rule,ttl)
    local entry=described[spell]
    if not entry then
        local old=descriptionOrder[nextSlot]
        if old then described[old]=nil end
        descriptionOrder[nextSlot]=spell
        nextSlot=nextSlot%128+1
        entry={}
        described[spell]=entry
    end
    entry.rule,entry.expires=rule,GetTime()+ttl
end
local function timing(spell)
    if type(H.Plain(spell))~='number' then return end
    local rule=H.periodicSpells[spell]
    if rule or not C_Spell or not C_Spell.GetSpellDescription then return rule end
    local cached=described[spell]
    if cached and GetTime()<cached.expires then return cached.rule end
    local raw=H.Plain(C_Spell.GetSpellDescription(spell))
    if type(raw)~='string' or raw=='' then cacheDescription(spell,nil,2); return end
    local desc=raw:gsub('[A-Z]',string.lower):gsub('’',"'"):gsub(' ',' '):gsub(' ',' ')
    local element,seconds=desc:match('([a-z]+) damage every ([%d%.,]+) sec')
    if not element then
        element,seconds=desc:match("dégâts d[e']%s*([%a\128-\255]+) toutes les ([%d%.,]+) s")
    end
    local period=seconds and tonumber((seconds:gsub(',','.')))
    if schools[element] and period and period>=.25 and period<=30 then
        rule={school=schools[element],period=period,duration=120,direct=true,auraOnly=true}
    end
    cacheDescription(spell,rule,300)
    return rule
end

-- The third result distinguishes a readable absence from an unavailable query.
local function ownedAura(unit,spell,now)
    if not issecretvalue or not canaccesstable or type(H.Plain(unit))~='string'
        or not C_Secrets or not C_Secrets.ShouldAurasBeSecret or not C_Secrets.ShouldSpellAuraBeSecret
        or not C_UnitAuras
        or H.Plain(C_Secrets.ShouldAurasBeSecret())~=false
        or H.Plain(C_Secrets.ShouldSpellAuraBeSecret(spell))~=false then return end
    local aura
    -- The unfiltered ID lookup returns only the first caster's copy. Prefer
    -- the player's debuff, then verify its exact rank and source. Never retry
    -- a restricted or missing result through another API.
    if C_UnitAuras.GetAuraDataBySpellName and C_Spell and C_Spell.GetSpellName then
        local name=H.Plain(C_Spell.GetSpellName(spell))
        if type(name)~='string' or name=='' then return end
        aura=C_UnitAuras.GetAuraDataBySpellName(unit,name,'HARMFUL|PLAYER')
    elseif C_UnitAuras.GetUnitAuraBySpellID then
        aura=C_UnitAuras.GetUnitAuraBySpellID(unit,spell)
    else return end
    if issecretvalue(aura) then return end
    if aura==nil then return nil,nil,true end
    if type(aura)~='table' or H.Plain(canaccesstable(aura))~=true then return end
    local source,id=H.Plain(aura.sourceUnit),H.Plain(aura.spellId)
    if type(source)~='string' or type(id)~='number' then return end
    if source~='player' or id~=spell then return nil,nil,true end
    local rate=H.Plain(aura.timeMod)
    local duration,expires=H.Plain(aura.duration),H.Plain(aura.expirationTime)
    if type(rate)~='number' or type(duration)~='number' or type(expires)~='number' then return end
    if rate==1 and duration>0 and duration<=600
        and expires>=now-tolerance and expires<=now+duration+tolerance then return expires-duration,expires,true end
    return nil,nil,true
end

local Tracker={}
Tracker.__index=Tracker

function H.NewPeriodicTracker(token,position,render)
    return setmetatable({plates={},recent={},token=token,position=position,render=render},Tracker)
end
function Tracker:Clear()
    self.plates,self.recent,self.channel,self.channelCast={},{},nil,nil
    self.cadence=nil
end
-- Native text may have already displayed an impact that's waiting for the
-- ambiguity window to close. Keep its index consumed and drop its pending hit.
function Tracker:Pause()
    self.channelCast=nil
    for _,list in pairs(self.plates) do
        for _,dot in pairs(list) do dot.hit=nil end
    end
end
function Tracker:HasActive()
    local now=GetTime()
    for plate,list in pairs(self.plates) do
        for _,dot in pairs(list) do
            local recentMatch=dot.matched and now<=dot.start+(dot.matched+2)*dot.period+tolerance
            if not dot.inFlight and (dot.bound or dot.owned or recentMatch or (self.channel and self.channel.dot==dot))
                and now<(dot.stop or dot.expires) and dot.token and dot.token==H.Plain(self.token(plate)) then
                return true
            end
        end
    end
    return false
end
function Tracker:Remember(spell)
    local rule=timing(spell)
    if rule and not rule.channel then
        self.recent[spell]=GetTime()+rule.duration+tolerance+(H.painRanks[spell] and 6 or 0)
    end
end
function Tracker:HasCandidates(plate)
    return self.plates[plate]~=nil or next(self.recent)~=nil
end
local function family(spell,rule)
    return H.painRanks[spell] and 589 or rule.family or spell
end
function Tracker:Attach(plate,spell,rule,start,expires,period,owned)
    local list=self.plates[plate]
    if not list then list={}; self.plates[plate]=list end
    local key=family(spell,rule)
    local dot={plate=plate,token=self.token(plate),spell=spell,rule=rule,start=start,
        expires=expires,period=period,owned=owned}
    list[key]=dot
    local function expire()
        if self.plates[plate]==list and list[key]==dot then
            local remaining=(dot.stop or dot.expires)+2*tolerance-GetTime()
            if remaining>.005 then C_Timer.After(remaining,expire)
            else
                list[key]=nil
                if not next(list) then self.plates[plate]=nil end
            end
        end
    end
    C_Timer.After(math.max(0,expires-GetTime())+2*tolerance,expire)
    return dot
end
function Tracker:BindRecentOwnedAura(unit,plate,spell,castTime)
    if not plate or type(H.Plain(castTime))~='number' then return end
    local rule=timing(spell)
    if not rule or rule.channel then return end
    local now=GetTime()
    local start,expires=ownedAura(unit,spell,now)
    if not start or start<castTime-tolerance or start>now+tolerance or expires<=now then return end
    self:Remember(spell)
    self:Attach(plate,spell,rule,start,expires,rule.period,true)
    return true
end
-- Return true when the application has no direct damage component. A hybrid
-- (e.g. Immolate) still opens a separate direct-hit window for its first hit.
function Tracker:Bind(plate,spell,castID,estimated,barID)
    local rule=timing(spell)
    if not rule or not plate then return false end
    if rule.channel then
        castID,barID=H.Plain(castID),H.Plain(barID)
        if type(castID)=='string' and (not self.channel or self.channel.id~=castID)
            and not (self.channel and self.channel.spell==spell and self.channel.barID and self.channel.barID==barID) then
            local binding={plate=plate,token=self.token(plate),spell=spell,id=castID,at=GetTime(),
                estimated=estimated,barID=barID}
            self.channelCast=binding
            -- START can precede SENT, be missing, or arrive before the bar
            -- exists. Give a successful targeted cast one frame to settle.
            -- A normal START, STOP, plate removal, pause or recast disarms it.
            C_Timer.After(0,function()
                if self.channelCast~=binding or GetTime()-binding.at>tolerance then return end
                if not binding.token or self.token(plate)~=binding.token then
                    self.channelCast=nil
                    return
                end
                self:Channel('observe',castID,spell,nil,nil,binding.barID)
            end)
        end
        return not rule.direct
    end
    self:Remember(spell)
    local now=GetTime()
    if not rule.auraOnly then
        local duration=H.painRanks[spell] and H.PainTicks()*3 or rule.duration
        local dot=self:Attach(plate,spell,rule,now,now+duration,rule.period,false)
        dot.bound,dot.estimated=not estimated,estimated
        if rule.direct and H.projectileSpells and H.projectileSpells[spell] then dot.inFlight=castID end
    end
    return not rule.direct
end
-- A projectile's periodic component begins when it lands. Use only an
-- unambiguous impact for this cast, never the later confirmation timer.
function Tracker:Land(plate,spell,castID,hit)
    local list=self.plates[plate]
    local rule=H.periodicSpells[spell]
    local dot=list and rule and list[family(spell,rule)]
    if not dot or not castID or dot.inFlight~=castID or dot.spell~=spell or dot.owned
        or hit.plate~=plate or hit.kind~='hit' or not H.SchoolMatches(rule.school,hit.school) then return end
    dot.inFlight=nil
    dot.start,dot.expires=hit.at,hit.at+rule.duration
    self.recent[spell]=math.max(self.recent[spell] or 0,dot.expires+tolerance)
end
local function playerBar(spell,barID)
    if not UnitChannelInfo then return end
    if C_Secrets and C_Secrets.ShouldUnitSpellCastBeSecret
        and H.Plain(C_Secrets.ShouldUnitSpellCastBeSecret('player',spell))~=false then
        return
    end
    local _,_,_,from,to,_,_,current,_,_,observed=UnitChannelInfo('player')
    from,to,current,observed=H.Plain(from),H.Plain(to),H.Plain(current),H.Plain(observed)
    if type(current)~='number' or type(from)~='number' or type(to)~='number' or to<=from then
        return
    end
    if current~=spell or (barID and observed and observed~=barID) then return end
    return from/1000,to/1000,observed or barID
end
local function sameChannel(cast,id,spell,barID)
    if not cast or cast.spell~=spell then return false end
    if cast.barID and barID then return cast.barID==barID end
    return cast.id==id
end
-- A channel may shorten or end early. Observe only this player's public casting
-- bar, bind once to the validated cast recipient, and discard the interrupted tail.
function Tracker:Channel(event,id,spell,plate,estimated,barID)
    id,spell,barID=H.Plain(id),H.Plain(spell),H.Plain(barID)
    if type(id)~='string' or type(spell)~='number' then
        return
    end
    local rule=timing(spell)
    if not rule or not rule.channel then return end
    local active,binding=self.channel,self.channelCast
    local ongoing=sameChannel(active,id,spell,barID)
    local pending=sameChannel(binding,id,spell,barID)
    if event=='UNIT_SPELLCAST_CHANNEL_STOP' then
        if pending then self.channelCast=nil end
        if ongoing then
            active.dot.stop=math.min(GetTime(),active.dot.stop or active.dot.expires)
            self.channel=nil
        end
        return
    end
    if ongoing then plate=active.dot.plate; barID=barID or active.barID end
    if not plate and pending and GetTime()-binding.at<=.5 and self.token(binding.plate)==binding.token then
        plate,estimated=binding.plate,binding.estimated
        barID=barID or binding.barID
    end
    if not plate then return end
    local start,expires,observed=playerBar(spell,barID)
    if not start then return end
    if start>GetTime()+tolerance or expires<=GetTime()
        or (event=='observe' and math.abs(start-binding.at)>tolerance) then
        return
    end
    local baseTicks=math.floor(rule.duration/rule.period+.5)
    if baseTicks<1 then return end
    if ongoing then
        -- Pushback can remove an end tick. Preserve the observed initial cadence.
        if start~=active.dot.start then return end
        active.dot.stop=expires
        -- A shortened channel can end with a partial tick. Only consider
        -- an explicitly updated endpoint well clear of both regular slots.
        local dot=active.dot
        local remaining=(expires-start)/dot.period-(baseTicks-1)
        dot.shortEnd=event=='UNIT_SPELLCAST_CHANNEL_UPDATE' and baseTicks>=3
            and remaining>=.2 and remaining<=.8 and expires or nil
        return
    end
    if active then active.dot.stop=math.min(GetTime(),active.dot.stop or active.dot.expires) end
    local dot=self:Attach(plate,spell,rule,start,expires,(expires-start)/baseTicks,false)
    dot.estimated=estimated
    dot.observedOnly=event=='observe'
    dot.barID,dot.ticks=observed,baseTicks
    self.channel,self.channelCast={id=id,spell=spell,barID=observed,dot=dot},nil
    return true
end

function Tracker:Finish(dot,removed)
    if dot.hit then
        local hit=dot.hit
        dot.hit=nil
        dot.previousMatched,dot.matched=dot.matched,dot.index
        if dot.estimated then
            if not removed and not hit.partial and not dot.observedOnly then learnTiming(self,dot,hit.at) end
        end
        self.render(hit,removed)
    end
end
function Tracker:Remove(token,plate,finish)
    if self.channelCast and (self.channelCast.plate==plate or (token and self.channelCast.token==token)) then self.channelCast=nil end
    for bound,list in pairs(self.plates) do
        for key,dot in pairs(list) do
            if bound==plate or (token and dot.token==token) then
                if finish then self:Finish(dot,true) end
                if self.channel and self.channel.dot==dot then self.channel=nil end
                list[key]=nil
            end
        end
        if not next(list) then self.plates[bound]=nil end
    end
end

function Tracker:CheckAuras(unit,plate,kind,school,now)
    if kind~='hit' or not school then return end
    for spell,deadline in pairs(self.recent) do
        local rule=timing(spell)
        if now>deadline then self.recent[spell]=nil
        elseif rule and H.SchoolMatches(rule.school,school) then
            local key=family(spell,rule)
            local list=self.plates[plate]
            local dot=list and list[key]
            -- A named cast provides its own timing hypothesis, including on
            -- dying units. For unbound and area casts recheck the public aura.
            if not dot or dot.spell==spell then
                local start,expires,read=ownedAura(unit,spell,now)
                if start then
                    self.recent[spell]=math.max(deadline,expires+tolerance)
                    if not dot or math.abs(dot.start-start)>.02 then
                        local updated=self:Attach(plate,spell,rule,start,expires,rule.period,true)
                        updated.bound=dot and dot.bound
                    else dot.owned=true; dot.expires=expires; dot.unverified=nil; dot.estimated=nil; dot.inFlight=nil end
                elseif dot and not read then
                    -- Preserve the schedule when the client hides aura data.
                    -- An aura-only recipient must be readable again to match.
                    dot.unverified=not (dot.bound or dot.estimated)
                elseif dot and not dot.inFlight and (dot.owned or (H.groupKey~='useSolo' and now-dot.start>tolerance)) then
                    -- Expiration and death can remove the debuff just before
                    -- its final report. Never extend a dispel into a new tick.
                    local dead=(dot.bound or dot.owned or (dot.estimated and dot.matched))
                        and UnitIsDeadOrGhost and H.Plain(UnitIsDeadOrGhost(unit))==true
                    local finishing=dot.owned and dot.matched and math.abs(now-dot.expires)<=estimateTolerance
                    if not dead and not finishing then
                        list[key]=nil
                        if not next(list) then self.plates[plate]=nil end
                    end
                end
            end
        end
    end
end
-- A recovered cast might also lack a matching STOP. Require the same
-- public bar at each prospective tick before the natural endpoint.
local function stillChanneling(self,dot,now)
    if not dot.observedOnly then return true end
    local endpoint=dot.shortEnd or dot.expires
    if now>=endpoint-.04 and dot.matched and dot.matched>=dot.ticks-1 then return true end
    if not self.channel or self.channel.dot~=dot then return false end
    local start,expires=playerBar(dot.spell,dot.barID)
    if start==dot.start and expires>=now-.04 then return true end
    self.channel=nil
    dot.stop,dot.hit,dot.shortEnd=now,nil,nil
    return false
end
function Tracker:Impact(plate,unit,enemy,kind,amount,crit,school)
    if not kind or kind=='heal' then return false end
    local now=GetTime()
    if enemy then self:CheckAuras(unit,plate,kind,school,now) end
    local list=self.plates[plate]
    if not list then return false end
    local match,index,partial
    for _,dot in pairs(list) do
        local elapsed=now-dot.start
        local i=math.floor(elapsed/dot.period+.5)
        local endTime=dot.stop or dot.expires
        -- Unnamed party casts require a narrow cadence and recent corroboration.
        -- One missed/contested tick is allowed. Never start late in a stale series.
        local slack,offset=tickWindow(self,dot,now)
        if i==0 then offset=0 end
        local inWindow=i>=0 and now<=endTime+slack+offset and dot.start+i*dot.period<=endTime+.04
            and math.abs(elapsed-i*dot.period-offset)<=math.min(slack,dot.period*.24)
            and (not dot.estimated or i<=(dot.matched or 0)+2)
        local matchingSchool=H.SchoolMatches(dot.rule.school,school)
        local last=dot.shortEnd and kind=='hit' and endTime>=dot.shortEnd
            and dot.matched==dot.ticks-1 and dot.previousMatched==dot.ticks-2
            and math.abs(now-dot.shortEnd)<=.04
        if last then i=dot.ticks end
        local applicationAvoid=i==0 and kind=='avoid' and not dot.rule.direct and not dot.owned and not dot.observedOnly
            and ((not school and not dot.estimated) or matchingSchool)
        if not dot.inFlight and not dot.unverified and (inWindow or last)
            and (applicationAvoid or (i>0 and kind=='hit' and matchingSchool))
            and stillChanneling(self,dot,now) then
            if match then
                -- Multiple schedules can explain this same impact; never count it twice.
                match.hit,dot.hit=nil,nil
                return true
            end
            match,index,partial=dot,i,last
        end
    end
    if not match then return false end
    local dot=match
    local report=unit=='target' and 'targetReport' or 'plateReport'
    if dot.index==index then
        if dot.hit and (dot[report] or now~=dot.hit.at) then
            dot.hit=nil
        end
        dot[report]=true
        return true
    end
    dot.index=index; dot.targetReport=false; dot.plateReport=false; dot[report]=true
    if unit~='target' then dot.token=unit end
    dot.hit={at=now,kind=kind,amount=amount,crit=crit,school=school,plate=plate,token=dot.token,position=self.position(plate),partial=partial}
    if index==0 then dot.stop=now end
    local slack,offset=tickWindow(self,dot,now)
    local deadline=partial and dot.shortEnd+.04 or dot.start+index*dot.period+slack+(index>0 and offset or 0)
    local wait=H.groupKey~='useSolo' and math.max(0,deadline-now) or 0
    local key=family(dot.spell,dot.rule)
    C_Timer.After(wait,function()
        if self.plates[plate]==list and list[key]==dot and dot.index==index then self:Finish(dot,false) end
    end)
    return true
end
