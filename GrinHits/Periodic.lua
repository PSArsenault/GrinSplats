local _, H = ...
local tolerance=.25
local estimateTolerance=.08
local warmupTolerance=.15
-- A millisecond bar converted to seconds can differ by a few bits from
-- the same endpoint computed by a timer. Never extend an impact window.
local endpointEpsilon=1e-6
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
    -- A contested debuff recovered from two precise reports must stay
    -- on that same tight cadence. It cannot train the shared clock.
    -- A delayed projectile can appear just before the next bar tick.
    -- Without its child success, keep only the precise solo bar fallback.
    if dot.observedOnly or dot.recovered or (dot.child and H.groupKey=='useSolo') then return .04,0 end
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
        or not C_UnitAuras then
        if H.SupportEvent then H.SupportEvent('auraUnavailable',spell) end -- beta-only
        return
    end
    if H.Plain(C_Secrets.ShouldAurasBeSecret())~=false
        or H.Plain(C_Secrets.ShouldSpellAuraBeSecret(spell))~=false then
        if H.SupportEvent then H.SupportEvent('auraRestricted',spell) end -- beta-only
        return
    end
    local aura
    -- The unfiltered ID lookup returns only the first caster's copy. Prefer
    -- the player's debuff, then verify its exact rank and source. Never retry
    -- a restricted or missing result through another API.
    if C_UnitAuras.GetAuraDataBySpellName and C_Spell and C_Spell.GetSpellName then
        local name=H.Plain(C_Spell.GetSpellName(spell))
        if type(name)~='string' or name=='' then
            if H.SupportEvent then H.SupportEvent('auraUnavailable',spell) end -- beta-only
            return
        end
        aura=C_UnitAuras.GetAuraDataBySpellName(unit,name,'HARMFUL|PLAYER')
    elseif C_UnitAuras.GetUnitAuraBySpellID then
        aura=C_UnitAuras.GetUnitAuraBySpellID(unit,spell)
    else
        if H.SupportEvent then H.SupportEvent('auraUnavailable',spell) end -- beta-only
        return
    end
    if issecretvalue(aura) then
        if H.SupportEvent then H.SupportEvent('auraRestricted',spell) end -- beta-only
        return
    end
    if aura==nil then
        if H.SupportEvent then H.SupportEvent('auraAbsent',spell) end -- beta-only
        return nil,nil,true
    end
    if type(aura)~='table' or H.Plain(canaccesstable(aura))~=true then
        if H.SupportEvent then H.SupportEvent('auraRestricted',spell) end -- beta-only
        return
    end
    local source,id=H.Plain(aura.sourceUnit),H.Plain(aura.spellId)
    if H.SupportEvent then H.SupportEvent((type(source)~='string' or id~=spell) and 'auraUnknown' or source=='player' and 'auraPlayer' or 'auraOther',spell) end -- beta-only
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
        for _,dot in pairs(list) do
            dot.hit,dot.pair,dot.pendingLast=nil,nil,nil
            dot.contested,dot.nearby=nil,nil
            dot.launch,dot.sample,dot.travel=nil,nil,nil
        end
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
            -- A confirmed final launch can land after the casting bar ends.
            if dot.launch then remaining=math.max(remaining,dot.launch.deadline+.1-GetTime()) end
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
            local function observe()
                if self.channelCast~=binding or GetTime()-binding.at>tolerance then return end
                if not binding.token or self.token(plate)~=binding.token then
                    self.channelCast=nil
                    return
                end
                -- A recast can still expose the previous, expired bar on
                -- the first frame. Retry once for stale timing only.
                local _,stale=self:Channel('observe',castID,spell,nil,nil,binding.barID)
                if stale and not binding.retried then
                    binding.retried=true
                    C_Timer.After(.05,observe)
                end
            end
            C_Timer.After(0,observe)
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
        if H.SupportEvent then H.SupportEvent('barRestricted',spell) end -- beta-only
        return
    end
    local _,_,_,from,to,_,_,current,_,_,observed=UnitChannelInfo('player')
    from,to,current,observed=H.Plain(from),H.Plain(to),H.Plain(current),H.Plain(observed)
    if type(current)~='number' or type(from)~='number' or type(to)~='number' or to<=from then
        if H.SupportEvent then H.SupportEvent('barMissing',spell) end -- beta-only
        return
    end
    if current~=spell or (barID and observed and observed~=barID) then
        if H.SupportEvent then H.SupportEvent('barMismatch',spell) end -- beta-only
        return
    end
    return from/1000,to/1000,observed
