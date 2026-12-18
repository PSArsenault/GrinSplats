"""Offline checks of recipient binding, timing, aura ownership and channel lifetime."""
from pathlib import Path
import sys

root = Path(__file__).resolve().parent
sys.path.insert(0, str(root.parent / "test-runtime"))
from lupa.lua51 import LuaRuntime

lua = LuaRuntime(unpack_returned_tuples=True)
ns = lua.table()
lua.globals().H = ns
lua.execute((root / "GrinHits" / "Logic.lua").read_text(), "GrinHits", ns)
lua.execute((root / "GrinHits" / "Pain.lua").read_text(), "GrinHits", ns)
lua.execute((root / "GrinHits" / "Periodic.lua").read_text(encoding="utf-8"), "GrinHits", ns)
lua.execute("""
now=0; function GetTime() return now end
local work={}
C_Timer={After=function(delay,fn) work[#work+1]={now+delay,fn} end}
local function advance(t)
    now=t
    for i=#work,1,-1 do if work[i][1]<=now then table.remove(work,i)[2]() end end
end
local hidden=setmetatable({},{__index=function() error('accessed a secret') end})
function issecretvalue(value) return rawequal(value,hidden) end
H.groupKey='useSolo'
local damage,position={},{}
local enemy1={unit='nameplate1'}
local enemy2={unit='nameplate2'}
local h=H.NewPeriodicTracker(function(p) return p.unit end,function() return position end,
  function(hit,removed) damage[#damage+1]={at=hit.at,plate=hit.plate,amount=hit.amount,removed=removed} end)
local function hit(p,unit,school,amount) return h:Impact(p,unit,true,'hit',amount or 42,false,school) end
H.periodicSpells={
    [19280]={school=32,period=3,duration=24}, [1111]={school=4,period=2,duration=8,direct=true},
    [2222]={school=16,period=1,duration=4,channel=true}, [3333]={school=8,period=2,duration=12,auraOnly=true}
}
-- Matches the player's real Plague recording at +3.105 and +6.107, also on
-- the original plate after retargeting. Never creates a hit from a timer.
assert(h:Bind(enemy1,19280,'A'))
advance(3.105); assert(hit(enemy1,'nameplate1',32,179)); hit(enemy1,'target',32,179)
advance(3.12); advance(6.107); assert(hit(enemy1,'nameplate1',32,197))
h:Remove('nameplate1',nil,true); assert(#damage==2 and damage[2].amount==197 and damage[2].removed)
advance(12); assert(#damage==2)
-- Overlapping different spells share no state. Hybrid application hits remain
-- eligible for the direct matcher; their later ticks use the periodic path.
assert(not h:Bind(enemy1,1111,'B')); advance(12.4); assert(h:Bind(enemy1,19280,'C'))
advance(14); assert(hit(enemy1,'target',4)); advance(14.1)
advance(15.4); assert(hit(enemy1,'nameplate1',32)); advance(15.5); assert(#damage==4)
h:Clear()
-- A harmful periodic aura can establish its own recipient, but a debuff owned
-- by someone else, other schools, and restricted fields cannot.
local aura,secret,reads=nil,false,0
C_Secrets={ShouldAurasBeSecret=function() return secret end, ShouldSpellAuraBeSecret=function() return false end}
canaccesstable=function() return true end
C_UnitAuras={GetUnitAuraBySpellID=function() assert(not secret); reads=reads+1; return aura end}
H.groupKey='useParty'; h:Remember(3333); local start=now
aura={spellId=3333,sourceUnit='party1',duration=12,expirationTime=start+12,timeMod=1}
advance(start+2); assert(not hit(enemy2,'nameplate2',8))
aura.sourceUnit='player'; assert(not hit(enemy2,'nameplate2',4)); secret=true
local previous=reads; assert(not hit(enemy2,'nameplate2',8) and reads==previous); secret=false
assert(hit(enemy2,'nameplate2',8)); advance(start+2.11); hit(enemy2,'nameplate2',8)
advance(start+2.3); assert(#damage==4,'ambiguous impacts attributed in party')
advance(start+4); hit(enemy2,'nameplate2',8); advance(start+4.3); assert(#damage==5)
aura=nil; advance(start+6); assert(not hit(enemy2,'nameplate2',8))
-- Channel ticks use the actual player cast interval. When interrupted,
-- subsequent ticks cannot match on a previously observed target.
h:Clear(); H.groupKey='useSolo'; start=now
UnitChannelInfo=function() return 'channel',nil,nil,start*1000,(start+3)*1000,false,false,2222 end
assert(h:Bind(enemy2,2222,'chan') and not h:HasActive())
h:Channel('UNIT_SPELLCAST_CHANNEL_START','chan',2222,nil)
assert(h:HasActive())
advance(start+.75); assert(hit(enemy2,'target',16)); advance(start+.8); assert(#damage==6)
h:Channel('UNIT_SPELLCAST_CHANNEL_STOP','chan',2222,nil); assert(not h:HasActive())
advance(start+1.5); assert(not hit(enemy2,'target',16))
-- A future spell with explicit public damage school/cadence is still
-- eligible, and requires an actual player-owned aura at the destination.
h:Clear(); start=now; C_Spell={GetSpellDescription=function() return 'Deals 25 Fire damage every 2 sec.' end}
assert(not h:Bind(enemy1,55555,'new')); advance(start+2); assert(not hit(enemy1,'target',4))
aura={spellId=55555,sourceUnit='player',duration=10,expirationTime=start+10,timeMod=1}
assert(hit(enemy1,'target',4)); advance(start+2.1); assert(#damage==7)
h:Clear()
local reads=0
C_Spell.GetSpellDescription=function()
    reads=reads+1
    if reads==1 then return nil end
    return 'Inflige des dégâts d’ombre toutes les 3 secondes.'
end
assert(not h:Bind(enemy2,55556,'fr')); assert(not h:Bind(enemy2,55556,'fr') and reads==1)
advance(now+2.1); start=now
assert(not h:Bind(enemy2,55556,'fr'))
aura={spellId=55556,sourceUnit='player',duration=12,expirationTime=start+12,timeMod=1}
advance(start+3); assert(hit(enemy2,'nameplate2',32)); advance(start+3.1)
assert(reads==2 and #damage==8,'retry unloaded descriptions, then cache explicit French timing')
h:Clear(); start=now
H.periodicSpells[55557]={school=36,period=2,duration=10}
h:Bind(enemy1,55557,'composite')
advance(start+2); assert(not hit(enemy1,'target',8) and hit(enemy1,'target',4))
advance(start+2.1); advance(start+4); assert(hit(enemy1,'target',32))
advance(start+4.1); assert(#damage==10)
-- Two priests can each have the same rank of Pain on one mob. The ID
-- lookup would only see the other priest. Do not retry a filtered miss.
h:Clear(); H.groupKey='useParty'; start=now
H.periodicSpells[10894]={school=32,period=3,duration=18}
local name,queries,blocked='Mot de l’ombre : Douleur',0,false
local mine={spellId=10894,sourceUnit='player',duration=18,expirationTime=start+18,timeMod=1}
local other={spellId=10894,sourceUnit='party1',duration=18,expirationTime=start+18,timeMod=1}
C_Spell.GetSpellName=function(id) assert(id==10894 and not secret and not blocked); return name end
C_Secrets.ShouldSpellAuraBeSecret=function(id) assert(id==10894); return blocked end
C_UnitAuras.GetUnitAuraBySpellID=function() error('unfiltered lookup on a shared mob') end
C_UnitAuras.GetAuraDataBySpellName=function(unit,requested,filter)
    assert((unit=='target' or unit=='nameplate1') and requested==name and filter=='HARMFUL|PLAYER')
    queries=queries+1; return aura
end
local function bindPain() return h:BindRecentOwnedAura('target',enemy1,10894,start) end
h:Remember(10894); assert(not h:HasActive(),'an unbound success is not an active effect')
aura=mine; secret=true; assert(not bindPain()); secret=false
blocked=true; assert(not bindPain()); blocked=false
local publicName=name; name=hidden; assert(not bindPain()); name=publicName
assert(not h:BindRecentOwnedAura(hidden,enemy1,10894,start))
assert(not h:BindRecentOwnedAura('target',enemy1,hidden,start))
assert(not h:BindRecentOwnedAura('target',enemy1,10894,hidden))
assert(queries==0)
aura=nil; assert(not bindPain()); aura=other; assert(not bindPain())
aura=hidden; assert(not bindPain())
aura=setmetatable({},{__index=function() error('read locked table') end})
canaccesstable=function() return false end; assert(not bindPain())
canaccesstable=function() return true end
aura=mine; mine.spellId=10893; assert(not bindPain()); mine.spellId=10894
for _,key in ipairs({'spellId','sourceUnit','timeMod','duration','expirationTime'}) do
    local saved=mine[key]; mine[key]=hidden; assert(not bindPain()); mine[key]=saved
end
assert(not h:HasActive() and bindPain() and h:HasActive())
enemy1.unit='nameplate9'; assert(not h:HasActive()); enemy1.unit='nameplate1'
-- Fallback cancels a queued render and consumes its alias. The next
-- verified tick remains eligible on the original nameplate.
advance(start+3); assert(hit(enemy1,'target',32)); h:Pause()
assert(h:HasActive() and hit(enemy1,'nameplate1',32))
advance(start+3.3); assert(#damage==10)
advance(start+6); assert(hit(enemy1,'nameplate1',32)); advance(start+6.3); assert(#damage==11)
advance(start+9); secret=true
assert(not hit(enemy1,'target',32) and h:HasActive(),'preserve ownership without using hidden data')
secret=false; advance(start+12); assert(hit(enemy1,'target',32)); advance(start+12.3); assert(#damage==12)
aura=nil; advance(start+15); assert(not hit(enemy1,'target',32) and not h:HasActive())
-- A validated named cast remains independently usable when a previously
-- public aura is hidden. Removed, avoided and expired casts are inactive.
h:Clear(); start=now; aura=mine; mine.expirationTime=now+18
assert(h:Bind(enemy1,10894,'named') and h:HasActive())
advance(start+3); assert(hit(enemy1,'target',32)); h:Pause()
secret=true; advance(start+6); assert(hit(enemy1,'target',32))
advance(start+6.3); assert(#damage==13)
h:Remove('nameplate1',nil,true); assert(not h:HasActive())
h:Bind(enemy1,10894,'miss')
assert(h:Impact(enemy1,'target',true,'avoid','Miss',false,32) and not h:HasActive())
h:Pause(); h:Remove('nameplate1',nil,true); assert(#damage==13)
h:Bind(enemy1,10894,'expire'); advance(now+18); assert(not h:HasActive())
-- A public cast ID and stable plate give a provisional schedule. Reports
-- can lag the nominal cadence. Require convergence and fresh feedback.
h:Clear(); start=now; secret=true
local count=#damage
assert(h:Bind(enemy1,19280,'delayed',true) and not h:HasActive())
for i=1,5 do
 advance(start+3*i+.105)
 assert(hit(enemy1,'target',32,hidden)); assert(hit(enemy1,'nameplate1',32,hidden))
 advance(start+3*i+.18); assert(#damage==count+i)
end
assert(h.cadence.debuff.offset>.10 and h.cadence.debuff.offset<.11)
advance(start+18-.06); assert(not hit(enemy1,'target',32))
advance(start+18+.105); assert(hit(enemy1,'target',32)); advance(start+18.25)
assert(#damage==count+6)
advance(start+21.10); assert(hit(enemy1,'target',32)); advance(start+21.13)
assert(hit(enemy1,'target',32)); advance(start+21.25)
assert(#damage==count+6,'an ambiguous pair must not render or calibrate')
advance(start+24.105); assert(hit(enemy1,'target',32)); advance(start+24.25)
assert(#damage==count+7,'last tick survives an isolated missed tick')
h:Clear(); assert(not h.cadence); start=now
h:Bind(enemy1,19280,'stale',true); advance(start+9)
assert(not hit(enemy1,'target',32),'do not revive a stale series on a coincidental hit')
h:Clear(); start=now
h:Bind(enemy2,2222,'interrupt',true)
h:Channel('UNIT_SPELLCAST_CHANNEL_START','interrupt',2222,nil)
advance(start+.84); h:Channel('UNIT_SPELLCAST_CHANNEL_STOP','interrupt',2222,nil)
advance(start+1); assert(not hit(enemy2,'target',16),'a clipped channel cannot claim another caster’s tick')
advance(start+2); assert(not hit(enemy2,'target',16))
assert(#damage==count+7,'no synthetic ticks after last impact')
-- Released projectiles must not move a newer application or a public aura.
h:Clear(); start=now
H.projectileSpells={[1111]=true}
h:Bind(enemy1,1111,'old',true); advance(start+.1); h:Bind(enemy1,1111,'new',true)
local impact={kind='hit',plate=enemy1,school=4,at=start+.45}
h:Land(enemy1,1111,'old',impact)
local dot=h.plates[enemy1][1111]
assert(dot.inFlight=='new' and dot.start==now)
advance(start+2.45); assert(not hit(enemy1,'target',4),'unconfirmed projectile claimed a tick')
h:Clear(); start=now
h:Bind(enemy1,1111,'public',true)
h:Attach(enemy1,1111,H.periodicSpells[1111],start+.3,start+8.3,2,true)
impact.at=start+.5; h:Land(enemy1,1111,'public',impact)
assert(h.plates[enemy1][1111].start==start+.3,'public aura start changed')
-- The observer requires a new, readable bar for the exact spell and a
-- surviving recipient. It cannot infer numbers or tick from a timer.
do
 H.periodicSpells[18807]={school=32,period=1,duration=3,channel=true}
 local function bind()
  h:Clear(); start=now
  UnitChannelInfo=function() return nil,nil,nil,start*1000,(start+3)*1000,nil,nil,18807,nil,nil,12 end
  assert(h:Bind(enemy1,18807,'tracked',true,12))
 end
 local function reject()
  advance(start+.01); advance(start+1)
  assert(not hit(enemy1,'target',32) and not h:HasActive(),'invalid channel recovered')
 end
 local base=#damage
 bind(); UnitChannelInfo=nil; reject()
 bind(); UnitChannelInfo=function() end; reject()
 bind(); UnitChannelInfo=function() return nil,nil,nil,hidden,hidden,nil,nil,hidden end; reject()
 bind(); C_Secrets.ShouldUnitSpellCastBeSecret=function() return true end
 UnitChannelInfo=function() error('queried a restricted channel') end
 reject(); C_Secrets.ShouldUnitSpellCastBeSecret=nil
 bind(); UnitChannelInfo=function() return nil,nil,nil,start*1000,(start+3)*1000,nil,nil,2222 end; reject()
 bind(); UnitChannelInfo=function() return nil,nil,nil,start*1000,(start+3)*1000,nil,nil,18807,nil,nil,11 end; reject()
 bind(); UnitChannelInfo=function() return nil,nil,nil,(start-1)*1000,(start+2)*1000,nil,nil,18807 end; reject()
 bind(); h:Channel('UNIT_SPELLCAST_CHANNEL_STOP','tracked',18807); reject()
 bind(); h:Pause(); reject()
 bind(); h:Remove('nameplate1',nil,false); reject()
 bind(); enemy1.unit='nameplate9'; reject(); enemy1.unit='nameplate1'
 bind(); advance(start+.01); UnitChannelInfo=function() end
 advance(start+1); assert(not hit(enemy1,'target',32),'missing STOP kept a stale recovery')
 bind(); advance(start+.01); advance(start+1); assert(hit(enemy1,'target',32))
 advance(start+1.02); assert(hit(enemy1,'target',32)); advance(start+1.2)
 assert(#damage==base,'competing reports earned a recovered tick')
 -- The public timing still belongs to a completed channel on
 -- the first frame. One delayed retry, cancelled by a stop or plate reuse.
 for _,mode in ipairs({'fresh','stale','stop','reuse','pause','conflict'}) do
  bind()
  local reads=0
  UnitChannelInfo=function()
   reads=reads+1
   local t=(reads==1 or mode=='stale') and start-4 or start
   return nil,nil,nil,t*1000,(t+3)*1000,nil,nil,18807,nil,nil,mode=='conflict' and 77 or 12
  end
  advance(start+.033)
  if mode=='stop' then h:Channel('UNIT_SPELLCAST_CHANNEL_STOP','tracked',18807) end
  if mode=='reuse' then enemy1.unit='nameplate9' end
  if mode=='pause' then h:Pause() end
  advance(start+.09); advance(start+.20)
  enemy1.unit='nameplate1'
  assert(reads==((mode=='fresh' or mode=='stale') and 2 or 1),'unexpected retry '..mode)
  advance(start+1)
  assert(hit(enemy1,'target',32)==(mode=='fresh'),'stale timing recovered '..mode)
  advance(start+1.18)
 end
 base=base+1
 assert(#damage==base)
 -- Public pushback update, 1 s, 2 s and one real report near 2.25 s.
 -- STOP alone must never create the partial slot or reopen the old tail.
 local function shortened(update,collision)
  bind()
  h:Channel('UNIT_SPELLCAST_CHANNEL_START','tracked',18807,nil,nil,12)
  advance(start+.2)
  if update then
   UnitChannelInfo=function() return nil,nil,nil,start*1000,(start+2.25)*1000,nil,nil,18807,nil,nil,12 end
   h:Channel('UNIT_SPELLCAST_CHANNEL_UPDATE','tracked',18807,nil,nil,12)
  end
  for i=1,2 do
   advance(start+i); assert(hit(enemy1,'target',32)); advance(start+i+.18)
  end
  advance(start+2.25)
  if not update then h:Channel('UNIT_SPELLCAST_CHANNEL_STOP','tracked',18807) end
  assert(hit(enemy1,'target',32)==update)
  if collision then advance(start+2.26); assert(hit(enemy1,'target',32)) end
  advance(start+2.31)
  base=base+((update and not collision) and 3 or 2)
  assert(#damage==base,'bad shortened channel end')
  advance(start+3); h:Channel('UNIT_SPELLCAST_CHANNEL_STOP','tracked',18807)
  assert(not hit(enemy1,'target',32),'late stop extended shortened channel')
 end
 shortened(true,false); shortened(true,true); shortened(false,false)
 -- A later UPDATE may only adjust a known cast, with a public identity.
 for _,test in ipairs({
   {'wrong',18807,12,12}, {'tracked',18807,13,13}, {hidden,1111,12,12},
   {hidden,hidden,12,13}, {hidden,hidden,12,nil}, {hidden,hidden,13,12}
 }) do
  bind(); advance(start+.01); advance(start+.8)
  local active=h.channel
  UnitChannelInfo=function() return nil,nil,nil,(start+.75)*1000,(start+2.25)*1000,nil,nil,18807,nil,nil,test[4] end
  h:Channel('UNIT_SPELLCAST_CHANNEL_UPDATE',test[1],test[2],enemy1,true,test[3])
  assert(active==h.channel and not active.dot.stop,'conflicting update created or changed a channel')
 end
 bind(); advance(start+.01); advance(start+.8)
 UnitChannelInfo=function() return nil,nil,nil,start*1000,(start+2.25)*1000,nil,nil,18807 end
 h:Channel('UNIT_SPELLCAST_CHANNEL_UPDATE',hidden,hidden,nil,nil,hidden)
 assert(not h.channel.dot.stop,'update with no readable identity')
 C_Secrets.ShouldUnitSpellCastBeSecret=function() return true end
 UnitChannelInfo=function() error('restricted player bar read') end
 h:Channel('UNIT_SPELLCAST_CHANNEL_UPDATE',hidden,hidden,nil,nil,12)
 C_Secrets.ShouldUnitSpellCastBeSecret=nil
 assert(not h.channel.dot.stop)
 h:Clear(); h:Channel('UNIT_SPELLCAST_CHANNEL_UPDATE','tracked',18807,enemy1,true,12)
 assert(not h.channel,'update attached a fresh recipient')
 -- Reproduce the two impact frames in a channel and debuff overlap. Alias order can change,
 -- and the second report may fall only in the debuff's wider window.
 local function overlap(mode,early)
  h:Clear(); start=now; local prior=#damage
  h:Bind(enemy1,19280,'debuff',true)
  advance(start+3); assert(hit(enemy1,'target',32)); advance(start+3.2)
  advance(start+4)
  UnitChannelInfo=function() return nil,nil,nil,(start+4)*1000,(start+7)*1000,nil,nil,18807,nil,nil,12 end
  h:Bind(enemy1,18807,'tracked',true,12)
  if mode=='changed-bar' or mode=='public-start' then
   h:Channel('UNIT_SPELLCAST_CHANNEL_START','tracked',18807,nil,nil,12)
  end
  advance(start+4.01)
  advance(start+5); assert(hit(enemy1,'target',32)); advance(start+5.15)
  if mode=='changed-bar' then
   UnitChannelInfo=function() return nil,nil,nil,(start+4)*1000,(start+7)*1000,nil,nil,18807,nil,nil,13 end
  end
  assert(#damage==prior+2)
  advance(start+(early and 5.935 or 6.002))
  assert(hit(enemy1,'target',32,91))
  if mode~='aliases' and mode~='reversed' then assert(hit(enemy1,'nameplate1',32,91)) end
  if mode=='already-contested' then
   advance(start+5.942); assert(hit(enemy1,'target',32,12))
  end
  if mode=='already-paused' then h:Pause() end
  if mode~='single' then
   advance(start+((mode=='same' or mode=='incomplete' or mode=='extra') and 6.002 or mode=='near' and 6.003 or mode=='later' and 6.075 or 6.035))
   assert(hit(enemy1,'nameplate1',32,73))
   if mode~='aliases' and mode~='incomplete' then assert(hit(enemy1,'target',32,73)) end
   if mode=='extra' then assert(hit(enemy1,'target',32,16)) end
  end
  if mode=='third' then advance(start+6.06); assert(hit(enemy1,'target',32,11)) end
  if mode=='paused' then h:Pause() end
  if mode=='removed' then h:Remove('nameplate1',nil,true) end
  if mode=='reused' then enemy1.unit='nameplate9' end
  advance(start+6.25)
  enemy1.unit='nameplate1'
  if mode=='both' or mode=='later' or mode=='reversed' or mode=='same' or mode=='near' or mode=='public-start' then
   assert(#damage==prior+4 and damage[prior+3].amount==91 and damage[prior+4].amount==73,mode)
   UnitChannelInfo=function() end
   advance(start+7.004); assert(hit(enemy1,'target',32)); advance(start+7.3)
   assert(#damage==prior+5,'lost terminal tick after resolving overlap')
  else assert(#damage==prior+2,'pair must stay ambiguous '..mode) end
 end
 for _,mode in ipairs({'both','later','reversed','single','same','near','extra','incomplete','aliases','third','paused','removed','reused','changed-bar','public-start'}) do
  overlap(mode)
 end
 -- Pending debuff before the first shared frame. Never promote a slot
 -- whose hit was already cancelled, or treat a delayed alias as two hits.
 for _,mode in ipairs({'both','reversed','aliases','third','paused','removed','reused','already-paused','already-contested'}) do
  overlap(mode,true)
 end
 -- Two distinct debuffs (including a first tick) need two independent
 -- reports and a confirmed prior tick. A third impact remains contested.
 H.periodicSpells[172]={school=32,period=3,duration=18,family=172}
 H.periodicSpells[6222]={school=32,period=3,duration=18,family=172}
 local function debuffs(mode)
  h:Clear(); local start=now; local before=#damage
  h:Bind(enemy1,172,'A',true)
  advance(start+3); hit(enemy1,'target',32,47); advance(start+3.20)
  assert(#damage==before+1)
  -- Backdate the second cast relative to the next prospective tick
  -- by using a public owned schedule, just like an aura update.
  h:Attach(enemy1,19280,H.periodicSpells[19280],start+3.02,start+27.02,3,true)
  advance(start+6); hit(enemy1,'target',32,71)
  if mode~='split' then hit(enemy1,'nameplate1',32,71) end
  if mode~='single' then
   advance(start+(mode=='same' and 6 or 6.018))
   hit(enemy1,'nameplate1',32,55)
   if mode~='split' then hit(enemy1,'target',32,55) end
  end
  if mode=='third' then advance(start+6.065); hit(enemy1,'target',32,19) end
  if mode=='pause' then h:Pause() end
  if mode=='reuse' then enemy1.unit='nameplate9' end
  if mode=='remove' then h:Remove('nameplate1',nil,true) end
  if mode=='refresh' then h:Bind(enemy1,6222,'refresh',true) end
  advance(start+6.31); enemy1.unit='nameplate1'
  if mode=='both' then
   assert(#damage==before+3 and damage[before+2].amount+damage[before+3].amount==126)
   assert(h.cadence and #h.cadence.debuff.samples==1,'overlap trained the timing clock')
  else assert(#damage==before+1,'debuff overlap '..mode) end
 end
 for _,mode in ipairs({'both','same','split','third','single','pause','reuse','remove','refresh'}) do debuffs(mode) end
 -- Repeated debuffs on one recipient. Two established schedules can
 -- use simultaneous reports. A single stream or extra hit is insufficient.
 for _,mode in ipairs({'both','one','extra','reverse'}) do
  h:Clear(); local stamp=now; local before=#damage
  h:Bind(enemy1,172,'A',true)
  advance(stamp+3); hit(enemy1,'target',32,10); advance(stamp+3.2)
  h:Attach(enemy1,19280,H.periodicSpells[19280],stamp+3.02,stamp+27.02,3,true)
  advance(stamp+6); hit(enemy1,'target',32,71)
  advance(stamp+6.018); hit(enemy1,'target',32,55); advance(stamp+6.3)
  assert(#damage==before+3)
  advance(stamp+9)
  hit(enemy1,'nameplate1',32,45); hit(enemy1,'nameplate1',32,64)
  if mode~='one' then
   hit(enemy1,'target',32,mode=='reverse' and 64 or 45)
   hit(enemy1,'target',32,mode=='reverse' and 45 or 64)
  end
  if mode=='extra' then hit(enemy1,'target',32,53) end
  advance(stamp+9.3)
  if mode=='both' or mode=='reverse' then
   assert(#damage==before+5 and damage[before+4].amount+damage[before+5].amount==109)
  else assert(#damage==before+3,'unverified DoT pair '..mode) end
 end
end
""")
print("PASS: periodic binding, Plague, hybrids, aliases, shared auras, restrictions, fallback, channels and spell metadata")
