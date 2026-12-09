local _, H = ...
local tolerance=.25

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
    if type(spell)~='number' then return end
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

local function ownedAura(unit,spell,now)
    if not C_Secrets or not C_Secrets.ShouldAurasBeSecret or not C_Secrets.ShouldSpellAuraBeSecret
        or not C_UnitAuras or not C_UnitAuras.GetUnitAuraBySpellID or not canaccesstable
        or H.Plain(C_Secrets.ShouldAurasBeSecret())~=false
        or H.Plain(C_Secrets.ShouldSpellAuraBeSecret(spell))~=false then return end
    local aura=H.Plain(C_UnitAuras.GetUnitAuraBySpellID(unit,spell))
    if type(aura)~='table' then return nil,nil,true end
    if not canaccesstable(aura) then return end
    if H.Plain(aura.sourceUnit)~='player' or H.Plain(aura.spellId)~=spell
        or H.Plain(aura.timeMod)~=1 then return nil,nil,true end
    local duration,expires=H.Plain(aura.duration),H.Plain(aura.expirationTime)
    if type(duration)=='number' and duration>0 and duration<=600 and type(expires)=='number'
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
function Tracker:Bind(plate,spell,castID)
    local rule=timing(spell)
    if not rule or not plate then return false end
    if rule.channel then
        self.channelCast={plate=plate,token=self.token(plate),spell=spell,id=castID,at=GetTime()}
        return not rule.direct
    end
    self:Remember(spell)
    local now=GetTime()
    if not rule.auraOnly then
        local duration=H.painRanks[spell] and H.PainTicks()*3 or rule.duration
        local dot=self:Attach(plate,spell,rule,now,now+duration,rule.period,false)
        dot.bound=true
    end
    return not rule.direct
end
-- A channel may shorten or end early. Observe only this player's public casting
-- bar, bind once to the validated cast recipient, and discard the interrupted tail.
function Tracker:Channel(event,id,spell,plate)
    if type(id)~='string' or type(spell)~='number' then return end
    local rule=timing(spell)
    if not rule or not rule.channel then return end
    local active=self.channel
    if event=='UNIT_SPELLCAST_CHANNEL_STOP' then
        if self.channelCast and self.channelCast.id==id then self.channelCast=nil end
        if active and active.id==id then
            active.dot.stop=GetTime()
            self.channel=nil
        end
        return
    end
    if active and active.id==id then plate=active.dot.plate end
    local binding=self.channelCast
    if not plate and binding and binding.id==id and binding.spell==spell and GetTime()-binding.at<=.5 then plate=binding.plate end
    if not plate or not UnitChannelInfo then return end
    local _,_,_,from,to,_,_,current=UnitChannelInfo('player')
    from,to,current=H.Plain(from),H.Plain(to),H.Plain(current)
    if current~=spell or type(from)~='number' or type(to)~='number' or to<=from then return end
    local start,expires=from/1000,to/1000
    if start>GetTime()+tolerance or expires<GetTime()-tolerance then return end
    local baseTicks=math.floor(rule.duration/rule.period+.5)
    if baseTicks<1 then return end
    if active and active.id==id then
        -- Pushback can remove an end tick. Preserve the observed initial cadence.
        active.dot.stop=expires
        return
    end
    if active then active.dot.stop=GetTime() end
    local dot=self:Attach(plate,spell,rule,start,expires,(expires-start)/baseTicks,false)
    self.channel,self.channelCast={id=id,dot=dot},nil
end

function Tracker:Finish(dot,removed)
    if dot.hit then
        local hit=dot.hit
        dot.hit=nil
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
                    else dot.owned=true; dot.expires=expires end
                elseif dot and (dot.owned or (read and H.groupKey~='useSolo' and now-dot.start>tolerance)) then
                    -- An observed death can remove the debuff before UNIT_COMBAT
                    -- delivers its last tick. Only a bound cast retains its window.
                    local dead=dot.bound and UnitIsDeadOrGhost and H.Plain(UnitIsDeadOrGhost(unit))==true
                    if not dead then
                        list[key]=nil
                        if not next(list) then self.plates[plate]=nil end
                    end
                end
            end
        end
    end
end
function Tracker:Impact(plate,unit,enemy,kind,amount,crit,school)
    if not kind or kind=='heal' then return false end
    local now=GetTime()
    if enemy then self:CheckAuras(unit,plate,kind,school,now) end
    local list=self.plates[plate]
    if not list then return false end
    local match,index
    for _,dot in pairs(list) do
        local elapsed=now-dot.start
        local i=math.floor(elapsed/dot.period+.5)
        local endTime=dot.stop or dot.expires
        local inWindow=i>=0 and now<=endTime+tolerance and dot.start+i*dot.period<=endTime+.04
            and math.abs(elapsed-i*dot.period)<=math.min(tolerance,dot.period*.24)
        local matchingSchool=H.SchoolMatches(dot.rule.school,school)
        local applicationAvoid=i==0 and kind=='avoid' and not dot.rule.direct and not dot.owned and (not school or matchingSchool)
        if inWindow and (applicationAvoid or (i>0 and kind=='hit' and matchingSchool)) then
            if match then
                -- Multiple schedules can explain this same impact; never count it twice.
                match.hit,dot.hit=nil,nil
                return true
            end
            match,index=dot,i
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
    dot.hit={at=now,kind=kind,amount=amount,crit=crit,school=school,plate=plate,token=dot.token,position=self.position(plate)}
    if index==0 then dot.stop=now end
    local wait=H.groupKey~='useSolo' and math.max(0,dot.start+index*dot.period+tolerance-now) or 0
    local key=family(dot.spell,dot.rule)
    C_Timer.After(wait,function()
        if self.plates[plate]==list and list[key]==dot and dot.index==index then self:Finish(dot,false) end
    end)
    return true
end