end
H.PlayerChannelBar=playerBar
local function sameChannel(cast,id,spell,barID)
    if not cast or cast.spell~=spell then return false end
    if cast.barID and barID then return cast.barID==barID end
    return cast.id==id
end
-- Keep cadence anchored to the first public bar. An update can move the
-- displayed start as well as the end. A moved start requires the very same
-- public bar ID from UnitChannelInfo and cannot extend or restart a channel.
local function reviseChannel(self,dot,start,expires,observed)
    local now=GetTime()
    if not dot.token or self.token(dot.plate)~=dot.token or now>(dot.stop or dot.expires)
        or expires<=now or expires>(dot.stop or dot.expires) then return false end
    if start~=dot.start and (not dot.barID or observed~=dot.barID or start>now+tolerance
        or math.abs(start-dot.start)>dot.expires-expires+.04) then return false end
    -- Pushback can happen more than once. Index the actual shortened
    -- interval, leaving every full tick on the original cadence.
    local periods=(expires-dot.start)/dot.period
    local whole=math.floor(periods)
    local fraction=periods-whole
    local sameBar=dot.barID and observed==dot.barID
    local shortenedAgain=sameBar and dot.firstReduction and expires<dot.firstReduction
    if sameBar and expires<dot.expires and not dot.firstReduction then dot.firstReduction=expires end
    -- A report queued for the previous endpoint cannot stand in for a
    -- different partial tick, even if both endpoints fall in one frame.
    if dot.hit and dot.hit.partial and dot.shortEnd~=expires then dot.hit=nil end
    dot.barStart,dot.stop=start,expires
    dot.shortEnd,dot.shortIndex=nil,nil
    -- Longer channels can lose several full intervals. With just one
    -- prior tick, require two distinct reductions of the same public bar.
    if whole>=1 and whole<dot.ticks and fraction>=.2 and fraction<=.8
        and ((whole>=2 and (whole==dot.ticks-1 or sameBar)) or shortenedAgain) then
        dot.shortEnd,dot.shortIndex=expires,whole+1
    end
    if H.SupportEvent then H.SupportEvent('revisedMs',math.floor((expires-dot.start)*1000+.5)) end -- beta-only
    return true
end
-- A channel may shorten or end early. Observe only this player's public casting
-- bar, bind once to the validated cast recipient, and discard the interrupted tail.
function Tracker:Channel(event,id,spell,plate,estimated,barID)
    id,spell,barID=H.Plain(id),H.Plain(spell),H.Plain(barID)
    local active,binding=self.channel,self.channelCast
    if type(id)~='string' or type(spell)~='number' then
        -- A player UPDATE can lack a cast GUID even though the public bar
        -- is available. Only amend an existing cast, never create one here.
        if active and event=='UNIT_SPELLCAST_CHANNEL_UPDATE'
            and (not id or id==active.id) and (not spell or spell==active.spell)
            and (not barID or not active.barID or barID==active.barID) then
            local start,finish,observed=playerBar(active.spell,active.barID or barID)
            local identified=(id and id==active.id) or (observed and observed==active.barID)
            if start and identified then reviseChannel(self,active.dot,start,finish,observed) end
        end
        return
    end
    local rule=timing(spell)
    if not rule or not rule.channel then return end
    local ongoing=sameChannel(active,id,spell,barID)
    local pending=sameChannel(binding,id,spell,barID)
    if event=='UNIT_SPELLCAST_CHANNEL_UPDATE' and (not ongoing or active.id~=id) then
        return
    end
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
        return nil,event=='observe'
    end
    if ongoing then
        if event=='UNIT_SPELLCAST_CHANNEL_UPDATE' then reviseChannel(self,active.dot,start,expires,observed) end
        return
    end
    local baseTicks=math.floor(rule.duration/rule.period+.5)
    if baseTicks<1 then return end
    if active then active.dot.stop=math.min(GetTime(),active.dot.stop or active.dot.expires) end
    local previous=self.plates[plate] and self.plates[plate][family(spell,rule)]
    local dot=self:Attach(plate,spell,rule,start,expires,(expires-start)/baseTicks,false)
    dot.estimated=estimated
    dot.observedOnly=event=='observe'
    dot.barID,dot.ticks=observed or barID,baseTicks
    dot.child=H.channelChildren and H.channelChildren[spell]
    -- A new bar can start while the previous final report is settling.
    -- Keep only that report, and only across one unambiguous handoff.
    if previous and previous.observedOnly and previous.hit and previous.barID and dot.barID
        and previous.barID~=dot.barID and previous.token and previous.token==dot.token
        and previous.targetReport and previous.plateReport and previous.hit.at<=start
        and previous.index>1 and previous.matched==previous.index-1
        and previous.index==(previous.shortIndex or previous.ticks) then
        local endpoint=previous.shortEnd or previous.expires
        if start>=endpoint and (previous.stop or previous.expires)+endpointEpsilon>=endpoint then
            dot.pendingLast=previous.hit
        end
    end
    if H.SupportEvent then H.SupportEvent('barMs',math.floor((expires-start)*1000+.5)) end -- beta-only
    self.channel,self.channelCast={id=id,spell=spell,barID=dot.barID,dot=dot},nil
    return true
