"""Synthetic shortened and full-duration periodic reports on the shipped class catalog."""
from pathlib import Path
import sys

root = Path(__file__).resolve().parent
sys.path.insert(0, str(root.parent / "test-runtime"))
from lupa import lua51, lua54

for backend in (lua51, lua54):
    runtime = backend.LuaRuntime(unpack_returned_tuples=True)
    ns = runtime.table()
    runtime.globals().H = ns
    for name in ("Logic", "Pain", "PeriodicData", "GroundData", "Periodic"):
        runtime.execute((root / "GrinHits" / (name + ".lua")).read_text(encoding="utf-8"), "GrinHits", ns)
    runtime.execute("""
local t,queue,hidden=0,{},{}
function GetTime() return t end
function issecretvalue(x) return rawequal(x,hidden) end
function canaccesstable() return true end
function UnitCanAttack() return true end
C_Timer={After=function(delay,f) queue[#queue+1]={t+delay,f} end}
local function step(at)
    while true do
        table.sort(queue,function(a,b) return a[1]<b[1] end)
        if not queue[1] or queue[1][1]>at then break end
        local row=table.remove(queue,1)
        t=row[1]; row[2]()
    end
    t=at
end
H.groupKey='useParty'
local a,b,c={token='nameplate1'},{token='nameplate2'},{token='nameplate3'}
local data={}
C_Secrets={ShouldAurasBeSecret=function() return false end,ShouldSpellAuraBeSecret=function() return false end}
C_UnitAuras={GetUnitAuraBySpellID=function(token,id) return data[token] end}
local function check(spell,rule,short,mode)
    t,queue,data=0,{},{}
    local n=0
    local tracker=H.NewPeriodicTracker(function(p) return p.token end,function() end,function(hit)
        assert(hit.amount==hidden and (hit.plate==a or hit.plate==b or hit.plate==c))
        n=n+1
    end)
    tracker.spreadAllowed=function(plate)
        if mode=='targeted' and plate==a then return false,'groupTarget' end
        if mode=='member' or mode=='otherOwner' then return false,'unknownMember' end
        if mode=='petHidden' then return false,'unknownGroupPet' end
        if mode=='petRival' then return false,'groupPet' end
        return true
    end
    local period=rule.period
    local duration=short and (period*2+.5) or rule.duration
    local function report(p)
        tracker:Impact(p,p.token,true,'hit',hidden,false,rule.school)
    end
    for _,p in ipairs({a,b,c}) do
        data[p.token]={sourceUnit='player',spellId=spell,duration=duration,expirationTime=duration,timeMod=1,isHarmful=true}
    end
    tracker:AddedAuras({addedAuras={data[a.token]}},a.token)
    if short then
        for i=1,2 do
            step(i*period); report(a)
            if mode~='noProof' or i~=1 then report(b) end
            if mode=='third' then report(c) end
        end
    else
        step(duration-period); report(a)
    end
    step(duration-.08)
    local before=n
    assert(before>0,'missing control '..spell)
    local aura=data[a.token]
    if mode=='source' or mode=='otherOwner' then aura.sourceUnit='party1'
    elseif mode=='rank' then aura.spellId=spell+1
    elseif mode=='rate' then aura.timeMod=2
    elseif mode=='hidden' then aura.sourceUnit=hidden
    elseif mode=='absent' then data[a.token]=nil
    elseif mode=='gone' then tracker:Remove(a.token,a)
    elseif mode=='pause' then tracker:Pause()
    end
    step(duration)
    if mode~='missing' then report(a) end
    if mode=='duplicate' then report(a) end
    if mode=='stagger' then step(duration+.015) end
    if short then report(b) end
    step(duration+1)
    local expected=(mode=='clean' or mode=='absent' or mode=='targeted' or mode=='member' or mode=='petHidden')
        and (short and 2 or 1) or 0
    assert(n-before==expected,('rank %d short %s %s expected %d, got %d'):format(spell,tostring(short),mode,expected,n-before))
    assert(not tracker.spreads)
end

local normal,short=0,0
for spell,rule in pairs(H.periodicSpells) do
    if not rule.channel and not H.groundDamageSpells[spell] then
        if rule.duration>=2*rule.period and rule.duration%rule.period==0 then
            for _,mode in ipairs({'clean','absent','source','rank','rate','hidden','missing','duplicate'}) do
                check(spell,rule,false,mode)
            end
            normal=normal+1
        end
        if rule.duration>2*rule.period+.6 then
            for _,mode in ipairs({'clean','absent','source','rank','rate','hidden','missing','duplicate','gone',
                                   'noProof','stagger','third','pause','targeted','member','petHidden','petRival','otherOwner'}) do
                check(spell,rule,true,mode)
            end
            short=short+1
        end
    end
end
assert(normal>250 and short>150)
print('PASS: final aura controls for '..normal..' ranks and paired shortened clocks for '..short..' ranks')
""")
