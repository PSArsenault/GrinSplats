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
-- The cloud launcher (12766) is not the damaging aura. The same
-- recipient can have multiple players' clouds. Only a public, timed
-- aura with the exact child ID and player source can bind a tick.
local itemTicks={[1300240]={school=8,period=2,duration=20,auraOnly=true}}
local function timing(spell)
    if type(H.Plain(spell))~='number' then return end
    local rule=H.periodicSpells[spell] or itemTicks[spell]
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
        return nil,nil,true,'absent'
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
function Tracker:CancelSpread()
    self.shortPair=nil
    self.spreads=nil
    self.spreadEpoch=(self.spreadEpoch or 0)+1
end
function Tracker:Clear()
    self:CancelSpread()
    self.rejected=nil
    self.plates,self.recent,self.channel,self.channelCast={},{},nil,nil
    self.cadence,self.startHint=nil,nil
end
-- Native text may have already displayed an impact that's waiting for the
-- ambiguity window to close. Keep its index consumed and drop its pending hit.
function Tracker:Pause()
    self:CancelSpread()
    self.rejected=nil
    self.channelCast,self.startHint=nil,nil
    for _,list in pairs(self.plates) do
        for _,dot in pairs(list) do
            dot.hit,dot.pair,dot.pendingLast=nil,nil,nil
            dot.clockFrame,dot.clockPair,dot.clockProof,dot.tailReady=nil,nil,nil,nil
            if dot.openingRestart then dot.openingRestart.invalid=true end
            dot.gapChecked=nil
            dot.contested,dot.nearby=nil,nil
            dot.channelContest,dot.earlyFirst,dot.earlyCadence=nil,nil,nil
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
-- A cleave, proc or transfer may apply a different spell than the cast.
-- A public player-owned addition is a lookup hint only. CheckAuras still
-- requires that exact rank, caster and a readable clock at the wound.
function Tracker:AddedAuras(update,unit)
    if not issecretvalue or not canaccesstable or not C_Secrets or not C_Secrets.ShouldAurasBeSecret
        or not C_Secrets.ShouldSpellAuraBeSecret or H.Plain(C_Secrets.ShouldAurasBeSecret())~=false
        or type(H.Plain(update))~='table' or H.Plain(canaccesstable(update))~=true then return end
    local added=H.Plain(update.addedAuras)
    if type(added)~='table' or H.Plain(canaccesstable(added))~=true then return end
    for i=1,math.min(#added,32) do
        local aura=H.Plain(added[i])
        if type(aura)=='table' and H.Plain(canaccesstable(aura))==true then
            local id=H.Plain(aura.spellId)
            if type(id)=='number' and not (H.groundDamageSpells and H.groundDamageSpells[id])
                and H.Plain(C_Secrets.ShouldSpellAuraBeSecret(id))==false
                and H.Plain(aura.isHarmful)==true and H.Plain(aura.sourceUnit)=='player'
                and H.Plain(UnitCanAttack('player',unit))==true then
                local rule=H.periodicSpells[id]
                if rule then
                    if not rule.channel then self:Remember(id) end
                else
                    -- Unknown ranks need a timed public aura before even
                    -- consulting the cached, explicit spell description.
                    local expires=H.Plain(aura.expirationTime)
                    local now=GetTime()
                    if type(expires)=='number' and expires>now and expires<=now+120
                        and H.Plain(aura.timeMod)==1 and timing(id) then
                        self.recent[id]=math.max(self.recent[id] or 0,expires+tolerance)
                    end
                end
            end
        end
    end
end
function Tracker:HasCandidates(plate)
    return self.plates[plate]~=nil or next(self.recent)~=nil or self.spreads~=nil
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
                if self.shortPair and self.shortPair.dot==dot then self.shortPair=nil end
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
-- UNIT_COMBAT has no attacker. A readable immune/resist may veto an
-- estimated application, never establish ownership. Keep other enemies
-- and schools from overwriting that evidence in a busy combat frame.
local function rejectedApplication(self,dot,now)
    local prior=self.rejected and self.rejected[dot.token]
    if not prior or prior.plate~=dot.plate or not dot.estimated or dot.owned
        or dot.rule.direct or dot.rule.channel or not H.UsePartyMatching() then return false end
    -- With no usable school, only the exact application frame qualifies.
    if prior.unknown==dot.start then return true end
    for school,at in pairs(prior.schools) do
        if now-at<=.055 and H.SchoolMatches(dot.rule.school,school) then return true end
    end
    return false
end
-- Return true when the application has no direct damage component. A hybrid
-- (e.g. Immolate) still opens a separate direct-hit window for its first hit.
function Tracker:Bind(plate,spell,castID,estimated,barID)
    local rule=timing(spell)
    if not rule or not plate then return false end
    if rule.channel then
        castID,barID=H.Plain(castID),H.Plain(barID)
        local hint=self.startHint
        self.startHint=nil
        if type(castID)=='string' and (not self.channel or self.channel.id~=castID)
            and not (self.channel and self.channel.spell==spell and self.channel.barID and self.channel.barID==barID) then
            local binding={plate=plate,token=self.token(plate),spell=spell,id=castID,at=GetTime(),
                estimated=estimated,barID=barID}
            -- Pushback can shift the entire displayed bar before the next
            -- frame. Keep the original clock only with a same-frame player
            -- START and a successful targeted cast, never from START alone.
            if hint and hint.at==binding.at and hint.spell==spell and binding.token and not rule.auraOnly
                and (not barID or barID==hint.barID) and not self.channel and not self.channelCast then
                local start,finish,observed=H.PlayerChannelBar(spell,hint.barID)
                if observed==hint.barID and start and math.abs(start-binding.at)<=.040001 and finish>binding.at then
                    hint.start,hint.finish=start,finish
                    binding.opening=hint
                end
            end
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
        -- A public resist/immune can reach UNIT_COMBAT before the matching
        -- SUCCEEDED. It cannot establish an ongoing debuff on this target.
        if rejectedApplication(self,dot,now) then
            dot.stop=now
        end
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
local function playerBar(spell,barID,requireEmptyID)
    if not UnitChannelInfo then return end
    if C_Secrets and C_Secrets.ShouldUnitSpellCastBeSecret
        and H.Plain(C_Secrets.ShouldUnitSpellCastBeSecret('player',spell))~=false then
        if H.SupportEvent then H.SupportEvent('barRestricted',spell) end -- beta-only
        return
    end
    local _,_,_,from,to,_,_,current,_,_,observed=UnitChannelInfo('player')
    local empty=not (issecretvalue and (issecretvalue(from) or issecretvalue(to) or issecretvalue(current)))
        and from==nil and to==nil and current==nil
        and (not requireEmptyID or (not (issecretvalue and issecretvalue(observed)) and observed==nil))
    from,to,current,observed=H.Plain(from),H.Plain(to),H.Plain(current),H.Plain(observed)
    if type(current)~='number' or type(from)~='number' or type(to)~='number' or to<=from then
        if H.SupportEvent then H.SupportEvent('barMissing',spell) end -- beta-only
        return nil,'no readable bar',nil,empty
    end
    if current~=spell or (barID and observed and observed~=barID) then
        if H.SupportEvent then H.SupportEvent('barMismatch',spell) end -- beta-only
        return nil,current~=spell and 'different spell' or 'different bar'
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
    dot.restartStart,dot.restartEnd=nil,nil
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
-- An early pushback can move both displayed endpoints back together.
-- Require two public clocks and the exact event identity. A later bar
-- reading has to confirm the new pair before it can change a schedule.
local function readShortening(read,spell,barID)
    local now=GetTime()
    if not read or read.updatedAt or now<=read.at then return end
    local start,finish,observed=playerBar(spell,barID)
    if start and observed==barID and start<read.start-tolerance and finish>now
        and finish<read.finish and math.abs((read.start-start)-(read.finish-finish))<=.04 then
        read.updatedAt,read.updatedStart,read.updatedEnd=now,start,finish
        return read
    end
end
-- A channel may shorten or end early. Observe only this player's public casting
-- bar, bind once to the validated cast recipient, and discard the interrupted tail.
function Tracker:Channel(event,id,spell,plate,estimated,barID)
    id,spell,barID=H.Plain(id),H.Plain(spell),H.Plain(barID)
    local active,binding=self.channel,self.channelCast
    if event~='observe' then
        local previous=self.startHint
        self.startHint=nil
        if event=='UNIT_SPELLCAST_CHANNEL_START' and not active and not binding and id==nil
            and type(spell)=='number' and barID and H.periodicSpells[spell] and H.periodicSpells[spell].channel then
            local now=GetTime()
            self.startHint={at=now,barID=barID,spell=(not previous or previous.at~=now) and spell}
        end
        if binding and binding.opening then
            local hint=binding.opening
            binding.opening=nil
            if not active and event=='UNIT_SPELLCAST_CHANNEL_UPDATE'
                and (not id or id==binding.id) and spell==binding.spell and barID==hint.barID
                and GetTime()-binding.at<=.080001 and self.token(binding.plate)==binding.token then
                binding.opening=readShortening(hint,spell,barID)
            end
        end
    end
    -- A second START can lack a cast GUID. It is not itself a new binding
    -- or a tick. Keep the public event ID only until the next bar check.
    if active and active.dot.observedOnly then
        local dot=active.dot
        if dot.openingRestart then dot.openingRestart.invalid=true end
        if event=='UNIT_SPELLCAST_CHANNEL_UPDATE' and dot.restartRead then
            local read=dot.restartRead
            -- The new ID had to show exactly the original spell and
            -- clocks at START, before this same-ID shortening.
            if not read.invalid and not read.updatedAt and not binding and not dot.index and not dot.stop and not dot.barStoppedAt
                and id==nil and spell==dot.spell and barID==dot.restartID
                and read.start==dot.start and read.finish==dot.expires and GetTime()<dot.start+dot.period
                and dot.token and self.token(dot.plate)==dot.token then
                read.invalid=not readShortening(read,spell,barID)
            else read.invalid=true end
        end
        if dot.gapChecked and (event=='UNIT_SPELLCAST_CHANNEL_START' or event=='UNIT_SPELLCAST_CHANNEL_UPDATE') then
            dot.gapChecked,dot.tailReady=nil,nil
        end
        if event=='UNIT_SPELLCAST_CHANNEL_START' or event=='UNIT_SPELLCAST_CHANNEL_STOP' then
            dot.restartID=nil
            dot.restartRead=nil
        end
        if event=='UNIT_SPELLCAST_CHANNEL_START' and id==nil and spell==dot.spell
            and barID and dot.barID and barID~=dot.barID and not dot.reidentified
            and not binding and not dot.child and GetTime()>dot.start and GetTime()<(dot.stop or dot.expires) then
            dot.restartID=barID
            -- Some replacement bars round the two ends independently.
            -- Take one extra public reading here, only on a replacement
            -- START. Later evidence must agree on both clocks and the ID.
            local now=GetTime()
            if not dot.barStoppedAt and now>dot.start+.025 and dot.token and self.token(dot.plate)==dot.token then
                local start,finish,observed=playerBar(spell,barID)
                if observed==barID and start and start<now and finish>now then
                    dot.restartRead={at=now,start=start,finish=finish}
                end
            end
        end
    end
    if type(id)~='string' or type(spell)~='number' then
        -- A recovered player channel can send STOP without a cast GUID.
        -- Keep an exact spell and bar match as negative evidence for
        -- late tails. The original timestamp protects already queued hits.
        if event=='UNIT_SPELLCAST_CHANNEL_STOP' and id==nil and active and active.dot.observedOnly
            and barID and barID==active.barID and spell==active.spell and not active.dot.child then
            local dot=active.dot
            dot.barStoppedAt=dot.barStoppedAt or GetTime()
            return
        end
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
    -- A second public reading must agree exactly with the early UPDATE.
    -- Keep the recovered channel's normal narrow wound and ownership checks.
    local opening=event=='observe' and pending and not active and binding.opening
    if opening and observed==opening.barID and start==opening.updatedStart and expires==opening.updatedEnd
        and expires>GetTime() then
        start,expires=opening.start,opening.finish
    else opening=nil end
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
    if active then
        active.dot.stop=math.min(GetTime(),active.dot.stop or active.dot.expires)
    end
    local previous=self.plates[plate] and self.plates[plate][family(spell,rule)]
    local dot=self:Attach(plate,spell,rule,start,expires,(expires-start)/baseTicks,false)
    dot.estimated=estimated
    dot.observedOnly=event=='observe'
    dot.barID,dot.ticks=observed or barID,baseTicks
    dot.child=H.channelChildren and H.channelChildren[spell]
    -- A recast can replace the old bar while its last wound is settling.
    if previous and previous.observedOnly and previous.hit and previous.barID and dot.barID
        and previous.barID~=dot.barID and previous.token and previous.token==dot.token
        and previous.targetReport and previous.plateReport and previous.hit.at<=start
        and previous.index>1 and previous.matched==previous.index-1 then
        local endpoint=previous.shortEnd or previous.expires
        if previous.index==(previous.shortIndex or previous.ticks)
            and start>=endpoint and (previous.stop or previous.expires)+endpointEpsilon>=endpoint then
            dot.pendingLast=previous.hit
        elseif H.UsePartyMatching() and previous.spell==spell and dot.observedOnly
            and not previous.shortEnd and not previous.child and not previous.pair
            and previous.index<previous.ticks and previous.hit.school==rule.school
            and start-previous.hit.at<=.016001 and (previous.stop or start)>=previous.hit.at
            and math.abs(previous.hit.at-previous.start-previous.index*previous.period)<=.016001 then
            -- Keep the original timer and original aliases. A second
            -- wound before settlement still vetoes this nonfinal tick.
            dot.pendingLast=previous.hit
            previous.hit.recast=true
        end
    end
    if H.SupportEvent then H.SupportEvent('barMs',math.floor((expires-start)*1000+.5)) end -- beta-only
    self.channel,self.channelCast={id=id,spell=spell,barID=dot.barID,dot=dot},nil
    if opening then
        reviseChannel(self,dot,opening.updatedStart,opening.updatedEnd,observed)
    end
    return true
end

-- A recovered channel may end early without a usable STOP. Check once,
-- just before the last tick, while a full-length public bar would still
-- exist. At the endpoint itself even a natural ending has no visible bar.
local function watchChannelEnd(self,dot)
    if not dot.observedOnly or not dot.barID or not dot.estimated or not H.UsePartyMatching()
        or dot.stop or (dot.index~=dot.ticks-1 and not dot.clockProof) or dot.tailCheck or dot.child then return end
    local delay=dot.expires-.12-GetTime()
    if delay<=0 then return end
    dot.tailCheck=true
    C_Timer.After(delay,function()
        local now=GetTime()
        if not self.channel or self.channel.dot~=dot or dot.stop or now>=dot.expires-.06
            or (dot.index~=dot.ticks-1 and not dot.clockProof) or self.token(dot.plate)~=dot.token then
            return
        end
        local start,finish,identity,empty=playerBar(dot.spell,dot.barID)
        if empty or finish=='different bar' or finish=='different spell'
            or (start and identity==dot.barID and finish<=now) then
            dot.stop=now
            self.channel=nil
        elseif dot.clockProof and not dot.shortEnd and start==dot.start and finish==dot.expires
            and identity==dot.barID then
            if (dot.matched or 0)<dot.ticks-2 then
                dot.tailReady=true
            elseif dot.matched==dot.ticks-2 and not dot.hit and not dot.pair
                and not dot.barStoppedAt and not dot.reidentified and not dot.restartID and not self.channelCast then
                -- One confirmed tick followed by a disputed one. Preserve
                -- the normal bar check until it actually disappears.
                dot.gapChecked=true
            end
        end
    end)
end
-- A fresh, on-time tick on this recipient gives us an independent
-- reference for an overlapping debuff. Without it, keep the normal
-- latency allowance, including a previously learned clock adjustment.
local function conflictsWithCadence(self,dot,at)
    local clock=self.cadence and self.cadence.debuff
    if clock and clock.offset and at-clock.last<=12 then return false end
    local list=self.plates[dot.plate]
    if not list then return false end
    for _,other in pairs(list) do
        if other~=dot and other.token==dot.token and other.rule.school==dot.rule.school
            and other.onTime and not other.stop and not other.unverified
            and other.onTime>=dot.start and at>=other.onTime and at-other.onTime<=other.period then
            return true
        end
    end
    return false
end
function Tracker:Finish(dot,removed)
    if dot.hit then
        local hit=dot.hit
        dot.hit=nil
        if hit.kind=='hit' and self.foreignKill and self.foreignKill(hit) then
            return
        end
        -- The last slot already had competing reports near the expected
        -- tick. A plate-only killing blow on that former target cannot
        -- restart the estimate when its source is unknown and it arrives
        -- early against both the cast and the last matched tick.
        if dot.estimated and not dot.owned and not dot.rule.channel and not hit.paired
            and dot.nearby and dot.contested==dot.index-1 and dot.matched==dot.index-2
            and dot.onTime and hit.at<dot.start+dot.index*dot.period-.016001
            and hit.at<dot.onTime+2*dot.period-.016001
            and dot.plateReport and not dot.targetReport and hit.kind=='hit'
            and H.UsePartyMatching() and self.uncertainDeath and self.uncertainDeath(hit) then
            return
        end
        -- Two complete early reports can straddle the channel window.
        -- Neither is reliable if both agree with the last measured tick.
        if dot.observedOnly and dot.estimated and dot.barID and not dot.child and not dot.shortEnd
            and hit.kind=='hit' and not hit.paired and not hit.partial and not hit.tail
            and dot.targetReport and dot.plateReport and H.UsePartyMatching() then
            if dot.earlyPlate and dot.earlyPlate==dot.earlyTarget and dot.lastChannelHit
                and dot.matched==dot.index-1 and dot.index<dot.ticks
                and dot.earlyPlate<hit.at and hit.at-dot.earlyPlate<=.040001
                and hit.at<dot.start+dot.index*dot.period
                and math.abs(hit.at-dot.lastChannelHit-dot.period)<=.025001
                and math.abs(dot.earlyPlate-dot.lastChannelHit-dot.period)<=.025001 then
                return
            end
            dot.lastChannelHit=hit.at
        end
        -- Two earlier impacts already followed this channel's cadence.
        -- A late, unpaired second tick cannot establish it on its own.
        if dot.earlyCadence and dot.index==2 and not dot.matched and not hit.paired and not hit.partial
            and hit.at>dot.start+2*dot.period+.016001 then
            return
        end
        -- Settle competing reports first. Releasing this wound earlier
        -- would let an overlapping effect claim it instead. Only veto a
        -- final wound clearly after an early stop for this exact bar.
        if dot.barStoppedAt and dot.observedOnly and dot.barID and dot.estimated and not dot.child
            and dot.index==dot.ticks and not dot.shortEnd and not hit.paired and not hit.partial and not hit.tail
            and dot.barStoppedAt+.016001<dot.expires and hit.at>dot.expires+.016001
            and hit.at>dot.barStoppedAt+.040001
            and H.UsePartyMatching() then
            return
        end
        if hit.tail then
            if removed or not dot.tailReady or not dot.targetReport or not dot.plateReport
                or dot.shortEnd or dot.pair or hit.paired or (dot.stop and dot.stop<dot.expires-.016001)
                or (dot.barStoppedAt and hit.at>dot.barStoppedAt+.016001)
                or (dot.gapChecked and self.directAction and self.directAction(dot,hit.at,hit.at)~=nil)
                or math.abs(hit.at-dot.expires)>.016001 then
                return
            end
        end
        -- Keep a questionable opening report out of other cast slots
        -- until settlement so a rival proc cannot displace a real hit.
        if dot.index==1 and dot.estimated and not dot.owned and not dot.rule.channel
            and H.UsePartyMatching() and hit.at<dot.start+dot.period-.10
            and conflictsWithCadence(self,dot,hit.at) then
            return
        end
        if hit.partial and (not dot.shortEnd or dot.shortIndex~=dot.index
            or (dot.stop or dot.expires)+endpointEpsilon<dot.shortEnd) then
            return
        end
        -- A single school match on a disappearing group target is weak
        -- evidence. An owned aura or a bound spell with two preceding
        -- consecutive ticks can also use the retained live attachment.
        hit.established=dot.owned or (dot.bound and not dot.estimated and not dot.observedOnly
            and dot.index>=3 and dot.matched==dot.index-1 and dot.previousMatched==dot.index-2)
        dot.previousMatched,dot.matched=dot.matched,dot.index
        if H.groupKey=='useSolo' and not dot.rule.channel then
            dot.soloTimely=hit.kind=='hit' and not hit.paired and math.abs(hit.at-dot.start-dot.index*dot.period)<=.025001 and hit.at
        end
        if not dot.rule.channel and not removed and not hit.paired and not dot.recovered
            and dot.index>0 and hit.kind=='hit' and type(hit.at)=='number' and (H.UsePartyMatching() or dot.owned) then
            local previous=dot.onTime
            dot.onTime=math.abs(hit.at-dot.start-dot.index*dot.period)<=.04 and hit.at or nil
            if dot.index==1 and dot.estimated then
                dot.openingPair=dot.targetReport and dot.plateReport and hit.school==dot.rule.school
            end
            if dot.owned and dot.onTime and previous and dot.previousMatched==dot.index-1
                and self.spreadAllowed and math.abs(hit.at-previous-dot.period)<=.04 then
                self:WatchShortPair(dot,previous)
            end
        end
        if dot.rule.channel and not removed then watchChannelEnd(self,dot) end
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
    local short=self.shortPair
    if short and (short.dot.token==token or short.dot.plate==plate) then self.shortPair=nil end
    if self.rejected then
        for unit,prior in pairs(self.rejected) do
            if unit==token or prior.plate==plate then self.rejected[unit]=nil end
        end
    end
    if self.spreads then
        for s in pairs(self.spreads) do
            if (s.first and (s.first.token==token or s.first.plate==plate))
                or (s.second and (s.second.token==token or s.second.plate==plate)) then
                self.spreads[s]=nil
            end
        end
        if not next(self.spreads) then self.spreads=nil end
    end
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
    local explicit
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
                local start,expires,read,reason=ownedAura(unit,spell,now)
                if dot and dot.owned then dot.publicAt=read and now or nil end
                if read and self.spreads then
                    for s in pairs(self.spreads) do
                        if s.family==key then explicit=true end
                    end
                end
                if start then
                    self.recent[spell]=math.max(deadline,expires+tolerance)
                    -- A timed aura from the player outranks an anonymous
                    -- avoid, even if its clock equals the rejected estimate.
                    if not dot or dot.stop or math.abs(dot.start-start)>.02 then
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
                    if reason~='absent' or (not dead and not finishing) then
                        list[key]=nil
                        if not next(list) then self.plates[plate]=nil end
                    end
                end
            end
        end
    end
    return explicit
end
local function loseChannel(self,dot,now)
    self.channel=nil
    dot.stop,dot.hit,dot.shortEnd=now,nil,nil
    dot.openingRestart,dot.restartID,dot.restartRead=nil,nil,nil
    return false
end
-- A recovered cast might also lack a matching STOP. Require the same
-- public bar at each prospective tick before the natural endpoint.
local function stillChanneling(self,dot,now,i,unit,school)
    if not dot.observedOnly then return true end
    if dot.openingRestart then return false end
    local endpoint=dot.shortEnd or dot.expires
    if now>=endpoint-.04 and dot.matched and dot.matched>=(dot.shortIndex or dot.ticks)-1 then
        return true
    end
    if not self.channel or self.channel.dot~=dot then return false end
    local start,expires,observed,empty=playerBar(dot.spell,nil,dot.gapChecked)
    if start and dot.barID and observed and dot.barID~=observed then
        -- BRD clocks move together. Two UBRS replacements also rounded
        -- the start back one ms while extending the end by up to seven.
        -- Require the new START identity and pin both readings thereafter.
        local unchanged=start==(dot.barStart or dot.start) and expires==(dot.stop or dot.expires)
        local from,to=start-dot.start,expires-dot.expires
        local shifted=not dot.stop and not dot.barStoppedAt and (
            (from*to>0 and math.abs(from)<=.016001 and math.abs(to)<=.016001 and math.abs(to-from)<=.005001)
            or (from<0 and from>=-.001001 and to>0 and to<=.007001))
        local read=dot.restartRead
        -- A replacement START and the first impact can share a frame.
        -- Reserve only an isolated opening wound. The second independent
        -- reading must still happen on a later frame, before settlement.
        if not shifted and read and read.at==now and read.start==start and read.finish==expires
            and dot.restartID==observed and not self.channelCast and not dot.stop and not dot.barStoppedAt
            and from<0 and from>=-.005001 and to>0 and to-from<=.008001
            and i==1 and not dot.index and not dot.pair and dot.ticks>=2 and dot.estimated
            and math.abs(now-dot.start-dot.period)<=.016001 and school==dot.rule.school
            and (unit=='target' or unit==dot.token) and H.UsePartyMatching() then
            dot.openingRestart=read
            return false
        end
        if not unchanged and not shifted and read and now>read.at and not dot.barStoppedAt
            and read.start==start and read.finish==expires and math.abs(from)<=.025001 then
            -- A pushback can reset the displayed start to the original
            -- cast. Compare its end with the accepted *short* deadline.
            -- Never extend the schedule or claim another partial tick.
            if dot.stop then
                shifted=dot.shortEnd==dot.stop and math.abs(expires-dot.stop)<=.016001
            else
                shifted=math.abs(to)<=.025001 and math.abs(to-from)<=.012001
            end
        end
        local shorter=read and not read.invalid and read.updatedAt and now>read.updatedAt
            and start==read.updatedStart and expires==read.updatedEnd and not dot.stop and not dot.barStoppedAt
            and i==1 and not dot.index and not dot.pair and math.abs(now-dot.start-dot.period)<=.016001
            and school==dot.rule.school and (unit=='target' or unit==dot.token)
        local stable=(unchanged or shifted or shorter) and dot.restartID==observed and not self.channelCast
            and now<expires and now<(dot.stop or dot.expires) and dot.token and self.token(dot.plate)==dot.token
        if stable then
            dot.barID,self.channel.barID,dot.reidentified=observed,observed,true
            if shorter then
                if not reviseChannel(self,dot,start,expires,observed) then return loseChannel(self,dot,now) end
            else
                if shifted then dot.restartStart,dot.restartEnd=start,expires end
            end
        else
            start,expires,observed=nil,'different bar',nil
        end
    end
    dot.restartID,dot.restartRead=nil,nil
    -- Pin the replacement exactly until a verified UPDATE shortens it.
    -- The original start, period and expiration still govern every tick.
    if start and dot.restartStart then
        if start==dot.restartStart and expires==dot.restartEnd and observed==dot.barID then
            start=dot.barStart or dot.start
        else
            start,expires=nil,'different bar'
        end
    end
    if start and start==(dot.barStart or dot.start) and expires>=now-.04
        and (start==dot.start or observed==dot.barID) then
        -- Overlapping effects may hide one or both prior ticks. Keep
        -- timing evidence only, without awarding any disputed reports.
        if dot.estimated and dot.barID and observed==dot.barID and not dot.child
            and not dot.shortEnd and dot.ticks>=3 and i>=dot.ticks-2 and i<dot.ticks
            and school==dot.rule.school and (unit=='target' or unit==dot.token)
            and math.abs(now-start-i*dot.period)<=.016001 then
            if dot.clockFrame~=now then
                dot.clockFrame,dot.clockUnit=now,unit
            elseif dot.clockUnit~=unit and dot.clockUnit then
                dot.clockUnit=nil
                if i==dot.ticks-2 then dot.clockPair=true
                elseif dot.clockPair and not dot.clockProof then
                    dot.clockProof=true
                    watchChannelEnd(self,dot)
                end
            end
        end
        return true
    end
    -- At natural expiry an explicitly empty bar can corroborate neither
    -- source nor amount. Only reserve an independent, two-stream wound
    -- after a successful pre-end check and two precise earlier clocks.
    if empty and dot.gapChecked and i==dot.ticks and dot.index~=i and not dot.hit and not dot.pair
        and not dot.stop and not self.channelCast and not dot.barStoppedAt
        and now+endpointEpsilon>=dot.expires and now<=dot.expires+.016001
        and school==dot.rule.school and (unit=='target' or unit==dot.token) then
        dot.tailReady=true
        return false
    end
    return loseChannel(self,dot,now)
end
-- Keep this provisional channel out of the normal overlap and direct
-- matching paths. A second wound or any channel event vetoes the hold.
local function openingImpact(self,dot,unit,now,amount,crit,school,contested)
    local read=dot.openingRestart
    local report=unit=='target' and 'targetReport' or 'plateReport'
    if contested or read.invalid or now~=read.at or dot[report] or school~=dot.rule.school
        or (unit~='target' and unit~=dot.token) or self.token(dot.plate)~=dot.token or self.channelCast
        or (self.directAction and self.directAction(dot,now,now)~=nil) then
        return loseChannel(self,dot,now)
    end
    dot[report]=true
    if read.hit then
        local start,finish,id=playerBar(dot.spell,dot.restartID)
        if start~=read.start or finish~=read.finish or id~=dot.restartID then return loseChannel(self,dot,now) end
        if unit=='target' then read.hit.amount,read.hit.crit=amount,crit end
        return true
    end
    read.hit={at=now,kind='hit',amount=amount,crit=crit,school=school,plate=dot.plate,
        token=dot.token,position=self.position(dot.plate)}
    C_Timer.After(dot.start+dot.period+.04-now,function()
        if not self.channel or self.channel.dot~=dot or dot.openingRestart~=read then return end
        dot.openingRestart=nil
        local at=GetTime()
        local list=self.plates[dot.plate]
        local start,finish,id=playerBar(dot.spell,dot.restartID)
        if not read.invalid and not dot.stop and not dot.barStoppedAt and not self.channelCast
            and list and list[family(dot.spell,dot.rule)]==dot
            and at>read.at and at<dot.expires and at<read.at+.15 and H.UsePartyMatching()
            and dot.targetReport and dot.plateReport and self.token(dot.plate)==dot.token
            and start==read.start and finish==read.finish and id and id==dot.restartID
            and not (self.foreignKill and self.foreignKill(read.hit,true))
            and not (self.directAction and self.directAction(dot,read.at,read.at)~=nil) then
            dot.barID,self.channel.barID,dot.reidentified=id,id,true
            dot.restartStart,dot.restartEnd=start,finish
            dot.restartID,dot.restartRead=nil,nil
            dot.index,dot.hit=1,read.hit
            self:Finish(dot,false)
        else loseChannel(self,dot,read.at) end
    end)
    return true
end
local collectBatch
local function dualReports(batch,token)
    for _,hit in ipairs(batch) do
        if not (hit.target and hit[token]) then return false end
    end
    return true
end
local function seedBatch(batch,first,queued)
    first.target,first[queued.token],first.paired=queued.targetReport,queued.plateReport,true
    batch[1],batch.frame,batch.base=first,first.at,0
    batch.targets,batch.plates=first.target and 1 or 0,first[queued.token] and 1 or 0
    queued.hit=nil
end
-- Wait out both windows if a confirmed channel and debuff tick together.
-- Two impacts in a frame require two occurrences on BOTH streams.
-- Two recurring effects, three same-school reports. Keep only the
-- independently corroborated channel tick if the other two reports
-- compete around a distinct debuff deadline. Do not pick between them.
local function isolatedChannel(pair,a,i,b,j,ca,cb)
    if pair.invalid or #pair~=3 or not a.observedOnly or not a.barID
        or not a.estimated or not b.estimated or b.unverified or a.stop or b.stop
        or i<2 or i>=a.ticks or a.matched~=i-1 or j<2 or b.matched~=j-1
        or math.abs(ca-cb)<.015 then return end
    local only
    for _,hit in ipairs(pair) do
        if not hit.target or not hit[a.token] then return end
        local dc,db=math.abs(hit.at-ca),math.abs(hit.at-cb)
        if dc<=.016001 and dc+.008<db then
            if only then return end
            only=hit
        elseif dc<.025 or db>.04 or db+.008>=dc then return end
    end
    if not only then return end
    for _,hit in ipairs(pair) do
        if hit~=only and math.abs(hit.at-only.at)<.025 then return end
    end
    return only
end
local function soloPairAllowed(self,dot)
    if H.groupKey~='useSolo' or not GetInstanceInfo or not self.uncontested or not self.spreadAllowed then return false end
    if C_Secrets and C_Secrets.CanCompareUnitTokens
        and H.Plain(C_Secrets.CanCompareUnitTokens('target',dot.token))~=true then return false end
    local _,kind,_,_,_,_,_,id=GetInstanceInfo()
    id=H.Plain(id)
    return H.Plain(kind)=='party' and type(id)=='number' and id>0
        and H.Plain(UnitIsUnit('target',dot.token))==true
        and self.spreadAllowed(dot.plate,dot.token) and self.uncontested(dot.plate,dot.token)
end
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
    -- The previous three-way collision left a proven debuff one tick
    -- behind. Reopen only the next slot against a new observed channel.
    local continuation=i==1 and j>=3 and b.channelContest==j-1 and b.matched==j-2
        and (b.index==j-1 or (a.pair and a.pair==b.pair))
        and b.estimated and a.estimated and a.observedOnly and a.barID and not a.child
        and not a.stop and not b.stop and not partial and not a.shortEnd
        and a.spreadContest~=i and b.spreadContest~=j and math.abs(a.start+a.period-b.start-j*b.period)<=.025
    local strict=continuation or retry or firstDebuff or (i==1 and b.matched==j-1)
        or (i>1 and a.matched==i-1 and j>=3 and b.matched==j-2)
    local solo=H.groupKey=='useSolo'
    local separation=solo and math.abs(a.start+i*a.period-b.start-j*b.period)
    if solo and (not a.observedOnly or not a.barID or a.child or a.stop or a.unverified or b.stop or b.unverified
        or a.shortEnd or partial or b.rule.direct or b.inFlight or a.spreadContest==i or b.spreadContest==j
        or j<2 or b.matched~=j-1 or separation>.025001) then return false end
    if (not a.observedOnly and not a.barID) or b.rule.channel or (not solo and not H.UsePartyMatching())
        or (j<2 and not firstDebuff) or (not strict and (i<2 or a.matched~=i-1 or b.matched~=j-1))
        or a.rule.school~=school or b.rule.school~=school
        or not a.token or a.token~=b.token or a.token~=self.token(a.plate)
        or (unit~='target' and unit~=a.token) then return false end
    local pair=a.pair
    if not pair then
        if b.pair or (a.index==i and b.index==j) or (solo and not soloPairAllowed(self,a)) then return false end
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
        pair={channel=true,solo=solo}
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
            -- A solo channel and an established debuff can be 17-25 ms
            -- apart. Require both reports within 25 ms of their own
            -- clocks and put the earlier report on the earlier clock.
            local separated=solo and separation>.016001
            local soloRadius=separated and .025001 or .04
            if solo and (replaced or pair.invalid or #pair~=2 or not dualReports(pair,a.token)
                or a.unverified or b.unverified or a.spreadContest==i or b.spreadContest==j
                or (self.foreignKill and (self.foreignKill(one,true) or self.foreignKill(two,true)))
                or (a.stop and a.stop+endpointEpsilon<ca) or (a.barStoppedAt and a.barStoppedAt+.016001<ca)
                or not ((math.abs(one.at-ca)<=soloRadius and math.abs(two.at-cb)<=soloRadius)
                    or (math.abs(two.at-ca)<=soloRadius and math.abs(one.at-cb)<=soloRadius))
                or not soloPairAllowed(self,a)) then return end
            if continuation then
                -- Both independent clocks must be filled by complete
                -- reports. Only discard an extra clearly later impact.
                local third=pair[3]
                if pair.invalid or replaced or not two or a.stop or b.stop or a.unverified or b.unverified
                    or not self.channel or self.channel.dot~=a or self.channelCast
                    or a.spreadContest==i or b.spreadContest==j or not dualReports(pair,a.token)
                    or math.abs(one.at-ca)>.025 or math.abs(two.at-cb)>.025
                    or (third and third.at<math.max(two.at,ca,cb)+.05)
                    or (self.foreignKill and (self.foreignKill(one,true) or self.foreignKill(two,true))) then return end
            elseif pair[3] then
                local single=not partial and not replaced and isolatedChannel(pair,a,i,b,j,ca,cb)
                -- Remember the rejected slot, never an amount or a hit.
                if not pair.invalid and not partial and not replaced and not a.stop and not b.stop
                    and a.observedOnly and a.barID and not a.child and not a.shortEnd
                    and not a.unverified and not b.unverified and a.spreadContest~=i and b.spreadContest~=j
                    and b.estimated and b.matched==j-1 and b.onTime
                    and math.abs(b.onTime-b.start-(j-1)*b.period)<=.040001
                    and dualReports(pair,a.token) then b.channelContest=j end
                if single then
                    a.hit=single
                    self:Finish(a,false)
                end
                return
            end
            if pair.invalid or not two or b.unverified or
                not ((one.target and two.target) or (one[a.token] and two[a.token])) then
                if H.SupportEvent then H.SupportEvent('ambiguous') end -- beta-only
                return
            end
            local close=two.at-one.at<.01
            if partial and a.shortEnd~=ca then return end
            if (partial or retry) and (a.stop or a.expires)+endpointEpsilon<ca then return end
            if separated and cb<ca then one,two=two,one end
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
    if n>(batch.channel and 3 or 4) then batch.invalid=true; return end
    local hit=batch[n]
    if not hit then
        hit={at=now,kind='hit',school=school,plate=dot.plate,token=dot.token,
            position=self.position(dot.plate),paired=true}
        batch[n]=hit
    end
    -- Keep all target payloads together even when alias order differs.
    if unit=='target' or not hit.target then hit.amount,hit.crit=amount,crit end
    hit[unit]=true
    if not batch.soloDots and not batch.channel and not batch.action and self.directAction then
        local action=self.directAction(dot,batch[1].at,now,batch)
        if action then batch.action,action.periodicPair=action,batch end
    end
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
    -- Do not show the disputed second tick. An unambiguous opening and
    -- just one precise report in this batch can corroborate tick three.
    if i==2 and #batch==2 and near==1 and dot.matched==1 and dot.openingPair
        and not dot.rule.direct and not dot.rule.channel and not dot.owned and not dot.recovered
        and not dot.stop and not dot.inFlight and not batch.action and dot.spreadContest~=i
        and dot.onTime and math.abs(dot.onTime-dot.start-dot.period)<=.016001 then
        local da,db=math.abs(batch[1].at-due),math.abs(batch[2].at-due)
        dot.secondProof=math.min(da,db)<=.016001 and math.max(da,db)>.055
    end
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
-- A broad collision window can contain both our scheduled tick and
-- another player's proc. Never select by payload, ordering or proximity
-- alone. Require a proven clock and two complete, separated reports
-- with only one inside the narrow timing band. Never learn from a split.
local function isolatedTick(self,dot,i,batch)
    if batch.invalid or #batch~=2 or not dualReports(batch,dot.token)
        or dot.unverified or dot.child or dot.recovered or dot.inFlight or dot.stop
        or dot.pair or batch.action or dot.spreadContest==i or dot.plate~=batch[1].plate
        or batch[2].at-batch[1].at<(dot.rule.channel and .025 or .050) then return end
    local due=dot.start+i*dot.period
    if dot.rule.channel then
        if not dot.observedOnly or not dot.barID or dot.shortEnd
            or not self.channel or self.channel.dot~=dot or self.channelCast
            or i>=dot.ticks or (i>1 and dot.matched~=i-1) then return end
    elseif not dot.owned then
        local retry=i==3 and dot.secondProof and dot.matched==1 and dot.contested==2
        if not dot.estimated or not dot.onTime or (dot.matched~=i-1 and not retry) then return end
        -- Tick two has just one prior observation. It must itself have
        -- landed within the narrow band around the original cast clock.
        if i==2 then
            if not dot.openingPair or math.abs(dot.onTime-dot.start-dot.period)>.016001 then return end
        elseif not retry and (i<3 or dot.previousMatched~=i-2) then return end
    end
    local a,b=batch[1],batch[2]
    local da,db=math.abs(a.at-due),math.abs(b.at-due)
    if db<da then a,b,da,db=b,a,db,da end
    if da>.016001 or db<.025 or db-da<.016 then return end
    -- Until two previous ticks are confirmed, the rival must fall
    -- outside the entire normal estimate window, even after warmup.
    if (i==2 or (i==3 and dot.secondProof)) and not dot.rule.channel and not dot.owned and db<=estimateTolerance+endpointEpsilon then return end
    if self.foreignKill and self.foreignKill(a,true) then return end
    return a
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
    local solo=H.groupKey=='useSolo'
    -- A solo dungeon can have two separately established debuffs on
    -- the selected enemy. Require the exact clocks, then verify both
    -- target and plate streams at settlement. Never infer a third hit.
    if solo then
        if not b or c or not a.token or a.rule.channel or b.rule.channel or a.rule.direct or b.rule.direct
            or a.stop or b.stop or a.inFlight or b.inFlight or a.recovered or b.recovered
            or a.spreadContest==i or b.spreadContest==j or a.unverified or b.unverified
            or (i<1 or j<1 or (i==1 and j==1)) or (i>1 and a.matched~=i-1) or (j>1 and b.matched~=j-1)
            or math.abs(a.start+i*a.period-b.start-j*b.period)>.04
            or (not a.pair and not soloPairAllowed(self,a)) then return false end
    elseif not H.UsePartyMatching() then return false end
    if not a.token or self.token(a.plate)~=a.token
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
    local retry=not b and not c and i==3 and a.secondProof and a.matched==1 and a.contested==2
    local sa=tickSlot(self,a,i,now,recovering or retry)
    local channel=a.rule.channel and not b and not c and a.observedOnly and a.barID
        and not a.child and not a.shortEnd and i>0 and i<a.ticks and not a.stop
    if channel then
        sa=channelSlot(a,i)
        sa.deadline=sa.high
    end
    local sb=b and tickSlot(self,b,j,now,recovering)
    if not sa or (b and (not sb or (i==1 and j==1) or (a.index==i and b.index==j))) then return false end
    local sc
    if c then
        if not c.observedOnly or c.index==k or c.matched~=k-1 or k<2 or i<2 or (b and j<2) then return false end
        sc=channelSlot(c,k)
    end
    local batch={batch=true,third=c,channel=channel,soloDots=solo or nil}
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
        if batch.soloDots then
            if H.groupKey~='useSolo' or action~=nil or batch.invalid or #batch~=2 or not dualReports(batch,a.token)
                or a.stop or b.stop or a.spreadContest==i or b.spreadContest==j
                or (self.foreignKill and (self.foreignKill(batch[1],true) or self.foreignKill(batch[2],true)))
                or not soloPairAllowed(self,a) then return end
            local one,two=batch[1],batch[2]
            local ca,cb=a.start+i*a.period,b.start+j*b.period
            if cb<ca then one,two=two,one end
            if math.abs(one.at-ca)>.04 or math.abs(two.at-cb)>.04 then return end
            a.hit,b.hit=one,two
            self:Finish(a,false)
            self:Finish(b,false)
            return
        end
        -- Never allocate a contested channel slot to a pending strike.
        if (channel or retry) and action~=nil then return end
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
        -- A new DoT can start on the exact frame of another DoT's
        -- first confirmed tick. Require two distinct cast schedules
        -- and two complete echoes in the next shared frame.
        if b and not established and not c and not action and not recovering
            and ((i==2 and j==1) or (i==1 and j==2))
            and a.estimated and b.estimated and a.period==b.period
            and not a.rule.direct and not b.rule.direct and not a.stop and not b.stop
            and not a.recovered and not b.recovered and not a.inFlight and not b.inFlight
            and a.spreadContest~=i and b.spreadContest~=j and not batch.invalid
            and #batch==2 and batch[1].at==batch[2].at and dualReports(batch,a.token) then
            local older,newer=i==2 and a or b,i==2 and b or a
            established=older.matched==1 and older.openingPair and older.onTime==newer.start
                and math.abs(older.onTime-older.start-older.period)<=.016001
                and math.abs(batch[1].at-newer.start-newer.period)<=.016001
                and math.abs(batch[1].at-older.start-2*older.period)<=.016001
                and not (self.foreignKill and (self.foreignKill(batch[1],true) or self.foreignKill(batch[2],true)))
        end
        if not assignReports(batch,slots,a.token,action or established) then
            if not b and not c and not action then
                local single=isolatedTick(self,a,i,batch)
                if single then
                    if retry then a.recovered=true end
                    a.hit=single
                    self:Finish(a,false)
                    return
                end
            end
            if not channel and not b and not c then
                rememberContest(a,i,batch)
                if self.contestedShot and not action and not batch.invalid and #batch==2
                    and batch[1].at<batch[2].at and dualReports(batch,a.token) then
                    self.contestedShot(a,batch[1].at,batch[2].at)
                end
            end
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
-- Only Devouring Plague's generated rank family has evidence for this
-- particular on-death mechanic. The period and school come from the rule.
-- A coincident death of a Pain, bleed or channel target cannot seed it.
local spreadFamilies={[2944]={leech=true}}
local spreadSlack=.1
local expirySlack=.04
-- Only a witnessed sibling death can leave a solo recipient. With hidden
-- targets, retain its clock only after two full, heal-backed pairs.
local function provenSurvivor(s)
    return s.solo and s.repeated and not s.terminal and s.echoPairs and s.echoPairs>=2
end
-- After one confirmed pair and one witnessed death, the exact sibling
-- may corroborate a second transfer. This cannot show a survivor tick.
local function siblingWitness(s)
    return s.solo and s.index==2 and s.parentSchool and s.unknown=='unknownMember'
        and not s.uncertainPet and s.precise and not s.chained and not s.terminal and H.groupKey=='useParty'
end
-- A late death notification can shift the first pair. Require
-- two consecutive source ticks, or a party opener with three full
-- heal-backed pairs. Never move the deadline or infer a new target.
local function earlyPair(s,now,limit,allowProbe)
    return (s.established or (allowProbe and s.unproven and H.groupKey=='useParty')) and not s.chained and not s.terminal and not s.solo
        and (now<s.at-expirySlack or (s.shiftSchool and now<s.at)) and now>=s.at-(limit or estimateTolerance)
        and ((s.index==1 and s.at+2*s.period<=s.expires)
            or (s.earlyOffset and math.abs(now-s.at-s.earlyOffset)<=.016+endpointEpsilon))
end
-- A leeching pair can have two HEAL reports on the player in the same
-- frame as the two WOUNDs. This is corroboration only. Neither a heal nor
-- a timer can introduce a recipient. Do not inspect the amounts.
function Tracker:SpreadHeal(now,school)
    for s in pairs(self.spreads) do
        local mechanic=spreadFamilies[s.family]
        if mechanic and mechanic.leech and earlyPair(s,now,spreadSlack,true) then
            if earlyPair(s,now) then s.earlyHeal=true end
            if not s.earlyCount then s.earlyAt,s.earlySchool=now,school end
            if now~=s.earlyAt or school~=s.earlySchool or (school~=s.school and school~=1) then
                s.earlyConflict=true
            end
            s.earlyCount=(s.earlyCount or 0)+1
        elseif mechanic and mechanic.leech and not s.public and (not s.solo or provenSurvivor(s) or siblingWitness(s))
            and math.abs(now-s.at)<=expirySlack then
            if not s.healAt then s.healAt,s.healSchool=now,school end
            -- A split is never a same-frame echo. Remember the second
            -- timestamp only to check one heal per distinct wound frame.
            if s.heals==1 and s.splitSchool and school==s.splitSchool and school==s.healSchool then
                s.splitHealAt=now
            end
            if s.healAt~=now or s.healSchool~=school or (school~=s.school and school~=1) then
                s.healConflict=true
            end
            s.heals=(s.heals or 0)+1
        end
    end
end
local function cancelPair(self,s)
    if not self.spreads or not self.spreads[s] then return end
    if self.shortPair and self.shortPair.schedule==s then self.shortPair=nil end
    self.spreads[s]=nil
    if not next(self.spreads) then self.spreads=nil end
end
local function clearRecipient(self,s,plate,token,now)
    local list=self.plates[plate]
    local owned=s.public and s.public[plate]
    if s.public and (not owned or not list or list[s.family]~=owned or owned.unverified or owned.publicAt~=now
        or not owned.owned or owned.stop or owned.expires~=s.expires) then return false end
    if list then
        for key,dot in pairs(list) do
            if key==s.family and dot~=owned then return false end
            if dot~=owned and not (s.overlap and s.overlap.dot==dot) and H.SchoolMatches(dot.rule.school,s.school) then
                local i=math.floor((now-dot.start)/dot.period+.5)
                local slack,offset=tickWindow(self,dot,now)
                if dot.launch or dot.inFlight then return false end
                if (dot.shortEnd and math.abs(now-dot.shortEnd)<=tolerance)
                    or (i>0 and now<=(dot.stop or dot.expires)+tolerance
                    and math.abs(now-dot.start-i*dot.period-offset)<=slack) then return false end
            end
        end
    end
    local ok,why,targeted=self.spreadAllowed(plate,token,s.overlap and s.overlap.hit,s)
    if ok then return true end
    if why=='unknownMember' or why=='unknownOwnPet' or why=='unknownGroupPet' then
        -- Public copies already have two player-owned, rank-checked clocks.
        -- Inferred copies must stay paired and prove their cadence. Keep
        -- uncertainty sticky through settlement, even if targeting changes.
        if not s.public then
            if (s.solo and not provenSurvivor(s)
                and not (why=='unknownMember' and siblingWitness(s))) or (math.abs(now-s.at)>expirySlack
                and not (why=='unknownMember' and not targeted and earlyPair(s,now,nil,true))
                and not (why=='unknownGroupPet' and not targeted and not s.probe and s.source
                    and (s.index==1 or s.earlyLeech) and earlyPair(s,now,spreadSlack))) then return false,why end
            if why~='unknownMember' then s.uncertainPet=true end
            if not s.unknown or (s.unknown=='unknownMember' and s.uncertainPet) then s.unknown=why end
        end
        if not targeted then return true end
        why='groupTarget'
    end
    -- A teammate selecting ONE mob doesn't explain two simultaneous ticks
    -- on separate enemies. Never relax pet, projectile or area exclusions.
    if why~='groupTarget' or s.solo or s.probe or (s.unproven and s.index==2) then return false end
    if (s.targeted and s.targeted~=plate) or (s.previousTarget and s.previousTarget~=plate) then
        return false
    end
    s.targeted=plate
    return true
end
local function inherited(s,hit)
    return {plate=hit.plate,token=hit.token,spell=s.spell,rule=s.rule,start=s.last,
        period=s.period,expires=s.expires,matched=0,parent=s}
end
local function checkReport(self,s,hit)
    if not hit or not hit.report then return false end
    if self.token(hit.plate)~=hit.token then return false end
    if self.foreignKill and self.foreignKill(hit,s.overlap~=nil or s.recoverSchool~=nil
        or siblingWitness(s) or (s.witness and s.witness.witnessSchool~=nil) or s.heldSchool~=nil or s.shiftSchool~=nil
        or (s.second and s.second.at~=s.first.at)) then return false end
    return clearRecipient(self,s,hit.plate,hit.token,hit.at)
end
-- Only a complete, uncontested leech pair can bridge a frame boundary.
-- Keep the original schedule and both plate lifetimes. A split never
-- establishes another transfer, an expiry tick or a survivor on its own.
local function cleanLeechPair(s,a,b)
    return b and s.source and not s.chained and not s.terminal and not s.earlyOffset
        and not s.uncertainPet and not s.targeted and not s.busy and not s.overlap
        and not (a.alias and b.alias) and math.abs(a.at-s.at)<=expirySlack
        and math.abs(b.at-s.at)<=expirySlack
end
local function queuePair(self,s)
    local active=self.spreads or {}
    local count=0
    for other in pairs(active) do
        count=count+1
        if (s.terminal or other.terminal) and s.school==other.school
            and math.abs(s.at-other.at)<=spreadSlack+expirySlack then
            if other.terminal then cancelPair(self,other) end
            if s.terminal then return end
        end
    end
    if count>=4 then return end
    s.slack=s.terminal and expirySlack or spreadSlack
    active[s]=true
    self.spreads=active
    C_Timer.After(math.max(0,s.at+s.slack-GetTime()),s.settle)
end
-- A leech can transfer to just one nearby enemy. In a solo dungeon,
-- use the first synchronized wound and self-heal as evidence only.
-- Each later tick needs the same plate, its own heal and the original
-- cadence. Only a verified repeat can reach the original expiry. No child or gap.
local function settleSingle(self,s,a)
    local _,kind,_,_,_,_,_,id=GetInstanceInfo()
    id=H.Plain(id)
    if H.Plain(kind)~='party' or type(id)~='number' or id<=0
        or s.busy or s.unknown or s.targeted or s.overlap or s.heals~=1
        or s.healAt~=a.at or s.healConflict or math.abs(a.at-s.at)>expirySlack
        or (s.last and not s.terminal and math.abs(a.at-s.last-s.period)>expirySlack)
        or (s.terminal and (s.healSchool~=s.school or math.abs(a.at-s.at)>.016+endpointEpsilon))
        or not self.uncontested or not self.uncontested(a.plate,a.token)
        or (s.terminal and (not self.claimExpiry or not self.claimExpiry(a))) then
        return
    end
    if s.single then self.render(a,false) end
    if s.terminal then return end
    s.onlyOwnSchool=(s.onlyOwnSchool~=false and s.healSchool==s.school)
    local future=s.at+s.period
    if future>s.expires then
        -- Require a witness and three clean full repeats on this plate.
        -- Schedule only the original expiry. A new wound and matching
        -- player heal must both arrive then, with no competing action.
        if not s.single or not s.onlyOwnSchool or s.index<4 or s.chained or s.probe or self.spreads or not s.source
            or s.expires-a.at<.20 or s.expires-s.at>=s.period-.1 then
            return
        end
        future,s.terminal=s.expires,true
    end
    s.single,s.last,s.at,s.index,s.frame=true,a.at,future,s.index+1,nil
    s.first={plate=a.plate,token=a.token}
    s.heals,s.healAt,s.healSchool,s.healConflict=nil,nil,nil,nil
    queuePair(self,s)
end
local function settlePair(self,s)
    if not self.spreads or not self.spreads[s] then return end
    if GetTime()>s.at+.25 then cancelPair(self,s); return end
    local a,b=s.first,s.second
    local ok=checkReport(self,s,a)
    if s.single or (ok and not b and s.index==1 and s.source and not s.solo
        and not s.public and not s.terminal and not s.chained and H.groupKey=='useSolo') then
        cancelPair(self,s)
        if ok and not b and H.groupKey=='useSolo' and GetInstanceInfo then
            settleSingle(self,s,a)
        end
        return
    end
    if ok and not s.solo then ok=checkReport(self,s,b) end
    -- Check competing casts at the original spread deadline and again
    -- if the independent debuff has a longer competition window.
    local extra=s.overlap
    if ok and extra and GetTime()<extra.deadline then
        C_Timer.After(math.max(.001,extra.deadline-GetTime()),s.settle)
        return
    end
    cancelPair(self,s)
    if not ok then return end
    if s.solo and s.index==2 then
        if s.unknown then
            if not siblingWitness(s) or b or s.overlap or s.targeted or s.heals~=1
                or s.healAt~=a.at or s.healSchool~=s.parentSchool or s.healConflict
                or math.abs(a.at-s.at)>expirySlack then return end
            s.witnessSchool=s.healSchool
        end
        s.continued=true
        return
    end
    if s.witness then
        if not s.witness.continued then return end
        if s.witness.witnessSchool then
            local prior=s.witness.first
            if not b or a.plate==prior.plate or b.plate==prior.plate or a.token==prior.token or b.token==prior.token then
                return
            end
            s.heldSchool=s.witness.witnessSchool
        end
        s.witness=nil
    end
    -- Keep only recipient identities and the time of an uncertain first
    -- pair. Never render it later or use it to seed a child transfer.
    if s.targeted and not s.terminal and math.abs(a.at-s.at)>expirySlack then
        return
    end
    local wait=s.probe or (s.targeted and not s.last)
    local echo=s.heals==2 and s.healAt==a.at and not s.healConflict
    local split=b and a.at~=b.at
    if s.heldSchool then
        -- The new pair needs its own two simultaneous wounds and two
        -- matching heals on every cycle. Keep the original deadlines.
        if not echo or split or not b or s.solo or s.targeted or s.uncertainPet or s.busy or extra
            or s.healSchool~=s.heldSchool or (a.alias and b.alias) or H.groupKey~='useParty'
            or math.abs(a.at-s.at)>expirySlack then return end
        wait=s.index<(s.chained and 2 or 3)
    elseif s.index==1 and s.unknown=='unknownMember' and not wait and not s.unproven
        and b and not split and not s.terminal and not s.chained and s.source and not s.uncertainPet
        and not s.busy and not extra and not (a.alias and b.alias) and s.heals==1 and s.healAt==a.at
        and not s.healConflict and math.abs(a.at-s.at)<=expirySlack and s.at+2*s.period<=s.expires
        and H.groupKey=='useParty' then
        -- An absorbed tick can leave two reports but only one heal.
        -- Never show that pair. Hold the next full pair as evidence too.
        s.heldSchool=s.healSchool
        wait=true
    end
    if split then
        if not s.splitSchool or not cleanLeechPair(s,a,b) or s.heals~=2
            or s.healAt~=math.min(a.at,b.at) or s.splitHealAt~=math.max(a.at,b.at) then
            return
        end
        wait=true
        s.recoverSchool,s.splitOther,s.echoPairs=s.splitSchool,b.at,nil
    elseif s.recoverSchool then
        -- Require fresh simultaneous wounds and heals on each repeat.
        -- The first repeat must maintain cadence with BOTH prior reports.
        if not echo or s.healSchool~=s.recoverSchool or not cleanLeechPair(s,a,b)
            or (s.splitOther and math.abs(a.at-s.splitOther-s.period)>expirySlack) then
            return
        end
    end
    if extra then
        local dot=extra.dot
        local list=self.plates[dot.plate]
        local hit=a.plate==dot.plate and a or b
        if not echo or wait or s.targeted or not hit or not dot.plateReport
            or dot.targetReport~=(hit.alias or false) or not list or list[family(dot.spell,dot.rule)]~=dot
            or dot.index~=extra.index or dot.unverified or dot.stop or dot.pair or dot.hit
            or extra.hit.at~=hit.at or extra.hit.presented then
            return
        end
    end
    if not split and s.unknown and s.solo then
        -- Never infer a recipient from a single heal. The exact surviving
        -- plate must report a fresh wound and one player heal on this frame.
        if not provenSurvivor(s) or wait or b or math.abs(a.at-s.at)>expirySlack
            or s.heals~=1 or s.healAt~=a.at or s.healConflict then
            return
        end
    elseif s.shiftSchool or (s.index==1 and s.unknown=='unknownMember' and earlyPair(s,a.at,nil,true)
        and (s.earlyHeal or s.heals or s.unproven)) then
        -- The first pair can precede the recorded death clock. Hold it
        -- and the next pair. Both heals may follow the opening pair by
        -- up to 33 ms. Every repeat needs both heals on its own frame.
        local mask=s.earlySchool or s.healSchool
        local normal=echo or (s.index==1 and s.established and s.heals==2 and not s.healConflict
            and s.healAt>a.at and s.healAt-a.at<=.033+endpointEpsilon)
        local paired=(not s.heals and not s.earlyConflict and s.earlyCount==2 and s.earlyAt==a.at)
            or (not s.earlyCount and normal)
        if not paired or not b or s.uncertainPet or s.targeted or s.busy or extra or split
            or (a.alias and b.alias) or H.groupKey~='useParty'
            or (s.shiftSchool and (mask~=s.shiftSchool or math.abs(a.at-s.last-s.period)>.016+endpointEpsilon
                or math.abs(a.at-s.at-s.earlyOffset)>.016+endpointEpsilon)) then
            return
        end
        s.earlyOffset,s.shiftSchool=s.earlyOffset or a.at-s.at,mask
        s.earlyCount,s.earlyAt,s.earlySchool,s.earlyConflict=nil,nil,nil,nil
        wait=s.index<3
    elseif s.earlyLeech or (s.unknown=='unknownGroupPet' and earlyPair(s,a.at,spreadSlack)) then
        -- A delayed death notification can put every full pair just
        -- ahead of the clock. Hold two whole cycles. Require two fresh
        -- player heals on every frame, including the original expiry.
        local complete=s.terminal and echo and s.healSchool==s.earlyLeech
            or (not s.terminal and earlyPair(s,a.at,spreadSlack) and not s.heals
                and not s.earlyConflict and s.earlyCount==2 and s.earlyAt==a.at
                and (not s.earlyLeech or s.earlySchool==s.earlyLeech)
                and (not s.last or math.abs(a.at-s.last-s.period)<=.016+endpointEpsilon))
        if not complete or not b or not s.source or s.probe or s.chained or s.solo
            or s.targeted or extra or s.busy or split or (a.alias and b.alias)
            or (s.index>1 and not s.earlyLeech) or H.groupKey~='useParty' then
            return
        end
        s.earlyOffset,s.earlyLeech=s.earlyOffset or a.at-s.at,s.earlyLeech or s.earlySchool
        s.earlyCount,s.earlyAt,s.earlySchool,s.earlyConflict=nil,nil,nil,nil
        wait=s.index<3
    elseif not split and s.unknown and (s.earlyOffset or earlyPair(s,a.at)) then
        -- Scholomance: hold two full pairs. All three must agree on
        -- the shift and cadence within 16 ms. No mixed heal evidence,
        -- overlapping effects, child transfers or survivor inference.
        if not b or s.uncertainPet or s.targeted or s.busy or extra or s.heals or s.earlyHeal
            or (a.alias and b.alias) or (not s.terminal and (not earlyPair(s,a.at)
                or (s.last and math.abs(a.at-s.last-s.period)>.016+endpointEpsilon))) then
            return
        end
        s.earlyOffset=s.earlyOffset or a.at-s.at
        wait=s.index<3
    elseif not split and s.unknown then
        -- BRD: both heals can arrive together up to 16 ms after the
        -- wounds. Only a precise repeat after a full same-frame echo
        -- may use that delay. Never build survivor proof from it.
        local delayed=s.precise and s.echoPairs and not s.terminal and not s.targeted
            and not s.uncertainPet and s.heals==2 and not s.healConflict
            and s.healAt>a.at and s.healAt-a.at<=.016+endpointEpsilon
        -- Unknown is never a negative target comparison. With a hidden
        -- pet, require two independent player heal reports on this frame.
        -- With hidden members alone, two precise full pairs also qualify.
        -- A partial expiry cannot serve as the second full pair.
        if not b or math.abs(a.at-s.at)>expirySlack
            or (s.uncertainPet and not echo) or (s.heals and not echo and not delayed and not s.heldSchool) then
            return
        end
        if not echo and not s.public then
            if s.terminal then
                if not s.repeated then return end
            elseif not s.precise then wait=true end
        end
        s.echoPairs=echo and not wait and not s.targeted and (s.echoPairs or 0)+1 or nil
    end
    if s.terminal and wait then return end
    if wait then
        s.probe=nil
    else
        if extra then
            extra.hit.paired=true
            extra.dot.hit=extra.hit
            self:Finish(extra.dot,false)
        end
        self.render(a,false)
        if b then self.render(b,false) end
    end
    -- Do not roll a sibling witness into a third generation, expiry
    -- or another speculative window over a normal direct/kill report.
    if s.terminal or (s.heldSchool and s.chained and not wait) then return end
    local nextAt=s.at+s.period
    if s.shiftSchool and nextAt>s.expires then return end
    if nextAt>s.expires+spreadSlack then
        -- A transferred effect can pay a fractional final tick exactly
        -- at the original expiration. It still needs two real reports.
        if s.solo or wait or s.recoverSchool or s.expires-a.at<=spreadSlack then
            return
        end
        -- A late death can leave room for just one full pair. In that
        -- case require two consecutive source ticks and a precise pair.
        if not s.last and (not s.established or math.abs(a.at-s.at)>expirySlack) then
            return
        end
        nextAt,s.terminal=s.expires,true
    end
    local precise=not split and math.abs(a.at-s.at)<=expirySlack
    s.repeated,s.precise=s.precise and precise,precise
    if not split then s.splitOther=nil end
    if s.repeated then s.recoverSchool=nil end
    s.splitSchool=echo and not s.recoverSchool and cleanLeechPair(s,a,b) and s.healSchool or nil
    if s.index==1 and echo and not wait and not s.overlap and b and not (a.alias and b.alias) then
        s.parentSchool=s.healSchool
    end
    s.splitHealAt=nil
    s.previousEcho=not s.heldSchool and echo and not wait and not s.targeted and not s.solo and not s.recoverSchool
    s.overlap,s.heals,s.healAt,s.healSchool,s.healConflict=nil,nil,nil,nil,nil
    s.last,s.at,s.index,s.frame,s.busy=a.at,nextAt,s.index+1,nil,nil
    s.first,s.second={plate=a.plate,token=a.token},b and {plate=b.plate,token=b.token}
    s.left,s.right=nil,nil
    if not s.terminal and not s.heldSchool and not s.earlyOffset and not s.recoverSchool
        and (s.index>=3 or not s.chained) and not (wait and (s.targeted or s.unknown)) then
        s.left,s.right=inherited(s,a),b and inherited(s,b)
    end
    s.previousTarget,s.targeted=s.targeted,nil
    queuePair(self,s)
end
local function startPair(self,s)
    s.settle=function() settlePair(self,s) end
    queuePair(self,s)
end

-- For two shortened copies from any class, require exact public player
-- ownership on both plates and two consecutive synchronized reports.
-- Do not infer a death mechanic, an extra tick on a full duration aura,
-- or a period from an unrelated class.
function Tracker:WatchShortPair(dot,previous)
    local rule=dot.rule
    local remaining=dot.expires-dot.onTime
    if dot.stop or dot.unverified or not dot.token or remaining<=spreadSlack or remaining>=dot.period-spreadSlack
        or not rule.duration or dot.expires-dot.start>=rule.duration-spreadSlack
        or not H.periodicSpells[dot.spell] or (H.groundDamageSpells and H.groundDamageSpells[dot.spell]) then return end
    local cached=self.shortPair
    if not cached or cached.dot.onTime~=dot.onTime or cached.dot.spell~=dot.spell then
        self.shortPair={dot=dot,previous=previous}
        return
    end
    local first=cached.dot
    if cached.schedule then cancelPair(self,cached.schedule); return end
    if first.plate==dot.plate or first.token==dot.token or first.start~=dot.start
        or first.expires~=dot.expires or previous~=cached.previous then return end
    local s={spell=dot.spell,family=family(dot.spell,rule),school=rule.school,period=dot.period,
        expires=dot.expires,at=dot.expires,last=dot.onTime,terminal=true,index=dot.index+1,
        first={plate=first.plate,token=first.token},second={plate=dot.plate,token=dot.token},
        public={[first.plate]=first,[dot.plate]=dot}}
    cached.schedule=s
    startPair(self,s)
end
local function observeDeath(self,dot)
    local list=self.plates[dot.plate]
    local parent=dot.parent
    if self.spreadEpoch~=dot.spreadEpoch or dot.deathSeen or dot.stop or dot.unverified or not UnitIsDead
        or (not parent and (not list or list[dot.rule.family]~=dot))
        or (parent and (not self.spreads or not self.spreads[parent] or (list and list[parent.family])
            or (parent.left~=dot and parent.right~=dot) or parent.frame))
        or GetTime()-dot.lastWound>.2 or self.token(dot.plate)~=dot.token then return end
    local dead=H.Plain(UnitIsDead(dot.token))
    if dead~=true then return end
    if not C_NamePlate or not C_NamePlate.GetNamePlateForUnit
        or H.Plain(C_NamePlate.GetNamePlateForUnit(dot.token))~=dot.plate then
        return
    end
    dot.deathSeen=true
    if UnitCreatureType then
        local name,id=UnitCreatureType(dot.token)
        name,id=H.Plain(name),H.Plain(id)
        if id==8 or name=='Critter' or (name and name==CRITTER) then return end
    end
    -- If a recipient dies after just one pair, use its sibling's next
    -- wound solely to check continuity. The child still needs two complete
    -- pairs. Without a witnessed death, losing a plate cancels both.
    local witness=parent and parent.index==2 and parent
    if parent then
        if parent.solo then
            cancelPair(self,parent)
            if witness then return end
        else
            local sibling=parent.left==dot and parent.right or parent.left
            parent.first={plate=sibling.plate,token=sibling.token}
            parent.second,parent.left,parent.right,parent.solo=nil,sibling,nil,true
        end
    end
    local early=not dot.matched
    local s={source=dot.plate,token=dot.token,spell=dot.spell,family=dot.rule.family,school=dot.rule.school,
        period=dot.period,at=dot.lastWound+dot.period,expires=dot.expires,index=1,rule=dot.rule,
        established=dot.matched and dot.matched>=2 and dot.previousMatched==dot.matched-1,
        probe=early or parent~=nil,chained=parent~=nil,witness=witness}
    -- Keep separate origins only if their timing windows are distinct.
    -- An unproven transfer must never displace an established schedule.
    local active=self.spreads or {}
    local count,overlap=0,nil
    for other in pairs(active) do
        count=count+1
        local offset=(s.at-other.at)%s.period
        if not other.terminal and math.min(offset,s.period-offset)<=2*spreadSlack then
            if overlap then return end
            overlap=other
        end
    end
    if overlap then
        if s.probe and not overlap.probe then return end
        cancelPair(self,overlap)
        if not overlap.probe or s.probe then return end
    elseif count>=4 then return end
    s.unproven=s.probe
    startPair(self,s)
end
local function watchDeath(self,dot,now)
    if dot.deathSeen or dot.lastWound==now then return end
    if not UnitIsDead or not dot.token then return end
    if dot.stop or dot.inFlight or dot.unverified or not (dot.parent or dot.bound or dot.estimated) then
        return
    end
    if now+dot.period>dot.expires+spreadSlack then return end
    if (not dot.matched and (now<=dot.start or now>=dot.start+dot.period-.04))
        or now>dot.start+((dot.matched or 0)+1)*dot.period+warmupTolerance then
        return
    end
    dot.lastWound=now
    if dot.checking then return end
    -- One callback per application, one delayed read per burst. A recycled
    -- plate or a combat/context change invalidates the original schedule.
    if not dot.recheck then
        dot.spreadEpoch=self.spreadEpoch
        dot.recheck=function()
            dot.checking=nil
            observeDeath(self,dot)
            -- A new wound can arrive just before the pending check. Allow
            -- one more read after that wound, while the same plate is bound.
            if not dot.deathSeen and not dot.stop and dot.spreadEpoch==self.spreadEpoch
                and GetTime()-dot.lastWound<.072 and self.token(dot.plate)==dot.token then
                dot.checking=true
                C_Timer.After(.08,dot.recheck)
            end
        end
    elseif dot.spreadEpoch~=self.spreadEpoch then return end
    observeDeath(self,dot)
    if not dot.deathSeen then
        dot.checking=true
        C_Timer.After((not dot.matched or dot.parent) and .16 or .1,dot.recheck)
    end
end
local function collectSpread(self,s,plate,unit,now,amount,crit)
    local token=self.token(plate)
    if not token or token==s.token or plate==s.source or (unit~='target' and unit~=token)
        or (s.busy and s.busy[plate]) or (s.solo and s.first.plate~=plate)
        or (s.last and not s.terminal and math.abs(now-s.last-s.period)>.04)
        or (s.frame and s.frame~=now and (not s.splitSchool or s.solo or s.overlap
            or math.abs(s.frame-now)>.016+endpointEpsilon))
        or not clearRecipient(self,s,plate,token,now) then
        cancelPair(self,s)
        return false
    end
    s.frame=s.frame or now
    local hit
    if not s.first then s.first={plate=plate,token=token} end
    if s.first.plate==plate then hit=s.first
    else
        if not s.second then s.second={plate=plate,token=token} end
        hit=s.second
    end
    local alias=unit=='target' and 'alias' or 'report'
    if hit.at and hit.at~=now then cancelPair(self,s); return false end
    if hit.plate~=plate or hit.token~=token or hit[alias] or (hit==s.second and token==s.first.token) then
        cancelPair(self,s); return false
    end
    hit[alias],hit.at,hit.kind,hit.school=true,now,'hit',s.school
    -- The ordinary tick keeps the target stream. Use that same stream
    -- for its companion even if the plate reports arrived in reverse.
    if not s.overlap or unit=='target' or not hit.alias then hit.amount,hit.crit=amount,crit end
    -- Keep the normal direct/kill path open until the expiry has its own heal.
    if s.single and s.terminal then return false end
    return true,hit
end
-- One independently scheduled, same-school debuff can tick on one
-- recipient of a confirmed pair. Leave its first report on the usual
-- path. Only a second occurrence in the same stream reserves a spread
-- slot, and both plates and both contemporaneous heals must still agree.
local function spreadDot(self,s,dot,index,now)
    if not s.previousEcho or not s.precise or s.terminal or s.solo or s.targeted
        or math.abs(now-s.at)>expirySlack or dot.rule.school~=s.school or dot.rule.direct
        or dot.stop or dot.pair or dot.recovered or (s.first.plate~=dot.plate and s.second.plate~=dot.plate)
        or (index==1 and math.abs(dot.start-s.last)>expirySlack) then return false end
    if s.overlap then return s.overlap.dot==dot and s.overlap.index==index and s.overlap.deadline end
    if dot.index==index and (not dot.hit or dot.hit.at~=now or dot.hit.kind~='hit'
        or dot.hit.school~=s.school or dot.hit.token~=dot.token) then return false end
    local slot=tickSlot(self,dot,index,now)
    return slot and now>=slot.low and now<=slot.high and math.abs(now-dot.start-index*dot.period)<=expirySlack
        and slot.deadline
end
function Tracker:Impact(plate,unit,enemy,kind,amount,crit,school)
    if not kind or kind=='heal' then return false end
    local now=GetTime()
    local rejectionToken
    if enemy and kind=='avoid' and H.UsePartyMatching()
        and (H.Plain(amount)=='Immune' or H.Plain(amount)=='Resist') then
        local token=H.Plain(self.token(plate))
        if token and (unit=='target' or unit==token) then
            self.rejected=self.rejected or {}
            local prior=self.rejected[token]
            if not prior or prior.plate~=plate then
                prior={plate=plate,schools={}}
                self.rejected[token]=prior
            end
            school=H.Plain(school)
            if type(school)=='number' and school>=1 and school<=127 and school%1==0 then
                prior.schools[school]=now
            elseif school==nil or school==0 then prior.unknown=now end
            rejectionToken=token
        end
    end
    local explicit=enemy and self:CheckAuras(unit,plate,kind,school,now)
    local list=self.plates[plate]
    if list and kind=='hit' then
        local current=self.channel and self.channel.dot
        local last=current and current.pendingLast
        if last and last.recast and last.plate==plate and (not school or H.SchoolMatches(last.school,school)) then
            current.pendingLast=nil
        end
    end
    if list and kind=='hit' and self.spreadAllowed then
        for key in pairs(spreadFamilies) do
            if list[key] then watchDeath(self,list[key],now) end
        end
    end
    local s
    if self.spreads and kind=='hit' then
        local witness,contested
        local hiddenSchool=type(school)~='number' or school<=0 or school>127 or school%1~=0
        for pair in pairs(self.spreads) do
            if pair.overlap and pair.overlap.dot.plate==plate and pair.frame~=now
                and (hiddenSchool or H.SchoolMatches(pair.school,school)) then
                cancelPair(self,pair)
            elseif math.abs(now-pair.at)<=pair.slack then
                if hiddenSchool then
                    cancelPair(self,pair)
                elseif pair.school==school then s=pair end
            elseif pair.left and now<pair.at-spreadSlack then
                local node=pair.left.plate==plate and pair.left or (pair.right and pair.right.plate==plate and pair.right)
                if node and not (list and list[pair.family]) then
                    if witness then contested=true end
                    witness=node
                end
            end
        end
        if witness and not contested then watchDeath(self,witness,now) end
    end
    if s and self.spreads and self.spreads[s] then
        if not enemy or (not s.public and (explicit or (list and list[s.family]))) then
            cancelPair(self,s)
        elseif not s.terminal and s.last and math.abs(now-s.last-s.period)>.04
            and not s.single and (not s.solo or s.first.plate~=plate) then
            -- Once both recipients are known, only their synchronized
            -- repeat is eligible. Retain the full veto for a lone survivor.
            s=nil
        elseif not list then return collectSpread(self,s,plate,unit,now,amount,crit) end
    end
    if not list then return false end
    local match,index,partial,other,second,third,thirdIndex,contested,projectile,tail
    for _,dot in pairs(list) do
        local elapsed=now-dot.start
        local i=math.floor(elapsed/dot.period+.5)
        -- A missing school cannot authorize an avoid splat. It can still
        -- invalidate a simultaneous guess in either event order.
        if rejectionToken and rejectionToken==dot.token and elapsed==0 and not dot.stop
            and rejectedApplication(self,dot,now) then
            dot.stop=now
        end
        local endTime=dot.stop or dot.expires
        -- Unnamed party casts require a narrow cadence and recent corroboration.
        -- One missed/contested tick is allowed. Never start late in a stale series.
        local slack,offset=tickWindow(self,dot,now)
        if i==0 then offset=0 end
        local inWindow=i>=0 and now<=endTime+slack+offset and dot.start+i*dot.period<=endTime+.04
            and math.abs(elapsed-i*dot.period-offset)<=math.min(slack,dot.period*.24)
            and (not dot.estimated or i<=(dot.matched or 0)+2)
        local matchingSchool=H.SchoolMatches(dot.rule.school,school)
        -- Record only timing outside the normal window. Such a report
        -- cannot win the slot or train a clock.
        if dot.observedOnly and dot.estimated and dot.lastChannelHit and dot.matched==i-1
            and i<dot.ticks and enemy and kind=='hit' and dot.rule.school==school
            and elapsed<i*dot.period-.04 and elapsed>=i*dot.period-.065001 then
            if unit=='target' then dot.earlyTarget=now
            elseif unit==dot.token then dot.earlyPlate=now end
        end
        -- Two early reports a full period apart can contradict a late
        -- first match. Limit this to three-tick bars. On longer channels
        -- losing the second tick can invalidate an entire remaining run.
        if dot.observedOnly and dot.ticks==3 and not inWindow and dot.index==nil and not dot.matched
            and (i==1 or i==2) and enemy and kind=='hit' and dot.rule.school==school
            and elapsed<i*dot.period-.04 and elapsed>=i*dot.period-.10
            and dot.estimated and dot.barID and not dot.child and not dot.stop and not dot.shortEnd
            and self.channel and self.channel.dot==dot and (unit=='target' or unit==dot.token)
            and H.UsePartyMatching() then
            if i==1 then dot.earlyFirst=now
            elseif dot.earlyFirst and math.abs(now-dot.earlyFirst-dot.period)<=.016001 then
                dot.earlyCadence=true
            end
        end
        local last=dot.shortEnd and kind=='hit' and endTime+endpointEpsilon>=dot.shortEnd
            and dot.matched==dot.shortIndex-1 and (dot.shortIndex==2 or dot.previousMatched==dot.shortIndex-2)
            and math.abs(now-dot.shortEnd)<=.04
        if last then i=dot.shortIndex end
        local applicationAvoid=i==0 and kind=='avoid' and not dot.rule.direct and not dot.owned and not dot.observedOnly
            and ((not school and not dot.estimated) or matchingSchool)
        local eligible=not dot.launch and not dot.tailReady and not dot.inFlight and not dot.unverified
            and (inWindow or last) and (applicationAvoid or (i>0 and kind=='hit' and matchingSchool))
            and stillChanneling(self,dot,now,i,unit,school)
        if dot.tailReady and i==dot.ticks and not dot.shortEnd and math.abs(now-dot.expires)<=.04
            and kind=='hit' and enemy and school==dot.rule.school and (not dot.stop or dot.stop>=dot.expires-.016001) then
            if tail then tail.tailReady=false; dot.tailReady=false else tail=dot end
        elseif dot.launch then
            -- A known launch replaces that channel's immediate tick model.
            -- One WOUND cannot also fill the following bar tick.
            if enemy and kind=='hit' and school==dot.rule.school and not dot.launch.settled
                and now<=dot.launch.deadline then
                if projectile then projectile.launch.invalid,dot.launch.invalid=true,true end
                projectile=dot
            end
        elseif eligible then
            if not match then match,index,partial=dot,i,last
            elseif not other then other,second,partial=dot,i,partial or last
            elseif not third then third,thirdIndex,partial=dot,i,partial or last
            else
                contested=true
                dot.hit,dot.pair=nil,nil
            end
        end
    end
    local active=self.channel and self.channel.dot
    if active and active.openingRestart and active.plate==plate and kind=='hit'
        and (not school or school==0 or H.SchoolMatches(active.rule.school,school))
        and openingImpact(self,active,unit,now,amount,crit,school,
            not enemy or match or projectile or tail or s) then return true end
    if tail and tail.tailReady then
        if match or projectile or (s and school==s.school) then
            tail.tailReady=false
        else
            match,index=tail,tail.ticks
        end
    end
    -- An independent, on-time channel may hit a recipient after a
    -- complete early pair. Leave it on its bar and out of the pair.
    if s and s.unknown=='unknownGroupPet' and not s.targeted and not s.busy and match and not other and not projectile
        and not partial and match.rule.channel and match.barID and not match.stop
        and match.token==self.token(plate) and match.rule.school==school and index>0
        and s.first and s.second and s.first.report and s.second.report
        and (s.first.plate==plate or s.second.plate==plate)
        and s.frame and now-s.frame>=.06 and s.earlyCount==2 and s.earlyAt==s.frame
        and not s.earlyConflict and math.abs(now-match.start-index*match.period)<=.025001 then
        s=nil
    end
    if s and self.spreads and self.spreads[s] and school==s.school then
        if match or projectile then
            -- A competing spread remains an alternative explanation even
            -- when that schedule is later cancelled before settlement.
            if match then match.spreadContest=index end
            local deadline=not projectile and not other and not partial and spreadDot(self,s,match,index,now)
            if deadline then
                local key=unit=='target' and 'targetReport' or 'plateReport'
                if s.overlap or (match.index==index and match[key]) then
                    if not s.overlap then
                        s.overlap={dot=match,index=index,hit=match.hit,deadline=deadline}
                        match.hit=nil
                    end
                    return collectSpread(self,s,plate,unit,now,amount,crit)
                end
            elseif projectile or other or partial or not match.matched or match.matched~=index-1
                or (s.first and s.first.plate==plate) or (s.second and s.second.plate==plate)
                or math.abs(now-match.start-index*match.period)>.04 then cancelPair(self,s)
            else
                -- A separately established tick on a third plate cannot
                -- seed or replace a spread recipient in this window.
                s.busy=s.busy or {}
                s.busy[plate]=true
            end
        else return collectSpread(self,s,plate,unit,now,amount,crit) end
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
    if dot.pair and dot.pair.solo and dot.index==index then
        -- A later wound now fits only this clock. Leave the disputed pair
        -- unclaimed and let this independent solo report settle as usual.
        dot.pair.invalid=true
        dot.index,dot.pair=nil,nil
    end
    if dot.pair then
        if dot.index==index then
            collectBatch(self,dot,unit,now,amount,crit,school)
            return true
        end
        dot.pair=nil
    end
    -- A new occupant of the frame is not an alias for the bound plate.
    if unit~='target' and dot.token and unit~=dot.token then
        dot.hit=nil; return true
    end
    local report=unit=='target' and 'targetReport' or 'plateReport'
    if dot.index==index then
        -- Allied mobs can hit a former target while we channel elsewhere.
        -- Replace a held early wound only with a single timely plate report
        -- on both the original clock and the previous tick's cadence.
        local due=dot.hit and dot.hit.earlyDue
        if due and dot.soloTimely and H.groupKey=='useSolo' and now>dot.hit.at and not dot.targetReport
            and unit==dot.token and kind=='hit' and school==dot.rule.school
            and math.abs(now-due)<=.025001 and math.abs(now-dot.soloTimely-dot.period)<=.025001
            and not dot.stop and not dot.pair and dot.spreadContest~=index then
            dot.hit.at,dot.hit.amount,dot.hit.crit,dot.hit.earlyDue=now,amount,crit,nil
            return true
        end
        if dot.hit and (dot[report] or now~=dot.hit.at) then
            if not dot.hit.tail and kind=='hit' and self.directAction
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
    if tail==dot then dot.hit.tail=true end
    if index==0 then dot.stop=now end
    local slack,offset=tickWindow(self,dot,now)
    local deadline=partial and dot.shortEnd+.04 or dot.start+index*dot.period+slack+(index>0 and offset or 0)
    local wait=H.groupKey~='useSolo' and math.max(0,deadline-now) or 0
    if H.groupKey=='useSolo' and index>=3 and dot.soloTimely and not dot.rule.direct
        and not dot.rule.channel and not dot.stop and not dot.pair and dot.spreadContest~=index
        and dot.matched==index-1 and dot.previousMatched==index-2 and dot.rule.school==school
        and self.channel and self.channel.dot and self.channel.dot.plate~=plate
        and kind=='hit' and unit==dot.token then
        local due=dot.start+index*dot.period
        if due-now>=.05 and due-now<=.10 and dot.soloTimely+dot.period-now>=.05 then
            dot.hit.earlyDue,wait=due,due-now+.025001
        end
    end
    local key=family(dot.spell,dot.rule)
    C_Timer.After(wait,function()
        if self.plates[plate]~=list or dot.index~=index or not dot.hit then return end
        local current=list[key]
        if current~=dot then
            if not current or current.pendingLast~=dot.hit then
                return
            end
            current.pendingLast=nil
        end
        if dot.token and self.token(plate)~=dot.token then
            dot.hit=nil; return
        end
        self:Finish(dot,false)
    end)
    return true
end