end

function Tracker:Finish(dot,removed)
    if dot.hit then
        local hit=dot.hit
        dot.hit=nil
        if hit.partial and (not dot.shortEnd or dot.shortIndex~=dot.index
            or (dot.stop or dot.expires)+endpointEpsilon<dot.shortEnd) then return end
        -- A single school match on a disappearing group target is weak
        -- evidence. An owned aura or a bound spell with two preceding
        -- consecutive ticks can also use the retained live attachment.
        hit.established=dot.owned or (dot.bound and not dot.estimated and not dot.observedOnly
            and dot.index>=3 and dot.matched==dot.index-1 and dot.previousMatched==dot.index-2)
        dot.previousMatched,dot.matched=dot.matched,dot.index
        if H.SupportEvent and dot.index>0 then H.SupportEvent(hit.partial and 'partialTick' or 'tick',dot.spell) end -- beta-only
        if dot.estimated then
            if not removed and not hit.partial and not hit.paired and not dot.observedOnly and not dot.recovered then
                learnTiming(self,dot,hit.at)
            end
        end
        self.render(hit,removed)
    end
end

-- A triggered projectile has two clocks. The player's child success is
-- near a bar tick, but its WOUND can follow well after that tick. Keep
-- the first isolated pair of aliases until a second consecutive launch
-- confirms the same travel offset. Never feed this into the shared clock.
local function settleLaunch(self,dot,removed)
    local shot=dot.launch
    if not shot or shot.settled then return end
    shot.settled=true
    local sample=dot.sample
    dot.sample=nil
    if H.groupKey~='useSolo' or shot.invalid or self.token(dot.plate)~=dot.token then return end
    if not (shot.target and shot.plate) then
        return
    end
    if not self.uncontested or not self.uncontested(dot.plate,dot.token) then return end
    local offset=shot.hit.at-shot.due
    if dot.travel then
        if math.abs(offset-dot.travel)>.04 then return end
    else
        if not sample or sample.index~=shot.index-1 or math.abs(offset-(sample.hit.at-sample.due))>.04 then
            dot.sample=shot
            return
        end
        dot.travel=(offset+sample.hit.at-sample.due)/2
        -- The first sample has waited an entire interval for confirmation.
        -- Start its display now, preserving the report time for kill credit.
        if not sample.hit.presented then
            sample.hit.displayAt=GetTime()
            dot.index,dot.hit=sample.index,sample.hit
            self:Finish(dot,removed)
        end
    end
    if shot.hit.presented then return end -- already displayed by the kill event
    shot.hit.displayAt=GetTime()
    dot.index,dot.hit=shot.index,shot.hit
    self:Finish(dot,removed)
    shot.hit=nil
end

-- Only orphan player successes explicitly linked by the spell cards to
-- this rank can open a slot. Do not widen party, raid or ordinary ticks.
function Tracker:Launch(spell)
    local dot=self.channel and self.channel.dot
    spell=H.Plain(spell)
    if not dot or H.groupKey~='useSolo' or dot.estimated or not dot.token
        or not spell or dot.child~=spell
        or self.token(dot.plate)~=dot.token then return end
    local now=GetTime()
    local index=math.floor((now-dot.start)/dot.period+.5)
    local due=dot.start+index*dot.period
    local previous=dot.launch
    if index<1 or index>dot.ticks or (previous and previous.index>=index)
        or (dot.index or 0)>=index or math.abs(now-due)>estimateTolerance
        or due>(dot.stop or dot.expires)+endpointEpsilon then return end
    -- The last success can arrive just after UnitChannelInfo disappears.
    -- Require the preceding launch on the same verified bar in that case.
    if index~=dot.ticks or not previous or previous.index~=index-1 then
        local start,finish=playerBar(dot.spell,dot.barID)
        if start~=(dot.barStart or dot.start) or finish~=(dot.stop or dot.expires) then return end
    end
    settleLaunch(self,dot,false)
    local delay=math.min(.9,dot.period*.9)
    if dot.travel then delay=math.min(delay,dot.travel+.04) end
    if due+delay<now then return end
    local shot={index=index,due=due,deadline=due+delay}
    dot.launch=shot
    local function settle()
        local list=self.plates[dot.plate]
        if dot.launch~=shot or not list or list[family(dot.spell,dot.rule)]~=dot then return end
        local wait=shot.deadline-GetTime()
        if wait>0 then C_Timer.After(wait,settle); return end
        settleLaunch(self,dot,false)
    end
    C_Timer.After(shot.deadline-now,settle)
    return true
end

local function projectileImpact(self,dot,unit,now,amount,crit,school)
    local shot=dot.launch
    local alias=unit=='target' and 'target' or 'plate'
    if shot.invalid or shot[alias] or (shot.hit and shot.hit.at~=now)
        or (unit~='target' and unit~=dot.token) or self.token(dot.plate)~=dot.token then
        shot.invalid=true
        return true
    end
    shot[alias]=true
    if not shot.hit then
        shot.hit={at=now,kind='hit',school=school,plate=dot.plate,token=dot.token,
            position=self.position(dot.plate),amount=amount,crit=crit}
    elseif unit=='target' then shot.hit.amount,shot.hit.crit=amount,crit end
    return true,shot.hit
end

function Tracker:Remove(token,plate,finish)
    if self.channelCast and (self.channelCast.plate==plate or (token and self.channelCast.token==token)) then self.channelCast=nil end
    for bound,list in pairs(self.plates) do
        for key,dot in pairs(list) do
            if bound==plate or (token and dot.token==token) then
                if finish then settleLaunch(self,dot,true); self:Finish(dot,true) end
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
                    else
                        dot.owned=true; dot.expires=expires; dot.unverified=nil; dot.estimated=nil; dot.inFlight=nil
                    end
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
    if now>=endpoint-.04 and dot.matched and dot.matched>=(dot.shortIndex or dot.ticks)-1 then return true end
    if not self.channel or self.channel.dot~=dot then return false end
    local start,expires,observed=playerBar(dot.spell,dot.barID)
    if start and start==(dot.barStart or dot.start) and expires>=now-.04
        and (start==dot.start or observed==dot.barID) then return true end
    self.channel=nil
    dot.stop,dot.hit,dot.shortEnd=now,nil,nil
    return false
end
local collectBatch
local function seedBatch(batch,first,queued)
    first.target,first[queued.token],first.paired=queued.targetReport,queued.plateReport,true
    batch[1],batch.frame,batch.base=first,first.at,0
    batch.targets,batch.plates=first.target and 1 or 0,first[queued.token] and 1 or 0
    queued.hit=nil
end
-- Wait out both windows if a confirmed channel and debuff tick together.
-- Two impacts in a frame require two occurrences on BOTH streams.
local function pairedImpact(self,list,a,i,b,j,unit,now,amount,crit,school,partial)
    -- A fresh public channel can meet an established debuff. A confirmed
    -- channel can also meet a debuff whose previous tick was contested.
    -- Require a distinct on-time report for each schedule, with both
    -- aliases if either report could be the channel tick.
    local firstDebuff=j==1 and i>=2 and a.matched==i-1 and (b.estimated or b.owned or b.bound)
    -- A contested opening can corroborate the next tick only if multiple
    -- complete reports were on time. The opening itself stays suppressed.
    local retry=j==2 and b.estimated and not b.matched and b.contested==1 and b.nearby
        and i>=2 and a.matched==i-1
    local strict=retry or firstDebuff or (i==1 and b.matched==j-1)
        or (i>1 and a.matched==i-1 and j>=3 and b.matched==j-2)
    if (not a.observedOnly and not a.barID) or b.rule.channel or not H.UsePartyMatching()
        or (j<2 and not firstDebuff) or (not strict and (i<2 or a.matched~=i-1 or b.matched~=j-1))
        or a.rule.school~=school or b.rule.school~=school
        or not a.token or a.token~=b.token or a.token~=self.token(a.plate)
        or (unit~='target' and unit~=a.token) then return false end
    local pair=a.pair
    if not pair then
        if b.pair or (a.index==i and b.index==j) then return false end
        if not a.observedOnly then
            local start,finish,id=playerBar(a.spell,a.barID)
            if id~=a.barID or start~=(a.barStart or a.start) or finish~=(a.stop or a.expires) then return false end
        end
        -- A report may already be waiting on just one timer before the
        -- shared window opens. Move it into the pair, including its alias
        -- flags. A consumed or contested slot must never be reopened.
        local queued=(a.index==i and a) or (b.index==j and b)
        local first
        if queued then
            first=queued.hit
            if not first or first.kind~='hit' or first.school~=school
                or first.token~=a.token or (first.partial and not partial) then return false end
        end
        local slack,offset=tickWindow(self,b,now)
        local ca,cb=partial and a.shortEnd or a.start+i*a.period,b.start+j*b.period+offset
        local deadline=math.max(ca+.04,cb+slack)
        pair={channel=true}
        if first then seedBatch(pair,first,queued) end
        a.pair,b.pair=pair,pair
        a.index,b.index=i,j
        C_Timer.After(math.max(0,deadline-now),function()
            local valid=a.pair==pair and b.pair==pair and a.index==i and b.index==j
            if a.pair==pair then a.pair=nil end
            if b.pair==pair then b.pair=nil end
            -- A new channel can replace the finished bar during the
            -- debuff's longer settle time. Only keep the completed pair
            -- if the same recipient and debuff survived that recast.
            local current=list[family(a.spell,a.rule)]
            local replaced=current~=a
            if replaced and (not current or current.token~=a.token or i~=(a.shortIndex or a.ticks)
                or current.start<ca+.04 or (partial and not a.barID)) then return end
            if not valid or self.plates[a.plate]~=list
                or list[family(b.spell,b.rule)]~=b or self.token(a.plate)~=a.token then return end
            local one,two=pair[1],pair[2]
            if pair.invalid or not two or b.unverified or
                not ((one.target and two.target) or (one[a.token] and two[a.token])) then
                if H.SupportEvent then H.SupportEvent('ambiguous') end -- beta-only
                return
            end
            local close=two.at-one.at<.01
            if partial and a.shortEnd~=ca then return end
            if (partial or retry) and (a.stop or a.expires)+endpointEpsilon<ca then return end
            if strict or close or partial or replaced or not a.observedOnly then
                local dual=one.target and two.target and one[a.token] and two[a.token]
                if not dual and (retry or firstDebuff or replaced or close or partial or (math.abs(one.at-ca)<=.04 and math.abs(two.at-ca)<=.04)) then return end
                local radius=math.min(slack,(retry or firstDebuff) and .04 or estimateTolerance,b.period*.24)
                if not (math.abs(one.at-ca)<=.04 and math.abs(two.at-cb)<=radius) then
                    if not (math.abs(two.at-ca)<=.04 and math.abs(one.at-cb)<=radius) then return end
                    one,two=two,one
                end
            end
            one.partial,two.partial=partial,nil
            a.hit,b.hit=one,two
            self:Finish(a,false)
            self:Finish(b,false)
        end)
    elseif b.pair~=pair or a.index~=i or b.index~=j then return false end
    collectBatch(self,a,unit,now,amount,crit,school)
    return true
end
-- A debuff tick may coincide with another debuff or up to two instant
-- casts. Count reports by occurrence on each stream, never by amount.
collectBatch=function(self,dot,unit,now,amount,crit,school)
    local batch=dot.pair
    if batch.invalid then return end
    if school~=dot.rule.school or (unit~='target' and unit~=dot.token) then
        batch.invalid=true
        return
    end
    if batch.frame~=now then
        batch.frame,batch.base,batch.targets,batch.plates=now,#batch,0,0
    end
    local stream=unit=='target' and 'targets' or 'plates'
    batch[stream]=batch[stream]+1
    local n=batch.base+batch[stream]
    if n>(batch.channel and 2 or 4) then batch.invalid=true; return end
    local hit=batch[n]
    if not hit then
        hit={at=now,kind='hit',school=school,plate=dot.plate,token=dot.token,
            position=self.position(dot.plate),paired=true}
        batch[n]=hit
    end
    -- Keep all target payloads together even when alias order differs.
    if unit=='target' or not hit.target then hit.amount,hit.crit=amount,crit end
    hit[unit]=true
    if not batch.channel and not batch.action and self.directAction then
        local action=self.directAction(dot,batch[1].at,now,batch)
        if action then batch.action,action.periodicPair=action,batch end
    end
end
local function dualReports(batch,token)
    for _,hit in ipairs(batch) do
        if not (hit.target and hit[token]) then return false end
    end
    return true
end
-- Remember only the index and strength of a rejected, single-debuff
-- batch. Neither its reports nor their amounts can be reused later.
local function rememberContest(dot,i,batch)
    if not dot.estimated or batch.invalid or #batch<2 or not dualReports(batch,dot.token) then return end
    local due,near=dot.start+i*dot.period,0
    for _,hit in ipairs(batch) do
        if math.abs(hit.at-due)<=.04 then near=near+1 end
    end
    if near>0 then dot.contested,dot.nearby=i,near>1 end
end
-- One new debuff can corroborate a single contested slot on the older
-- series. Require a continuous prior cadence and equal tick periods.
local function recoveryPair(a,i,b,j)
    if not (a.estimated and b.estimated and a.period==b.period) then return false end
    if not ((i==1 and j>1) or (j==1 and i>1)) then return false end
    local older,n=i>1 and a or b,math.max(i,j)
    return older.contested==n-1 and older.index==n-1 and (older.matched or 0)==n-2
end
local function tickSlot(self,dot,i,now,recovering)
    if dot.rule.channel or not dot.rule.school or i<1 then return end
    local first=i==1 and (dot.bound or dot.estimated or dot.owned)
    if not first and not recovering and dot.matched~=i-1 then return end
    local slack,offset=tickWindow(self,dot,now)
    local center=dot.start+i*dot.period+offset
    -- Opening and recovery ticks require a tighter bound. Always wait
    -- the full window for competing reports.
    local radius=math.min((first or recovering) and .04 or estimateTolerance,slack,dot.period*.24)
    return {low=center-radius,high=center+radius,deadline=center+slack}
end
local function channelSlot(dot,i)
    local due=dot.start+i*dot.period
    return {low=due-.04,high=due+.04,due=due}
end
local function assignReports(batch,slots,token,corroborated)
    if batch.invalid or #batch~=#slots then return false end
    local targets,plates=true,true
    for i,hit in ipairs(batch) do
        targets,plates=targets and hit.target,plates and hit[token]
        if i>1 and hit.at-batch[i-1].at<.01 then
            -- Require a direct cast or independent established schedules
            -- and two complete streams to reject a delayed alias.
            local prev=batch[i-1]
            if not (corroborated and prev.target and prev[token] and hit.target and hit[token]) then return false end
        end
    end
    if not (targets or plates) then return false end
    -- Reports are chronological. Allocate each to the available slot
    -- closing first. Every report and slot must be used exactly once.
    for _,hit in ipairs(batch) do
        local best
        for _,slot in ipairs(slots) do
            if not slot.hit and hit.at>=slot.low and hit.at<=slot.high
                and (not best or slot.high<best.high) then best=slot end
        end
        if not best then return false end
        best.hit=hit
    end
    return true
end
-- A third periodic slot needs a separately confirmed player channel.
-- A new, successful strike can instead explain the apparent last tick
-- of an interrupted channel when the debuff report was already pending.
local function reserveBatch(self,list,a,i,b,j,unit,now,amount,crit,school,c,k)
    if not H.UsePartyMatching() or not a.token or self.token(a.plate)~=a.token
        or a.rule.school~=school or (unit~='target' and unit~=a.token)
        or (b and (b.token~=a.token or b.rule.school~=school))
        or (c and (c.token~=a.token or c.rule.school~=school)) then return false end
    -- Two debuffs can already be waiting when a confirmed channel first
    -- enters its narrower window. Extend that batch once, never reopen it.
    local pair=a.pair
    if b and c and pair and pair.batch and b.pair==pair and not c.pair
        and not pair.invalid and not pair.action and not pair.third and #pair==2
        and a.index==i and b.index==j and i>=2 and j>=2 and a.matched==i-1 and b.matched==j-1
        and c.observedOnly and c.index~=k and k>=2 and c.matched==k-1 then
        pair.third,pair.thirdIndex,c.pair,c.index=c,k,pair,k
    end
    if a.pair or (b and b.pair) or (c and c.pair) then
        if not (a.pair and a.pair.batch and a.index==i and (b or c)
            and (not b or (b.pair==a.pair and b.index==j))
            and (not c or (c.pair==a.pair and c.index==k))) then return false end
        collectBatch(self,a,unit,now,amount,crit,school)
        return true
    end
    local recovering=b and not c and recoveryPair(a,i,b,j)
    local sa=tickSlot(self,a,i,now,recovering)
    local sb=b and tickSlot(self,b,j,now,recovering)
    if not sa or (b and (not sb or (i==1 and j==1) or (a.index==i and b.index==j))) then return false end
    local sc
    if c then
        if not c.observedOnly or c.index==k or c.matched~=k-1 or k<2 or i<2 or (b and j<2) then return false end
        sc=channelSlot(c,k)
    end
    local batch={batch=true,third=c}
    local queued=(a.index==i and a) or (b and b.index==j and b)
    if queued then
        local first=queued.hit
        if not first or first.kind~='hit' or first.partial or first.school~=school or first.token~=a.token then return false end
        seedBatch(batch,first,queued)
    end
    a.pair,a.index=batch,i
    if b then b.pair,b.index=batch,j end
    if c then c.pair,c.index=batch,k end
    collectBatch(self,a,unit,now,amount,crit,school)
    local function resolve()
        if not c and batch.third then
            c,k=batch.third,batch.thirdIndex
            sc=channelSlot(c,k)
            local wait=sc.high-GetTime()
            if wait>0 then C_Timer.After(wait,resolve); return end
        end
        local valid=a.pair==batch and a.index==i and not a.unverified
            and self.plates[a.plate]==list and list[family(a.spell,a.rule)]==a and self.token(a.plate)==a.token
            and (not b or (b.pair==batch and b.index==j and not b.unverified and list[family(b.spell,b.rule)]==b))
            and (not c or (c.pair==batch and c.index==k and list[family(c.spell,c.rule)]==c))
        if a.pair==batch then a.pair=nil end
        if b and b.pair==batch then b.pair=nil end
        if c and c.pair==batch then c.pair=nil end
        if not valid then return end
        local action=self.directAction and self.directAction(a,batch[1].at,batch[#batch].at,batch)
        local slots={sa,sb}
        if sc then
            if not b and not action then return end
            if b or #batch>2 then
                if (c.stop or c.expires)+endpointEpsilon<sc.due then return end
                slots[#slots+1]=sc
            end
            if not dualReports(batch,a.token) then batch.invalid=true end
        end
        if action==false or (batch.action and action~=batch.action) then batch.invalid=true end
        if action and not batch.invalid then
            local latest=action.second and action.second.high or action.first.high
            if latest>GetTime() then
                a.pair,batch.action,action.periodicPair=batch,action,batch
                if b then b.pair=batch end
                if c then c.pair=batch end
                C_Timer.After(latest-GetTime(),resolve)
                return
            end
            slots[#slots+1]=action.first
            if action.second then slots[#slots+1]=action.second end
        end
        if recovering and (action or #batch~=2 or not dualReports(batch,a.token)
            or not (sa.high<sb.low or sb.high<sa.low)) then return end
        local established=b and i>1 and j>1
        if not assignReports(batch,slots,a.token,action or established) then
            if not b and not c then rememberContest(a,i,batch) end
            if H.SupportEvent then H.SupportEvent('ambiguous') end -- beta-only
            return
        end
        if recovering then
            if math.abs(sa.hit.at-(a.start+i*a.period))>.04 or math.abs(sb.hit.at-(b.start+j*b.period))>.04 then return end
            a.recovered,b.recovered=true,true
        end
        if action then self.confirmDirect(action) end
        a.hit=sa.hit
        self:Finish(a,false)
        if b then
            b.hit=sb.hit
            self:Finish(b,false)
        end
        if sc and sc.hit then
            c.hit=sc.hit
            self:Finish(c,false)
        end
    end
    C_Timer.After(math.max(0,math.max(sa.deadline,sb and sb.deadline or 0,sc and sc.high or 0)-now),resolve)
    return true
end
function Tracker:Impact(plate,unit,enemy,kind,amount,crit,school)
    if not kind or kind=='heal' then return false end
    local now=GetTime()
    if enemy then self:CheckAuras(unit,plate,kind,school,now) end
    local list=self.plates[plate]
    if not list then return false end
    local match,index,partial,other,second,third,thirdIndex,contested,projectile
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
        local last=dot.shortEnd and kind=='hit' and endTime+endpointEpsilon>=dot.shortEnd
            and dot.matched==dot.shortIndex-1 and (dot.shortIndex==2 or dot.previousMatched==dot.shortIndex-2)
            and math.abs(now-dot.shortEnd)<=.04
        if last then i=dot.shortIndex end
        local applicationAvoid=i==0 and kind=='avoid' and not dot.rule.direct and not dot.owned and not dot.observedOnly
            and ((not school and not dot.estimated) or matchingSchool)
        if dot.launch then
            -- A known launch replaces that channel's immediate tick model.
            -- One WOUND cannot also fill the following bar tick.
            if enemy and kind=='hit' and school==dot.rule.school and not dot.launch.settled
                and now<=dot.launch.deadline then
                if projectile then projectile.launch.invalid,dot.launch.invalid=true,true end
                projectile=dot
            end
        elseif not dot.inFlight and not dot.unverified and (inWindow or last)
            and (applicationAvoid or (i>0 and kind=='hit' and matchingSchool))
            and stillChanneling(self,dot,now) then
            if not match then match,index,partial=dot,i,last
            elseif not other then other,second,partial=dot,i,partial or last
            elseif not third then third,thirdIndex,partial=dot,i,partial or last
            else
                contested=true
                dot.hit,dot.pair=nil,nil
            end
        end
    end
    if projectile then
        if not match then return projectileImpact(self,projectile,unit,now,amount,crit,school) end
        projectile.launch.invalid=true
    end
    if not match then return false end
    if other then
        if not contested and kind=='hit' then
            if third then
                if match.rule.channel then match,index,third,thirdIndex=third,thirdIndex,match,index
                elseif other.rule.channel then other,second,third,thirdIndex=third,thirdIndex,other,second end
                if not partial and third.rule.channel
                    and reserveBatch(self,list,match,index,other,second,unit,now,amount,crit,school,third,thirdIndex) then return true end
            elseif match.rule.channel or other.rule.channel then
                if other.rule.channel then match,index,other,second=other,second,match,index end
                local batch=other.pair
                local queued=other.index==second and other.hit
                local strike=not partial and not batch and queued and queued.at<now and match.observedOnly
                    and index==match.ticks and now<match.expires and self.directAction
                    and self.directAction(other,queued.at,now)
                if (batch and batch.batch and match.pair==batch)
                    or (strike and strike.at>queued.at and not strike.second) then
                    if reserveBatch(self,list,other,second,nil,nil,unit,now,amount,crit,school,match,index) then return true end
                elseif pairedImpact(self,list,match,index,other,second,unit,now,amount,crit,school,partial) then return true end
            elseif reserveBatch(self,list,match,index,other,second,unit,now,amount,crit,school) then return true end
        end
        if third then third.hit,third.pair=nil,nil end
        match.hit,other.hit,match.pair,other.pair=nil,nil,nil,nil
        if H.SupportEvent then H.SupportEvent('ambiguous') end -- beta-only
        return true
    end
    local dot=match
    if dot.pair then
        if dot.index==index then
            collectBatch(self,dot,unit,now,amount,crit,school)
            return true
        end
        dot.pair=nil
    end
    -- A new occupant of the frame is not an alias for the bound plate.
    if unit~='target' and dot.token and unit~=dot.token then dot.hit=nil; return true end
    local report=unit=='target' and 'targetReport' or 'plateReport'
    if dot.index==index then
        if dot.hit and (dot[report] or now~=dot.hit.at) then
            if kind=='hit' and self.directAction
                and reserveBatch(self,list,dot,index,nil,nil,unit,now,amount,crit,school) then return true end
            dot.hit=nil
            if H.SupportEvent then H.SupportEvent('ambiguous') end -- beta-only
        end
        if dot.hit and unit=='target' and not dot.targetReport then dot.hit.amount,dot.hit.crit=amount,crit end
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
        if self.plates[plate]~=list or dot.index~=index or not dot.hit then return end
        local current=list[key]
        if current~=dot then
            if not current or current.pendingLast~=dot.hit then return end
            current.pendingLast=nil
        end
        if dot.token and self.token(plate)~=dot.token then dot.hit=nil; return end
        self:Finish(dot,false)
    end)
    return true
end
