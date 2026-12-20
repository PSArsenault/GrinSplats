from pathlib import Path
import sys
sys.path.insert(0,str(Path(__file__).resolve().parent.parent/'test-runtime'))
from lupa.lua54 import LuaRuntime
root=Path(__file__).resolve().parent
lua=LuaRuntime(unpack_returned_tuples=True)
ns=lua.table()
lua.execute((root/'GrinHits/Logic.lua').read_text(),'GrinHits',ns)
lua.execute((root/'GrinHits/Pain.lua').read_text(),'GrinHits',ns)
lua.execute((root/'GrinHits/PeriodicData.lua').read_text(encoding='utf-8'),'GrinHits',ns)
lua.execute((root/'GrinHits/GroundData.lua').read_text(encoding='utf-8'),'GrinHits',ns)
lua.execute((root/'GrinHits/Periodic.lua').read_text(encoding='utf-8'),'GrinHits',ns)
lua.globals().H=ns
lua.execute('''
local k,n,c=H.Feedback('WOUND','CRITICAL',123,false)
assert(k=='hit' and n==123 and c)
assert(H.Feedback('HEAL','',10,false)==nil)
assert(H.Feedback('HEAL','',10,true)=='heal')
assert(H.Feedback('ENERGIZE','',20,true)==nil)
local k,n=H.Feedback('WOUND','ABSORB',0,false); assert(k=='avoid' and n=='Absorb')
assert(H.Feedback('MISS','',0,false)=='avoid')
assert(H.Feedback('WOUND','',-1,false)==nil)
assert(H.Feedback('WOUND','',0/0,false)==nil)
local secret=setmetatable({}, {__tostring=function() error('secret formatting') end,
 __lt=function() error('secret comparison') end, __add=function() error('secret math') end})
function issecretvalue(v) return rawequal(v,secret) end
local k,n,c=H.Feedback('WOUND','CRITICAL',secret,false)
assert(k=='hit' and rawequal(n,secret) and c)
local _,_,hiddenCrit=H.Feedback('WOUND',secret,secret,false); assert(not hiddenCrit)
assert(H.Feedback(secret,'',1,false)==nil)
assert(H.Alpha(0)==0 and H.Alpha(.5)==1 and H.Alpha(1.3)==0)
''')
# UI smoke test: synthetic events only; never connect to or operate the game.
lua.execute('''
frames={}; fontCalls={}; timerQueue={}; SlashCmdList={}; UISpecialFrames={}; now=0
local M={}
function M:SetScript(k,f) self.scripts[k]=f end
function M:HookScript(k,f)
 local previous=self.scripts[k]
 self.scripts[k]=function(...) if previous then previous(...) end; f(...) end
end
function M:SetupMenu(generator) self.menuGenerator=generator; self:GenerateMenu() end
function M:GenerateMenu()
 self.radio={}
 self.menuGenerator(self,{CreateRadio=function(_,title,selected,choose,id)
  local entry={selected=selected,choose=choose,id=id}
  function entry:GetData() return self.id end
  function entry:AddInitializer(init) self.init=init end
  self.radio[title]=entry
  return entry
 end})
end
function M:SetScrollChild(child) self.scrollChild=child end
function M:SetSize(w,h) self.w,self.h=w,h end
function M:SetWidth(w) self.w=w end
function M:GetWidth() return self.w end
function M:SetVerticalScroll(offset) self.scrollOffset=offset end
function M:SetPoint(...) self.anchor={...} end
function M:GetCenter() error('restricted frame measurement') end
function M:SetAlpha(value) self.alpha=value end
function M:SetScale(value) self.scale=value end
function M:SetFrameLevel(value) self.level=value end
function M:SetText(value)
 self.title=value
 if self.scripts.OnTextChanged then self.scripts.OnTextChanged(self) end
end
function M:GetText() return rawget(self,'title') or '' end
function M:SetColorRGB(r,g,b) self.rgb={r,g,b} end
function M:SetEnabled(value) self.enabled=value end
function M:SetChecked(value) self.checked=value end
function M:GetChecked() return self.checked end
function M:SetValue(value)
 if rawget(self,'value')~=value then
  self.value=value
  if self.scripts.OnValueChanged then self.scripts.OnValueChanged(self,value) end
 end
end
function M:SetShown(value) self.hidden=not value end
function M:Hide() self.hidden=true end
function M:Show() self.hidden=false end
function M:CreateFontString()
 local f={SetText=function(self,v) self.value=v; fontCalls[#fontCalls+1]=v end,
          SetFont=function(self,path,size,flags) self.font={path,size,flags} end,
          GetStringWidth=function(self) return #self.value*7 end}
 return setmetatable(f,{__index=function() return function() end end})
end
function M:CreateTexture()
 return setmetatable({SetColorTexture=function(self,...) self.color={...} end,SetVertexColor=function(self,...) self.color={...} end},{__index=function() return function() end end})
end
setmetatable(M,{__index=function(_,key)
 if key=='rank' or key=='position' or key=='plate' or key=='plateToken' then return nil end
 return function() end
end})
function CreateFrame(kind,name,parent,template)
 local f=setmetatable({scripts={},Low=false,High=false,parent=parent}, {__index=M})
 if name then _G[name]=f end
 if template=='UICheckButtonTemplate' then f.Text=f:CreateFontString() end
 if template=='WowStyle1DropdownTemplate' then
  f.Text=f:CreateFontString()
  f.Arrow=f:CreateTexture()
  function f.Text:SetAlpha(a) self.alpha=a end
  function f.Text:SetFontObject(face) self.face=face end
  function f.Text:GetFont() return self.face.path end
  function f.Text:GetUnboundedStringWidth() return 130 end
  f.strokes={}
  function f:CreateTexture()
   local t=M.CreateTexture(self)
   function t:Hide() self.visible=false end
   function t:Show() self.visible=true end
   self.strokes[#self.strokes+1]=t
   return t
  end
 end
 if template=='InputScrollFrameTemplate' then
  f.CharCount=f:CreateFontString()
  f.EditBox=CreateFrame('EditBox',nil,f)
  f.EditBox:SetScript('OnTextChanged',function() f.layoutUpdated=true end)
 end
 if template=='ScrollFrameTemplate' then
  f.ScrollBar={SetHideIfUnscrollable=function(self,value) self.autoHide=value end}
 end
 frames[#frames+1]=f; return f
end
function GetTime() return now end
function IsInGroup() return grouped or false end
function IsInRaid() return raid or false end
function UnitCanAttack() return true end
function UnitIsUnit(a,b) return a==b end
function UnitCanAssist() return false end
threat={player={target=1},pet={}}
function UnitThreatSituation(who,unit) return threat[who][unit] end
function UnitAffectingCombat(unit) return unit=='target' or unit=='nameplate8' end
function UnitExists(unit) return (unit=='pet' and hasPet==true) or (plates and plates[unit]~=nil) end
function UnitPlayerOrPetInParty(unit) return unit==partyUnit end
function UnitPlayerOrPetInRaid(unit) return unit==raidUnit end
C_Timer={After=function(_,f) timerQueue[#timerQueue+1]=f end}
local function fakeFont(path) return {GetFont=function() return path,12,'OUTLINE' end} end
GrinTestNativeFont=fakeFont('Fonts/ClientFace.ttf')
GrinTestDuplicate=fakeFont('FONTS/CLIENTFACE.TTF')
GrinTestAddonFont=fakeFont('Interface/AddOns/Other/Other.ttf')
function GetFonts() return {'GrinTestNativeFont','GrinTestDuplicate','GrinTestAddonFont'} end
UIParent={GetEffectiveScale=function() return .8 end}
function UIParent:CreateFontString()
 assert(not testProbe)
 local probe={}
 testProbe=probe
 function probe:SetSize(w,h) self.sized=w>0 and h>0 end
 function probe:SetPoint() self.anchored=true end
 function probe:SetAlpha(a) self.alpha=a end
 function probe:Hide() self.hidden=true end
 function probe:Show() self.hidden=false end
 function probe:SetFont(path,size,flags)
  assert(path:find('GrinPixelText.ttf',1,true) and size==14)
  if probeFault=='error' then error('font not ready') end
  if probeFault=='missing' then return false end
  self.path=path
 end
 function probe:GetFont() return probeFault=='wrong' and 'Fonts/ARIALN.TTF' or self.path end
 function probe:SetText(text) self.text=text end
 function probe:GetUnboundedStringWidth()
  if self.hidden or not self.sized or not self.anchored or self.alpha~=0 then return 0 end
  return probeFault=='boxes' and 32 or ({iiii=12,mmmm=36})[self.text]
 end
 return probe
end
local function plate(token)
 return {namePlateUnitToken=token,IsForbidden=function() return false end,IsShown=function() return true end}
end
plates={player=plate('nameplate2'),target=plate('nameplate1')}
C_NamePlate={GetNamePlateForUnit=function(unit)
 assert(unit=='target' or not unit:match('target$'),'invalid compound nameplate lookup: '..unit)
 return plates[unit]
end}
''')
lua.execute((root/'GrinHits/BlizzardText.lua').read_text(),'GrinHits',ns)
lua.execute('''
values={floatingCombatTextCombatDamage_v2='1',floatingCombatTextCombatHealing_v2='0',enableFloatingCombatText='1'}
C_CVar={GetCVar=function(k) return values[k] end,SetCVar=function(k,v) values[k]=v end}
GrinHitsCharDB={enabled=true}
H.SyncBlizzardText(); assert(values.floatingCombatTextCombatDamage_v2=='0')
H.SyncBlizzardText(); assert(GrinHitsCharDB.blizzardTextBackup.floatingCombatTextCombatDamage_v2=='1')
H.RestoreBlizzardText()
assert(values.floatingCombatTextCombatDamage_v2=='1' and values.floatingCombatTextCombatHealing_v2=='0')
assert(GrinHitsCharDB.blizzardTextBackup==nil)
H.SyncBlizzardText(); values.enableFloatingCombatText='1'; GrinHitsCharDB.enabled=false; H.SyncBlizzardText()
assert(values.enableFloatingCombatText=='1' and values.floatingCombatTextCombatDamage_v2=='1')
GrinHitsCharDB=nil
''')
lua.execute((root/'GrinHits/Profiles.lua').read_text(),'GrinHits',ns)
lua.execute((root/'GrinHits/GrinHits.lua').read_text(),'GrinHits',ns)
lua.execute((root/'GrinHits/Settings.lua').read_text(),'GrinHits',ns)
lua.execute('''
Settings={RegisterCanvasLayoutCategory=function(panel,name)
 assert(not settingsPanel and name=='GrinSplats' and panel.hidden)
 settingsPanel=panel
 function panel:IsVisible() return not self.hidden end
 function panel:Show()
  if not self.hidden then return end
  self.hidden=false
  self.scripts.OnShow(self)
 end
 function panel:Hide()
  if self.hidden then return end
  self.hidden=true
  if self.scripts.OnHide then self.scripts.OnHide(self) end
 end
 return {GetID=function() return 42 end}
end,
 RegisterAddOnCategory=function(category) assert(not settingsCategory); settingsCategory=category end,
 OpenToCategory=function(id) assert(id==settingsCategory:GetID()); settingsPanel:Show() end}
StaticPopupDialogs={}
-- Offline replays load only the mock above, up to assert(SLASH_GRINHITS3
''')
lua.execute('''
assert(SLASH_GRINHITS3=='/grinsplats')
local dispatch=frames[1].scripts.OnEvent
function UnitGUID() return nil end -- register PARTY_KILL, default to unavailable identities
dispatch(frames[1],'ADDON_LOADED','GrinHits')
assert(settingsCategory and settingsPanel.hidden and settingsPanel.scripts.OnShow)
assert(not H.RefreshGroupSettings and not StaticPopupDialogs.GRINHITS_RESET_SETTINGS)
assert(not H.pixelTextFont and not testProbe)
assert(GrinHitsCharDB.style=='Splat')
assert(GrinHitsCharDB.otherFights==false)
probeFault='missing'
dispatch(frames[1],'PLAYER_ENTERING_WORLD')
assert(not H.pixelTextFont and testProbe.hidden)
for _,fault in ipairs({'wrong','error','boxes'}) do
 probeFault=fault
 assert(not H.LoadPixelText() and testProbe.hidden)
end
probeFault=nil
assert(values.floatingCombatTextCombatDamage_v2=='0')
dispatch(frames[1],'PLAYER_LOGOUT')
assert(values.floatingCombatTextCombatDamage_v2=='1')
dispatch(frames[1],'PLAYER_ENTERING_WORLD')
assert(H.pixelTextFont and H.pixelTextFont:find('GrinPixelText.ttf',1,true) and testProbe.hidden)
assert(values.floatingCombatTextCombatDamage_v2=='0')
local count=#frames
assert(count==12 and frames[count]==settingsPanel) -- event frame, two lanes, eight splats, one empty settings panel
for i=1,100 do dispatch(frames[1],'UNIT_COMBAT','target','WOUND','',i,1) end
assert(#frames==count and fontCalls[#fontCalls]==100)
dispatch(frames[1],'UNIT_COMBAT','target','WOUND','CRITICAL',200,1)
assert(frames[8].border[1].color[1]==1 and frames[8].border[1].color[2]==.78)
local beforeSmall=#fontCalls
dispatch(frames[1],'UNIT_COMBAT','target','WOUND','',1,1)
assert(#fontCalls==beforeSmall) -- keep four larger active hits
assert(frames[8].level==30 and frames[9].level==20)
H.SetCritSize(true,1.5); assert(frames[8].scale==1.5 and frames[9].scale==1)
H.SetCritSize(false,1.5); assert(frames[8].scale==1)
for i=1,4 do dispatch(frames[1],'UNIT_COMBAT','target','WOUND','',200+i,1) end
assert(frames[8].border[1].color[1]==.04) -- reused splat must lose crit trim
assert(frames[7].anchor[2]==plates.target) -- target lane follows target's plate
assert(frames[7].anchor[5]==GrinHitsCharDB.plateOffset-18)
local saved=plates.target
plates.target=nil
local beforeMissing=#fontCalls
dispatch(frames[1],'UNIT_COMBAT','target','WOUND','',101,1)
assert(#fontCalls==beforeMissing) -- no screen-centre fallback
plates.target=saved
dispatch(frames[1],'UNIT_COMBAT','target','WOUND','',102,1)
dispatch(frames[1],'NAME_PLATE_UNIT_REMOVED','nameplate1')
assert(frames[7].scripts.OnUpdate and frames[7].finishing)
local before=#fontCalls; grouped=true
dispatch(frames[1],'GROUP_ROSTER_UPDATE')
dispatch(frames[1],'UNIT_COMBAT','target','WOUND','',999,1)
assert(#fontCalls==before)
dispatch(frames[1],'UNIT_COMBAT','player','WOUND','',22,1)
assert(#fontCalls==before and values.floatingCombatTextCombatDamage_v2=='1')
H.SetDisplayOption('useParty',true)
dispatch(frames[1],'UNIT_COMBAT','player','WOUND','',23,1)
assert(fontCalls[#fontCalls]==23)
assert(frames[2].anchor[2]==plates.player)
now=2
for _,f in ipairs(frames) do if f.scripts.OnUpdate then f.scripts.OnUpdate(f) end end
for _,f in ipairs(frames) do assert(not f.scripts.OnUpdate) end
SlashCmdList.GRINHITS('off'); before=#fontCalls
assert(values.floatingCombatTextCombatDamage_v2=='1')
dispatch(frames[1],'UNIT_COMBAT','player','WOUND','',24,1)
assert(#fontCalls==before)
''')
lua.execute('''
GrinHitsCharDB.enabled=true; grouped=false
local dispatch=frames[1].scripts.OnEvent
dispatch(frames[1],'GROUP_ROSTER_UPDATE')
-- Every frame measurement throws in this mock, matching the live client.
dispatch(frames[1],'UNIT_COMBAT','target','WOUND','',50,1)
assert(frames[8].active)
dispatch(frames[1],'NAME_PLATE_UNIT_REMOVED','nameplate1')
dispatch(frames[1],'PLAYER_TARGET_CHANGED')
assert(frames[8].active and frames[7].finishing)
plates.nameplate3=plates.target
dispatch(frames[1],'NAME_PLATE_UNIT_ADDED','nameplate3')
assert(not frames[7].scripts.OnUpdate and not frames[8].active)
local slots={{active=true,started=1,rank=10},{active=true,started=1.1,rank=30},
 {active=true,started=1.2,rank=20},{active=true,started=1.3,rank=40}}
assert(H.ChooseSlot(slots,5,1.4,1)==nil)
assert(H.ChooseSlot(slots,25,1.4,1)==1)
slots[2].rank=nil; assert(H.ChooseSlot(slots,5,1.4,1)==1)
assert(H.ChooseSlot(slots,5,3,3)==3)
function UnitIsPlayer() return false end
plates.nameplate1=plates.target
C_NamePlate.GetNamePlates=function() return {plates.target} end
C_Timer.NewTimer=function(delay,run)
 local timer={delay=delay,Cancel=function(self) self.cancelled=true end}
 timer.callback=function()
  assert(not timer.cancelled and not timer.fired)
  timer.fired=true; now=now+delay; run()
 end
 ticker=timer; return timer
end
local beforePreview=#frames
H.SetTestMode(true)
local count=#frames
assert(count==beforePreview+10 and H.testMode)
for i=1,20 do ticker.callback() end
assert(#frames==count) -- reuse the nearby preview pool
H.SetTestMode(false); assert(ticker.cancelled and not H.testMode)
for _,f in ipairs(frames) do assert(not f.scripts.OnUpdate) end
''')
lua.execute('''
local dispatch=frames[1].scripts.OnEvent
local function send(action,flag)
 now=now+2
 local count=#fontCalls
 dispatch(frames[1],'UNIT_COMBAT','player',action,flag,0,1)
 assert(#fontCalls==count+1)
 return frames[2].lastSlot.number
end
local words={'Miss','Dodge','Parry','Immune','Evade','Resist','Absorb','Block','Deflect','Reflect'}
table.sort(words)
assert(table.concat(words,',')==table.concat(H.avoidLabels,','))
for _,id in ipairs({'pixel','morpheus.ttf'}) do
 H.SetNumberFont('damageFont',id)
 local digits=H.NumberFontSpec(id)
 for _,zeros in ipairs({false,true}) do
  H.SetDisplayOption('zeroAvoids',zeros)
  for _,word in ipairs(words) do
   for _,action in ipairs({word:upper(),'WOUND','HEAL'}) do
    local text=send(action,action==word:upper() and '' or word:upper())
    assert(text.value==(zeros and '0' or word))
    if zeros then
     assert(text.font[1]==digits and text.font[2]==14)
    elseif id=='pixel' then
     assert(text.font[1]==H.pixelTextFont and text.font[2]==(#word>=6 and 10 or 11))
    else
     assert(text.font[1]==digits and text.font[2]==11)
    end
   end
  end
  local text=send('WOUND','UNKNOWN')
  assert(text.value=='0' and text.font[1]==digits and text.font[2]==14)
 end
end
H.SetDisplayOption('zeroAvoids',false)
H.SetNumberFont('damageFont','pixel')
local path=H.pixelTextFont
H.pixelTextFont=nil
assert(send('RESIST','').font[1]==H.NumberFontSpec('wow'))
H.pixelTextFont=path
assert(send('RESIST','').font[1]==path)
''')
print('PASS: all 10 outcomes through direct, WOUND and HEAL events with Grin Pixel, native, zero and fallback text')
lua.execute('''
function StaticPopup_Show(id) shownDialog=id end
function StaticPopup_Hide(id) if shownDialog==id then shownDialog=nil end end
ColorPickerFrame={
 SetupColorPickerAndShow=function(self,info)
  self.info=info; self.shown=true; self.cancelFunc=info.cancelFunc
  self.r,self.g,self.b=info.r,info.g,info.b; info.swatchFunc()
 end,
 IsShown=function(self) return self.shown end,
 Hide=function(self) self.shown=false end,
 GetExtraInfo=function(self) return self.info.extraInfo end,
 GetColorRGB=function(self) return self.r,self.g,self.b end,
}
local faces={}
function CreateFont(name)
 assert(not faces[name])
 local face={}
 function face:SetFont(path,size,flags)
  if path=='missing' then error('Unavailable font') end
  if path=='bad' then return false end
  if path=='empty' then return end
  if failTextFace and path:find('GrinPixelText.ttf',1,true) then return false end
  self.path,self.size,self.flags=path,size,flags
 end
 function face:GetFont() return self.path,self.size,self.flags end
 faces[name]=face
 return face
end
H.pixelTextFont=nil
probeFault='boxes'
-- Opening through Blizzard's category list never calls the addon's slash handler.
assert(settingsPanel.hidden and not H.RefreshGroupSettings and not GrinSplatsTransferDialog)
settingsPanel:Show()
assert(H.RefreshGroupSettings and StaticPopupDialogs.GRINHITS_RESET_SETTINGS and not GrinSplatsTransferDialog)
local controls,sliders,offsetSliders,menus={},{},{},{}
for _,frame in ipairs(frames) do
 local title=rawget(frame,'title') or (rawget(frame,'Text') and frame.Text.value)
 if title and not ((title=='Damage' or title=='Healing') and controls[title]) then controls[title]=frame end
 if frame.scripts.OnValueChanged then
  local list=frame.scripts.OnMouseUp and sliders or offsetSliders
  list[#list+1]=frame
 end
 if rawget(frame,'menuGenerator') then menus[#menus+1]=frame end
end
local function click(title)
 local control=assert(controls[title],title)
 control.scripts.OnClick(control)
end
assert(menus[1].Text.alpha==0 and #menus[1].strokes>60 and menus[1].strokes[1].visible)
assert(menus[2].Text.alpha==0 and #menus[2].strokes>80 and menus[2].strokes[1].visible)
assert(not controls.General.enabled and controls.General.anchor[2]==0)
local function panelSample()
 for _,frame in ipairs(frames) do
  if rawget(frame,'unit')=='panelSample' then return frame end
 end
end
local sample=assert(panelSample())
local sidebar=sample.fixedAnchor.parent
settingsCanvas=sample.fixedAnchor
assert(sidebar.parent==settingsPanel and controls.Damage.parent==sidebar and controls.Healing.parent==sidebar and controls.Both.parent==sidebar)
assert(controls['Static test'].parent==sidebar and controls['Static test'].checked and not controls['Nameplates and portrait'].checked and sample.scripts.OnUpdate)
assert(sample.slots[1].active and not sample.slots[1].isCrit and type(sample.slots[1].rank)=='number')
ticker.callback()
assert(sample.slots[2].active and sample.slots[2].isCrit)
click('Both'); assert(sample.scripts.OnUpdate)
local function checkPreview(title, expectDamage, expectHeals)
 click(title)
 local damage,heals,critHeal,critDamage=false,false,false,false
 local function record()
  local slot=assert(sample.lastSlot)
  if slot.kind=='heal' then heals=true; critHeal=critHeal or slot.isCrit
  else damage=true; critDamage=critDamage or slot.isCrit end
 end
 record()
 local delays={}
 for i=1,12 do
  assert(ticker.delay>=.11 and ticker.delay<=1.3)
  delays[ticker.delay]=true
  ticker.callback()
  record()
 end
 assert(next(delays,next(delays)),'static cadence must vary')
 assert(damage==expectDamage and critDamage==expectDamage and heals==expectHeals and critHeal==expectHeals)
end
checkPreview('Damage',true,false)
checkPreview('Healing',false,true)
checkPreview('Both',true,true)
for _,mode in ipairs({'Damage','Healing','Both'}) do
 click(mode)
 for i=1,8 do if ticker.delay==1.3 then break end; ticker.callback() end
 assert(ticker.delay==1.3)
 ticker.callback()
 local amounts={sample.lastSlot.rank}
 for i=2,5 do
  assert(ticker.delay>=.11 and ticker.delay<=.18)
  ticker.callback()
  assert(sample.lastSlot.started==now and (mode=='Both' or (sample.lastSlot.kind=='heal')==(mode=='Healing')))
  amounts[i]=sample.lastSlot.rank
 end
 local visible={}
 for i,slot in ipairs(sample.slots) do
  assert(slot.active and now-slot.started<1)
  visible[i]=slot.rank
 end
 table.sort(amounts); table.sort(visible)
 assert(#visible==4 and ticker.delay==1.25)
 for i,value in ipairs(visible) do assert(value==amounts[i+1]) end
end
assert(#offsetSliders==2 and menus[1].radio['ClientFace'] and not menus[1].radio.Other)
local nativeCount=0
for _,entry in ipairs(H.fonts) do if entry[1]=='clientface.ttf' then nativeCount=nativeCount+1 end end
assert(nativeCount==1)
click('Friendly'); offsetSliders[1]:SetValue(-23); offsetSliders[2]:SetValue(17)
click('Self'); offsetSliders[1]:SetValue(14); offsetSliders[2]:SetValue(-8)
click('Enemy'); offsetSliders[2]:SetValue(22)
click('Friendly'); assert(offsetSliders[1].value==-23 and offsetSliders[2].value==17)
click('Reset position'); assert(GrinHitsCharDB.unitOffsets.friendly.x==0 and GrinHitsCharDB.unitOffsets.enemy.y==22)
click('Self'); assert(offsetSliders[1].value==14 and offsetSliders[2].value==-8)
click('Reset position'); click('Enemy'); click('Reset position')
local function choose(caption,index)
 local entry=menus[index] and menus[index].radio[caption]
 if entry then entry.choose(entry.id); assert(entry.selected(entry.id)); return end
 for _,control in ipairs(frames) do
  if rawget(control,'caption') and control.caption.value==caption then
   index=index-1
   if index==0 then control.scripts.OnClick(control); return end
  end
 end
 error('Missing choice: '..caption)
end
for _,entry in ipairs(H.healStyles) do
 choose(entry[2],1)
 assert(sample.lastSlot.kind=='heal' and sample.lastSlot.artStyle==entry[1] and GrinHitsCharDB.style=='Splat')
end
assert(GrinHitsCharDB.healFont=='damage' and menus[2].radio['Same as Damage hitsplats']
 and not menus[1].radio['Same as Damage hitsplats'])
do
 -- Menu regions are pooled and cannot use SetFont. Only independent Font objects can.
 local function region(title)
  local text={value=title}
  function text:SetAlpha(value) self.alpha=value end
  function text:GetFont() return wrongMenuFace and 'Fonts/ARIALN.TTF' or self.face.path end
  function text:SetFont() error('Menu compositor disallows SetFont') end
  function text:SetFontObject(face) self.face=face end
  function text:GetText() return self.value end
  function text:SetTextToFit(value) assert(self.face); self.value=value; self.refit=true end
  function text:GetUnboundedStringWidth() return #self.value*8 end
  function text:SetPoint(point) self.point=point end
  function text:SetJustifyH() end
  function text:SetHeight() end
  function text:SetTextColor() end
  return text
 end
 local function openRow(index,title,fail)
  local entry=assert(menus[index].radio[title])
  local row={fontString=region(title),runs={}}
  function row:AttachTexture()
   local t={}
   function t:SetSize(w,h) self.w,self.h=w,h end
   function t:SetPoint(_,ref,_,x,y) assert(ref==row.fontString); self.x,self.y=x,y end
   function t:ClearAllPoints() end
   function t:SetColorTexture(r,g,b,a) assert(r==1 and g==1 and b==1 and a==1) end
   function t:Show() self.visible=true end
   self.runs[#self.runs+1]=t
   return t
  end
  function row:AttachFontString() assert(not self.sample); self.sample=region(); return self.sample end
  local width,height=entry.init(row,entry)
  assert(row.fontString.value==title)
  if fail then assert(not row.sample and not row.fontString.face); return end
  if entry.id=='pixel' or (entry.id=='damage' and GrinHitsCharDB.damageFont=='pixel') then
   if H.pixelTextFont and not failTextFace and not wrongMenuFace then
    assert(row.fontString.refit and row.fontString.face.path==H.pixelTextFont)
    assert(row.fontString.alpha==1 and #row.runs==0)
   else
    assert(row.fontString.alpha==0 and #row.runs>=60)
    for _,t in ipairs(row.runs) do
     assert(t.visible and t.x>=0 and t.x+t.w<=width-44-row.sample:GetUnboundedStringWidth())
     assert(t.y<height/2 and t.y-t.h>=-height/2)
    end
   end
   assert(row.sample.face.path==H.NumberFontSpec('pixel'))
  else
   assert(row.fontString.refit and row.fontString.face==row.sample.face)
  end
  assert(row.sample.value=='1234' and row.sample.point=='RIGHT')
  if #row.runs==0 then assert(width>=row.fontString:GetUnboundedStringWidth()+row.sample:GetUnboundedStringWidth()+32) end
  assert(height>=20)
  return row.sample.face
 end
 openRow(1,'Grin Pixel (Default)')
 openRow(2,'Same as Damage hitsplats')
 local countRuns=#menus[1].strokes
 choose('Grin Pixel (Default)',1)
 assert(#menus[1].strokes==countRuns and menus[1].strokes[1].visible)
 probeFault=nil
 failTextFace=true
 openRow(1,'Grin Pixel (Default)')
 failTextFace=false
 wrongMenuFace=true
 openRow(1,'Grin Pixel (Default)')
 openRow(2,'Same as Damage hitsplats')
 wrongMenuFace=false
 local pixel=openRow(1,'Grin Pixel (Default)')
 choose('Grin Pixel (Default)',1)
 assert(menus[1].Text.face.path==H.pixelTextFont and menus[2].Text.face.path==H.pixelTextFont)
 assert(menus[1].Text.alpha==1 and not menus[1].strokes[1].visible and not menus[2].strokes[1].visible)
 assert(pixel.path:find('GrinPixelNumbersFine.ttf',1,true) and pixel.flags=='MONOCHROME')
 assert(openRow(2,'Same as Damage hitsplats')==pixel)
 for _,font in ipairs(H.fonts) do
  local face=openRow(1,font[2])
  local path,_,flags=H.NumberFontSpec(font[1])
  assert(face.path==path and face.flags==flags and openRow(2,font[2])==face)
 end
 choose('Morpheus',1)
 assert(menus[1].Text.face==menus[2].Text.face and menus[1].Text.face.path:lower():find('morpheus.ttf',1,true))
 assert(openRow(2,'Same as Damage hitsplats')==openRow(1,'Morpheus'))
 menus[1]:GenerateMenu(); menus[2]:GenerateMenu()
 assert(openRow(1,'Grin Pixel (Default)')==pixel)
 assert(openRow(2,'Same as Damage hitsplats').path:lower():find('morpheus.ttf',1,true))
 local count=0
 for _ in pairs(faces) do count=count+1 end
 assert(count==#H.fonts+1 and GrinHitsCharDB.healFont=='damage')
 local spec=H.NumberFontSpec
 H.NumberFontSpec=function(id) return id,14,'OUTLINE' end
 for _,bad in ipairs({'missing','bad','empty'}) do
  local entry=menus[1].radio['ClientFace']
  entry.id=bad
  openRow(1,'ClientFace',true)
  entry.id='clientface.ttf'
 end
 H.NumberFontSpec=spec
 assert(openRow(1,'ClientFace').path=='Fonts/ClientFace.ttf')
 choose('Grin Pixel (Default)',1)
 assert(openRow(2,'Same as Damage hitsplats')==pixel)
end
choose('Morpheus',1); choose('Same as Damage hitsplats',2)
assert(sample.lastSlot.kind=='heal' and sample.lastSlot.number.font[1]:lower():find('morpheus.ttf',1,true))
choose('Grin Pixel (Default)',1)
choose('Arial Narrow',2)
assert(GrinHitsCharDB.healFont=='wow' and GrinHitsCharDB.damageFont=='pixel' and sample.lastSlot.number.font[1]=='Fonts\\\\ARIALN.TTF')
choose('Arial Narrow',1)
assert(sample.lastSlot.kind=='hit' and sample.lastSlot.number.font[1]=='Fonts\\\\ARIALN.TTF')
for _,title in ipairs({'Friz Quadrata','Morpheus','Skurri','ClientFace'}) do
 choose(title,1); assert(sample.lastSlot.kind=='hit' and sample.lastSlot.number.font[3]=='OUTLINE')
end
choose('Grin Pixel (Default)',1); choose('Grin Pixel (Default)',2); choose('Plus',1)
assert(sample.lastSlot.number.font[1]:find('GrinPixelNumbersFine.ttf',1,true))
controls['Show healing']:SetChecked(false); click('Show healing')
assert(not controls.Healing.enabled and controls.Damage.enabled and controls.Both.enabled)
assert(controls['Healing color'].enabled and controls['Damage crit color'].enabled and controls['Healing crit color'].enabled)
controls['Show healing']:SetChecked(true); click('Show healing')
local damageCheck=controls['Show damage']
assert(damageCheck.checked)
damageCheck:SetChecked(false); click('Show damage')
assert(not controls.Damage.enabled and controls.Healing.enabled and controls.Both.enabled)
for i=1,12 do assert(sample.lastSlot.kind=='heal'); ticker.callback() end
do
 local event=frames[1].scripts.OnEvent
 local calls=#fontCalls
 event(frames[1],'UNIT_COMBAT','player','WOUND','CRITICAL',1842,4)
 event(frames[1],'UNIT_COMBAT','player','DODGE','',0,1)
 event(frames[1],'UNIT_COMBAT','target','WOUND','',42,4)
 assert(#fontCalls==calls)
 event(frames[1],'UNIT_COMBAT','player','HEAL','',419,2)
 assert(fontCalls[#fontCalls]==419)
end
controls['Show healing']:SetChecked(false); click('Show healing')
assert(not controls.Both.enabled and not sample.scripts.OnUpdate and not controls['Static test'].enabled)
damageCheck:SetChecked(true); click('Show damage')
controls['Show healing']:SetChecked(true); click('Show healing')
click('Both')
local zeros=controls['Show 0 for misses and avoids']
assert(not zeros.checked)
zeros:SetChecked(true); click('Show 0 for misses and avoids')
assert(GrinHitsCharDB.zeroAvoids and sample.slots[1].number.value=='0')
assert(sample.slots[1].number.font[1]:find('GrinPixelNumbersFine.ttf',1,true))
zeros:SetChecked(false); click('Show 0 for misses and avoids')
assert(H.Feedback(sample.slots[1].number.value:upper(),'',0,false)=='avoid')
assert(sample.slots[1].number.font[1]==H.pixelTextFont)
local static=controls['Static test']
static:SetChecked(false); click('Static test'); assert(not sample.scripts.OnUpdate)
sliders[1].scripts.OnMouseUp(sliders[1]); assert(not sample.scripts.OnUpdate)
static:SetChecked(true); click('Static test'); assert(sample.scripts.OnUpdate)
assert(#sliders==3 and sliders[1].enabled and not sliders[2].enabled and not sliders[3].enabled)
local larger=controls['Enlarge critical hits']
larger:SetChecked(true); click('Enlarge critical hits')
assert(sliders[2].enabled)
sliders[2]:SetValue(1.75); assert(GrinHitsCharDB.critScale==1.75)
larger:SetChecked(false); click('Enlarge critical hits')
assert(not sliders[2].enabled and GrinHitsCharDB.critScale==1.75)
controls['Enlarge critical heals']:SetChecked(true); click('Enlarge critical heals')
sliders[3]:SetValue(1.55); sliders[3].scripts.OnMouseUp(sliders[3])
assert(sample.lastSlot.kind=='heal' and sample.lastSlot.isCrit and sample.lastSlot.scale==1.55)
assert(sliders[3].enabled and not sliders[2].enabled and GrinHitsCharDB.critScale==1.75)
controls['Enlarge critical heals']:SetChecked(false); click('Enlarge critical heals')
local colorCheck=controls['Color all damage by spell school']
local options=colorCheck.parent.parent
assert(options.parent.scrollChild==options and options.parent.ScrollBar.autoHide)
assert(not colorCheck.checked)
assert(not controls.Fire.enabled and controls.Fire.alpha<1)
click('Fire'); assert(not ColorPickerFrame.shown)
colorCheck:SetChecked(true); click('Color all damage by spell school')
assert(GrinHitsCharDB.schoolColors and controls.Fire.enabled)
local picker=ColorPickerFrame
local function setPicker(r,g,b)
 picker.r,picker.g,picker.b=r,g,b
 picker.info.swatchFunc()
end
for _,school in ipairs(H.schools) do
 click(school.name)
 assert(picker.shown and picker.info.r==school.color[1] and sample.slots[1].damageSchool==school.mask)
 setPicker(.11,.22,.33)
 assert(H.GetPaletteColor(school.mask)[2]==.22 and controls[school.name].rgb[3]==.33)
 assert(sample.slots[1].fill[1].color[2]==.22)
 picker.cancelFunc(); picker:Hide()
 assert(not GrinHitsCharDB.palette[school.mask] and controls[school.name].rgb[3]==school.color[3])
end
local initialBlend=H.GetPaletteColor(20)
click('Fire'); setPicker(.2,.3,.4); picker:Hide() -- accept
assert(H.GetPaletteColor(20)[1]==(.2+.10)/2 and H.GetPaletteColor(20)~=initialBlend)
click('Fire'); setPicker(0,0,0); picker.cancelFunc(); picker:Hide()
assert(GrinHitsCharDB.palette[4][1]==.2)
colorCheck:SetChecked(false); click('Color all damage by spell school')
click('Healing color')
assert(sample.slots[1].artStyle=='Heal' and picker.info.r==.55)
setPicker(.12,.81,.44); picker:Hide()
assert(sample.slots[1].fill[1].color[2]==.81 and GrinHitsCharDB.palette.heal[1]==.12)
click('Healing color'); setPicker(.3,.4,.6); picker.cancelFunc(); picker:Hide()
assert(controls['Healing color'].rgb[2]==.81 and H.GetPaletteColor('heal')[3]==.44)
controls['Use healing color']:SetChecked(false); click('Use healing color')
click('Healing color'); setPicker(.19,.68,.31); picker:Hide()
assert(sample.lastSlot.fill[1].color[2]==.56 and H.GetPaletteColor('heal')[2]==.68)
controls['Use healing color']:SetChecked(true); click('Use healing color')
assert(sample.lastSlot.fill[1].color[2]==.68)
controls['Outline healing crits']:SetChecked(false); click('Outline healing crits')
click('Healing crit color'); setPicker(.35,.65,.85); picker:Hide()
assert(sample.lastSlot.kind=='heal' and sample.lastSlot.isCrit and sample.lastSlot.outlineThickness==0 and sample.lastSlot.border[1].color[1]==.04)
assert(GrinHitsCharDB.useCritBorder and H.GetPaletteColor('critBorder')[2]==.78)
controls['Outline healing crits']:SetChecked(true); click('Outline healing crits')
click('Healing crit color'); assert(sample.lastSlot.outlineThickness==1 and sample.lastSlot.border[1].color[2]==.65)
picker:Hide()
controls['Outline damage crits']:SetChecked(false); click('Outline damage crits')
assert(sample.lastSlot.kind=='hit' and sample.lastSlot.isCrit and sample.lastSlot.outlineThickness==0)
assert(GrinHitsCharDB.useHealCritBorder and H.GetPaletteColor('healCritBorder')[2]==.65)
controls['Outline damage crits']:SetChecked(true); click('Outline damage crits')
click('Damage'); click('Reset colors')
click('Damage crit color')
assert(sample.slots[1].isCrit and picker.info.r==1 and picker.info.g==.78)
setPicker(.4,.5,.7)
assert(sample.slots[1].border[1].color[3]==.7 and sample.slots[1].fill[1].color[1]==.62)
picker:Hide()
click('Damage crit color'); setPicker(1,1,1); picker.cancelFunc(); picker:Hide()
assert(GrinHitsCharDB.palette.critBorder[3]==.7 and controls['Damage crit color'].rgb[2]==.5)
colorCheck:SetChecked(true); click('Color all damage by spell school')
click('Reset colors')
assert(not next(GrinHitsCharDB.palette) and H.GetPaletteColor(20)[1]==initialBlend[1])
assert(controls.Fire.rgb[1]==.94 and controls.Fire.rgb[2]==.47 and controls.Fire.rgb[3]==.04)
assert(GrinHitsCharDB.schoolColors and GrinHitsCharDB.critScale==1.75)
assert(controls['Damage crit color'].rgb[2]==.78 and controls['Healing crit color'].rgb[2]==.78)
assert(controls['Healing color'].rgb[2]==.18)
local enemies=controls['Enemies']
local scrolling=assert(controls['Keep scrolling combat text'])
assert(not scrolling.checked and not GrinHitsCharDB.keepScrollingText)
scrolling:SetChecked(true); click('Keep scrolling combat text')
assert(GrinHitsCharDB.keepScrollingText and not GrinHitsCharDB.blizzardTextBackup)
assert(values.enableFloatingCombatText=='1' and values.floatingCombatTextCombatHealing_v2=='0')
assert(values.floatingCombatTextCombatDamage_v2=='1' and H.IsActive())
scrolling:SetChecked(false); click('Keep scrolling combat text')
assert(values.enableFloatingCombatText=='0' and values.floatingCombatTextCombatDamage_v2=='0')
local filter=controls['Only my outgoing damage (experimental)']
filter:SetChecked(true); click('Only my outgoing damage (experimental)')
assert(GrinHitsCharDB.personalOnly)
filter:SetChecked(false); click('Only my outgoing damage (experimental)')
for title,key in pairs({Solo='useSolo',Party='useParty',Raid='useRaid'}) do
 local previous=GrinHitsCharDB[key]
 controls[title]:SetChecked(not previous); click(title)
 assert(GrinHitsCharDB[key]~=previous)
 controls[title]:SetChecked(previous); click(title)
end
local otherFights=controls["Show damage in other players' fights"]
assert(not otherFights.checked)
otherFights:SetChecked(true); click("Show damage in other players' fights")
assert(GrinHitsCharDB.otherFights)
assert(enemies.parent.parent.parent==options and enemies.checked and sample.scripts.OnUpdate)
enemies:SetChecked(false); click('Enemies')
assert(not controls['Include enemies in groups'] and GrinHitsCharDB.target=='off')
enemies:SetChecked(true); click('Enemies')
assert(GrinHitsCharDB.target=='all')
local repeatPreview=controls['Nameplates and portrait']
assert(repeatPreview.parent==sidebar and sample.scripts.OnUpdate)
local panelTimer=ticker
repeatPreview:SetChecked(true); click('Nameplates and portrait')
local worldTimer=ticker
assert(H.testMode and not panelTimer.cancelled and worldTimer~=panelTimer and sample.scripts.OnUpdate)
panelTimer.callback(); panelTimer=ticker
worldTimer.callback(); worldTimer=ticker
static:SetChecked(false); click('Static test')
assert(panelTimer.cancelled and not worldTimer.cancelled and H.testMode and not sample.scripts.OnUpdate)
click('Healing')
assert(worldTimer.cancelled and H.testMode and not sample.scripts.OnUpdate)
static:SetChecked(true); click('Static test')
assert(H.testMode and sample.scripts.OnUpdate and sample.lastSlot.kind=='heal')
panelTimer=ticker
repeatPreview:SetChecked(false); click('Nameplates and portrait')
assert(not H.testMode and not panelTimer.cancelled and sample.scripts.OnUpdate)
click('Both')
local builtCount=#frames
settingsPanel:Hide()
H.RefreshGroupSettings()
assert(not H.testMode and ticker.cancelled and not sample.scripts.OnUpdate)
SlashCmdList.GRINHITS('')
assert(settingsPanel:IsVisible() and #frames==builtCount and not repeatPreview.checked)
assert(colorCheck.checked and sample.scripts.OnUpdate)
colorCheck:SetChecked(false); click('Color all damage by spell school')
for _,entry in ipairs(H.styles) do
 local found=false
 for _,button in ipairs(frames) do
  if rawget(button,'caption') then
   button.scripts.OnClick(button)
   if GrinHitsCharDB.style==entry[1] then found=true; break end
  end
 end
 assert(found)
 frames[1].scripts.OnEvent(frames[1],'PLAYER_TARGET_CHANGED')
 now=now+2
 frames[1].scripts.OnEvent(frames[1],'UNIT_COMBAT','target','WOUND','CRITICAL',1248,1)
 local rendered=false
 for _,slot in ipairs(frames[7].slots) do
  if slot.active and slot.started==now and slot.artStyle==entry[1] and slot.isCrit then rendered=true end
 end
 assert(rendered)
end
H.SetStyle('unknown'); assert(GrinHitsCharDB.style=='Splat')
H.SetStyle('Star'); H.SetScale(1.8); H.SetCritSize(true,1.6)
H.SetDisplayOption('schoolColors',true); click('Fire'); setPicker(.22,.44,.66); picker:Hide()
click('Damage crit color'); setPicker(.1,.2,.3); picker:Hide()
GrinHitsCharDB.positions.player={x=17,y=29}; GrinHitsCharDB.plateOffset=-60; GrinHitsCharDB.enemyMode='all'
H.SyncBlizzardText()
local backup=assert(GrinHitsCharDB.blizzardTextBackup)
click('Reset settings'); assert(shownDialog and GrinHitsCharDB.scale==1.8)
StaticPopup_Hide(shownDialog); assert(GrinHitsCharDB.style=='Star' and H.GetPaletteColor(4)[1]==.22)
repeatPreview:SetChecked(true); click('Nameplates and portrait')
local beforeReset=ticker
click('Reset settings'); StaticPopupDialogs[shownDialog].OnAccept(); StaticPopup_Hide(shownDialog)
assert(not H.testMode and beforeReset.cancelled and not repeatPreview.checked)
assert(GrinHitsCharDB.style=='Splat' and GrinHitsCharDB.scale==1 and not GrinHitsCharDB.largeCrits and GrinHitsCharDB.critScale==1.3)
assert(GrinHitsCharDB.healFont=='damage')
assert(GrinHitsCharDB.target=='all' and GrinHitsCharDB.enemyMode==nil and GrinHitsCharDB.plateOffset==-32 and not next(GrinHitsCharDB.positions))
assert(not GrinHitsCharDB.otherFights and not otherFights.checked)
assert(GrinHitsCharDB.blizzardTextBackup==backup and not next(GrinHitsCharDB.palette) and H.GetPaletteColor(4)[1]==.94)
assert(controls['Damage crit color'].rgb[2]==.78 and controls['Healing crit color'].rgb[2]==.78)
assert(not colorCheck.checked and sliders[1].value==1 and not sliders[2].enabled)
assert(GrinHitsCharDB.healStyle=='Heal' and GrinHitsCharDB.useHealColor and GrinHitsCharDB.useCritBorder)
assert(GrinHitsCharDB.healFont=='damage' and GrinHitsCharDB.damageFont=='pixel')
settingsPanel:Hide()
local before=#fontCalls
while #timerQueue>0 do table.remove(timerQueue,1)() end
assert(#fontCalls==before and not sample.scripts.OnUpdate)
''')
lua.execute('''
local dispatch=frames[1].scripts.OnEvent
local portrait={IsVisible=function() return true end}
PlayerFrame={IsVisible=function() return true end,PlayerFrameContainer={PlayerPortrait=portrait}}
plates.player=nil
GrinHitsCharDB.healing=true
H.SetDisplayOption('enemy',false)
dispatch(frames[1],'UNIT_COMBAT','player','HEAL','',71)
assert(frames[2].anchor[2]==portrait and fontCalls[#fontCalls]==71)
assert(frames[2].anchor[5]+frames[2].slots[2].anchor[3]==0) -- diamond's middle row is at the portrait center
H.SetDisplayOption('body',true)
dispatch(frames[1],'UNIT_COMBAT','player','WOUND','',72)
assert(frames[2].anchor[2]==portrait and fontCalls[#fontCalls]==72)
assert(frames[2].anchor[5]==20)
H.SetDisplayOption('player',false)
local before=#fontCalls
dispatch(frames[1],'UNIT_COMBAT','player','HEAL','',73)
assert(#fontCalls==before)
plates.nameplate4={IsShown=function() return true end,IsForbidden=function() return false end,namePlateUnitToken='nameplate4'}
dispatch(frames[1],'NAME_PLATE_UNIT_ADDED','nameplate4')
local watcher=frames[#frames]
function UnitCanAttack() return false end
function UnitCanAssist() return true end
watcher.scripts.OnEvent(watcher,'UNIT_COMBAT','nameplate4','HEAL','',74)
assert(fontCalls[#fontCalls]==74)
before=#fontCalls
plates.target=plates.nameplate4
watcher.scripts.OnEvent(watcher,'UNIT_COMBAT','nameplate4','HEAL','',75)
assert(#fontCalls==before)
dispatch(frames[1],'UNIT_COMBAT','target','HEAL','',75)
assert(#fontCalls==before+1 and fontCalls[#fontCalls]==75)
H.SetDisplayOption('friendly',false)
dispatch(frames[1],'UNIT_COMBAT','target','HEAL','',76)
assert(#fontCalls==before+1)
''')
lua.execute('''
local dispatch=frames[1].scripts.OnEvent
GrinHitsCharDB.player=true
local function color(action,school)
    now=now+2
    dispatch(frames[1],'UNIT_COMBAT','player',action,'',47,school)
    for _,slot in ipairs(frames[2].slots) do
        if slot.active and slot.started==now then return slot.fill[1].color end
    end
    error('expected a splat')
end
assert(not GrinHitsCharDB.schoolColors and color('WOUND',8)[1]==.62)
H.SetDisplayOption('schoolColors',true)
for mask,red in pairs({[1]=.62,[2]=.76,[4]=.94,[8]=.16,[16]=.10,[32]=.27,[64]=.69}) do
    assert(color('WOUND',mask)[1]==red)
end
local blended=color('WOUND',20) -- Frostfire
assert(blended[1]==(.94+.10)/2 and blended[2]==(.47+.56)/2 and blended[3]==(.04+.67)/2)
for _,mask in ipairs({0,128,4.5}) do assert(color('WOUND',mask)[1]==.62) end
assert(color('WOUND',nil)[1]==.62)
local hidden={}
function issecretvalue(v) return rawequal(v,hidden) end
assert(color('WOUND',hidden)[1]==.62)
assert(color('HEAL',4)[1]==.55 and color('DODGE',4)[1]==.08)
H.SetPaletteColor('heal',.2,.9,.3)
assert(color('HEAL',2)[2]==.9)
H.SetDisplayOption('schoolColors',false)
assert(color('WOUND',4)[1]==.62)
H.SetPaletteColor('critBorder',.15,.25,.35)
H.SetPaletteColor('healCritBorder',.4,.6,.2)
H.SetCritSize(true,1.4)
H.SetCritSize(true,1.8,'healing')
for _,action in ipairs({'WOUND','HEAL','DODGE'}) do
    now=now+2
    dispatch(frames[1],'UNIT_COMBAT','player',action,'CRITICAL',1842,4)
    local slot
    for _,s in ipairs(frames[2].slots) do if s.active and s.started==now then slot=s end end
    assert(slot and slot.border[1].color[2]==({DODGE=.025,WOUND=.25,HEAL=.6})[action])
    assert(slot.scale==({DODGE=1,WOUND=1.4,HEAL=1.8})[action])
    assert(slot.artStyle==(action=='HEAL' and 'Heal' or GrinHitsCharDB.style))
    if action=='HEAL' then
        assert(slot.isCrit and slot.number.value==1842 and slot.fill[1].color[2]==.9)
    end
end
H.SetCritSize(false,1.3)
H.SetCritSize(false,1.3,'healing')
H.ResetColors()
''')
lua.execute('''
local function previewColors(enabled)
    H.SetDisplayOption('schoolColors',enabled)
    local seen,crits={},0
    local start=#fontCalls
    SlashCmdList.GRINHITS('test')
    for i=1,9 do
        for _,lane in ipairs(frames) do
            if lane.preview==true then
                for _,slot in ipairs(lane.slots) do
                    if slot.active and slot.started==now then
                        local red=slot.fill[1].color[1]
                        seen[red]=(seen[red] or 0)+1
                        if slot.isCrit then crits=crits+1 end
                    end
                end
            end
        end
        if i<9 then now=now+.45; table.remove(timerQueue,1)() end
    end
    assert(#timerQueue==0 and crits==1 and seen[.55]==1 and seen[.08]==1)
    return seen
end
local seen=previewColors(true)
for _,red in ipairs({.62,.76,.94,.16,.10,.27,.69}) do assert(seen[red]==1) end
assert(previewColors(false)[.62]==7)
SlashCmdList.GRINHITS('test'); H.StopQuickPreview()
local before=#fontCalls; table.remove(timerQueue,1)()
assert(#fontCalls==before and #timerQueue==0)
''')
lua.execute('''
local function plate(unit)
 return {GetUnit=function() return unit end,IsShown=function() return true end,IsForbidden=function() return false end}
end
local enemy,friend,own=plate('nameplate5'),plate('nameplate6'),plate('nameplate7')
plates.nameplate5=enemy; plates.nameplate6=friend; plates.nameplate7=own; plates.player=own
C_NamePlate.GetNamePlates=function() return {own,friend,enemy} end
function UnitCanAttack(_,u) return u=='nameplate5' end
function UnitCanAssist(_,u) return u=='nameplate6' or u=='nameplate7' end
local portrait=PlayerFrame.PlayerFrameContainer.PlayerPortrait
local function anchors()
 local result={}
 for _,lane in ipairs(frames) do
  if lane.preview==true and lane.scripts.OnUpdate then result[lane.anchor[2]]=(result[lane.anchor[2]] or 0)+1 end
 end
 return result
end
GrinHitsCharDB.player=true; GrinHitsCharDB.friendly=true; GrinHitsCharDB.target='solo'
GrinHitsCharDB.selfAnchor='portrait'; GrinHitsCharDB.healing=false; grouped=false
SlashCmdList.GRINHITS('test')
local hits=anchors()
assert(hits[portrait]==1 and hits[friend]==1 and hits[enemy]==1 and not hits[own])
local function laneAt(anchor)
 for _,lane in ipairs(frames) do
  if lane.preview==true and lane.scripts.OnUpdate and lane.anchor[2]==anchor then return lane end
 end
 error('missing test lane')
end
H.SetUnitOffset('enemy','x',19); H.SetUnitOffset('enemy','y',-6)
H.SetUnitOffset('friendly','x',-22); H.SetUnitOffset('friendly','y',14)
H.SetUnitOffset('self','x',12); H.SetUnitOffset('self','y',8)
assert(laneAt(enemy).anchor[4]==19 and laneAt(enemy).anchor[5]==GrinHitsCharDB.plateOffset-18-6)
assert(laneAt(friend).anchor[4]==-22 and laneAt(friend).anchor[5]==GrinHitsCharDB.plateOffset+14)
assert(laneAt(portrait).anchor[4]==12 and laneAt(portrait).anchor[5]==20+8)
local steps=1
while #timerQueue>0 do now=now+.45; table.remove(timerQueue,1)(); steps=steps+1 end
assert(steps==8) -- deck omits the healing sample
do
 local db=GrinHitsCharDB
 local oldOther=db.otherFights
 db.target='all'; db.otherFights=true; db.healing=true
 H.SetDisplayOption('enemyHealing',false); H.SetDisplayOption('friendlyDamage',false)
 local function check(unit,action,visible)
  now=now+2; local before=#fontCalls
  frames[1].scripts.OnEvent(frames[1],'UNIT_COMBAT',unit,action,'',123,4)
  assert((#fontCalls>before)==visible,unit..' '..action)
 end
 check('nameplate5','WOUND',true); check('nameplate5','HEAL',false)
 check('nameplate6','WOUND',false); check('nameplate6','DODGE',false); check('nameplate6','HEAL',true)
 check('player','WOUND',true); check('player','HEAL',true)
 local share=H.ExportSettings()
 assert(share:match('^GHS5:') and share:match(';100111;end$'))
 assert(H.ImportSettings(share) and H.ExportSettings()==share)
 H.SetDisplayOption('enemyHealing',true); H.SetDisplayOption('friendlyDamage',true)
 GrinHitsCharDB.otherFights=oldOther; GrinHitsCharDB.healing=false
end
grouped=true; GrinHitsCharDB.selfAnchor='body'
H.SetDisplayOption('useParty',true)
frames[1].scripts.OnEvent(frames[1],'GROUP_ROSTER_UPDATE')
H.SetTestMode(true)
local first=anchors()
assert(first[own]==1 and not first[friend] and not first[enemy])
for i=1,8 do ticker.callback() end
hits=anchors()
assert(hits[own]==1 and hits[friend]==1 and hits[enemy]==1 and not hits[portrait])
assert(laneAt(own).anchor[4]==12 and laneAt(own).anchor[5]==GrinHitsCharDB.plateOffset+8)
for _,g in ipairs({'enemy','friendly','self'}) do H.SetUnitOffset(g,'x',0); H.SetUnitOffset(g,'y',0) end
H.SetDisplayOption('friendly',false); H.SetDisplayOption('player',false)
H.SetDisplayOption('enemy',false)
ticker.callback(); assert(not next(anchors()))
H.SetDisplayOption('enemy',true); ticker.callback()
assert(anchors()[enemy]==1)
H.SetTestMode(false); assert(not next(anchors()))
-- The in-panel preview works without any portrait or visible nameplates.
PlayerFrame=nil; plates={}; C_NamePlate.GetNamePlates=function() return {} end
local canvas=settingsCanvas
H.PlayPreview(canvas)
local panelLane
for _,f in ipairs(frames) do if f.fixedAnchor==canvas then panelLane=f end end
assert(panelLane and panelLane.anchor[2]==canvas and panelLane.scripts.OnUpdate)
now=now+.1; panelLane.scripts.OnUpdate(panelLane)
assert(panelLane.scripts.OnUpdate)
H.StopQuickPreview(); assert(not panelLane.scripts.OnUpdate)
local before=#fontCalls; table.remove(timerQueue,1)()
assert(#fontCalls==before)
''')
lua.execute('''
-- A spectator can watch or select somebody else's mob without participating.
local events=frames[1]
function UnitCanAttack(_,unit) return unit~='nameplate9' end
function UnitCanAssist(_,unit) return unit=='nameplate9' end
local mobVictim
function UnitIsUnit(unit,other)
 if unit=='nameplate8target' then return other==mobVictim end
 return unit==other or (plates[unit]~=nil and plates[unit]==plates[other])
end
local function watch(unit)
 plates[unit]={namePlateUnitToken=unit,IsShown=function() return true end,IsForbidden=function() return false end}
 events.scripts.OnEvent(events,'NAME_PLATE_UNIT_ADDED',unit)
 return frames[#frames]
end
local strangerMob=watch('nameplate8')
local strangerPet=watch('nameplate9')
local function displayed(frame,unit,action)
 now=now+2
 local before=#fontCalls
 frame.scripts.OnEvent(frame,'UNIT_COMBAT',unit,action or 'WOUND','',56,1)
 return #fontCalls>before
end
GrinHitsCharDB.friendly=true; GrinHitsCharDB.healing=true; GrinHitsCharDB.target='all'
GrinHitsCharDB.otherFights=false
assert(not displayed(strangerMob,'nameplate8'))
plates.target=plates.nameplate8; threat.player.target=nil
assert(not displayed(events,'target')) -- selecting a stranger's mob does not include it
plates.target=nil
local restricted={}
function issecretvalue(value) return rawequal(value,restricted) end
threat.player.nameplate8=restricted
assert(not displayed(strangerMob,'nameplate8'))
threat.player.nameplate8=0; assert(displayed(strangerMob,'nameplate8')) -- on its threat table
threat.player.nameplate8=nil; hasPet=true
threat.pet.nameplate8=1; assert(displayed(strangerMob,'nameplate8'))
threat.pet.nameplate8=nil; mobVictim='player'; assert(displayed(strangerMob,'nameplate8'))
mobVictim='pet'; assert(displayed(strangerMob,'nameplate8'))
mobVictim='other'; assert(not displayed(strangerMob,'nameplate8'))
-- A dying enemy can lose threat and hostility before its last damage report.
local beforeAttack=UnitCanAttack
local dead=false
function UnitIsDead(unit) return dead end
function UnitCanAttack(who,unit) return not dead and beforeAttack(who,unit) end
threat.player.target=1; plates.target=plates.nameplate8
assert(displayed(events,'target'))
dead=true; threat.player.target=nil
local beforeFinal=#fontCalls
strangerMob.scripts.OnEvent(strangerMob,'UNIT_COMBAT','nameplate8','WOUND','',82,1)
events.scripts.OnEvent(events,'UNIT_COMBAT','target','WOUND','',82,1)
assert(#fontCalls==beforeFinal+1 and fontCalls[#fontCalls]==82,'final aliases should render exactly once')
assert(displayed(events,'target'),'normal mode lost a final hit after threat cleared')
plates.target=nil
assert(displayed(strangerMob,'nameplate8'),'target loss discarded the original enemy plate')
-- Same frame, separate damage schools. A mirrored physical hit should
-- never swallow a plate-only Fire proc, even when the unit has died.
do
 now=now+1
 plates.target=plates.nameplate8
 local before=#fontCalls
 local function shot(unit,school)
  events.scripts.OnEvent(events,'UNIT_COMBAT',unit,'WOUND','',school==4 and 40 or 3,school)
 end
 shot('target',1); shot('nameplate8',4); shot('nameplate8',1)
 assert(#fontCalls==before+2 and fontCalls[before+1]==3 and fontCalls[before+2]==40)
 now=now+.2
 shot('nameplate8',1); shot('nameplate8',1); shot('target',1); shot('target',1)
 assert(#fontCalls==before+4,'same-school hits should pair by occurrence')
 plates.target=nil
end
-- A recycled token and frame must never turn a bystander's kill into ours.
events.scripts.OnEvent(events,'NAME_PLATE_UNIT_REMOVED','nameplate8')
events.scripts.OnEvent(events,'NAME_PLATE_UNIT_ADDED','nameplate8')
assert(not displayed(strangerMob,'nameplate8'))
dead=false; threat.player.nameplate8=1
assert(displayed(strangerMob,'nameplate8'))
dead=restricted; threat.player.nameplate8=nil
assert(not displayed(strangerMob,'nameplate8'),'opaque death state must not authorize a hit')
dead=true; now=now+15
assert(not displayed(strangerMob,'nameplate8'),'stale engagement must expire')
dead=false; UnitCanAttack=beforeAttack; UnitIsDead=nil
assert(not displayed(strangerPet,'nameplate9'))
partyUnit='nameplate9'; assert(displayed(strangerPet,'nameplate9'))
partyUnit=nil; raidUnit='nameplate9'; assert(displayed(strangerPet,'nameplate9'))
raidUnit=nil; assert(displayed(strangerPet,'nameplate9','HEAL'))
H.SetDisplayOption('otherFights',true)
assert(displayed(strangerMob,'nameplate8') and displayed(strangerPet,'nameplate9'))
GrinHitsCharDB.target='off'; grouped=true
assert(not displayed(strangerMob,'nameplate8'))
H.SetDisplayOption('otherFights',false)
assert(not displayed(strangerPet,'nameplate9'))
''')
lua.execute('''
local events=frames[1]
local function event(name,...) events.scripts.OnEvent(events,name,...) end
local function drain()
 now=now+1
 while #timerQueue>0 do table.remove(timerQueue,1)() end
end
local function hit(action,amount,flags)
 event('UNIT_COMBAT','target',action or 'WOUND',flags or '',amount or 172,1)
end
local function swing() event('PLAYER_SWING',2.5,0) end
local function counts(callback,expected)
 now=now+2
 local start=#fontCalls
 callback()
 drain()
 assert(#fontCalls-start==expected,'expected '..expected..' splats, saw '..(#fontCalls-start))
end
grouped=false; raid=false
event('GROUP_ROSTER_UPDATE')
H.SetDisplayOption('enemy',true)
H.SetDisplayOption('personalOnly',true)
plates.target=plates.nameplate8
function UnitName(unit) if unit=='target' then return 'Wolf' end end
C_Spell={IsSpellHarmful=function(spell) return spell==123 end}
drain()
counts(function() hit() end,0)
counts(function() swing(); now=now+.05; hit() end,1)
assert(fontCalls[#fontCalls]==172)
counts(function() hit(); now=now+.05; swing() end,1)
counts(function() swing(); hit(); hit() end,0)
counts(function() hit(); hit(); swing() end,0)
counts(function() swing(); hit(); swing() end,0)
counts(function() swing(); now=now+.2; hit() end,0)
counts(function() swing(); hit(); event('PLAYER_TARGET_CHANGED') end,1)
counts(function() swing(); hit(); H.SetDisplayOption('personalOnly',false) end,0)
H.SetDisplayOption('personalOnly',true)
local function cast(target,spell)
 event('UNIT_SPELLCAST_SENT','player',target,'cast1',spell)
 event('UNIT_SPELLCAST_SUCCEEDED','player','cast1',spell)
end
counts(function() cast('Wolf',123); hit() end,1)
counts(function() cast('Wolf',123); now=now+.85; hit() end,1)
-- Advance a real deadline-ordered mock clock. A projectile displays after
-- the current event batch, without an impact delay or fade-in.
local originalAfter=C_Timer.After
local timers={}
local function queueTimer(delay,callback) timers[#timers+1]={at=now+delay,callback=callback} end
C_Timer.After=queueTimer
local function advance(delay)
 local finish=now+delay
 while true do
  table.sort(timers,function(a,b) return a.at<b.at end)
  if not timers[1] or timers[1].at>finish then break end
  local timer=table.remove(timers,1); now=timer.at; timer.callback()
 end
 now=finish
end
-- Reproduce two distinct successful casts on the same enemy only 6 ms apart.
-- Spell IDs here are anonymous fixtures; the matching path must work for any class.
do
 local harmful=C_Spell.IsSpellHarmful
 C_Spell.IsSpellHarmful=function(id) return id==38101 or id==38202 or harmful(id) end
 local function complete(id,spell)
  event('UNIT_SPELLCAST_SENT','player','Wolf',id,spell)
  event('UNIT_SPELLCAST_SUCCEEDED','player',id,spell)
 end
 local function simulate(impacts,expected,repeatID)
  advance(4)
  local before=#fontCalls
  complete('first',38101); advance(.006); complete(repeatID and 'first' or 'second',38202)
  advance(.12)
  for i=1,impacts do
   event('UNIT_COMBAT','nameplate8','WOUND','',210+i,32)
   event('UNIT_COMBAT','target','WOUND','',210+i,32)
  end
  event('PLAYER_TARGET_CHANGED')
  advance(.3)
  assert(#fontCalls-before==expected,'distinct spell batch: expected '..expected..', got '..(#fontCalls-before))
 end
 simulate(1,1); simulate(2,2); simulate(3,0); simulate(0,0); simulate(2,0,true)
 advance(4)
 local before=#fontCalls
 event('UNIT_SPELLCAST_SENT','player','Wolf','queued-A',38101)
 event('UNIT_SPELLCAST_SENT','player','Wolf','queued-B',38202)
 event('UNIT_SPELLCAST_SUCCEEDED','player','queued-A',38101)
 advance(.006); event('UNIT_SPELLCAST_SUCCEEDED','player','queued-B',38202)
 advance(.12); hit(); hit(); advance(.16)
 assert(#fontCalls-before==2,'queued casts lost their distinct confirmed actions')
 -- An explicit mouseover recipient can differ from the current target. An
 -- unrelated target impact must not satisfy the off-target cast.
 local oldName=UnitName
 local secondary={namePlateUnitToken='nameplate10',IsShown=function() return true end,IsForbidden=function() return false end}
 UnitName=function(unit) if unit=='mouseover' then return 'Bear' end return oldName(unit) end
 plates.nameplate10=secondary; plates.mouseover=secondary
 event('NAME_PLATE_UNIT_ADDED','nameplate10')
 advance(4); before=#fontCalls
 event('UNIT_SPELLCAST_SENT','player','Bear','hover',38101)
 event('UNIT_SPELLCAST_SUCCEEDED','player','hover',38101)
 hit(); event('UNIT_COMBAT','nameplate10','WOUND','',217,32); advance(.03)
 local renders=0
 for i=before+1,#fontCalls do if type(fontCalls[i])=='number' then renders=renders+1; assert(fontCalls[i]==217) end end
 assert(renders==1,'mouseover cast used the wrong recipient')
 advance(4); before=#fontCalls
 event('UNIT_SPELLCAST_SENT','player','Bear','stale',38101)
 event('NAME_PLATE_UNIT_REMOVED','nameplate10'); event('NAME_PLATE_UNIT_ADDED','nameplate10')
 event('UNIT_SPELLCAST_SUCCEEDED','player','stale',38101)
 event('UNIT_COMBAT','nameplate10','WOUND','',217,32); advance(.03)
 assert(#fontCalls==before,'recycled recipient claimed a queued spell')
 plates.nameplate10=nil; plates.mouseover=nil; UnitName=oldName
 local partyEnabled=GrinHitsCharDB.useParty
 H.SetDisplayOption('useParty',true); grouped=true; event('GROUP_ROSTER_UPDATE')
 simulate(1,1); simulate(2,0)
 grouped=false; event('GROUP_ROSTER_UPDATE'); H.SetDisplayOption('useParty',partyEnabled)
 C_Spell.IsSpellHarmful=harmful
end
-- A real direct-area cast can justify concurrent impacts on visibly engaged
-- secondary enemies in solo. Spell samples are injected as build data here.
do
 local areaData,tap,controlled=H.areaDamageSpells,UnitIsTapDenied,UnitPlayerControlled
 local visibleBefore=C_NamePlate.GetNamePlates
 C_NamePlate.GetNamePlates=function() return {} end
 local originalTarget=plates.target
 local tapped,ownedByPlayer=false,false
 H.areaDamageSpells={[941001]=4}
 function UnitIsTapDenied(unit) return tapped end
 function UnitPlayerControlled(unit) return ownedByPlayer end
 local token='nameplate12'
 local function newPlate()
  plates[token]={namePlateUnitToken=token,IsShown=function() return true end,IsForbidden=function() return false end}
  event('NAME_PLATE_UNIT_ADDED',token)
 end
 newPlate(); threat.player[token]=3
 local function areaSpell(name)
  event('UNIT_SPELLCAST_SENT','player',name,'area-one',941001)
  event('UNIT_SPELLCAST_SUCCEEDED','player','area-one',941001)
 end
 local function wound(unit,school)
  event('UNIT_COMBAT',unit,'WOUND','',142,school or 4)
 end
 local function check(callback,count)
  advance(4); local before=#fontCalls
  callback(); advance(.3)
  local draws=0
  for i=before+1,#fontCalls do if fontCalls[i]==142 then draws=draws+1 end end
  assert(draws==count,'direct area: expected '..count..', saw '..draws)
 end
 plates.target=nil; event('PLAYER_TARGET_CHANGED')
 check(function() areaSpell(''); advance(.07); wound(token) end,1)
 check(function() wound(token) end,0)
 check(function() areaSpell('') end,0)
 check(function() areaSpell(''); advance(.2); wound(token) end,0)
 check(function() areaSpell(''); wound(token,16) end,0)
 H.areaDamageSpells[941001]=20 -- fire/frost metadata, delivered as frost
 check(function() areaSpell(''); wound(token,16) end,1)
 H.areaDamageSpells[941001]=4
 check(function() areaSpell(''); wound(token); wound(token) end,0)
 check(function() areaSpell(''); wound(token); newPlate() end,0)
 check(function() areaSpell(''); newPlate(); wound(token) end,0)
 tapped=true; check(function() areaSpell(''); wound(token) end,0); tapped=false
 ownedByPlayer=true; check(function() areaSpell(''); wound(token) end,0); ownedByPlayer=false
 threat.player[token]=1; check(function() areaSpell(''); wound(token) end,0); threat.player[token]=3
 threat.player[token]=2; check(function() areaSpell(''); wound(token) end,0); threat.player[token]=3
 local allPlates,combat,wasControlled=C_NamePlate.GetNamePlates,UnitAffectingCombat,UnitPlayerControlled
 local stranger={namePlateUnitToken='nameplate15',IsForbidden=function() return false end}
 C_NamePlate.GetNamePlates=function() return {stranger} end
 UnitPlayerControlled=function(unit) return unit=='nameplate15' end
 UnitAffectingCombat=function(unit) return unit=='nameplate15' or combat(unit) end
 plates.nameplate15target=plates[token]
 check(function() areaSpell(''); wound(token) end,0)
 plates.nameplate15target=nil
 C_NamePlate.GetNamePlates,UnitAffectingCombat,UnitPlayerControlled=allPlates,combat,wasControlled
 -- Ground pulses: use real build IDs for Consecration and Blizzard. The two
 -- mobs can receive one actual hit per pulse, even without a selected target.
 do
  local second='nameplate13'
  plates[second]={namePlateUnitToken=second,IsShown=function() return true end,IsForbidden=function() return false end}
  event('NAME_PLATE_UNIT_ADDED',second); threat.player[second]=3
  assert(H.groundDamageSpells[26573].period==1 and H.groundDamageSpells[10].channel)
  local serial=0
  local function field(spell)
   serial=serial+1; local id='field'..serial
   event('UNIT_SPELLCAST_SENT','player','',id,spell); event('UNIT_SPELLCAST_SUCCEEDED','player',id,spell)
   return id
  end
  local function clean() event('PLAYER_REGEN_ENABLED'); advance(.3) end
  check(function()
   field(26573); advance(.45); wound(token,2); advance(.55); wound(token,2); wound(second,2)
   advance(1); wound(token,2); wound(second,4)
  end,3); clean()
  check(function() field(26573); advance(2.2) end,0); clean()
  check(function() field(26573); advance(.4); field(26573); advance(1); wound(token,2) end,0); clean()
  check(function() field(26573); advance(.9); event('PLAYER_REGEN_ENABLED'); advance(.1); wound(token,2) end,0)
  check(function() field(941999); advance(1); wound(token,2) end,0)
  check(function()
   field(26573); advance(.95); plates.target=plates[token]; event('PLAYER_TARGET_CHANGED'); cast('Wolf',123)
   advance(.05); wound(token,2); wound('target',2); wound(second,2)
  end,1); clean(); plates.target=nil; event('PLAYER_TARGET_CHANGED')
  local oldChannel=UnitChannelInfo
  -- Channel START and STOP can lack both cast GUID and spell ID. Exercise
  -- all ground channel ranks with a late bar, then reject stale pulses.
  local tested=0
  for spell,rule in pairs(H.groundDamageSpells) do
   if rule.channel then
    tested=tested+1
    local function exercise(mode,expected)
     check(function()
      local start=now
      UnitChannelInfo=function()
       if mode=='missing' or now<start+.02 then return end
       local bar=mode=='replaced' and now>start+.3 and 71 or 70
       return nil,nil,nil,start*1000,(start+rule.duration)*1000,nil,nil,spell,nil,nil,bar
      end
      field(spell)
      advance(rule.period-.03)
      wound(token,rule.school); wound(second,rule.school)
      advance(.23)
      event('UNIT_SPELLCAST_CHANNEL_STOP','player',nil,nil,nil,70)
      advance(rule.period-.20); wound(token,rule.school)
     end,expected)
     clean()
    end
    exercise('late',2); exercise('missing',0); exercise('replaced',0)
   end
  end
  assert(tested>=17)
  print('PASS: '..tested..' ground channels with late, missing, and replaced bars')
  -- A missing bar is shared only by recipients in the same frame. A new
  -- frame or a channel event must retry, even if the cast ID is unreadable.
  for _,mode in ipairs({'next frame','update','unreadable start','stopped'}) do
   check(function()
    local start,reads,missing=now,0,false
    UnitChannelInfo=function()
     reads=reads+1
     if not missing then return nil,nil,nil,start*1000,(start+8)*1000,nil,nil,10,nil,nil,70 end
    end
    local id=field(10); advance(.98)
    missing=true; reads=0
    wound(token,16); wound(second,16)
    assert(reads==1,'duplicate AoE bar read on '..mode)
    missing=false
    if mode=='next frame' then advance(.016)
    elseif mode=='update' then event('UNIT_SPELLCAST_CHANNEL_UPDATE','player',id,10,70)
    elseif mode=='unreadable start' then event('UNIT_SPELLCAST_CHANNEL_START','player',nil,nil,nil)
    else event('UNIT_SPELLCAST_CHANNEL_STOP','player',id,10,nil,70) end
    local before=reads
    wound(token,16); wound(second,16)
    assert(reads==before+(mode=='stopped' and 0 or 1),'bar retry on '..mode)
   end,mode=='stopped' and 0 or 2)
   clean()
  end
  print('PASS: one failed bar read per frame, same-frame event recovery and stop')
  check(function()
   local start=now; local ends=start+8
   UnitChannelInfo=function() return nil,nil,nil,start*1000,ends*1000,nil,nil,10 end
   local id=field(10); event('UNIT_SPELLCAST_CHANNEL_START','player',id,10)
   advance(1); wound(token,16); wound(second,16)
   advance(.3); event('UNIT_SPELLCAST_CHANNEL_STOP','player',id,10)
   advance(.7); wound(token,16); wound(second,16)
  end,2); clean()
  check(function()
   local start=now; local ends=start+8
   UnitChannelInfo=function() return nil,nil,nil,start*1000,ends*1000,nil,nil,10 end
   local id=field(10); event('UNIT_SPELLCAST_CHANNEL_START','player',id,10)
   advance(.2); ends=start+2; event('UNIT_SPELLCAST_CHANNEL_UPDATE','player',id,10)
   advance(.8); wound(token,16); advance(1); wound(token,16); advance(1); wound(token,16)
  end,2); clean()
  UnitChannelInfo=oldChannel
  event('NAME_PLATE_UNIT_REMOVED',second); plates[second]=nil; threat.player[second]=nil
 end
 plates.target=plates[token]; event('PLAYER_TARGET_CHANGED')
 check(function() areaSpell(''); wound('target'); wound(token) end,1)
 plates.target=originalTarget; event('PLAYER_TARGET_CHANGED')
 check(function() areaSpell('Wolf'); wound('target'); wound(token) end,2)
 local party,fallback=GrinHitsCharDB.useParty,GrinHitsCharDB.nativeFallback
 H.SetDisplayOption('useParty',true); grouped=true; event('GROUP_ROSTER_UPDATE')
 H.SetDisplayOption('nativeFallback',false)
 check(function() areaSpell(''); wound(token) end,0)
 H.SetDisplayOption('nativeFallback',true)
 areaSpell(''); assert(H.usingNativeOutgoing,'unbound group area cast should hand off to Blizzard')
 event('PLAYER_REGEN_ENABLED')
 grouped=false; event('GROUP_ROSTER_UPDATE')
 H.SetDisplayOption('useParty',party); H.SetDisplayOption('nativeFallback',fallback)
 event('NAME_PLATE_UNIT_REMOVED',token); plates[token]=nil; threat.player[token]=nil
 UnitIsTapDenied,UnitPlayerControlled=tap,controlled
 C_NamePlate.GetNamePlates=visibleBefore
 H.areaDamageSpells=areaData
end
advance(2)
local rendered=#fontCalls
cast('Wolf',123); advance(.8); hit()
assert(#fontCalls==rendered)
advance(.016); assert(#fontCalls==rendered+1)
local slot=frames[7].slots[(frames[7].next+2)%4+1]
assert(slot.alpha==1)
advance(3); assert(#fontCalls==rendered+1 and #timers==0)
-- The reported solo fight: the first shot generates a cast and a swing at
-- exactly .500. The closing impact and target/nameplate loss share a frame.
local oldPlate=plates.target
local opaque={}
function issecretvalue(v) return rawequal(v,opaque) end
local function impactPair()
 event('UNIT_COMBAT','nameplate8','WOUND','',opaque,1)
 event('UNIT_COMBAT','target','WOUND','',opaque,1)
end
local function renderedHits(start)
 local count=0
 for i=start+1,#fontCalls do if rawequal(fontCalls[i],opaque) then count=count+1 end end
 return count
end
local function replaySoloFight(castTime,firstFlight,nextSwing,secondFlight,secondTargetChange,removalDelay,readable)
 local start=#fontCalls
 event('UNIT_SPELLCAST_SENT','player','Wolf','shot1',123)
 advance(castTime)
 event('UNIT_SPELLCAST_SUCCEEDED','player','shot1',123); event('PLAYER_SWING',1.75,2)
 advance(firstFlight); impactPair(); advance(nextSwing)
 event('UNIT_SPELLCAST_SUCCEEDED','player','shot2',123); event('PLAYER_SWING',1.75,2)
 advance(secondFlight)
 assert(renderedHits(start)==1,'first solo shot was dropped or duplicated')
 impactPair()
 plates.target=nil; plates.nameplate8=nil
 event('PLAYER_TARGET_CHANGED')
 if secondTargetChange then advance(secondTargetChange); event('PLAYER_TARGET_CHANGED') end
 advance(removalDelay); event('NAME_PLATE_UNIT_REMOVED','nameplate8')
 advance(.31)
 local lane=frames[7]
 if readable then
  assert(renderedHits(start)==2 and lane.scripts.OnUpdate)
  local anchor=lane.anchor
  assert(anchor[2]==UIParent and anchor[3]=='BOTTOMLEFT')
  assert(anchor[4]==360*.6/(.8*GrinHitsCharDB.scale))
  assert(anchor[5]==200*.6/(.8*GrinHitsCharDB.scale)+GrinHitsCharDB.plateOffset-18)
  advance(.1); lane.scripts.OnUpdate(lane)
 else
  assert(renderedHits(start)==2 and lane.scripts.OnUpdate and lane.anchor[2]==oldPlate,
   'restricted final shot must keep its live attachment without reading coordinates')
 end
 plates.target=oldPlate; plates.nameplate8=oldPlate
 event('NAME_PLATE_UNIT_ADDED','nameplate8'); advance(1.5)
 if lane.scripts.OnUpdate then lane.scripts.OnUpdate(lane) end
 assert(not lane.scripts.OnUpdate)
end
local reads=0
oldPlate.GetCenter=function() reads=reads+1; return 360,200 end
oldPlate.GetEffectiveScale=function() return .6 end
oldPlate.IsAnchoringRestricted=function() return true end
oldPlate.IsAnchoringSecret=function() return false end
replaySoloFight(.500,.987,.764,.621,nil,0)
oldPlate.IsAnchoringRestricted=function() return false end
oldPlate.IsAnchoringSecret=function() return opaque end
replaySoloFight(.447,1.553,.212,1.527,.077,.134)
assert(reads==0,'restricted geometry was measured')
oldPlate.IsAnchoringSecret=function() return false end
-- A whole paired-spell batch must survive nameplate loss before the settle timer.
do
 advance(4); local before=#fontCalls
 event('UNIT_SPELLCAST_SENT','player','Wolf','burst-one',123)
 event('UNIT_SPELLCAST_SUCCEEDED','player','burst-one',123)
 advance(.006)
 event('UNIT_SPELLCAST_SENT','player','Wolf','burst-two',123)
 event('UNIT_SPELLCAST_SUCCEEDED','player','burst-two',123)
 advance(.1); impactPair(); impactPair()
 plates.target=nil; plates.nameplate8=nil
 event('PLAYER_TARGET_CHANGED'); event('NAME_PLATE_UNIT_REMOVED','nameplate8')
 advance(.3); assert(renderedHits(before)==2,'replayed both impacts exactly once at the final position')
 plates.target=oldPlate; plates.nameplate8=oldPlate; event('NAME_PLATE_UNIT_ADDED','nameplate8')
end
replaySoloFight(.500,.987,.764,.621,nil,0,true)
replaySoloFight(.447,1.553,.212,1.527,.077,.134,true)
-- Two observed removal delays exceeded the 250 ms position lifetime.
replaySoloFight(.500,.987,.764,1.419,nil,.273,true)
replaySoloFight(.500,.987,.764,1.146,.073,.200,true)
assert(reads>0)
-- The last impact can arrive on the mob's own plate after losing the target.
-- The matched splat follows that plate and then detaches with the normal fade.
local function latePlateHit(inGroup)
 H.SetDisplayOption('useParty',true)
 grouped=inGroup; event('GROUP_ROSTER_UPDATE')
 local start=#fontCalls
 advance(2); swing(); advance(.04)
 plates.target=nil; event('PLAYER_TARGET_CHANGED')
 local canAttack=UnitCanAttack
 UnitCanAttack=function() return false end
 event('UNIT_COMBAT','nameplate9','WOUND','',opaque,1)
 event('UNIT_COMBAT','nameplate8','WOUND','',opaque,1)
 UnitCanAttack=canAttack
 advance(.016)
 assert(renderedHits(start)==1,'original plate impact after target loss')
 local lane
 for _,f in ipairs(frames) do if rawget(f,'unit')=='nameplate8' then lane=f end end
 assert(lane and lane.anchor[2]==oldPlate)
 advance(.15); lane.scripts.OnUpdate(lane)
 plates.nameplate8=nil; event('NAME_PLATE_UNIT_REMOVED','nameplate8')
 assert(lane.scripts.OnUpdate and lane.anchor[2]==UIParent and lane.anchor[3]=='BOTTOMLEFT')
 advance(1.4); lane.scripts.OnUpdate(lane)
 assert(not lane.scripts.OnUpdate and renderedHits(start)==1)
 plates.target=oldPlate; plates.nameplate8=oldPlate; event('NAME_PLATE_UNIT_ADDED','nameplate8')
end
latePlateHit(false); latePlateHit(true)
grouped=false; event('GROUP_ROSTER_UPDATE')
-- Physical auto-attacks use the same evidence for every class. Exercise both
-- hands through the event dispatcher, including mirrored nameplate reports.
do
 local function check(label,expected,report)
  advance(2)
  local before=#fontCalls
  report()
  advance(1)
  local n=renderedHits(before)
  assert(n==expected,label..' expected '..expected..' got '..n)
 end
 local function strike(hand) event('PLAYER_SWING',2.8,hand) end
 for _,party in ipairs({false,true}) do
  grouped=party; event('GROUP_ROSTER_UPDATE')
  for first=0,1 do
   local function both() strike(first); advance(.02); strike(1-first); advance(.41) end
   check('staggered hands',2,function() both(); impactPair(); advance(.08); impactPair() end)
   check('same frame hands',2,function() both(); impactPair(); impactPair() end)
   check('one pair for two hands',0,function() both(); impactPair() end)
   check('surplus physical',0,function() both(); impactPair(); impactPair(); impactPair() end)
   check('repeated same hand',0,function()
    strike(first); advance(.02); strike(first); advance(.41); impactPair()
   end)
   check('fast then delayed hand',2,function()
    strike(first); advance(.02); impactPair(); advance(.02); strike(1-first); advance(.42); impactPair()
   end)
   check('early spell proc',1,function()
    strike(first); event('UNIT_COMBAT','target','WOUND','',opaque,32); advance(.52); impactPair()
   end)
   check('unreadable school',0,function()
    strike(first); advance(.42); event('UNIT_COMBAT','target','WOUND','',opaque,opaque)
   end)
   check('expired swing',0,function() strike(first); advance(.66); impactPair() end)
   check('competing physical',0,function() strike(first); advance(.05); impactPair(); advance(.4); impactPair() end)
   -- Simulate a callback firing 1 ms early. The 950 ms cleanup used
   -- to lose the hit if selection changed after the 650 ms deadline.
   check('early melee callback',1,function()
    strike(first); advance(.516)
    C_Timer.After=function(delay,callback) queueTimer(delay-.001,callback) end
    impactPair()
    C_Timer.After=queueTimer
    advance(.335); plates.target=nil; event('PLAYER_TARGET_CHANGED')
   end)
   plates.target=oldPlate; event('PLAYER_TARGET_CHANGED')
   check('new action before cleanup',1,function()
    strike(first); advance(.55)
    C_Timer.After=function(delay,callback) queueTimer(delay+.3,callback) end
    impactPair()
    C_Timer.After=queueTimer
    advance(.284); cast('Wolf',123)
   end)
   check('original plate after target loss',1,function()
    strike(first); advance(.04); plates.target=nil; event('PLAYER_TARGET_CHANGED')
    advance(.38); event('UNIT_COMBAT','nameplate8','WOUND','',opaque,1)
   end)
   plates.target=oldPlate; event('PLAYER_TARGET_CHANGED')
   check('replacement plate',0,function()
    strike(first); advance(.04); plates.target=nil; event('PLAYER_TARGET_CHANGED')
    plates.nameplate8=plates.nameplate9; event('NAME_PLATE_UNIT_ADDED','nameplate8')
    advance(.38); event('UNIT_COMBAT','nameplate8','WOUND','',opaque,1)
   end)
   plates.target=oldPlate; plates.nameplate8=oldPlate; event('NAME_PLATE_UNIT_ADDED','nameplate8')
  end
 end
 grouped=false; event('GROUP_ROSTER_UPDATE')
end
-- The next-frame timer may run after losing both aliases, before either event.
advance(2); local start=#fontCalls
swing(); impactPair(); plates.target=nil; plates.nameplate8=nil; advance(.016)
assert(renderedHits(start)==1)
event('PLAYER_TARGET_CHANGED'); advance(.273); event('NAME_PLATE_UNIT_REMOVED','nameplate8')
assert(renderedHits(start)==1)
plates.target=oldPlate; plates.nameplate8=oldPlate; event('NAME_PLATE_UNIT_ADDED','nameplate8')
-- A reused token cannot receive the dying mob's outstanding action.
advance(2); start=#fontCalls; swing(); plates.target=nil; event('PLAYER_TARGET_CHANGED')
plates.nameplate8=plates.nameplate9; event('NAME_PLATE_UNIT_ADDED','nameplate8')
event('UNIT_COMBAT','nameplate8','WOUND','',opaque,1); advance(.3)
assert(renderedHits(start)==0)
plates.target=oldPlate; plates.nameplate8=oldPlate; event('NAME_PLATE_UNIT_ADDED','nameplate8')
-- A moving plate is sampled while attached. Removing it preserves the last
-- readable position, slot, and original fade time, even after reuse.
local lane=frames[7]
advance(2); cast('Wolf',123); advance(.4); hit(); advance(.016)
local liveSlot=lane.slots[(lane.next+2)%4+1]
local started=liveSlot.started
oldPlate.GetCenter=function() return 410,220 end
advance(.1); lane.scripts.OnUpdate(lane)
event('NAME_PLATE_UNIT_REMOVED','nameplate8')
assert(lane.anchor[3]=='BOTTOMLEFT' and lane.anchor[4]==410*.6/(.8*GrinHitsCharDB.scale))
event('NAME_PLATE_UNIT_ADDED','nameplate8')
assert(liveSlot.active and liveSlot.started==started)
advance(1.1); lane.scripts.OnUpdate(lane); assert(liveSlot.active and liveSlot.alpha>0 and liveSlot.alpha<1)
advance(.35); lane.scripts.OnUpdate(lane); assert(not liveSlot.active)
-- Unreadable or stale points leave the splat attached to its original plate until reuse.
for _,scenario in ipairs({'stale','became restricted','secret coordinates'}) do
 advance(2); oldPlate.IsAnchoringRestricted=function() return false end
 oldPlate.GetCenter=function() if scenario=='secret coordinates' then return opaque,220 end; return 410,220 end
 cast('Wolf',123); advance(.4); hit(); advance(.016)
 if scenario=='stale' then advance(.3)
 elseif scenario=='became restricted' then oldPlate.IsAnchoringRestricted=function() return true end end
 event('NAME_PLATE_UNIT_REMOVED','nameplate8')
 assert(lane.scripts.OnUpdate and lane.finishing and lane.anchor[2]==oldPlate,scenario)
 event('NAME_PLATE_UNIT_ADDED','nameplate8')
 assert(not lane.scripts.OnUpdate,scenario)
end
oldPlate.IsAnchoringRestricted=function() return true end
-- The live wand trace lost its last displayed splat 228 ms after display.
-- Hold it on the original unreadable frame, then fade without measuring or moving it.
advance(2); swing(); hit(); advance(.016)
local final=lane.lastSlot
advance(.228); plates.target=nil; plates.nameplate8=nil
event('NAME_PLATE_UNIT_REMOVED','nameplate8')
local nextMob={namePlateUnitToken='nameplate6',IsShown=function() return true end,IsForbidden=function() return false end}
plates.nameplate6=nextMob; plates.target=nextMob
event('NAME_PLATE_UNIT_ADDED','nameplate6'); event('PLAYER_TARGET_CHANGED')
swing(); hit(); advance(.016)
assert(final.active and lane.anchor[2]==oldPlate and fontCalls[#fontCalls]==172)
advance(.85); lane.scripts.OnUpdate(lane)
assert(final.active and final.alpha==1 and lane.anchor[2]==oldPlate)
advance(.25); lane.scripts.OnUpdate(lane)
assert(final.active and final.alpha>0 and final.alpha<1 and lane.anchor[2]==oldPlate)
advance(.25); lane.scripts.OnUpdate(lane); assert(not final.active)
plates.target=oldPlate; plates.nameplate8=oldPlate; event('NAME_PLATE_UNIT_ADDED','nameplate8')

-- Two Pain casts with a target switch, reproducing the 3.06 and 2.98 second
-- gaps from the saved trace. Both unit aliases report the second mob's tick.
local other={namePlateUnitToken='nameplate7',IsShown=function() return true end,IsForbidden=function() return false end}
plates.nameplate7=other; event('NAME_PLATE_UNIT_ADDED','nameplate7')
local originalHarmful=C_Spell.IsSpellHarmful
-- Delayed child launches and paired self heals. Test the actual event
-- handler with opaque damage markers. The scorer sees only SetText calls.
do
 local tap,controlled,all=UnitIsTapDenied,UnitPlayerControlled,C_NamePlate.GetNamePlates
 local channel,priorThreat=UnitChannelInfo,threat.player.nameplate8
 local playerHeals=GrinHitsCharDB.selfHealing
 H.SetDisplayOption('selfHealing',false)
 UnitIsTapDenied=function() return false end
 UnitPlayerControlled=function() return false end
 C_NamePlate.GetNamePlates=function() return {} end
 C_Spell.IsSpellHarmful=function() return true end
 threat.player.nameplate8=3
 local function pair(school,one)
  event('UNIT_COMBAT','nameplate8','WOUND','',opaque,school)
  if not one then event('UNIT_COMBAT','target','WOUND','',opaque,school) end
 end
 local function channelCase(parent,mode,expected)
  advance(15)
  local t,before=now,#fontCalls
  local rule,child=H.periodicSpells[parent],H.channelChildren[parent]
  local ticks=math.floor(rule.duration/rule.period+.5)
  UnitChannelInfo=function()
   if mode~='missing' and now<t+rule.duration then
    return nil,nil,nil,t*1000,(t+rule.duration)*1000,nil,nil,parent,nil,nil,501
   end
  end
  event('UNIT_SPELLCAST_SENT','player','Wolf','parent',parent)
  if mode=='readable' or mode=='wrong' then event('UNIT_SPELLCAST_CHANNEL_START','player','parent',parent,501) end
  event('UNIT_SPELLCAST_SUCCEEDED','player','parent',parent,501)
  for i=1,ticks do
   advance(t+i*rule.period-now)
   event('UNIT_SPELLCAST_SUCCEEDED','player','child'..i,mode=='wrong' and 123 or child)
   if i==ticks or mode=='interrupt' and i==2 then event('UNIT_SPELLCAST_CHANNEL_STOP','player','parent',parent,nil,501) end
   advance((i%2==1 and .775 or .790)*rule.period)
   pair(rule.school,mode=='one')
   if mode=='extra' then pair(rule.school) end
  end
  advance(.4)
  assert(renderedHits(before)==(expected or ticks),'missiles '..parent..' '..mode..' saw '..renderedHits(before))
 end
 local tested=0
 for parent,child in pairs(H.channelChildren) do
  tested=tested+1
  assert(H.directSpellSchools[child]==H.periodicSpells[parent].school)
  channelCase(parent,'normal'); channelCase(parent,'readable')
  for _,mode in ipairs({'one','missing','extra','wrong'}) do channelCase(parent,mode,0) end
 end
 assert(tested>=11 and H.channelChildren[5145]==7270)
 channelCase(5145,'interrupt',2)
 threat.player.nameplate8=2; channelCase(5145,'contested',0); threat.player.nameplate8=3
 print('PASS: '..tested..' projectile channels, interruption, wrong child, contested and incomplete reports')
 UnitChannelInfo=channel
 local function leech(id,school,mode,expected)
  advance(12)
  local before=#fontCalls
  local extra=school==32 and 8 or 32
  if id then cast('Wolf',id) else swing() end
  advance(.032)
  local function heal()
   event('UNIT_COMBAT','player','HEAL','',opaque,mode=='wrong' and 2 or mode=='hidden' and opaque or extra)
  end
  if mode=='reverse' then heal(); pair(extra) end
  if mode~='no primary' then pair(school) end
  if mode~='reverse' then pair(extra,mode=='one') end
  if mode=='surplus' then pair(extra) end
  if mode=='late' then advance(.001) end
  if mode~='missing' and mode~='reverse' then heal() end
  if mode=='multiple heals' then heal() end
  advance(.8)
  assert(renderedHits(before)==expected,'leech '..(id or 'swing')..' '..mode..' saw '..renderedHits(before))
 end
 for _,sample in ipairs({{8406,16},{403,8},{585,2},{686,32},{1752,1},{5176,8},{3044,64},{879,2},{6572,1},{false,1}}) do
  leech(sample[1],sample[2],'normal',2); leech(sample[1],sample[2],'reverse',2)
 end
 for _,mode in ipairs({'one','late','missing','wrong','hidden','surplus','multiple heals'}) do leech(8406,16,mode,1) end
 leech(8406,16,'no primary',0)
 threat.player.nameplate8=2; leech(8406,16,'contested',1)
 threat.player.nameplate8=3
 -- Solo secondary wounds can precede or follow the confirmed hit. The
 -- self-heal is still simultaneous with the secondary, even if hidden.
 local function split(id,school,delta,healSchool,expected,mode)
  advance(12)
  local before=#fontCalls
  local extra=H.SchoolMatches(school,32) and (H.SchoolMatches(school,8) and 2 or 8) or 32
  if id=='ranged' then event('PLAYER_SWING',1.7,2)
  elseif id=='paired' then cast('Wolf',5019); event('PLAYER_SWING',1.7,2)
  elseif id=='area' then cast('',1449)
  elseif id then cast('Wolf',id) else swing() end
  advance(.005)
  local function proc()
   pair(extra,mode=='one')
   if healSchool then event('UNIT_COMBAT','player','HEAL','',opaque,healSchool) end
   if mode=='surplus' then pair(extra) end
  end
  if delta<0 then proc(); advance(-delta) end
  pair(school)
  if delta>=0 then advance(delta); proc() end
  advance(4)
  assert(renderedHits(before)==expected,'split '..tostring(id)..' '..delta..' '..tostring(mode)..' saw '..renderedHits(before))
 end
 local ranks=0
 for _,family in ipairs({H.directSpellSchools,H.weaponSpellSchools}) do
  for id,school in pairs(family) do
   if not H.periodicSpells[id] and not H.areaDamageSpells[id] and not H.groundDamageSpells[id]
       and not H.utilitySpells[id] and id~=75 and id~=5019 then
    local healSchool=H.SchoolMatches(school,32) and (H.SchoolMatches(school,8) and 2 or 8) or 1
    split(id,school,-.033,healSchool,2)
    split(id,school,.033,healSchool,2)
    ranks=ranks+1
   end
  end
 end
 for _,id in ipairs({false,'ranged','paired','area'}) do
  local school=id and 64 or 1
  for _,d in ipairs({-.050,-.033,.033,.050}) do split(id,school,d,1,2) end
  for _,d in ipairs({-.051,.051}) do split(id,school,d,1,1) end
  split(id,school,.033,nil,1)
  split(id,school,.033,opaque,1)
  split(id,school,.033,16,1)
  split(id,school,.033,1,1,'one')
  split(id,school,.033,1,1,'surplus')
  threat.player.nameplate8=2
  split(id,school,.033,1,id=='area' and 0 or 1)
  threat.player.nameplate8=3
 end
 -- Target and plate sometimes report the schools in opposite orders.
 for _,id in ipairs({8406,'ranged','area'}) do
  advance(12)
  local before=#fontCalls
  if id=='ranged' then event('PLAYER_SWING',1.7,2)
  elseif id=='area' then cast('',1449)
  else cast('Wolf',id) end
  local school=id==8406 and 16 or 64
  event('UNIT_COMBAT','target','WOUND','',opaque,school)
  event('UNIT_COMBAT','nameplate8','WOUND','',opaque,32)
  event('UNIT_COMBAT','nameplate8','WOUND','',opaque,school)
  event('UNIT_COMBAT','target','WOUND','',opaque,32)
  event('UNIT_COMBAT','player','HEAL','',opaque,1)
  advance(.8)
  assert(renderedHits(before)==2,'crossed aliases '..id)
 end
 -- An expired attack must not claim the next area proc. Nor can an
 -- unconfirmed proc take the impact from a later direct cast.
 advance(12); swing(); advance(1)
 local before=#fontCalls
 cast('',1449); pair(32); event('UNIT_COMBAT','player','HEAL','',opaque,1)
 advance(.033); pair(64); advance(.3)
 assert(renderedHits(before)==2,'stale melee action')
 advance(12); before=#fontCalls
 cast('',1449); advance(.02); pair(32); advance(.01); cast('Wolf',686); advance(.3)
 assert(renderedHits(before)==1,'unconfirmed proc must not consume a direct impact')
 assert(ranks>600)
 print('PASS: split life-steal in both orders for '..ranks..' direct and weapon entries, swings, ranged, area and controls')
 -- Afternoon mage capture: a clean ranged shot, then two schools at
 -- +523 ms. Only the first shot's school has evidence without a heal.
 do
  local oldID,oldSlot,oldAuto=GetInventoryItemID,INVSLOT_RANGED,C_Spell.IsRangedAutoAttackSpell
  local item
  INVSLOT_RANGED=18
  GetInventoryItemID=function(unit,slot) assert(unit=='player' and slot==18); return item end
  C_Spell.IsRangedAutoAttackSpell=function(id) return id==890123 end
  local function trial(id,school,mode,expected)
   advance(10)
   item=mode=='unknown item' and opaque or 830
   local secondary=school==32 and 8 or 32
   local function aliases(mask,value)
    event('UNIT_COMBAT','nameplate8','WOUND','',value,mask)
    event('UNIT_COMBAT','target','WOUND','',value,mask)
   end
   if mode=='contested prior' then threat.player.nameplate8=2 end
   event('UNIT_SPELLCAST_SENT','player','Wolf','autoA',id)
   event('UNIT_SPELLCAST_SUCCEEDED','player','autoA',id)
   event('PLAYER_SWING',2,2)
   advance(.707); aliases(school,73); advance(.1)
   threat.player.nameplate8=3
   if mode=='swap' then event('PLAYER_EQUIPMENT_CHANGED',18,true) end
   if mode=='different item' then item=831 end
   if mode=='switch' then event('PLAYER_TARGET_CHANGED') end
   if mode=='contamination' then aliases(2,77) end
   if mode=='contested' then threat.player.nameplate8=2 end
   if mode=='combat ended' then event('PLAYER_REGEN_ENABLED') end
   advance(mode=='expired' and 4 or 1.108)
   local before=#fontCalls
   if mode=='swing first' then event('PLAYER_SWING',2,2) end
   if mode~='no success' then
    local key=mode=='reused' and 'autoA' or mode=='hidden ID' and opaque or 'autoB'
    local spell=mode=='other spell' and (id==75 and 5019 or 75) or id
    event('UNIT_SPELLCAST_SUCCEEDED','player',key,spell)
   end
   if mode~='swing first' then event('PLAYER_SWING',2,2) end
   advance(mode=='late' and 1.5 or .523)
   if mode=='reverse' then aliases(secondary,35) end
   aliases(mode=='wrong school' and 4 or school,85)
   if mode~='reverse' then aliases(secondary,35) end
   if mode=='third' then aliases(2,99) end
   if mode=='heal' then event('UNIT_COMBAT','player','HEAL','',opaque,secondary) end
   if mode=='hidden heal' then event('UNIT_COMBAT','player','HEAL','',opaque,opaque) end
   advance(4)
   local shown={}
   for i=before+1,#fontCalls do
    local v=fontCalls[i]
    if v==85 or v==35 or v==99 then shown[#shown+1]=v end
   end
   assert(table.concat(shown,',')==expected,'mixed shot '..id..' '..mode..' saw '..table.concat(shown,','))
   threat.player.nameplate8=3
  end
  for _,id in ipairs({5019,75,890123}) do
   local mask=id==5019 and 64 or id==75 and 1 or 16
   for _,mode in ipairs({'normal','reverse','swing first','hidden heal'}) do trial(id,mask,mode,'85') end
   trial(id,mask,'heal','85,35')
   for _,mode in ipairs({'no success','reused','hidden ID','other spell','unknown item','swap','different item',
       'switch','contamination','contested','contested prior','combat ended','expired','late','wrong school','third'}) do
    trial(id,mask,mode,'')
   end
  end
  GetInventoryItemID,INVSLOT_RANGED,C_Spell.IsRangedAutoAttackSpell=oldID,oldSlot,oldAuto
  print('PASS: 63 consecutive-shot scenarios, exact weapon marker, school conflicts and stale evidence')
 end
 threat.player.nameplate8=priorThreat
 UnitIsTapDenied,UnitPlayerControlled,C_NamePlate.GetNamePlates=tap,controlled,all
 C_Spell.IsSpellHarmful=originalHarmful
 H.SetDisplayOption('selfHealing',playerHeals)
 print('PASS: life-steal with melee, weapon strikes, direct spells, hidden heals and contested recipients')
end
-- The real Arcane Missiles rank is a four-tick channel. Use its observed
-- player bar for speed and stop accepting impacts when the player cancels.
do
 local originalChannel=UnitChannelInfo
 C_Spell.IsSpellHarmful=function(id) return id==5144 or originalHarmful(id) end
 advance(30); local opening=now; local before=#fontCalls
 UnitChannelInfo=function() return 'Arcane Missiles',nil,nil,opening*1000,(opening+3)*1000,false,false,5144 end
 event('UNIT_SPELLCAST_SENT','player','Wolf','arcane',5144)
 event('UNIT_SPELLCAST_CHANNEL_START','player','arcane',5144)
 event('UNIT_SPELLCAST_SUCCEEDED','player','arcane',5144)
 advance(.75); event('UNIT_COMBAT','target','WOUND','',opaque,64); advance(.03)
 assert(renderedHits(before)==1,'channel start before cast success should bind Arcane Missiles')
 event('UNIT_SPELLCAST_CHANNEL_STOP','player','arcane',5144)
 advance(.72); event('UNIT_COMBAT','target','WOUND','',opaque,64); advance(.03)
 assert(renderedHits(before)==1,'an interrupted arcane channel must not retain its unused ticks')
 UnitChannelInfo=originalChannel
 C_Spell.IsSpellHarmful=originalHarmful
end
-- Rupture's base duration varies with combo points. A public aura with a
-- longer actual duration must outlive the original six-second cleanup timer.
do
 local oldSecrets,oldAuras,oldAccess=C_Secrets,C_UnitAuras,canaccesstable
 C_Spell.IsSpellHarmful=function(id) return id==1943 or originalHarmful(id) end
 advance(30); local opening=now; local before=#fontCalls
 C_Secrets={ShouldAurasBeSecret=function() return false end,ShouldSpellAuraBeSecret=function() return false end}
 canaccesstable=function() return true end
 C_UnitAuras={GetUnitAuraBySpellID=function(unit,id)
  if id==1943 then return {spellId=id,sourceUnit='player',duration=10,expirationTime=opening+10,timeMod=1} end
 end}
 cast('Wolf',1943)
 advance(2); event('UNIT_COMBAT','target','WOUND','',opaque,1); advance(.02)
 advance(5.98); event('UNIT_COMBAT','target','WOUND','',opaque,1); advance(.02)
 assert(renderedHits(before)==2,'Rupture duration should follow the player-owned debuff')
 C_Spell.IsSpellHarmful=originalHarmful
 C_Secrets,C_UnitAuras,canaccesstable=oldSecrets,oldAuras,oldAccess
end
-- Party Frostbolt landed 503 ms after CAST_SUCCESS on a Screeching Roguefeather.
do
 local harmful=C_Spell.IsSpellHarmful
 C_Spell.IsSpellHarmful=function(id) return id==8406 or harmful(id) end
 local partyEnabled=GrinHitsCharDB.useParty
 H.SetDisplayOption('useParty',true); grouped=true; event('GROUP_ROSTER_UPDATE')
 for _,case in ipairs({'single','competing','unknown','wrong','expired'}) do
  advance(4); local before=#fontCalls; cast('Wolf',8406)
  advance(case=='expired' and .8 or .503)
  local school=case=='unknown' and opaque or case=='wrong' and 32 or 16
  event('UNIT_COMBAT','nameplate8','WOUND','',opaque,school)
  event('UNIT_COMBAT','target','WOUND','',opaque,school)
  if case=='competing' then advance(.07); event('UNIT_COMBAT','target','WOUND','',opaque,16) end
  advance(.4); assert(renderedHits(before)==(case=='single' and 1 or 0),case)
 end
 grouped=false; event('GROUP_ROSTER_UPDATE'); H.SetDisplayOption('useParty',partyEnabled)
 C_Spell.IsSpellHarmful=harmful
end
-- Dec 18 party trace. Exercise the same handlers for all applicable
-- projectile ranks. Amounts are opaque and must never be compared.
do
 local harmful,size,guid,enabled=C_Spell.IsSpellHarmful,GetNumGroupMembers,UnitGUID,GrinHitsCharDB.useParty
 local members=2
 GetNumGroupMembers=function() return members end
 C_Spell.IsSpellHarmful=function() return true end
 H.SetDisplayOption('useParty',true); grouped=true; event('GROUP_ROSTER_UPDATE')
 local function launch(id,spell)
  event('UNIT_SPELLCAST_SENT','player','Wolf',id,spell)
  event('UNIT_SPELLCAST_SUCCEEDED','player',id,spell)
 end
 local function wound(school,only)
  event('UNIT_COMBAT','nameplate8','WOUND','',opaque,school)
  if not only then event('UNIT_COMBAT','target','WOUND','',opaque,school) end
 end
 local n=0
 for id in pairs(H.projectileSpells) do
  local s=H.directSpellSchools[id]
  if s and (s==1 or s==2 or s==4 or s==8 or s==16 or s==32 or s==64)
    and not H.weaponSpellSchools[id] and not H.periodicSpells[id] and not H.areaDamageSpells[id]
    and not H.groundDamageSpells[id] and not H.utilitySpells[id] then
   advance(2); local before=#fontCalls
   launch('late',id); advance(1.147); wound(s); advance(.4)
   assert(renderedHits(before)==1,'isolated projectile '..id)
   advance(2); before=#fontCalls
   launch('late',id); advance(.81); wound(s); advance(.08); wound(s); advance(.7)
   assert(renderedHits(before)==0,'contested projectile '..id)
   n=n+1
  end
 end
 assert(n>20)
 for _,case in ipairs({'two','split','bothLate','sameFrame','sameSpell','thirdHit','thirdCast','wrongAlias',
    'absentAlias','targetLoss','expired','shared','pet','ownPet','larger','secret','estimate','unrelated'}) do
  advance(3); local before=#fontCalls
  members=case=='larger' and 5 or 2
  if case=='estimate' then cast('',8406) else launch('first',8406) end
  local pair=case=='two' or case=='split' or case=='bothLate' or case=='sameFrame' or case=='sameSpell'
    or case=='thirdHit' or case=='thirdCast' or case=='absentAlias'
  if pair then launch('second',case=='sameSpell' and 8406 or 400640) end
  if case=='thirdCast' then launch('third',116) end
  if case=='targetLoss' then event('PLAYER_TARGET_CHANGED') end
  if case=='shared' then plates.party1target=plates.target end
  if case=='pet' then plates.partypet1target=plates.target end
  if case=='ownPet' then plates.pettarget=plates.target end
  if pair then
   advance(case=='split' and .521 or case=='bothLate' and .723 or .380); wound(16)
   if case~='sameFrame' then advance(case=='split' and .144 or .135) end
   wound(16,case=='absentAlias')
   if case=='thirdHit' then advance(.06); wound(16) end
  else
   advance(case=='expired' and 1.211 or .981)
   wound(case=='secret' and opaque or 16,case=='wrongAlias')
   if case=='wrongAlias' then event('UNIT_COMBAT','target','WOUND','',opaque,32) end
   if case=='unrelated' then wound(32) end
  end
  advance(1.6)
  local expected=({two=2,split=2,bothLate=2,unrelated=1})[case] or 0
  assert(renderedHits(before)==expected,case..' projectile displays '..renderedHits(before))
  plates.party1target,plates.partypet1target,plates.pettarget=nil,nil,nil
 end
 members=2
 for _,case in ipairs({'match','wrong','secret','changed','foreign','late','conflict','wrongSchool'}) do
  advance(3); local before=#fontCalls
  local victim='victim'
  UnitGUID=function(unit)
   if unit=='player' then return 'me' end
   if unit=='nameplate8' then return case=='secret' and opaque or victim end
  end
  launch('last',8406); advance(.301)
  event('PARTY_KILL',case=='foreign' and 'other' or 'me',case=='wrong' and 'other' or victim)
  plates.target=nil; event('PLAYER_TARGET_CHANGED')
  if case=='changed' then victim='replacement' end
  advance(case=='late' and .095 or .045); wound(case=='wrongSchool' and 32 or 16,true)
  if case=='conflict' then wound(16,true) end
  advance(.208); event('NAME_PLATE_UNIT_REMOVED','nameplate8'); advance(.8)
  assert(renderedHits(before)==(case=='match' and 1 or 0),case..' delayed credit')
  plates.target=plates.nameplate8; event('PLAYER_TARGET_CHANGED')
 end
 print('PASS: '..n..' projectile ranks, paired casts, competing reports and delayed public kill credit')
 C_Spell.IsSpellHarmful,GetNumGroupMembers,UnitGUID=harmful,size,guid
 grouped=false; event('GROUP_ROSTER_UPDATE'); H.SetDisplayOption('useParty',enabled)
end
-- Bloodfury recording: a Frostbolt and a Shadow proc landed together.
do
 local savedHarmful=C_Spell.IsSpellHarmful
 C_Spell.IsSpellHarmful=function(id) return id==7322 or id==1312002 or savedHarmful(id) end
 local function hit(school)
  event('UNIT_COMBAT','nameplate8','WOUND','',opaque,school)
  event('UNIT_COMBAT','target','WOUND','',opaque,school)
 end
 for _,schools in ipairs({{16,32},{32,16},{16,16}}) do
  advance(4); local before=#fontCalls; cast('Wolf',7322); advance(1.035)
  for _,school in ipairs(schools) do hit(school) end
  advance(.02); assert(renderedHits(before)==(schools[1]==schools[2] and 0 or 1))
 end
 advance(4); local before=#fontCalls
 cast('Wolf',7322)
 event('UNIT_SPELLCAST_SENT','player','Wolf','lance2',1312002)
 event('UNIT_SPELLCAST_SUCCEEDED','player','lance2',1312002); advance(.389)
 hit(16); hit(32); advance(.121); hit(16); advance(.16)
 assert(renderedHits(before)==2,'Frostbolt and Ice Lance should survive a simultaneous shadow proc')
 -- A queued instant and a projectile can arrive more than one 150ms batch
 -- apart. Both real impacts still belong within the existing solo window.
 for _,gap in ipairs({.08,.151,.25,.6,1.5}) do
  advance(4); before=#fontCalls
  cast('Wolf',7322)
  event('UNIT_SPELLCAST_SENT','player','Wolf','staggered-lance',1312002)
  event('UNIT_SPELLCAST_SUCCEEDED','player','staggered-lance',1312002)
  advance(.4); hit(16); advance(gap); hit(16); advance(.16)
  assert(renderedHits(before)==2,'Frostbolt/Ice Lance lost a hit with '..gap..' seconds between impacts')
 end
 -- Render the first hit without waiting for the entire travel deadline. No
 -- second impact means no second splat, including when the pending cast expires.
 advance(4); before=#fontCalls
 cast('Wolf',7322)
 event('UNIT_SPELLCAST_SENT','player','Wolf','single-lance',1312002)
 event('UNIT_SPELLCAST_SUCCEEDED','player','single-lance',1312002)
 advance(.4); hit(16); advance(.16)
 assert(renderedHits(before)==1,'first projectile waited for the other spell')
 advance(4); assert(renderedHits(before)==1,'invented an impact for an unused cast')
 hit(16); advance(.2); assert(renderedHits(before)==1,'accepted a hit after the projectile deadline')
 -- A target change/removal after the first flush must not replay that hit.
 advance(4); before=#fontCalls
 cast('Wolf',7322)
 event('UNIT_SPELLCAST_SENT','player','Wolf','departing-lance',1312002)
 event('UNIT_SPELLCAST_SUCCEEDED','player','departing-lance',1312002)
 advance(.4); hit(16); advance(.16)
 event('PLAYER_TARGET_CHANGED'); event('NAME_PLATE_UNIT_REMOVED','nameplate8')
 advance(.3); assert(renderedHits(before)==1,'target loss replayed a flushed projectile')
 event('NAME_PLATE_UNIT_ADDED','nameplate8')
 C_Spell.IsSpellHarmful=savedHarmful
end
-- Exercise the installed spell data and the normal event handler together.
-- The two Plague impact times come from the player's 02:25 Durotar recording.
do
 C_Spell.IsSpellHarmful=function(id)
  return id==10947 or id==1309636 or id==5019 or H.periodicSpells[id]~=nil or originalHarmful(id)
 end
 local examples={{19280,32,3.105,3.002},{172,32,3},{1978,8,3},{772,1,3},{703,1,3}}
 for _,sample in ipairs(examples) do
  advance(40)
  local spell,school,delay=sample[1],sample[2],sample[3]
  local before=#fontCalls
  cast('Wolf',spell)
  advance(delay)
  event('UNIT_COMBAT','nameplate8','WOUND','',opaque,school)
  event('UNIT_COMBAT','target','WOUND','',opaque,school)
  advance(.016)
  assert(renderedHits(before)==1,'missing or duplicated first periodic hit for spell '..spell)
  if sample[4] then
   advance(sample[4]-.016); event('UNIT_COMBAT','nameplate8','WOUND','',opaque,school)
   advance(.016); assert(renderedHits(before)==2,'second actual Devouring Plague tick was lost')
   -- The next mob died to Mind Blast. Both cast-success events arrived in the
   -- same UI frame; the combat log contains only one damage event for the pair.
   event('NAME_PLATE_UNIT_REMOVED','nameplate8'); event('NAME_PLATE_UNIT_ADDED','nameplate8')
   advance(2.7)
   event('UNIT_SPELLCAST_SENT','player','Wolf','blast',10947)
   event('UNIT_SPELLCAST_SUCCEEDED','player','blast',10947)
   event('UNIT_SPELLCAST_SENT','player','Wolf','death',1309636)
   event('UNIT_SPELLCAST_SUCCEEDED','player','death',1309636)
   advance(.126); event('UNIT_COMBAT','nameplate8','WOUND','',opaque,32)
   event('UNIT_COMBAT','target','WOUND','',opaque,32); event('PLAYER_TARGET_CHANGED')
   advance(.2); assert(renderedHits(before)==3,'killing combo should add one observed impact')
   event('NAME_PLATE_UNIT_REMOVED','nameplate8'); event('NAME_PLATE_UNIT_ADDED','nameplate8')
   for _,flight in ipairs({1.667,1.028,.571}) do
    advance(.6); cast('Wolf',5019); event('PLAYER_SWING',1.9,2)
    advance(flight); event('UNIT_COMBAT','nameplate8','WOUND','',opaque,32)
    event('UNIT_COMBAT','target','WOUND','',opaque,32); advance(.016)
   end
   assert(renderedHits(before)==6,'expected six outgoing splats in the Durotar replay')
  end
 end
 advance(40)
end
C_Spell.IsSpellHarmful=function(id) return H.painRanks[id] or originalHarmful(id) end
local function tickHit(unit,school)
 event('UNIT_COMBAT',unit,'WOUND','CRITICAL',opaque,school or 32)
end
advance(2); start=#fontCalls; cast('Wolf',589)
advance(1.309); plates.target=other; event('PLAYER_TARGET_CHANGED'); cast('Wolf',10894)
advance(1.751); tickHit('nameplate8'); advance(.02)
assert(renderedHits(start)==1)
advance(1.208); tickHit('target'); tickHit('nameplate7'); advance(.02)
assert(renderedHits(start)==2)
advance(1.712); tickHit('nameplate8',4); advance(.01)
assert(renderedHits(start)==2,'a fire impact was treated as Pain')
tickHit('nameplate8'); advance(.02); assert(renderedHits(start)==3)
advance(1.28); tickHit('target'); tickHit('target'); tickHit('nameplate7'); advance(.02)
assert(renderedHits(start)==3,'two shadow impacts in one batch were attributed to Pain')
advance(3); assert(renderedHits(start)==3,'invented a tick without an impact')
-- Reapplication restarts the cadence. Recycled tokens and resisted casts stop matching.
cast('Wolf',594); advance(1.3); tickHit('nameplate7'); advance(.02)
assert(renderedHits(start)==3)
advance(1.68); tickHit('nameplate7'); advance(.02); assert(renderedHits(start)==4)
event('NAME_PLATE_UNIT_REMOVED','nameplate7'); event('NAME_PLATE_UNIT_ADDED','nameplate7')
advance(2.98); tickHit('nameplate7'); advance(.02); assert(renderedHits(start)==4)
cast('Wolf',970); event('UNIT_COMBAT','target','RESIST','',0,32); advance(.02)
advance(2.98); tickHit('target'); advance(.02); assert(renderedHits(start)==4)
plates.target=oldPlate; event('PLAYER_TARGET_CHANGED')
advance(25); tickHit('target'); advance(.02); assert(renderedHits(start)==4)
-- Reproduce the Durotar combat log: Devouring Plague's two enemy ticks each
-- coincided with a separate self-heal. Only the enemy notifications alias.
do
 local prevHarmful=C_Spell.IsSpellHarmful
 C_Spell.IsSpellHarmful=function(id) return id==19280 or prevHarmful(id) end
 advance(3); local before=#fontCalls; cast('Wolf',19280)
 advance(3.105); tickHit('nameplate8'); tickHit('target')
 event('UNIT_COMBAT','player','HEAL','',179,32); advance(.02)
 advance(2.982); tickHit('nameplate8'); tickHit('target')
 event('UNIT_COMBAT','player','HEAL','',1,32); advance(.02)
 assert(renderedHits(before)==2,'one outgoing splat per Plague tick despite target aliases and heals')
 advance(3); before=#fontCalls
 cast('Wolf',19280); advance(2.98); cast('Wolf',123); advance(.02)
 tickHit('nameplate8'); tickHit('target'); tickHit('nameplate8'); tickHit('target'); advance(.3)
 assert(renderedHits(before)==0,'two ambiguous same-school impacts must not both be attributed')
 event('NAME_PLATE_UNIT_REMOVED','nameplate8'); event('NAME_PLATE_UNIT_ADDED','nameplate8')
 C_Spell.IsSpellHarmful=prevHarmful
end
-- A first cast may have no public recipient, even before combat or threat.
-- Replay real player events through the rendering path for all class families.
do
 local oldHarmful,oldMembers,oldParty=C_Spell.IsSpellHarmful,GetNumGroupMembers,GrinHitsCharDB.useParty
 local oldThreat=threat.player.target
 threat.player.target=nil
 C_Spell.IsSpellHarmful=function() return true end
 assert(H.groupKey=='useSolo' and plates.target==plates.nameplate8)
 local function sample(spell,school,name,delay,expected)
  advance(4)
  local before=#fontCalls
  event('UNIT_SPELLCAST_SENT','player',name,'opener',spell)
  advance(1.5)
  if delay<0 then tickHit('target',school); advance(-delay) end
  event('UNIT_SPELLCAST_SUCCEEDED','player','opener',spell)
  if delay>=0 then
   advance(delay)
   tickHit('nameplate8',school); tickHit('target',school)
  end
  advance(1)
  assert(renderedHits(before)==expected,'opener '..spell..' delay '..delay..' got '..renderedHits(before))
 end
 for _,rank in ipairs({585,591,598,984,1004,6060,10933,10934}) do
  sample(rank,2,opaque,.02,1)
  sample(rank,2,'',.02,1)
  sample(rank,2,opaque,-.07,1)
  sample(rank,2,opaque,.11,1)
  sample(rank,32,opaque,.01,0)
  sample(rank,opaque,opaque,.01,0)
  sample(rank,2,'different mob',.01,0)
  sample(rank,2,opaque,.25,0)
 end
 for _,s in ipairs({{2912,64},{2974,1},{2948,4},{879,2},{8092,32},{2098,1},{8042,8},{5676,4},{1715,1},
     {1082,1},{19434,1,.86},{116,16,.42},{678,2},{1752,1},{17364,1},{686,32,.42},{12294,1}}) do
  sample(s[1],s[2],opaque,s[3] or .02,1)
  sample(s[1],s[2]==1 and 2 or 1,opaque,s[3] or .02,0)
 end
 sample(116,16,opaque,1.2,0)
 sample(123,2,opaque,.02,0)
 -- Generated direct spells without a second mechanic all use this path.
 -- Verify every available rank, including physical abilities and missiles.
 local checked=0
 for _,family in ipairs({H.directSpellSchools,H.weaponSpellSchools}) do
  for spell,school in pairs(family) do
   if not H.periodicSpells[spell] and not H.areaDamageSpells[spell] and not H.groundDamageSpells[spell]
       and not H.utilitySpells[spell] and spell~=75 and spell~=5019 then
    sample(spell,school,opaque,H.projectileSpells[spell] and .35 or .02,1)
    checked=checked+1
   end
  end
 end
 assert(checked>139)
 print('PASS: '..checked..' generated single-target direct and weapon entries with omitted recipients')
 -- Periodic and channel estimates use their own cadence.
 for _,effect in ipairs({{589,32},{172,32},{1978,8},{772,1},{703,1}}) do
  advance(40)
  local prior=#fontCalls
  cast(opaque,effect[1]); advance(3)
  tickHit('target',effect[2]); tickHit('nameplate8',effect[2]); advance(.25)
  assert(renderedHits(prior)==1,'missing solo periodic estimate '..effect[1])
 end
 advance(40)
 local oldChannel,opening,prior=UnitChannelInfo,now,#fontCalls
 UnitChannelInfo=function() return nil,nil,nil,opening*1000,(opening+3)*1000,false,false,5144 end
 event('UNIT_SPELLCAST_SENT','player',opaque,'chan',5144)
 event('UNIT_SPELLCAST_CHANNEL_START','player','chan',5144)
 event('UNIT_SPELLCAST_SUCCEEDED','player','chan',5144)
 advance(.75); tickHit('target',64); advance(.25)
 assert(renderedHits(prior)==1,'missing solo channel estimate')
 event('UNIT_SPELLCAST_CHANNEL_STOP','player','chan',5144)
 advance(.50); tickHit('target',64); advance(.25)
 assert(renderedHits(prior)==1,'cancelled solo channel still active')
 UnitChannelInfo=oldChannel
 for _,total in ipairs({2,3}) do
  advance(4); prior=#fontCalls
  for _,spell in ipairs({10947,1309636}) do
   local id='pair'..spell
   event('UNIT_SPELLCAST_SENT','player',opaque,id,spell)
   event('UNIT_SPELLCAST_SUCCEEDED','player',id,spell)
  end
  for i=1,total do tickHit('target',32) end
  advance(.3)
  assert(renderedHits(prior)==(total==2 and 2 or 0),'two estimates must explain at most two hits')
 end
 local before=#fontCalls
 for _,reason in ipairs({'swap','recycle','no plate','no success','competing','no impact'}) do
  advance(4)
  if reason=='no plate' then plates.target=nil end
  event('UNIT_SPELLCAST_SENT','player',opaque,reason,10934)
  if reason=='swap' then plates.target=other; event('PLAYER_TARGET_CHANGED') end
  if reason=='recycle' then event('NAME_PLATE_UNIT_REMOVED','nameplate8'); event('NAME_PLATE_UNIT_ADDED','nameplate8') end
  plates.target=oldPlate
  if reason~='no success' then event('UNIT_SPELLCAST_SUCCEEDED','player',reason,10934) end
  if reason~='no impact' then tickHit('target',2) end
  if reason=='competing' then advance(.02); tickHit('target',2) end
  advance(.4)
  assert(renderedHits(before)==0,'unsafe solo estimate '..reason)
 end
 local members=1
 GetNumGroupMembers=function() return members end
 H.SetDisplayOption('useParty',true); grouped=true; event('GROUP_ROSTER_UPDATE')
 sample(10934,2,opaque,.11,1)
 sample(10934,2,opaque,-.07,1)
 for _,size in ipairs({2,5,0,opaque}) do
  members=size; event('GROUP_ROSTER_UPDATE')
  sample(10934,2,opaque,.11,0)
  sample(10934,2,opaque,-.07,0)
  sample(10934,2,opaque,.02,1)
 end
 -- BRD, Emperor. Two cast successes and both alias pairs share one UI
 -- frame. A different player's channel tick arrives 76 ms later.
 local function replayPair(first,second,school,spacing,firstImpact,third,expected,remove,gap,omitEcho)
  advance(4)
  local before=#fontCalls
  local a,b='pair1','pair2'
  event('UNIT_SPELLCAST_SENT','player',opaque,a,first)
  event('UNIT_SPELLCAST_SENT','player',opaque,b,second)
  event('UNIT_SPELLCAST_SUCCEEDED','player',a,first)
  if spacing>0 then advance(spacing) end
  event('UNIT_SPELLCAST_SUCCEEDED','player',b,second)
  if firstImpact>0 then advance(firstImpact) end
  local function both(unit)
   tickHit(unit,school)
   tickHit(unit=='target' and 'nameplate8' or 'target',school)
  end
  both('nameplate8')
  if third then
   if gap then advance(gap) end
   if omitEcho then tickHit('target',school) else both('target') end
   if third>0 then advance(third) end
   both('nameplate8')
  end
  if remove then
   plates.target=nil; plates.nameplate8=nil; event('PLAYER_TARGET_CHANGED')
   event('NAME_PLATE_UNIT_REMOVED','nameplate8')
  end
  advance(1)
  if remove then
   plates.target=oldPlate; plates.nameplate8=oldPlate; event('NAME_PLATE_UNIT_ADDED','nameplate8')
  end
  assert(renderedHits(before)==expected,'same-frame pair '..first..' expected '..expected..' got '..renderedHits(before))
 end
 replayPair(10947,1309636,32,0,0,.076,2)
 -- Two direct spells on adjacent frames and a later same-school proc.
 replayPair(10947,1309636,32,.004,0,.035,2,false,.001)
 replayPair(10947,1309636,32,.016,0,.032,2)
 replayPair(10947,1309636,32,.004,0,.035,0,false,.001,true)
 replayPair(10947,1309636,32,.004,0,.035,0,false,.012)
 replayPair(10947,1309636,32,.004,0,.012,0,false,.001)
 replayPair(10947,1309636,32,0,0,.076,0,true) -- restricted group pair without independent credit
 local oldRestriction,oldCenter=oldPlate.IsAnchoringRestricted,oldPlate.GetCenter
 oldPlate.IsAnchoringRestricted=function() return false end
 oldPlate.GetCenter=function() return 410,220 end
 replayPair(10947,1309636,32,0,0,.076,2,true)
 oldPlate.IsAnchoringRestricted,oldPlate.GetCenter=oldRestriction,oldCenter
 replayPair(10947,1309636,32,0,0,0,0)
 replayPair(10947,1309636,32,0,0,nil,1)
 replayPair(10947,1309636,32,.02,0,.05,0)
 replayPair(10947,1309636,32,0,.01,.05,0)
 replayPair(10947,1309636,4,0,0,.076,0)
 replayPair(10947,10947,32,0,0,.076,0)
 replayPair(686,10947,32,0,0,.076,0)
 replayPair(2948,2136,4,0,0,.076,2)
 replayPair(10207,10199,4,0,0,.067,2)
 -- A report between successes could belong to an earlier tick. Do
 -- not give it priority over another hit from the following frame.
 advance(4)
 local early=#fontCalls
 cast(opaque,10947); tickHit('target',32)
 event('UNIT_SPELLCAST_SENT','player',opaque,'pair-late',1309636)
 event('UNIT_SPELLCAST_SUCCEEDED','player','pair-late',1309636)
 tickHit('target',32); advance(.076); tickHit('target',32); advance(.3)
 assert(renderedHits(early)==0,'pre-existing candidate given pair priority')
 grouped=false; event('GROUP_ROSTER_UPDATE'); H.SetDisplayOption('useParty',oldParty)
 C_Spell.IsSpellHarmful,GetNumGroupMembers,threat.player.target=oldHarmful,oldMembers,oldThreat
end
-- Recreate the Shaper's Terrace spread via public event handlers. No death
-- or recipient report by itself can authorize the transfer.
do
 local oldDead,oldCount,oldHarmful,oldParty=UnitIsDead,GetNumGroupMembers,C_Spell.IsSpellHarmful,GrinHitsCharDB.useParty
 local oldTap,oldControl=UnitIsTapDenied,UnitPlayerControlled
 GetNumGroupMembers=function() return 5 end
 UnitIsTapDenied=function() return false end
 UnitPlayerControlled=function() return false end
 C_Spell.IsSpellHarmful=function() return true end
 H.SetDisplayOption('useParty',true); grouped=true; event('GROUP_ROSTER_UPDATE')
 for _,unit in ipairs({'nameplate51','nameplate52','nameplate53'}) do
  plates[unit]={namePlateUnitToken=unit,IsShown=function() return true end,IsForbidden=function() return false end}
  event('NAME_PLATE_UNIT_ADDED',unit)
 end
 local function spreadCase(spell,case,expected)
  advance(40)
  local school=H.periodicSpells[spell].school
  local dead=false
  UnitIsDead=function(u) if u=='nameplate8' then return dead end return false end
  plates.target=plates.nameplate8; event('PLAYER_TARGET_CHANGED')
  cast(opaque,spell); advance(3.001)
  if case~='noTick' then tickHit('nameplate8',school); tickHit('target',school) end
  advance(2.921)
  if case=='secret' then dead=opaque elseif case~='alive' and case~='late' and case~='recheck' then dead=true end
  tickHit('nameplate8',1)
  advance(.06)
  if case=='recheck' then dead=true end
  advance(.16); dead=true
  event('NAME_PLATE_UNIT_REMOVED','nameplate8')
  plates.target=plates.nameplate52; event('PLAYER_TARGET_CHANGED')
  if case=='rival' then plates.party1target=plates.target end
  if case=='pet' then plates.partypet1target=plates.nameplate51 end
  if case=='combatEnd' then event('PLAYER_REGEN_ENABLED') end
  advance(case=='late' and 2.94 or 2.779)
  local before=#fontCalls
  tickHit('nameplate51',school)
  if case=='offset' then advance(.031) end
  if case~='single' then
   tickHit('target',school)
   if case~='aliasOnly' then tickHit('nameplate52',school) end
  end
  if case=='double' then tickHit('nameplate51',school) end
  if case=='third' then tickHit('nameplate53',school) end
  if case=='hidden' then tickHit('nameplate53',opaque) end
  if case=='recycled' then event('NAME_PLATE_UNIT_ADDED','nameplate51') end
  advance(.3)
  if case=='recheck' or case=='moved' then
   advance(2.714); tickHit('nameplate52',school); tickHit('target',school)
   tickHit(case=='moved' and 'nameplate53' or 'nameplate51',school)
   advance(.3)
  end
  assert(renderedHits(before)==expected,'spread '..spell..' '..case..' got '..renderedHits(before))
  plates.party1target,plates.partypet1target=nil,nil
  event('NAME_PLATE_UNIT_ADDED','nameplate8')
 end
 for id,rule in pairs(H.periodicSpells) do if rule.family==2944 then spreadCase(id,'recheck',4) end end
 spreadCase(19280,'moved',2)
 for _,case in ipairs({'noTick','secret','alive','late','rival','pet','single','aliasOnly','double','offset',
   'third','hidden','recycled','combatEnd'}) do spreadCase(19280,case,0) end
 for _,id in ipairs({10894,172,772,1978,8050,18265,414644,703,400613,14914}) do spreadCase(id,'control',0) end
 -- A group target can suppress the first pair. Exact repeats need both
 -- nameplate reports. Neither timers nor target aliases can fill a gap.
 do
  local sameUnit,exists=UnitIsUnit,UnitExists
  local function synchronized(id,mode,expected)
   advance(40)
   local dead=false
   UnitIsDead=function(u) return u=='nameplate8' and dead end
   plates.target=plates.nameplate8; event('PLAYER_TARGET_CHANGED')
   cast(opaque,id)
   for i=1,5 do advance(3); tickHit('nameplate8'); tickHit('target') end
   local late=mode=='lateDeath'
   if late then advance(3); tickHit('nameplate8') end
   advance(1.5); dead=true; tickHit('nameplate8',1)
   advance(.2); event('NAME_PLATE_UNIT_REMOVED','nameplate8')
   plates.target=plates.nameplate52; event('PLAYER_TARGET_CHANGED')
   local before=#fontCalls
   local function pair(missing)
    tickHit('nameplate51')
    tickHit('target')
    if not missing then tickHit('nameplate52') end
   end
   if not late then plates.party1target=plates.nameplate51 end
   if mode=='pet' then plates.partypet2target=plates.nameplate51 end
   if mode=='ownPet' then plates.pettarget=plates.nameplate51 end
   if mode=='otherMob' then plates.pettarget=plates.nameplate53 end
   if mode=='hiddenTarget' then
    plates.pettarget=plates.nameplate51
    UnitIsUnit=function(a,b) if a=='pettarget' then return opaque end return sameUnit(a,b) end
   elseif mode=='hiddenExists' then
    UnitExists=function(a) if a=='pettarget' then return opaque end return exists(a) end
   end
   advance(2.8); pair(); advance(.3)
   assert(renderedHits(before)==(late and 2 or 0),'premature pair '..mode)
   if not late then
    if mode=='both' then plates.party2target=plates.nameplate52 end
    if mode=='swap' then plates.party1target=plates.nameplate52 end
    if mode=='recycle' then event('NAME_PLATE_UNIT_ADDED','nameplate51') end
    advance(2.7); pair(mode=='alias')
    if mode=='latePet' then plates.partypet2target=plates.nameplate52 end
    if mode=='third' then tickHit('nameplate53') end
    advance(.3)
   end
   advance(mode=='late' and 1.28 or 1.2)
   if mode~='none' then pair(mode=='half') end
   if mode=='duplicate' then tickHit('nameplate52') end
   advance(.3)
   assert(renderedHits(before)==expected,'synchronized '..mode..' '..renderedHits(before))
   plates.party1target,plates.party2target,plates.partypet2target=nil,nil,nil
   plates.pettarget=nil
   UnitIsUnit,UnitExists=sameUnit,exists
   event('NAME_PLATE_UNIT_ADDED','nameplate8'); event('PLAYER_REGEN_ENABLED')
  end
  for id,rule in pairs(H.periodicSpells) do if rule.family==2944 then
   synchronized(id,'clean',4)
   synchronized(id,'lateDeath',4)
  end end
  synchronized(19280,'otherMob',4)
  for _,mode in ipairs({'both','swap','pet','latePet',
   'ownPet','hiddenTarget','hiddenExists',
   'alias','third','recycle'}) do synchronized(19280,mode,0) end
  for mode in pairs({half='aliasOnly',duplicate='duplicateReport',none='noReports',late='noReports'}) do
   synchronized(19280,mode,2)
  end
 end
 -- Private party targets are not evidence of ownership. Keep the first
 -- uncertain pair off screen, and never substitute a different plate.
 do
  local oldExists,oldSame,healing,guid=UnitExists,UnitIsUnit,GrinHitsCharDB.healing,UnitGUID
  local secrets=C_Secrets
  C_Secrets={}
  UnitGUID=function(u) return u=='player' and 'Player-1-self' or u end
  GrinHitsCharDB.healing=false
  for _,order in ipairs({'before','after','unknown','different','previous'}) do
   advance(40)
   plates.target=plates.nameplate8; event('PLAYER_TARGET_CHANGED')
   cast(opaque,10894)
   advance(2.95)
   local function credit()
    event('PARTY_KILL',order=='unknown' and opaque or 'Player-1-other',order=='different' and 'nameplate51' or 'nameplate8')
   end
   if order=='previous' then credit() end
   advance(.05)
   local before=#fontCalls
   if order~='after' and order~='previous' then credit() end
   tickHit('target'); tickHit('nameplate8')
   if order=='after' then credit() end
   advance(.3)
   assert(renderedHits(before)==((order=='before' or order=='after') and 0 or 1),'kill evidence '..order)
   event('PLAYER_REGEN_ENABLED')
  end
  local function guarded(id,mode,expected)
   advance(40)
   local dead=false
   UnitIsDead=function(u) return u=='nameplate8' and dead end
   plates.target=plates.nameplate8; event('PLAYER_TARGET_CHANGED')
   cast(opaque,id)
   for i=1,3 do advance(3); tickHit('nameplate8'); tickHit('target') end
   advance(1.5); dead=true; tickHit('nameplate8',1)
   advance(.2); event('NAME_PLATE_UNIT_REMOVED','nameplate8')
   plates.target=plates.nameplate52; event('PLAYER_TARGET_CHANGED')
   local before=#fontCalls
   local pet=mode:match('^pet')
   local alias=pet and 'partypet1target' or 'party1target'
   UnitExists=function(a)
    if a==alias then
     if mode=='compare' or mode=='denied' or mode=='nil' then return true end
     return opaque
    end
    return oldExists(a)
   end
   if mode=='denied' then C_Secrets.CanCompareUnitTokens=function(a) return a~=alias end end
   UnitIsUnit=function(a,b)
    if a==alias then
     assert(mode~='denied','forbidden comparison attempted')
     if mode=='nil' then return nil end
     return opaque
    end
    return oldSame(a,b)
   end
   if mode=='rival' then plates.partypet4target=plates.nameplate52 end
   if mode=='both' then plates.party2target,plates.party3target=plates.nameplate51,plates.nameplate52 end
   for i=1,2 do
    advance(i==1 and 2.8 or 2.7)
    local function echo()
     local school=mode=='petGeneric' and 1 or mode=='petWrong' and 4 or mode=='petHidden' and opaque or 32
     event('UNIT_COMBAT','player','HEAL','',opaque,school)
    end
    if pet and mode~='petNone' then echo() end
    if i==2 and mode=='killBefore' then event('PARTY_KILL','Player-1-other','nameplate51') end
    tickHit('nameplate51')
    if mode=='extra' or mode=='petExtra' then tickHit('nameplate53') end
    if mode=='duplicate' then tickHit('nameplate51') end
    if not (i==2 and mode=='missing') then
     tickHit(i==2 and mode=='swap' and 'nameplate53' or 'nameplate52')
    end
    if pet and mode~='petOne' and mode~='petNone' then echo() end
    if mode=='petThird' then echo() end
    if i==2 and mode=='killAfter' then event('PARTY_KILL','Player-1-other','nameplate52') end
    if mode=='latePet' and i==2 then plates.partypet4target=plates.nameplate51 end
    advance(.3)
    if i==1 and expected<4 then assert(renderedHits(before)==0,'unproven '..mode) end
   end
   assert(renderedHits(before)==expected,'guarded '..mode..' '..renderedHits(before))
   plates.partypet4target,plates.party2target,plates.party3target=nil,nil,nil
   UnitExists,UnitIsUnit,C_Secrets.CanCompareUnitTokens=oldExists,oldSame,nil
   event('NAME_PLATE_UNIT_ADDED','nameplate8'); event('PLAYER_REGEN_ENABLED')
  end
  for id,rule in pairs(H.periodicSpells) do if rule.family==2944 then
   for _,mode in ipairs({'repeat','denied','nil','compare'}) do guarded(id,mode,2) end
   guarded(id,'petHeal',4)
   guarded(id,'petGeneric',4)
  end end
  for _,mode in ipairs({'rival','latePet','both',
    'petOne','petThird','petWrong','petHidden',
    'petNone','swap','missing','duplicate',
    'killBefore','killAfter','extra','petExtra'}) do guarded(19280,mode,0) end
  GrinHitsCharDB.healing,C_Secrets,UnitGUID=healing,secrets,guid
 end
 -- LBRS spiderlings died before tick one, then a recipient itself died.
 -- Each transfer must independently repeat before either wound is shown.
 local function spiders(spell,mode)
  advance(40)
  local dead={}
  UnitIsDead=function(u) return dead[u] or false end
  plates.target=plates.nameplate8; event('PLAYER_TARGET_CHANGED')
  cast(opaque,spell); advance(1.3)
  tickHit('nameplate8',1)
  if mode~='unproven' then dead.nameplate8=true end
  advance(.22); event('NAME_PLATE_UNIT_REMOVED','nameplate8')
  plates.target=nil; event('PLAYER_TARGET_CHANGED')
  local before=#fontCalls
  local function two(a,b)
   tickHit(a,32); tickHit(b,32)
   advance(.2)
  end
  advance(2.78); two('nameplate51','nameplate52')
  assert(renderedHits(before)==0,'unconfirmed first generation')
  if mode=='recycle' then event('NAME_PLATE_UNIT_ADDED','nameplate51') end
  if mode=='other' then plates.party1target=plates.nameplate52 end
  advance(2.8); two('nameplate51',mode=='shift' and 'nameplate53' or 'nameplate52')
  local proven=mode=='chain' or mode=='end' or mode=='sibling'
  assert(renderedHits(before)==(proven and 2 or 0),'early transmission '..mode)
  plates.party1target=nil
  advance(.9); tickHit('nameplate51',1)
  if mode~='sibling' then dead.nameplate51=true end
  advance(.21); event('NAME_PLATE_UNIT_REMOVED','nameplate51')
  if mode=='end' then event('PLAYER_REGEN_ENABLED') end
  event('NAME_PLATE_UNIT_ADDED','nameplate8'); dead.nameplate8=false
  advance(2.79); two('nameplate53','nameplate8')
  assert(renderedHits(before)==(proven and 2 or 0),'premature chain '..mode)
  advance(2.8); two('nameplate8','nameplate53')
  assert(renderedHits(before)==(mode=='chain' and 4 or proven and 2 or 0),'chain '..mode)
  event('NAME_PLATE_UNIT_ADDED','nameplate51')
  event('PLAYER_REGEN_ENABLED')
 end
 for id,rule in pairs(H.periodicSpells) do if rule.family==2944 then spiders(id,'chain') end end
 for _,mode in ipairs({'unproven','recycle','other','shift','end','sibling'}) do spiders(19280,mode) end
 -- Two different branches can follow a witnessed death. After just
 -- one pair, the old clock must continue AND the new pair must repeat.
 local function continuity(spell,early,case)
  advance(40)
  local dead={}
  UnitIsDead=function(u) return dead[u] or false end
  local oldType=UnitCreatureType
  UnitCreatureType=function() if case=='critter' then return 'Bestiole',8 end end
  plates.target=plates.nameplate8; event('PLAYER_TARGET_CHANGED')
  cast(opaque,spell); advance(1.3)
  dead.nameplate8=true; tickHit('nameplate8',1)
  advance(.2); event('NAME_PLATE_UNIT_REMOVED','nameplate8')
  plates.target=nil; event('PLAYER_TARGET_CHANGED')
  local before=#fontCalls
  advance(2.8); tickHit('nameplate51'); tickHit('nameplate52')
  if not early then advance(3); tickHit('nameplate51'); tickHit('nameplate52') end
  advance(.8)
  if case~='vanish' then dead.nameplate51=true end
  tickHit('nameplate51',1); advance(.2)
  event('NAME_PLATE_UNIT_REMOVED','nameplate51')
  event('NAME_PLATE_UNIT_ADDED','nameplate8'); dead.nameplate8=false
  if case=='recycled' then event('NAME_PLATE_UNIT_ADDED','nameplate52') end
  if case=='pet' then plates.partypet1target=plates.nameplate52 end
  advance(2)
  if case~='missing' then tickHit('nameplate52') end
  if case=='double' then tickHit('nameplate52') end
  advance(.25)
  local paired=(early or case=='critter') and 0 or 2
  assert(renderedHits(before)==paired+((not early and case=='ok') and 1 or 0),'survivor '..case)
  if early then
   advance(.55); tickHit('nameplate53'); tickHit('nameplate8')
   advance(.21); assert(renderedHits(before)==0,'premature child')
   advance(2.79); tickHit('nameplate53'); tickHit('nameplate8')
   advance(.21); assert(renderedHits(before)==(case=='ok' and 2 or 0),'early child '..case)
  end
  UnitCreatureType=oldType; plates.partypet1target=nil
  event('NAME_PLATE_UNIT_ADDED','nameplate51'); event('PLAYER_REGEN_ENABLED')
 end
 for _,early in ipairs({true,false}) do
  for id,rule in pairs(H.periodicSpells) do if rule.family==2944 then continuity(id,early,'ok') end end
  for _,case in ipairs({'pet','critter','vanish','missing','double','recycled'}) do
   continuity(19280,early,case)
  end
 end
 -- A second wound arrives 4 ms before a scheduled death read. The
 -- unambiguous case has another Shadow tick 200 ms after the pair.
 local function stagger(mode)
  advance(50)
  local dead=false
  UnitIsDead=function(u) return u=='nameplate8' and dead end
  plates.target=plates.nameplate8; event('PLAYER_TARGET_CHANGED')
  cast(opaque,19280)
  advance(3); tickHit('nameplate8'); tickHit('target')
  local delta=mode=='near' and .05 or .20
  advance(.08+delta)
  plates.target=plates.nameplate51; event('PLAYER_TARGET_CHANGED')
  cast(opaque,10894)
  advance(3-delta-.096); tickHit('nameplate8',1)
  advance(.096); tickHit('nameplate8',1)
  advance(.03); dead=mode~='alive'
  if mode=='gone' then event('NAME_PLATE_UNIT_REMOVED','nameplate8') end
  advance(delta-.03); tickHit('nameplate51'); tickHit('target')
  advance(3-delta)
  local before=#fontCalls
  tickHit('nameplate51'); tickHit('target'); tickHit('nameplate52')
  advance(delta); tickHit('nameplate51'); tickHit('target'); advance(.3)
  local count=renderedHits(before)
  assert(count==(mode=='clear' and 3 or mode=='near' and 0 or 1),'stagger '..mode..' got '..count)
  event('NAME_PLATE_UNIT_ADDED','nameplate8'); event('PLAYER_REGEN_ENABLED')
 end
 for _,case in ipairs({'clear','near','gone','alive'}) do stagger(case) end
 -- No corresponding player cast for a triggered DoT. Discover its rank
 -- from a readable update then prove caster and timing again at impact.
 do
  local oldSecrets,oldAuras,oldAccess=C_Secrets,C_UnitAuras,canaccesstable
  local unit='nameplate54'
  plates[unit]={namePlateUnitToken=unit,IsShown=function() return true end,IsForbidden=function() return false end}
  event('NAME_PLATE_UNIT_ADDED',unit)
  local watcher=frames[#frames]
  local function report(action,...)
   watcher.scripts.OnEvent(watcher,action,unit,...)
  end
  local function check(id,mode,unknown)
   advance(130)
   local rule=H.periodicSpells[id] or unknown
   local reads,before=0,#fontCalls
   local aura={spellId=id,sourceUnit='player',isHarmful=true,timeMod=1,duration=rule.duration,expirationTime=now+rule.duration}
   local update={addedAuras={aura}}
   canaccesstable=function(t) return mode~='locked' or t~=aura end
   local restricted=mode=='hidden'
   C_Secrets={ShouldAurasBeSecret=function() return restricted end,ShouldSpellAuraBeSecret=function() return mode=='private' end}
   C_UnitAuras={GetUnitAuraBySpellID=function(token,spell)
    assert(token==unit and spell==id and not restricted)
    reads=reads+1; return aura
   end}
   if mode=='other' then aura.sourceUnit='party2'
   elseif mode=='beneficial' then aura.isHarmful=false
   elseif mode=='secretOwner' then aura.sourceUnit=opaque end
   report('UNIT_AURA',mode=='secret' and opaque or update)
   aura.sourceUnit='player'; restricted=mode=='laterHidden'
   if mode=='replaced' then aura.sourceUnit='party2' end
   if mode=='differentRank' then aura.spellId=id+1 end
   advance(rule.period)
   report('UNIT_COMBAT','WOUND','',opaque,rule.school)
   if mode=='doubled' then report('UNIT_COMBAT','WOUND','',opaque,rule.school) end
   advance(.35)
   assert(renderedHits(before)==(mode=='clean' and 1 or 0),'added aura '..id..' '..mode)
   if mode~='replaced' and mode~='clean' and mode~='doubled' and mode~='differentRank' then
    assert(reads==0,'unexpected lookup '..mode)
   end
  end
  local tested=0
  for id,rule in pairs(H.periodicSpells) do
   if not rule.channel and not H.groundDamageSpells[id] then
    for _,mode in ipairs({'locked','secret','hidden','private','other','beneficial','secretOwner',
                          'laterHidden','replaced','differentRank','doubled','clean'}) do check(id,mode) end
    tested=tested+1
   end
  end
  assert(tested>250)
  print('PASS: added-aura ownership and conflict cases for '..tested..' periodic ranks')
  local description=C_Spell.GetSpellDescription
  local reads=0
  C_Spell.GetSpellDescription=function(id)
   reads=reads+1
   if id==800071 then return 'Deals 20 Holy damage every 2 sec.' end
   if id==800072 then return 'Deals Holy damage.' end
   return opaque
  end
  local sample={school=2,period=2,duration=8}
  for _,mode in ipairs({'other','secret','hidden','private','beneficial','locked'}) do check(800071,mode,sample) end
  assert(reads==0,'consulted a description without a public player debuff')
  check(800071,'clean',sample); check(800071,'replaced',sample)
  check(800072,'noPeriod',sample); check(800073,'noDescription',sample)
  assert(reads==3,'unknown aura timing should reuse the cached description')
  C_Spell.GetSpellDescription=description
  event('NAME_PLATE_UNIT_REMOVED',unit); plates[unit]=nil
  C_Secrets,C_UnitAuras,canaccesstable=oldSecrets,oldAuras,oldAccess
 end
 plates.target=plates.nameplate8; event('PLAYER_TARGET_CHANGED')
 for _,unit in ipairs({'nameplate51','nameplate52','nameplate53'}) do
  event('NAME_PLATE_UNIT_REMOVED',unit); plates[unit]=nil
 end
 UnitIsDead,GetNumGroupMembers,C_Spell.IsSpellHarmful=oldDead,oldCount,oldHarmful
 UnitIsTapDenied,UnitPlayerControlled=oldTap,oldControl
 grouped=false; event('GROUP_ROSTER_UPDATE'); H.SetDisplayOption('useParty',oldParty)
 print('PASS: confirmed spread pairs, rank family, contested and unrelated effects')
end
-- UBRS has a dungeon map and a raid roster. Only the Raid visibility
-- option controls it. Shared casts must keep all the normal ambiguity checks.
do
 local oldInfo,oldCount,oldHarmful=GetInstanceInfo,GetNumGroupMembers,C_Spell.IsSpellHarmful
 local oldLock,oldTime,oldTicker=InCombatLockdown,GetServerTime,C_Timer.NewTicker
 local oldParty,oldRaid,oldFallback=GrinHitsCharDB.useParty,GrinHitsCharDB.useRaid,GrinHitsCharDB.nativeFallback
 local size,kind,map=10,'party',229
 GetInstanceInfo=function() return nil,kind,1,nil,5,nil,nil,map end
 GetNumGroupMembers=function() return size end
 GetServerTime=function() return 1700000000+math.floor(now) end
 InCombatLockdown=function() return false end
 C_Timer.NewTicker=function() return {Cancel=function() end} end
 C_Spell.IsSpellHarmful=function() return true end
 H.SetDisplayOption('useParty',false); H.SetDisplayOption('useRaid',true)
 H.SetDisplayOption('nativeFallback',true)
 grouped=true; raid=true; event('GROUP_ROSTER_UPDATE')
 assert(H.groupKey=='useRaid' and H.IsActive() and H.UsePartyMatching())
 for _,s in ipairs({{1082,1},{19434,1,.82},{116,16,.36},{678,2},{8092,32},{1752,1},{17364,1},{686,32,.42},{12294,1}}) do
  advance(4); local prior=#fontCalls
  cast(opaque,s[1]); advance(s[3] or .02)
  tickHit('target',s[2]); tickHit('nameplate8',s[2]); advance(1)
  assert(not H.usingNativeOutgoing and renderedHits(prior)==1,'lost UBRS cast '..s[1])
 end
 advance(4); local before=#fontCalls
 cast(opaque,5019); advance(.368); tickHit('target',8); advance(.416); tickHit('target',32)
 advance(.4); assert(renderedHits(before)==0,'Thorns credited to an ambiguous wand shot')
 advance(4); cast(opaque,10947); advance(.02); tickHit('target',32); tickHit('target',32)
 advance(.4); assert(renderedHits(before)==0,'accepted two same-school candidates')
 advance(4); cast(opaque,10947); advance(.11); tickHit('target',32)
 advance(.4); assert(renderedHits(before)==0,'used the solo window inside UBRS')
 advance(4); cast(opaque,10894); advance(3); tickHit('nameplate8',32); advance(.3)
 assert(renderedHits(before)==1,'missing periodic tick in small raid')
 advance(40); cast(opaque,19434); advance(.15); tickHit('target',1)
 event('PLAYER_REGEN_ENABLED'); advance(.9)
 assert(renderedHits(before)==2,'last projectile missing from pull')
 advance(.15)
 -- The first unconfirmed tick can arrive a little late. An incidental
 -- same-school effect 148 ms beyond the predicted time is too uncertain.
 for _,delay in ipairs({.09,.148}) do
  advance(40); local prior=#fontCalls
  cast(opaque,172); advance(3+delay); tickHit('target',32); advance(.25)
  assert(renderedHits(prior)==(delay==.09 and 1 or 0),'raid first-tick timing')
 end
 advance(40)
 H.SetDisplayOption('useRaid',false); assert(not H.IsActive())
 before=#fontCalls; cast(opaque,10947); tickHit('target'); advance(.4)
 assert(renderedHits(before)==0,'raid visibility bypassed')
 H.SetDisplayOption('useRaid',true)
 event('UNIT_SPELLCAST_SENT','player',opaque,'resize',10947)
 size=11; event('GROUP_ROSTER_UPDATE')
 event('UNIT_SPELLCAST_SUCCEEDED','player','resize',10947); tickHit('target'); advance(.3)
 assert(renderedHits(before)==0 and not H.UsePartyMatching(),'stale hypothesis after roster change')
 for _,test in ipairs({{11,'party',229},{opaque,'party',229},{0,'party',229},{1,'party',229},
   {10,'raid',409},{10,'none',0},{10,opaque,229},{10,'party',opaque}}) do
  size,kind,map=test[1],test[2],test[3]; event('GROUP_ROSTER_UPDATE')
  assert(not H.UsePartyMatching())
  cast(opaque,10947); tickHit('target'); advance(.4)
  assert(H.usingNativeOutgoing and renderedHits(before)==0,'unsupported raid must retain fallback')
  event('PLAYER_REGEN_ENABLED')
 end
 size,kind,map=10,'raid',229; event('GROUP_ROSTER_UPDATE')
 assert(H.UsePartyMatching() and H.groupKey=='useRaid')
 kind,map='party',329; event('GROUP_ROSTER_UPDATE')
 assert(H.UsePartyMatching() and H.dungeonRaidID==329)
 advance(4); cast(opaque,10947); advance(.02); tickHit('target'); advance(.2)
 assert(renderedHits(before)==1 and not H.usingNativeOutgoing)
 raid=false; grouped=false; event('GROUP_ROSTER_UPDATE')
 H.SetDisplayOption('useParty',oldParty); H.SetDisplayOption('useRaid',oldRaid)
 H.SetDisplayOption('nativeFallback',oldFallback)
 GetInstanceInfo,GetNumGroupMembers,C_Spell.IsSpellHarmful=oldInfo,oldCount,oldHarmful
 InCombatLockdown,GetServerTime,C_Timer.NewTicker=oldLock,oldTime,oldTicker
end
-- Dungeon Pain: the sent target may be unavailable. Read the actual player's
-- aura only when public and leave crowded/secret tick windows empty.
do
 local oldSecrets,oldAuras,oldAccess=C_Secrets,C_UnitAuras,canaccesstable
 local oldFallback=GrinHitsCharDB.nativeFallback
 local aura,restricted,rankRestricted,reads,tableLocked=nil,false,false,0,false
 C_Secrets={ShouldAurasBeSecret=function() return restricted end,
  ShouldSpellAuraBeSecret=function(rank) assert(rank==10894); return rankRestricted end}
 canaccesstable=function() return not tableLocked end
 C_UnitAuras={GetUnitAuraBySpellID=function(unit,rank)
  assert(unit=='target' or unit=='nameplate8')
  assert(rank==10894 and not restricted and not rankRestricted)
  reads=reads+1; return aura
 end}
 grouped=true; H.SetDisplayOption('useParty',true); event('GROUP_ROSTER_UPDATE')
 H.SetDisplayOption('nativeFallback',false)
 local before=#fontCalls
 tickHit('target'); assert(reads==0)
 local applied=now
 event('UNIT_SPELLCAST_SENT','player',opaque,'own-cast',10894)
 event('UNIT_SPELLCAST_SUCCEEDED','player','own-cast',10894)
 aura={spellId=10894,sourceUnit='player',duration=18,expirationTime=applied+18,timeMod=1}
 tickHit('target'); advance(.3)
 assert(renderedHits(before)==0,'Pain has no damage tick on application')
 aura.sourceUnit='party2'; advance(2.7); tickHit('target'); advance(.3)
 assert(renderedHits(before)==0,'another priest owned the aura')
 aura.sourceUnit='player'
 advance(2.7); tickHit('target'); tickHit('nameplate8'); advance(.3)
 assert(renderedHits(before)==1,'the real tick from the two unit aliases should render once')
 advance(2.7); tickHit('target'); advance(.12); tickHit('target'); advance(.2)
 assert(renderedHits(before)==1,'two distinct shadow hits in a tick window are ambiguous')
 advance(2.68); local previousReads=reads
 restricted=true; tickHit('target'); restricted=false
 rankRestricted=true; tickHit('target'); rankRestricted=false
 H.usingNativeOutgoing=true; tickHit('target'); H.usingNativeOutgoing=false
 assert(reads==previousReads,'restricted or native mode queried an aura')
 tableLocked=true; tickHit('target'); tableLocked=false
 aura.duration=opaque; tickHit('target'); aura.duration=18
 aura.sourceUnit=opaque; tickHit('target'); aura.sourceUnit='player'
 aura.expirationTime=opaque; tickHit('target'); aura.expirationTime=applied+18
 advance(.3); assert(renderedHits(before)==1)
 advance(2.7); aura=nil; tickHit('target'); advance(.3)
 assert(renderedHits(before)==1,'dispelled or unreadable aura must not produce another tick')
 H.SetDisplayOption('nativeFallback',true); restricted=true
 cast('Wolf',10894); tickHit('target'); advance(.3)
 assert(not H.usingNativeOutgoing and renderedHits(before)==1,'named Pain should wait for the first tick')
 advance(2.7); tickHit('target'); tickHit('nameplate8'); advance(.3)
 assert(renderedHits(before)==2,'named group Pain must still work without public aura data')
 -- The second cast comes 1.3 seconds before a tick on the first plate.
 advance(1.4); plates.target=other; event('PLAYER_TARGET_CHANGED')
 cast(opaque,10894)
 assert(not H.usingNativeOutgoing,'new party Pain must not cancel the first mob')
 advance(1.3); tickHit('nameplate8'); advance(.3)
 advance(1.4); tickHit('target'); tickHit('nameplate7'); advance(.16)
 assert(renderedHits(before)==4,'both mobs must retain independent schedules')
 cast(opaque,123); assert(not H.usingNativeOutgoing,'keep active ticks across an unbound spell')
 advance(1.14); tickHit('nameplate8'); advance(.3)
 assert(renderedHits(before)==5,'a different cast erased the previous mob')
 advance(25); plates.target=oldPlate; event('PLAYER_TARGET_CHANGED')
 -- Unknown recipient and no continuous selection must still fall back.
 event('UNIT_SPELLCAST_SENT','player',opaque,'unbound',10894)
 event('PLAYER_TARGET_CHANGED')
 event('UNIT_SPELLCAST_SUCCEEDED','player','unbound',10894)
 assert(H.usingNativeOutgoing,'unbound Pain should honor the chosen native fallback')
 previousReads=reads
 event('UNIT_AURA','target')
 assert(H.usingNativeOutgoing and reads==previousReads,'restricted aura lookup must be skipped')
 restricted=false
 aura={spellId=10894,sourceUnit='party2',duration=18,expirationTime=now+18,timeMod=1}
 event('UNIT_AURA','target'); assert(H.usingNativeOutgoing)
 aura.sourceUnit='player'; aura.expirationTime=now+12
 event('UNIT_AURA','target'); assert(H.usingNativeOutgoing,'an old aura cannot confirm a new cast')
 aura.expirationTime=now+18
 event('UNIT_AURA','target'); assert(not H.usingNativeOutgoing)
 advance(3); tickHit('target'); tickHit('nameplate8'); advance(.3)
 assert(renderedHits(before)==6,'recovered periodic tick should render once across aliases')
 H.SetDisplayOption('nativeFallback',oldFallback)
 grouped=false; event('GROUP_ROSTER_UPDATE')
 C_Secrets,C_UnitAuras,canaccesstable=oldSecrets,oldAuras,oldAccess
end
C_Spell.IsSpellHarmful=originalHarmful
C_ClassTalents={GetActiveConfigID=function() return 42 end}
local rank=1
C_Traits={GetConfigInfo=function() return {treeIDs={7}} end,GetTreeNodes=function() return {8} end,
 GetNodeInfo=function() return {entryIDs={9},activeRank=rank} end,
 GetEntryInfo=function() return {definitionID=10} end,GetDefinitionInfo=function() return {spellID=15275} end}
assert(H.PainTicks()==7); rank=2; assert(H.PainTicks()==8); rank=0; assert(H.PainTicks()==6)
C_ClassTalents=nil; C_Traits=nil
C_Timer.After=originalAfter
counts(function() swing(); cast('Wolf',123); now=now+.8; hit() end,1)
counts(function() cast('Wolf',123); swing(); swing(); now=now+.8; hit() end,0)
counts(function() cast('Wolf',123); swing(); now=now+.8; hit(); hit() end,0)
counts(function() swing(); hit(); event('NAME_PLATE_UNIT_REMOVED','nameplate8'); event('PLAYER_TARGET_CHANGED') end,1)
counts(function() swing(); hit(); event('PLAYER_TARGET_CHANGED'); event('NAME_PLATE_UNIT_REMOVED','nameplate9') end,1)
counts(function()
 swing(); hit(); event('PLAYER_TARGET_CHANGED'); event('NAME_PLATE_UNIT_ADDED','nameplate8')
 event('NAME_PLATE_UNIT_REMOVED','nameplate8')
end,0)
counts(function()
 swing(); hit(); event('PLAYER_TARGET_CHANGED'); H.SetDisplayOption('personalOnly',false)
 event('NAME_PLATE_UNIT_REMOVED','nameplate8')
end,0)
H.SetDisplayOption('personalOnly',true)
counts(function() event('PLAYER_SWING',2.5,2); now=now+.65; hit() end,1)
counts(function() cast('Wolf',123); now=now+1.6; hit() end,1)
counts(function() cast('Wolf',123); now=now+2.3; hit() end,0)
counts(function() event('PLAYER_SWING',2.8,2); now=now+2.7; hit() end,1)
counts(function() event('PLAYER_SWING',4,2); now=now+3.1; hit() end,0)
counts(function() cast('Wolf',123); now=now+1.55; hit(); now=now+.1; swing() end,0)
counts(function() cast('Wolf',123); now=now+.75; hit(); hit() end,0)
counts(function() cast('Wolf',123); now=now+.6; swing(); hit() end,0)
counts(function() cast('Wolf',9); hit() end,0)
counts(function() cast('Other mob',123); hit() end,0)
counts(function() hit(); event('UNIT_SPELLCAST_SUCCEEDED','player','cast1',123) end,0)
local secret=setmetatable({}, {__tostring=function() error('formatted secret') end,
 __lt=function() error('compared secret') end,__add=function() error('added secret') end})
function issecretvalue(v) return rawequal(v,secret) end
counts(function() cast(secret,123); hit() end,0)
counts(function() swing(); hit('WOUND',secret,secret) end,1)
assert(rawequal(fontCalls[#fontCalls],secret))
local function plateHit()
 event('UNIT_COMBAT','nameplate8','WOUND',secret,secret,secret)
end
counts(function() swing(); plateHit() end,1)
counts(function() swing(); hit('WOUND',secret); plateHit() end,1)
counts(function() swing(); plateHit(); hit('WOUND',secret) end,1)
counts(function() swing(); plateHit(); plateHit(); hit(); hit() end,0)
counts(function() cast('Wolf',123); now=now+.9; plateHit() end,1)
assert(rawequal(fontCalls[#fontCalls],secret))
threat.player.target=1
counts(function() cast('',123); now=now+.4; hit() end,1)
counts(function() cast('different mob',123); hit() end,0)
threat.player.target=nil
counts(function() cast('',123); hit() end,0)
H.SetDisplayOption('zeroAvoids',true)
counts(function() swing(); hit('RESIST',0) end,1)
assert(fontCalls[#fontCalls]=='0')
H.SetDisplayOption('zeroAvoids',false)
counts(function() swing(); hit('WOUND',0,'DODGE') end,1)
assert(fontCalls[#fontCalls]=='Dodge')
H.SetDisplayOption('useParty',true); H.SetDisplayOption('useRaid',false)
counts(function() swing(); hit(); grouped=true; raid=true; event('GROUP_ROSTER_UPDATE') end,0)
assert(H.groupKey=='useRaid' and not H.IsActive() and values.floatingCombatTextCombatDamage_v2=='1')
counts(function() event('UNIT_COMBAT','player','WOUND','',67,1); swing(); hit() end,0)
H.SetTestMode(true); assert(not H.testMode)
raid=false; event('GROUP_ROSTER_UPDATE')
assert(H.groupKey=='useParty' and H.IsActive() and values.floatingCombatTextCombatDamage_v2=='0')
counts(function() cast('Wolf',123); swing(); hit() end,0)
-- A wand shot can report both its spellcast and its ranged swing. In a party
-- collapse that exact pair, keeping unrelated casts and rapid impacts ambiguous.
C_Spell.IsRangedAutoAttackSpell=function(id) return id==123 end
local function ranged() event('PLAYER_SWING',1.75,2) end
counts(function() cast('Wolf',123); ranged(); hit() end,1)
counts(function() ranged(); cast('Wolf',123); hit() end,1)
counts(function() ranged(); cast('Wolf',123); hit(); hit() end,0)
counts(function() cast('Wolf',123); swing(); hit() end,0)
C_Spell.IsRangedAutoAttackSpell=nil
counts(function() cast('Wolf',123); ranged(); hit() end,0)
counts(function() cast('Wolf',123); now=now+.8; hit() end,0)
counts(function() cast('Wolf',123); hit('WOUND',secret) end,1)
-- The reported pull: an opaque target on a successful harmful party cast,
-- then impact events from both aliases. Verify both fallback preferences.
local fight=true
function InCombatLockdown() return fight end
do
 local oldSecret=issecretvalue
 issecretvalue=function(v) return rawequal(v,opaque) or oldSecret(v) end
 local oldHarmful=C_Spell.IsSpellHarmful
 C_Spell.IsSpellHarmful=function() return true end
 C_Timer.After=queueTimer
 H.SetDisplayOption('nativeFallback',true)
 advance(3)
 local before=#fontCalls
 for _,spell in ipairs({10953,453,15286,8955,14323,2637,5116,118,853,15487,2070,370,702,676,
     9484,9485,10955,8122,8124,10888,10890,5484,17928,5782,710,2878,20066,2094}) do
  assert(H.utilitySpells[spell],'control spell missing from generated data '..spell)
  cast(secret,spell); assert(not H.usingNativeOutgoing,'utility spell switched on native damage')
 end
 for _,spell in ipairs({122,339,1776,1715,5246}) do
  assert(not H.utilitySpells[spell],'damage or triggered spell classified as pure control '..spell)
 end
 -- Stratholme: SENT and SUCCEEDED with no usable CHANNEL_START. The public
 -- bar becomes available next frame. Exercise all targeted channel ranks.
 do
  local saved,checked=UnitChannelInfo,{}
  local n=0
  for spell,rule in pairs(H.periodicSpells) do
   if rule.channel and not rule.auraOnly and not H.areaDamageSpells[spell]
       and not H.groundDamageSpells[spell] and not H.utilitySpells[spell] then
    advance(20)
    local opening,prior,id=now,#fontCalls,'recovered-'..spell
    UnitChannelInfo=function() end
    event('UNIT_SPELLCAST_SENT','player',secret,id,spell)
    event('UNIT_SPELLCAST_SUCCEEDED','player',id,spell,813)
    UnitChannelInfo=function(unit)
     assert(unit=='player')
     return nil,nil,nil,opening*1000,(opening+rule.duration)*1000,false,false,spell,nil,nil,813
    end
    advance(rule.period-.10); tickHit('target',rule.school)
    advance(.10); tickHit('target',rule.school==32 and 64 or 32)
    tickHit('target',rule.school); tickHit('nameplate8',rule.school)
    advance(.16)
    assert(renderedHits(prior)==1,'missing or duplicate recovered channel '..spell)
    event('UNIT_SPELLCAST_CHANNEL_STOP','player',id,spell,nil,813)
    advance(rule.period-.16); tickHit('target',rule.school); advance(.2)
    assert(renderedHits(prior)==1,'continued after interrupt '..spell)
    n=n+1; checked[spell]=true
   end
  end
  assert(checked[18807] and checked[15407] and checked[5144] and checked[689] and checked[1120])
  print('PASS: '..n..' generated targeted channel entries with missing START')
  -- Scholomance: successful targeted cast, opaque START and UPDATE, incoming
  -- damage during the channel. Shifted bar fields are a simulated condition.
  for _,spell in ipairs({18807,5144,689,1120}) do
   local rule=H.periodicSpells[spell]
   advance(25)
   local t,prior,id=now,#fontCalls,'pushback-'..spell
   local ticks=math.floor(rule.duration/rule.period+.5)
   local begin,finish=t,t+rule.duration
   UnitChannelInfo=function(unit)
    assert(unit=='player')
    return nil,nil,nil,begin*1000,finish*1000,nil,nil,spell,nil,nil,814
   end
   event('UNIT_SPELLCAST_SENT','player',secret,id,spell)
   event('UNIT_SPELLCAST_CHANNEL_START','player',opaque,opaque,814)
   event('UNIT_SPELLCAST_SUCCEEDED','player',id,spell,814)
   advance(.812*rule.period)
   begin,finish=t+.75*rule.period,t+rule.duration-.75*rule.period
   event('UNIT_SPELLCAST_CHANNEL_UPDATE','player',opaque,opaque,814)
   for j=1,ticks do
    local due=j==ticks and finish or t+j*rule.period
    advance(due-now-.008)
    tickHit('nameplate8',rule.school); tickHit('target',rule.school)
    advance(.075)
    assert(renderedHits(prior)==j,'shifted bar '..spell..' tick '..j)
   end
   event('UNIT_SPELLCAST_CHANNEL_STOP','player',opaque,opaque,nil,814)
   advance(t+rule.duration-now); tickHit('target',rule.school); advance(.28)
   assert(renderedHits(prior)==ticks,'revived shortened tail '..spell)
  end
  print('PASS: hidden channel events, same public bar and shortened ticks for priest, mage and warlock')
  -- A second pushback can put the partial tick before the last full
  -- interval. Use actual UNIT_COMBAT reports with opaque amounts. Test
  -- all generated targeted channel ranks against a same-school DoT.
  do
   local tracker=getmetatable(H.NewPeriodicTracker())
   local finish=tracker.Finish
   local channels,partials,others
   function tracker:Finish(dot,removed)
    local render=self.render
    self.render=function(hit,...)
     if hit.kind=='hit' and dot.index>0 then
      if dot.rule.channel then channels=channels+1 else others=others+1 end
      if hit.partial then partials=partials+1 end
     end
     return render(hit,...)
    end
    finish(self,dot,removed)
    self.render=render
   end
   local function reset()
    event('NAME_PLATE_UNIT_REMOVED','nameplate8'); event('NAME_PLATE_UNIT_ADDED','nameplate8')
    advance(31)
    channels,partials,others=0,0,0
   end
   local function dual(school)
    tickHit('nameplate8',school); tickHit('target',school)
   end
   local function shortened(spell,mode)
    reset()
    local rule=H.periodicSpells[spell]
    local period,school=rule.period,rule.school
    local dot=999991
    H.periodicSpells[dot]={period=3*period,duration=9*period,school=school}
    cast(secret,dot)
    advance(3*period); dual(school)
    advance(1.5*period)
    local t,prior=now,#fontCalls
    local from,to,bar=t,t+rule.duration,818
    UnitChannelInfo=function()
     return nil,nil,nil,from*1000,to*1000,nil,nil,spell,nil,nil,bar
    end
    local function update(length)
     from,to=t-(rule.duration-length*period),t+length*period
     event('UNIT_SPELLCAST_CHANNEL_UPDATE','player',opaque,opaque,bar)
    end
    local id='early-'..spell
    event('UNIT_SPELLCAST_SENT','player',secret,id,spell)
    event('UNIT_SPELLCAST_SUCCEEDED','player',id,spell,bar)
    advance(.81*period)
    if mode~='no-intermediate' then update(rule.duration/period-.75) end
    advance(.19*period)
    if mode~='no-first' then dual(school) end
    advance(.49*period)
    if mode=='foreign-bar' then bar=819 end
    update(1.5)
    if mode=='repeat' then update(1.5) end
    advance(.01*period)
    UnitChannelInfo=function() end
    if mode~='empty' then
     dual(school)
     if mode=='extra' then dual(school) end
     if mode=='single-stream' then tickHit('target',school) else dual(school) end
    end
    advance(.35)
    local positive=mode=='repeat' or mode=='both'
    local first=mode=='no-first' and 0 or 1
    assert(channels==first+(positive and 1 or 0) and partials==(positive and 1 or 0),
      'short channel '..spell..' '..mode..' got '..channels..' partial '..partials)
    assert(renderedHits(prior)==first+(positive and 2 or 0),'misattributed burst '..spell..' '..mode)
    H.periodicSpells[dot]=nil
   end
   for spell in pairs(checked) do
    shortened(spell,'repeat')
    shortened(spell,'extra')
   end
   for _,mode in ipairs({'both','no-first','empty','foreign-bar','single-stream','no-intermediate'}) do
    shortened(18807,mode)
   end
   -- Temple pull 451. A verified instant strike lands just before the
   -- channel's expected third tick. Only the strike and DoT were reported.
   reset()
   cast(secret,10894)
   advance(3); dual(32); advance(.059)
   local t=now
   UnitChannelInfo=function() return nil,nil,nil,t*1000,(t+3)*1000,nil,nil,18807,nil,nil,820 end
   cast(secret,18807)
   advance(1.011); dual(32); advance(1.002); dual(32)
   advance(.931); dual(32)
   advance(.023); UnitChannelInfo=function() end
   local prior=#fontCalls
   cast(secret,1309636); dual(32); advance(.3)
   assert(channels==2 and others==2 and renderedHits(prior)==2,'terminal direct strike counted as a channel')
   -- Stratholme pull 447. Two established DoTs, final channel tick
   -- and an immediately following strike. Reject surplus reports.
   for _,extra in ipairs({false,true}) do
    reset()
    cast(secret,10894); advance(3); dual(32); advance(.005); cast(secret,19280)
    advance(2.995); dual(32); dual(32)
    advance(.004); cast(secret,10947); advance(.005); dual(32)
    t=now
    UnitChannelInfo=function() return nil,nil,nil,t*1000,(t+3)*1000,nil,nil,18807,nil,nil,821 end
    cast(secret,18807)
    advance(1); dual(32); advance(1); dual(32)
    advance(1); UnitChannelInfo=function() end
    prior=#fontCalls
    dual(32); dual(32); dual(32)
    if extra then dual(32) end
    advance(.05); cast(secret,1309636); dual(32); advance(.3)
    assert(renderedHits(prior)==(extra and 0 or 4),'triple + strike '..renderedHits(prior))
   end
   reset()
   tracker.Finish=finish
   print('PASS: '..n..' twice-shortened channels with overlapping DoT and surplus reports, Temple and Stratholme bursts')
  end
  -- Pull 192. A prior confirmed Plague and an observed channel each
  -- have one tick, then two same-school reports ~33 ms apart and a final
  -- Mind Flay report after the bar vanishes. Dispatch through OnEvent.
  advance(25)
  local prior=#fontCalls
  cast(secret,19280)
  advance(3); tickHit('nameplate8',32); tickHit('target',32)
  advance(.986)
  local opening=now
  UnitChannelInfo=function()
   return nil,nil,nil,opening*1000,(opening+3)*1000,nil,nil,18807,nil,nil,815
  end
  cast(secret,18807)
  advance(1); tickHit('nameplate8',32); tickHit('target',32)
  advance(1.002); tickHit('nameplate8',32); tickHit('target',32)
  advance(.033); tickHit('nameplate8',32); tickHit('target',32)
  assert(renderedHits(prior)==2,'pair rendered before arbitration')
  advance(.969)
  UnitChannelInfo=function() end
  tickHit('nameplate8',32); tickHit('target',32)
  advance(.26)
  assert(renderedHits(prior)==5,'Scholomance pair or final tick was lost or duplicated')
  event('NAME_PLATE_UNIT_REMOVED','nameplate8'); event('NAME_PLATE_UNIT_ADDED','nameplate8')
  -- UBRS. Pain is already queued when the terminal channel tick
  -- arrives 78 ms later, still inside both schedules. Use the recorded
  -- combat log deltas with simulated target/nameplate alias delivery.
  advance(25)
  local stamp,prior=now,#fontCalls
  local function reportAt(offset)
   advance(stamp+offset-now)
   tickHit('nameplate8',32); tickHit('target',32)
  end
  cast(secret,10894)
  reportAt(2.996); reportAt(6); reportAt(8.998)
  advance(stamp+9.063-now)
  UnitChannelInfo=function()
   return nil,nil,nil,(stamp+9.063)*1000,(stamp+12.063)*1000,nil,nil,18807,nil,nil,816
  end
  cast(secret,18807)
  reportAt(10.071); reportAt(11.065)
  reportAt(11.999)
  UnitChannelInfo=function() end
  reportAt(12.077)
  assert(renderedHits(prior)==5,'UBRS pair finalized too soon')
  advance(.18)
  assert(renderedHits(prior)==7,'UBRS debuff-first pair lost or duplicated: '..renderedHits(prior))
  event('NAME_PLATE_UNIT_REMOVED','nameplate8'); event('NAME_PLATE_UNIT_ADDED','nameplate8')
  -- Same ordering on a warlock's Corruption and Drain Life. The next
  -- ordinary tick must still count once after both timers have fired.
  advance(25)
  stamp,prior=now,#fontCalls
  cast(secret,11672)
  reportAt(3)
  advance(stamp+4.063-now)
  UnitChannelInfo=function()
   return nil,nil,nil,(stamp+4.063)*1000,(stamp+9.063)*1000,nil,nil,689,nil,nil,817
  end
  cast(secret,689)
  reportAt(5.063); reportAt(6); reportAt(6.074); reportAt(7.064)
  advance(.25)
  assert(renderedHits(prior)==5,'Corruption and Drain Life ordering or duplicate regression')
  event('NAME_PLATE_UNIT_REMOVED','nameplate8'); event('NAME_PLATE_UNIT_ADDED','nameplate8')
  print('PASS: debuff-first pairs for Priest and Warlock through the combat event handler')
  UnitChannelInfo=saved
 end
 -- Collision coverage through SENT, SUCCEEDED, both UNIT_COMBAT streams
 -- and the normal display path. All payloads are opaque. Keep separate
 -- cast IDs so two spells succeeding in a frame remain distinguishable.
 do
  local serial=0
  local function send(spell,recipient)
   serial=serial+1
   local id='overlap-'..serial
   event('UNIT_SPELLCAST_SENT','player',recipient or secret,id,spell)
   event('UNIT_SPELLCAST_SUCCEEDED','player',id,spell)
  end
  local function resetPlate()
   event('NAME_PLATE_UNIT_REMOVED','nameplate8'); event('NAME_PLATE_UNIT_ADDED','nameplate8')
   advance(1)
  end
  local function pair(dot,spell,school,mode,expected)
   resetPlate()
   local period=H.periodicSpells[dot].period
   send(dot)
   advance(period)
   local first=#fontCalls
   local function both()
    tickHit('target',school); tickHit('nameplate8',school)
   end
   if mode=='ghoul' then
    both(); advance(period); both(); advance(period); both(); advance(period)
    assert(renderedHits(first)==3); first=#fontCalls
    both(); advance(.061); send(spell); advance(.002); both()
   elseif mode=='lead' then
    both(); advance(.021); both(); advance(.012); send(spell)
   elseif mode=='separate' then
    tickHit('target',school); advance(.02); send(spell); tickHit('nameplate8',school)
   elseif mode=='single-stream' then
    send(spell); tickHit('target',school); tickHit('target',school)
   elseif mode=='single' then
    send(spell); both()
   elseif mode=='triple' or mode=='fourth' then
    send(spell); send(1309636); both(); both(); advance(.018); both()
    if mode=='fourth' then both() end
   elseif mode=='late' then
    both(); advance(.02); both(); advance(.065); send(spell)
   elseif mode=='same' then
    tickHit('nameplate8',school); send(spell); tickHit('nameplate8',school)
    tickHit('target',school); tickHit('target',school)
   else
    both(); advance(.023); send(spell,mode=='named' and 'Wolf' or nil); both()
    if mode=='contested' then advance(.023); both() end
    if mode=='reused' then resetPlate() end
    if mode=='recast' then send(dot) end
   end
   advance(.85)
   assert(renderedHits(first)==expected,mode..' overlap '..dot..'/'..spell..' expected '..expected..' saw '..renderedHits(first))
  end
  pair(10894,1309636,32,'ghoul',2)
  pair(19280,10947,32,'same',2)
  pair(589,8092,32,'lead',2)
  pair(10894,10947,32,'triple',3)
  pair(10894,10947,32,'single',1)
  for _,mode in ipairs({'contested','separate','single-stream','late','fourth','reused','recast'}) do
   pair(10894,10947,32,mode,0)
  end
  pair(11672,686,32,'projectile',0)
  pair(772,12294,1,'named',2)
  pair(1079,1082,1,'melee',2)
  pair(703,1752,1,'same',2)
  -- Two different debuffs with two successful direct spells. One
  -- missing report or a fifth report must invalidate the whole burst.
  for _,n in ipairs({3,4,5}) do
   resetPlate()
   local function both()
    tickHit('target',32); tickHit('nameplate8',32)
   end
   send(10894); advance(3); both(); advance(.018); send(19280)
   advance(2.982); local first=#fontCalls
   both(); advance(.009); send(10947); send(1309636)
   both(); both(); advance(.009)
   if n>=4 then both() end
   if n==5 then both() end
   advance(.6)
   assert(renderedHits(first)==(n==4 and 4 or 0),'incorrect count for a four-hit burst with '..n..' reports')
  end
  -- A synthetic tick of the correct school tests the generic rule for
  -- every eligible rank. This does not grant real classes new spells.
  local checked,schools=0,{}
  assert(not H.periodicSpells[999999])
  for _,family in ipairs({H.directSpellSchools,H.weaponSpellSchools}) do
   for spell,school in pairs(family) do
    if not H.periodicSpells[spell] and not H.projectileSpells[spell]
       and not H.areaDamageSpells[spell] and not H.groundDamageSpells[spell]
       and not H.utilitySpells[spell] and spell~=75 and spell~=5019 then
     H.periodicSpells[999999]={school=school,duration=9,period=3}
     pair(999999,spell,school,'rank',2)
     pair(999999,spell,school,'contested',0)
     checked=checked+1; schools[school]=true
    end
   end
  end
  resetPlate()
  H.periodicSpells[999999]=nil
  assert(checked>100 and schools[1] and schools[4] and schools[32])
  print('PASS: '..checked..' direct and weapon entries with matching and contested synthetic ticks')
  -- A second distinct non-projectile cast succeeds after the first
  -- estimated hit settled, but inside the 300 ms general overlap guard.
  -- Exercise every eligible direct rank using an independent synthetic
  -- spell of the same school. No early, extra, or missing report can win.
  local second=999998
  assert(not H.directSpellSchools[second])
  local function chain(spell,school,mode,expected)
   resetPlate()
   local prior=#fontCalls
   send(spell)
   if mode~='missing' then tickHit('target',school); tickHit('nameplate8',school) end
   advance(.16)
   if mode=='early' then tickHit('target',school); advance(.02) end
   send(mode=='repeat' and spell or second)
   if mode~='early' then tickHit('target',school); tickHit('nameplate8',school) end
   if mode=='extra' then advance(.02); tickHit('target',school) end
   advance(.4)
   assert(renderedHits(prior)==expected,mode..' cast chain '..spell..' rendered '..renderedHits(prior))
  end
  local direct={}
  for spell,school in pairs(H.directSpellSchools) do
   if not H.periodicSpells[spell] and not H.projectileSpells[spell] and not H.weaponSpellSchools[spell]
      and not H.areaDamageSpells[spell] and not H.groundDamageSpells[spell] and not H.utilitySpells[spell] then
    direct[#direct+1]=spell
   end
  end
  for _,spell in ipairs(direct) do
   local school=H.directSpellSchools[spell]
   H.directSpellSchools[second]=school
   chain(spell,school,'settled',2)
   chain(spell,school,'extra',1)
   chain(spell,school,'early',1)
  end
  H.directSpellSchools[second]=32
  chain(10947,32,'missing',0)
  chain(10947,32,'repeat',1)
  H.directSpellSchools[second]=nil
  resetPlate()
  assert(#direct>0)
  for _,spell in ipairs(direct) do
   local school=H.directSpellSchools[spell]
   if school==1 or school==2 or school==4 or school==8 or school==16 or school==32 or school==64 then
    for _,mode in ipairs({'clean','late','near','one','extra'}) do
     resetPlate()
     local count=#fontCalls
     send(spell)
     if mode=='late' then advance(.015) end
     tickHit('target',school); tickHit('nameplate8',school)
     advance(mode=='near' and .012 or .038)
     tickHit('nameplate8',school)
     if mode~='one' then tickHit('target',school) end
     if mode=='extra' then advance(.01); tickHit('target',school) end
     advance(.2)
     assert(renderedHits(count)==(mode=='clean' and 1 or 0),'direct plus proc '..spell..' '..mode)
    end
   end
  end
  resetPlate()
  print('PASS: '..#direct..' settled direct spell ranks, early and competing impacts')
  -- A contested first tick stays hidden. Two later staggered, fully
  -- corroborated DoT reports can restart the schedules across schools.
  local function recoverDots(school,period,mode)
   resetPlate()
   local first,second=999991,999992
   H.periodicSpells[first]={school=school,period=period,duration=period*5}
   H.periodicSpells[second]={school=school,period=period,duration=period*5}
   local function dual()
    tickHit('nameplate8',school); tickHit('target',school)
   end
   local prior=#fontCalls
   local gap=mode=='tooClose' and .05 or .1
   send(first); advance(period); dual(); dual()
   advance(gap); send(second)
   advance(period-gap)
   assert(renderedHits(prior)==0,'awarded disputed first tick')
   dual()
   if mode=='surplus' then dual() end
   advance(gap)
   if mode=='oneStream' then tickHit('target',school) else dual() end
   advance(.4)
   assert(renderedHits(prior)==(mode=='clean' and 2 or 0),'debuff recovery '..school..' '..mode..' '..renderedHits(prior))
   H.periodicSpells[first],H.periodicSpells[second]=nil,nil
  end
  for _,school in ipairs({1,2,4,8,16,32,64}) do
   for _,mode in ipairs({'clean','tooClose','oneStream','surplus'}) do
    recoverDots(school,school==1 and 2 or 3,mode)
   end
  end
  resetPlate()
  print('PASS: disputed tick recovery and unrelated impacts across seven schools')
 end
 -- Shaper's Terrace: our auto succeeds without matching SENT, then the
 -- same-frame ranged swing. Synthetic tooltip and cast IDs, real offsets.
 do
  local oldID,oldSlot,oldAuto,oldTip=GetInventoryItemID,INVSLOT_RANGED,C_Spell.IsRangedAutoAttackSpell,C_TooltipInfo
  local item,lines,serial=nil,nil,0
  INVSLOT_RANGED=18
  GetInventoryItemID=function(unit,slot) assert(unit=='player' and slot==18); return item end
  C_Spell.IsRangedAutoAttackSpell=function(id) return id==890123 end
  C_TooltipInfo={GetInventoryItem=function(unit,slot)
   assert(unit=='player' and slot==18)
   if lines==false then error('unavailable') end
   return {lines=lines}
  end}
  local function trial(spell,label,school,mode,expected)
   advance(2)
   serial=serial+1
   item=mode=='hidden item' and opaque or 800000+serial
   lines={{leftText='Ranged'},{leftText='72 - 116 '..label..' Damage'},{leftText='Equip: extra Shadow damage'}}
   if mode=='unknown' then lines[2].leftText='72 - 116 Damage'
   elseif mode=='mixed' then lines[3].leftText='+1 - 9 Fire Damage'
   elseif mode=='hidden' then lines[2].leftText=opaque
   elseif mode=='hidden extra' then lines[3].leftText=opaque
   elseif mode=='hidden line' then lines[3]=opaque
   elseif mode=='missing' then lines=false end
   local count=#fontCalls
   local function wound(mask,amount,kind)
    local a,b='nameplate8','target'
    if mode=='reversed' then a,b=b,a end
    event('UNIT_COMBAT',a,'WOUND','',amount,mask)
    if kind~='one' then event('UNIT_COMBAT',b,'WOUND','',amount,kind=='wrong' and 2 or mask) end
   end
   if mode=='earlier' then wound(1,93); advance(.08) end
   if mode=='swing first' then ranged() end
   if mode=='sent' then event('UNIT_SPELLCAST_SENT','player','Wolf','auto'..serial,spell) end
   if mode~='no success' then
    event('UNIT_SPELLCAST_SUCCEEDED','player',mode=='hidden ID' and opaque or 'auto'..serial,spell)
   end
   if mode=='stale' then advance(.02) end
   if mode~='swing first' then ranged() end
   if mode=='flight' or mode=='late rival' or mode=='too late' or mode=='lone late' then
    advance(.67)
    if mode=='late rival' then wound(school,93) end
    advance(.066)
    if mode~='lone late' then wound(8,91) end
    advance(mode=='too late' and .25 or .153)
    wound(school,134)
   elseif mode=='second' then
    advance(.104); wound(1,91)
    advance(.150); wound(school,104)
    advance(.240); wound(1,92)
    advance(.150); wound(1,93)
   else
    advance(.138); wound(mode=='unknown school' and opaque or 8,91,mode=='one rival' and 'one')
    if mode~='same frame' then advance(mode=='late' and .560 or .432) end
    if mode~='no weapon hit' then wound(school,134,mode) end
    if mode=='rival' then advance(.01); wound(school,92) end
   end
   if mode=='swap' then item=123 end
   if mode=='same item swap' then event('PLAYER_EQUIPMENT_CHANGED',18,true) end
   if mode=='changed' then event('PLAYER_TARGET_CHANGED') end
   advance(1)
   local shown={}
   for i=count+1,#fontCalls do
    local v=fontCalls[i]
    if v==134 or v==104 or v==91 or v==92 or v==93 then shown[#shown+1]=v end
   end
   assert(table.concat(shown,',')==expected,'party auto '..spell..' '..mode..' saw '..table.concat(shown,','))
  end
  for _,spec in ipairs({{5019,'Shadow',32},{75,'Physical',1},{890123,'Arcane',64}}) do
   for _,mode in ipairs({'normal','reversed','swing first','sent','flight'}) do trial(spec[1],spec[2],spec[3],mode,'134') end
   for _,mode in ipairs({'late rival','too late','lone late'}) do trial(spec[1],spec[2],spec[3],mode,'') end
   for _,mode in ipairs({'one','wrong','one rival','unknown school','same frame','late','rival','swap','changed',
       'unknown','mixed','hidden','hidden item','missing','hidden ID','no success','stale','no weapon hit',
       'earlier','hidden extra','hidden line','same item swap'}) do
    trial(spec[1],spec[2],spec[3],mode,'')
   end
  end
  trial(5019,'Shadow',32,'second','104')
  GetInventoryItemID,INVSLOT_RANGED,C_Spell.IsRangedAutoAttackSpell,C_TooltipInfo=oldID,oldSlot,oldAuto,oldTip
  print('PASS: party auto shots, equipped schools, paired impacts and hostile controls')
 end
 -- The same party matcher is exercised through real spell IDs for all nine
 -- classes. Every example includes a wrong-school event and alias reports.
 local unpack=unpack or table.unpack
 for _,test in ipairs({
  {'Druid',1082,1}, {'Hunter',19434,1,.42}, {'Mage',116,16,.42},
  {'Paladin',678,2}, {'Priest',8092,32}, {'Rogue',1752,1},
  {'Shaman',17364,1}, {'Warlock',686,32,.42}, {'Warrior',12294,1},
  {'Hunter',437123,1,.42}, {'Hunter',20900,1,.9}, {'Paladin',24275,2,.42}, {'Shaman',408507,4},
 }) do
  local class,spell,school,travel=unpack(test)
  local function start()
   advance(1); cast(secret,spell)
   assert(not H.usingNativeOutgoing,class..' fallback on '..spell)
   advance(travel or .015)
  end
  local count=#fontCalls
  start(); tickHit('target',64); tickHit('target',school); tickHit('nameplate8',school); advance(.72)
  assert(renderedHits(count)==1,class..' missing or duplicate '..spell)
  start(); tickHit('target',school); advance(.02); tickHit('target',school); advance(.72)
  assert(renderedHits(count)==1,class..' accepted competing '..spell)
  start(); tickHit('target',opaque); advance(.72)
  assert(renderedHits(count)==1,class..' accepted an unreadable school '..spell)
  if not travel then
   start(); advance(.38); tickHit('target',school); advance(.72)
   assert(renderedHits(count)==1,class..' melee/instant got a projectile window')
  end
 end
 for _,recipient in ipairs({'Wolf',secret}) do
  advance(1); local count=#fontCalls
  cast(recipient,20900); advance(.86); tickHit('target',1); advance(.2)
  assert(renderedHits(count)==1,'lost a late Aimed Shot')
  advance(1); cast(recipient,20900); advance(.25); tickHit('target',1)
  advance(.6); tickHit('target',1); advance(.2)
  assert(renderedHits(count)==1,'two physical candidates are ambiguous')
  advance(1); cast(recipient,20900); advance(1); tickHit('target',1); advance(.2)
  assert(renderedHits(count)==1,'Aimed Shot matched a stale hit')
 end
 -- Delay periodic damage until the projectile lands. At cast time plus a
 -- period, someone else's hit must not match. Then deliver a genuine tick.
 for _,test in ipairs({{133,4,2},{11366,4,3},{401502,16,3}}) do
  local spell,school,period=unpack(test)
  advance(1); local count=#fontCalls
  cast(secret,spell); advance(.42); tickHit('target',school); advance(period-.42)
  tickHit('target',school); advance(.3)
  assert(renderedHits(count)==1,'incorrect cast-based tick for '..spell)
  advance(.12); tickHit('target',school); tickHit('nameplate8',school); advance(.3)
  assert(renderedHits(count)==2,'lost the first tick after impact for '..spell)
  event('NAME_PLATE_UNIT_REMOVED','nameplate8'); event('NAME_PLATE_UNIT_ADDED','nameplate8')
 end
 -- Exercise every generated weapon rank through the actual party event path.
 -- Mocked successful casts check dispatch only, not in-game spell availability.
 for spell,school in pairs(H.weaponSpellSchools) do
  advance(1); local count=#fontCalls; cast(secret,spell)
  advance(H.projectileSpells[spell] and .42 or .02); tickHit('target',school); advance(.72)
  assert(renderedHits(count)==1 and not H.usingNativeOutgoing,'weapon match failed '..spell)
  if H.periodicSpells[spell] then
   event('NAME_PLATE_UNIT_REMOVED','nameplate8'); event('NAME_PLATE_UNIT_ADDED','nameplate8')
  end
 end
 for spell in pairs(H.utilitySpells) do
  advance(.4); local count=#fontCalls; cast(secret,spell); tickHit('target',1); advance(.7)
  assert(renderedHits(count)==0 and not H.usingNativeOutgoing,'utility matched a hit '..spell)
 end
 advance(1); cast(secret,78); assert(H.usingNativeOutgoing,'weapon-dependent school guessed')
 event('PLAYER_REGEN_ENABLED'); advance(1)
 before=#fontCalls
 tickHit('target'); advance(.3); assert(renderedHits(before)==0)
 advance(1); ranged(); advance(.351); tickHit('target'); tickHit('nameplate8'); advance(.5)
 assert(renderedHits(before)==1,'LBRS ranged impact at 351ms was dropped or doubled')
 advance(1); ranged(); advance(.351); tickHit('target'); advance(.1); tickHit('target'); advance(.6)
 assert(renderedHits(before)==1,'two delayed weapon candidates were ambiguous')
 advance(1); swing(); advance(.351); tickHit('target'); advance(.5)
 assert(renderedHits(before)==1,'melee cannot use ranged timing')
 advance(1); cast(secret,10947); tickHit('target',4); tickHit('target'); tickHit('nameplate8'); advance(.2)
 assert(renderedHits(before)==2,'only the shadow impact on the selected plate matches')
 advance(1); cast(secret,10947); tickHit('target',opaque); advance(.2)
 advance(1); cast(secret,10947); tickHit('target'); advance(.06); tickHit('target'); advance(.2)
 advance(1); cast(secret,10947); advance(.2); tickHit('target'); advance(.2)
 assert(renderedHits(before)==2,'reject missing school, ambiguous or late shadow impacts')
 advance(1)
 event('UNIT_SPELLCAST_SENT','player',secret,'one',10947)
 event('UNIT_SPELLCAST_SUCCEEDED','player','one',10947)
 event('UNIT_SPELLCAST_SENT','player',secret,'two',1309636)
 event('UNIT_SPELLCAST_SUCCEEDED','player','two',1309636)
 tickHit('target'); tickHit('nameplate8'); tickHit('target'); tickHit('nameplate8'); advance(.3)
 assert(renderedHits(before)==4,'two successes and two same-batch impacts')
 for _,test in ipairs({{116,16},{5176,8},{686,32},{403,8},{3044,64}}) do
  advance(1); cast(secret,test[1]); advance(.42); tickHit('target',test[2]); advance(.4)
 end
 assert(renderedHits(before)==9,'other classes need time for projectile travel')
 advance(1); cast(secret,5019); ranged(); advance(.351); tickHit('target',32); advance(.4)
 assert(renderedHits(before)==10 and not H.usingNativeOutgoing,'an unnamed Shoot and swing are one action')
 advance(1); tickHit('target',opaque); tickHit('target',opaque); cast(secret,10947)
 assert(H.usingNativeOutgoing,'repeated unavailable schools require fallback')
 tickHit('target',32); cast(secret,10947); assert(not H.usingNativeOutgoing)
 advance(.01); tickHit('target'); advance(.2)
 assert(renderedHits(before)==11,'readable school should restore estimates on next cast')
 advance(1); event('UNIT_SPELLCAST_SENT','player',secret,'reuse',10947)
 event('NAME_PLATE_UNIT_REMOVED','nameplate8'); event('NAME_PLATE_UNIT_ADDED','nameplate8')
 event('UNIT_SPELLCAST_SUCCEEDED','player','reuse',10947); tickHit('target'); advance(.3)
 assert(H.usingNativeOutgoing and renderedHits(before)==11,'recycled plate cannot confirm the cast')
 event('PLAYER_REGEN_ENABLED')
 C_Timer.After=originalAfter; C_Spell.IsSpellHarmful=oldHarmful
 issecretvalue=oldSecret
end
H.SetDisplayOption('nativeFallback',false)
counts(function() cast(secret,123); hit() end,0)
assert(not H.usingNativeOutgoing and values.floatingCombatTextCombatDamage_v2=='0')
H.SetDisplayOption('nativeFallback',true)
H.SetDisplayOption('player',true)
PlayerFrame={IsVisible=function() return true end,portrait={IsVisible=function() return true end}}
local periodic='floatingCombatTextCombatLogPeriodicSpells_v2'
values[periodic]='0'
counts(function() event('UNIT_SPELLCAST_SENT','player',secret,'cancelled',123); hit() end,0)
counts(function() cast(secret,9); hit() end,0)
counts(function() cast('Other mob',123); hit() end,0)
assert(not H.usingNativeOutgoing)
counts(function() cast(secret,123); hit(); plateHit() end,0)
assert(H.usingNativeOutgoing and values.floatingCombatTextCombatDamage_v2=='1' and values[periodic]=='1')
counts(function() event('UNIT_COMBAT','player','WOUND','',67,1) end,1)
counts(function() swing(); hit() end,1)
assert(not H.usingNativeOutgoing and values.floatingCombatTextCombatDamage_v2=='0')
-- A queued next action must survive an intervening switch to native damage.
counts(function()
 event('UNIT_SPELLCAST_SENT','player',secret,'unclear',123)
 event('UNIT_SPELLCAST_SENT','player','Wolf','queued',123)
 event('UNIT_SPELLCAST_SUCCEEDED','player','unclear',123); assert(H.usingNativeOutgoing)
 event('UNIT_SPELLCAST_SUCCEEDED','player','queued',123); hit()
end,1)
-- Channels may start before SUCCEEDED. Observe the real player bar and
-- require the original named target, including on the way out of fallback.
do
 local harmfulFn,channelFn=C_Spell.IsSpellHarmful,UnitChannelInfo
 C_Timer.After=queueTimer
 C_Spell.IsSpellHarmful=function(id) return id==5144 or harmfulFn(id) end
 cast(secret,123); assert(H.usingNativeOutgoing)
 local opening=now
 UnitChannelInfo=function() return 'Arcane Missiles',nil,nil,opening*1000,(opening+3)*1000,false,false,5144 end
 event('UNIT_SPELLCAST_SENT','player','Wolf','arcane',5144)
 event('UNIT_SPELLCAST_CHANNEL_START','player','different-cast-id',5144); assert(H.usingNativeOutgoing)
 event('UNIT_SPELLCAST_CHANNEL_START','player','arcane',5144); assert(not H.usingNativeOutgoing)
 event('UNIT_SPELLCAST_SUCCEEDED','player','arcane',5144)
 local before=#fontCalls
 advance(.75); event('UNIT_COMBAT','target','WOUND','',172,64); advance(.3)
 assert(#fontCalls-before==1,'confirmed channel should resume and deliver the first tick')
 event('UNIT_SPELLCAST_CHANNEL_STOP','player','arcane',5144)
 C_Spell.IsSpellHarmful,UnitChannelInfo=harmfulFn,channelFn
 C_Timer.After=originalAfter
end
counts(function() cast(secret,123); hit() end,0)
assert(H.usingNativeOutgoing)
counts(function() cast('Wolf',123); hit() end,1)
assert(not H.usingNativeOutgoing and values.floatingCombatTextCombatDamage_v2=='0')
counts(function() cast(secret,123); hit() end,0)
assert(H.usingNativeOutgoing)
event('PLAYER_REGEN_ENABLED')
assert(not H.usingNativeOutgoing and values.floatingCombatTextCombatDamage_v2=='0' and values[periodic]=='0')
counts(function() cast('Wolf',123); hit() end,1)
fight=false
counts(function() cast(secret,123) end,0)
assert(not H.usingNativeOutgoing,'out-of-combat opener must release fallback')
fight=true
local fallbackPlate=plates.target
plates.target=nil
counts(function() cast(secret,123) end,0)
assert(H.usingNativeOutgoing,'native feedback can work without any selected nameplate')
event('PLAYER_REGEN_ENABLED')
plates.target=fallbackPlate
counts(function() cast(secret,123); H.SetDisplayOption('nativeFallback',false) end,0)
assert(not H.usingNativeOutgoing and values.floatingCombatTextCombatDamage_v2=='0')
H.SetDisplayOption('useParty',false)
assert(not H.IsActive() and values.floatingCombatTextCombatDamage_v2=='1')
grouped=false; event('GROUP_ROSTER_UPDATE')
assert(H.IsActive() and values.floatingCombatTextCombatDamage_v2=='0')
H.SetDisplayOption('useSolo',false)
assert(not H.IsActive() and values.floatingCombatTextCombatDamage_v2=='1')
-- An originally disabled native damage CVar is enabled for the inactive
-- context and restored when the addon releases control on logout.
event('PLAYER_LOGOUT')
values.floatingCombatTextCombatDamage_v2='0'
event('PLAYER_ENTERING_WORLD')
assert(values.floatingCombatTextCombatDamage_v2=='1')
event('PLAYER_LOGOUT')
assert(values.floatingCombatTextCombatDamage_v2=='0')
''')
lua.execute('''
-- Load a saved palette, including an invalid entry from a hand-edited profile.
GrinHitsCharDB={schoolColors=true,useCritBorder=false,largeCrits=true,critScale=1.65,palette={[4]={0,1,.25},[8]={.1,'bad',.2},critBorder={.6,.1,.2}}}
frames[1].scripts.OnEvent(frames[1],'ADDON_LOADED','GrinHits')
assert(GrinHitsCharDB.otherFights==false)
assert(H.GetPaletteColor(4)[1]==0 and H.GetPaletteColor(4)[2]==1)
assert(H.GetPaletteColor(8)[1]==.16 and not GrinHitsCharDB.palette[8])
assert(H.GetPaletteColor(20)[2]==(1+.56)/2)
assert(H.GetPaletteColor('critBorder')[1]==.6)
H.SetUnitOffset('friendly','y',190)
H.SetNumberFont('damageFont','morpheus.ttf')
H.SetNumberFont('healFont','wow')
assert(H.GetPaletteColor('healCritBorder')[1]==.6 and GrinHitsCharDB.useHealCritBorder==false)
assert(GrinHitsCharDB.largeHealCrits and GrinHitsCharDB.healCritScale==1.65)
H.SetPaletteColor('healCritBorder',1,.78,.18)
H.SetDisplayOption('useHealCritBorder',true)
H.SetCritSize(false,1.25,'healing')
frames[1].scripts.OnEvent(frames[1],'ADDON_LOADED','GrinHits')
assert(not GrinHitsCharDB.palette.healCritBorder and H.GetPaletteColor('healCritBorder')[2]==.78)
assert(GrinHitsCharDB.unitOffsets.friendly.y==150 and GrinHitsCharDB.unitOffsets.enemy.y==0)
assert(GrinHitsCharDB.damageFont=='morpheus.ttf' and GrinHitsCharDB.healFont=='wow')
assert(H.GetPaletteColor('critBorder')[1]==.6 and not GrinHitsCharDB.useCritBorder and GrinHitsCharDB.useHealCritBorder)
assert(GrinHitsCharDB.largeCrits and not GrinHitsCharDB.largeHealCrits and GrinHitsCharDB.healCritScale==1.25)
-- Legacy target visibility seeds the new group controls only once.
for mode,expected in pairs({solo=false,all=true}) do
 GrinHitsCharDB={target=mode}
 frames[1].scripts.OnEvent(frames[1],'ADDON_LOADED','GrinHits')
 assert(GrinHitsCharDB.target=='all' and GrinHitsCharDB.useSolo)
 assert(GrinHitsCharDB.useParty==expected and GrinHitsCharDB.useRaid==expected)
 GrinHitsCharDB.zeroAvoids=true; GrinHitsCharDB.useRaid=not expected
 frames[1].scripts.OnEvent(frames[1],'ADDON_LOADED','GrinHits')
 assert(GrinHitsCharDB.zeroAvoids and GrinHitsCharDB.useRaid~=expected)
end
for _,setting in ipairs({'off','solo','all'}) do
 GrinHitsCharDB={target=setting,enemyMode='solo',useSolo=false,useParty=true,useRaid=false}
 frames[1].scripts.OnEvent(frames[1],'ADDON_LOADED','GrinHits')
 assert(GrinHitsCharDB.target==(setting=='off' and 'off' or 'all') and not GrinHitsCharDB.enemyMode)
 assert(not GrinHitsCharDB.useSolo and GrinHitsCharDB.useParty and not GrinHitsCharDB.useRaid)
end
''')
lua.execute('''
-- Let a scrolling renderer own its settings, including deliberate changes
-- made while hitsplats are enabled or while the player is in a disabled raid.
local portraitHook
function CombatFeedback_OnCombatEvent() end
function hooksecurefunc(name,callback) assert(name=='CombatFeedback_OnCombatEvent'); portraitHook=callback end
H.HookPortraitText()
local portrait={feedbackText=CreateFrame('Frame')}
local dispatch=frames[1].scripts.OnEvent
grouped=false; raid=false; GrinHitsCharDB={keepScrollingText=true}
dispatch(frames[1],'ADDON_LOADED','GrinHits')
local writes=0
C_CVar.SetCVar=function(k,v) writes=writes+1; values[k]=v end
values.enableFloatingCombatText='1'; values.floatingCombatTextCombatDamage_v2='0'
dispatch(frames[1],'PLAYER_ENTERING_WORLD')
portrait.feedbackText:Show(); portraitHook(portrait); assert(not portrait.feedbackText.hidden)
local function splat(amount)
 now=now+2; plates.target=plates.nameplate8; threat.player.target=1
 dispatch(frames[1],'UNIT_COMBAT','target','WOUND','',amount,1)
 assert(fontCalls[#fontCalls]==amount)
end
splat(267)
values.floatingCombatTextCombatHealing_v2='1'
raid=true; dispatch(frames[1],'GROUP_ROSTER_UPDATE')
assert(not H.IsActive() and values.floatingCombatTextCombatDamage_v2=='0')
dispatch(frames[1],'PLAYER_LOGOUT'); dispatch(frames[1],'PLAYER_ENTERING_WORLD')
raid=false; dispatch(frames[1],'GROUP_ROSTER_UPDATE')
assert(writes==0 and H.IsActive() and values.floatingCombatTextCombatHealing_v2=='1')
H.SetDisplayOption('keepScrollingText',false)
assert(values.enableFloatingCombatText=='0' and values.floatingCombatTextCombatHealing_v2=='0')
portraitHook(portrait); assert(portrait.feedbackText.hidden)
H.SetDisplayOption('keepScrollingText',true)
assert(values.enableFloatingCombatText=='1' and values.floatingCombatTextCombatHealing_v2=='1')
assert(values.floatingCombatTextCombatDamage_v2=='0')
H.ResetSettings()
assert(not GrinHitsCharDB.keepScrollingText and values.enableFloatingCombatText=='0')
raid=true; dispatch(frames[1],'GROUP_ROSTER_UPDATE')
assert(values.floatingCombatTextCombatDamage_v2=='1' and GrinHitsCharDB.nativeDamageBackup=='0')
H.SetDisplayOption('keepScrollingText',true)
assert(values.floatingCombatTextCombatDamage_v2=='0' and not GrinHitsCharDB.nativeDamageBackup)
''')
print('PASS: scrolling combat text coexistence, final-hit replays, group modes, rendering and settings')
lua.execute('''
-- Start with an existing shared setup, switch characters, then restore a saved setup.
local function login() frames[1].scripts.OnEvent(frames[1],'ADDON_LOADED','GrinHits') end
GrinHitsDB={target='solo',scale=.85,healStyle='Spark',keepScrollingText=true,schoolColors=true,
 positions={target={x=-130,y=81.5}}, unitOffsets={friendly={x=12,y=-35}},
 palette={[4]={.119458,.55443322,1}}, internalNote='private-marker'}
GrinHitsCharDB=nil
login()
assert(GrinHitsCharDB.scale==.85 and GrinHitsCharDB.target=='all' and not GrinHitsCharDB.useParty)
local initial=H.ExportSettings()
assert(initial==GrinHitsDB.starter and not initial:find('private') and #initial<4096)
H.SetNumberFont('damageFont','morpheus.ttf')
H.SetNumberFont('healFont','clientface.ttf')
H.SetDisplayOption('useRaid',true)
H.SetDisplayOption('body',true)
H.SetDisplayOption('enemy',false)
H.SetUnitOffset('self','y',-75)
H.SetCritSize(true,1.75,'healing')
assert(GrinHitsCharDB.critThickness==1 and GrinHitsCharDB.healCritThickness==1)
H.SetDisplayOption('critThickness',2)
H.SetDisplayOption('healCritThickness',2)
H.SetPaletteColor('healCritBorder',.321123456789,.749,.003)
assert(H.SaveProfile('   Raid healing    '))
local shared=H.ExportSettings()
assert(shared~=initial and H.ProfileNames()[1]=='Raid healing')
assert(not H.SaveProfile('RAID HEALING') and not H.SaveProfile('|cRed') and not H.SaveProfile('   '))
local firstCharacter=GrinHitsCharDB
GrinHitsCharDB=nil
login()
assert(H.ExportSettings()==initial and GrinHitsCharDB.internalNote==nil)
assert(H.LoadProfile('Raid healing'))
assert(H.ExportSettings()==shared and GrinHitsCharDB.positions.target.y==81.5)
assert(GrinHitsCharDB.unitOffsets.self.y==-75 and GrinHitsCharDB.healFont=='clientface.ttf')
assert(GrinHitsCharDB.palette.healCritBorder[1]==.321123456789 and not GrinHitsCharDB.largeCrits)
H.SetUnitOffset('self','y',40)
assert(firstCharacter.unitOffsets.self.y==-75 and GrinHitsDB.profiles['Raid healing']==shared)
local second=GrinHitsCharDB
GrinHitsCharDB=firstCharacter; login(); assert(H.ExportSettings()==shared)
GrinHitsCharDB=second; login(); assert(GrinHitsCharDB.unitOffsets.self.y==40)
H.ResetSettings()
local before=H.ExportSettings()
H.SetDisplayOption('critThickness', 1)
GrinHitsCharDB.healCritThickness=3
login()
assert(GrinHitsCharDB.healCritThickness==2)
local customOutline=H.ExportSettings()
assert(customOutline:match('^GHS4:') and customOutline:match(';1;2;end$'))
assert(H.ImportSettings(before) and GrinHitsCharDB.critThickness==1 and GrinHitsCharDB.healCritThickness==1)
assert(H.ImportSettings((customOutline:gsub(';1;2;end',';1;3;end'))) and H.ExportSettings()==customOutline)
H.SetDisplayOption('critThickness',1.5)
H.SetDisplayOption('healCritThickness',1.5)
local medium=H.ExportSettings()
assert(medium:match(';1%.5;1%.5;end$') and H.ImportSettings(medium) and H.ExportSettings()==medium)
assert(not H.ImportSettings((customOutline:gsub(';1;2;end',';4;2;end'))))
assert(H.ImportSettings(before))
local original=GrinHitsCharDB
local backup=GrinHitsCharDB.blizzardTextBackup
for _,bad in ipairs({'',shared:sub(1,-2),shared..';',shared:gsub('^GHS3','GHS4'),shared:gsub('^GHS3','GHS2'),
 shared:gsub('GHS3:.','GHS3:x'),shared:gsub('12,%-35','151,-35'),shared:gsub('Spark','unknown'),
 shared:gsub('morpheus.ttf','../other.ttf'),shared:gsub('12,%-35','x,0'),
 shared:gsub('0%.[^,;]+,0%.[^,;]+,1;', '2,0,1;'),string.rep('0',4097)}) do
 assert(not H.ImportSettings(bad) and GrinHitsCharDB==original and H.ExportSettings()==before,bad)
 assert(GrinHitsCharDB.blizzardTextBackup==backup and GrinHitsDB.profiles['Raid healing']==shared)
end
assert(H.ImportSettings('  '..shared..'  ') and H.ExportSettings()==shared)
assert(GrinHitsCharDB.keepScrollingText and not GrinHitsCharDB.blizzardTextBackup)
assert(H.ImportSettings((shared:gsub('morpheus.ttf','absentfont.ttf'))) and GrinHitsCharDB.damageFont=='pixel')

-- Exercise the settings page using its actual buttons, dropdown, edit boxes and confirmation callback.
local function titled(title)
 for _,frame in ipairs(frames) do
  if rawget(frame,'title')==title or (rawget(frame,'Text') and frame.Text.value==title) then return frame end
 end
 error(title)
end
local function click(title)
 local frame=titled(title)
 assert(frame.enabled~=false,title)
 frame.scripts.OnClick(frame)
end
local pending
function StaticPopup_Show(id, _, _, action)
 pending=function() StaticPopupDialogs[id].OnAccept(nil,action) end
end
local beforeOpen=#frames
SlashCmdList.GRINHITS('settings')
assert(settingsPanel:IsVisible() and #frames==beforeOpen and not GrinSplatsTransferDialog)
local previewTimer=ticker
click('Position')
assert(ticker==previewTimer and not previewTimer.cancelled)
click('Profiles')
assert(ticker==previewTimer and not previewTimer.cancelled)
local profileCount=#frames
click('Position'); click('Profiles')
assert(#frames==profileCount and GrinSplatsTransferDialog)
local page=titled('Export').parent
local nameBox,menu
for _,frame in ipairs(frames) do
 if frame.parent==page then
  if frame.scripts.OnTextChanged then assert(not nameBox); nameBox=frame end
  if rawget(frame,'menuGenerator') then menu=frame end
 end
end
assert(nameBox and menu.radio['Raid healing'] and not titled('Load').enabled)
local entry=menu.radio['Raid healing']; entry.choose(entry.id)
click('Load'); click('Export')
local shield=_G[UISpecialFrames[#UISpecialFrames]]
local dialog=titled('Select all').parent
local scroll
for _,frame in ipairs(frames) do
 if frame.parent==dialog and rawget(frame,'EditBox') then scroll=frame end
end
local field=assert(scroll.EditBox)
assert(scroll.h>=120 and field.w==scroll.w-18 and scroll.layoutUpdated)
assert(scroll.scrollOffset==0 and not field.scripts.OnEnterPressed)
assert(dialog.parent==shield and shield.parent==UIParent and not shield.hidden and field:GetText()==shared)
field:SetText('x'); field.scripts.OnTextChanged(field,true); assert(field:GetText()==shared)
scroll:SetVerticalScroll(80); click('Select all'); assert(scroll.scrollOffset==0 and field:GetText()==shared)
field.scripts.OnEscapePressed(field); assert(shield.hidden)
click('Import')
assert(not shield.hidden and field:GetText()=='' and not titled('Apply settings').enabled)
field:SetText('damaged'); click('Apply settings')
assert(not shield.hidden and H.ExportSettings()==shared)
field:SetText(initial); click('Cancel'); assert(shield.hidden and H.ExportSettings()==shared)
click('Import'); assert(field:GetText()=='')
field:SetText(initial); click('Apply settings'); assert(shield.hidden and H.ExportSettings()==initial)
click('Save current settings')
assert(pending and GrinHitsDB.profiles['Raid healing']==shared)
pending(); assert(GrinHitsDB.profiles['Raid healing']==initial)
click('Delete'); assert(GrinHitsDB.profiles['Raid healing']); pending()
assert(not GrinHitsDB.profiles['Raid healing'] and H.ExportSettings()==initial and not titled('Load').enabled)
nameBox:SetText('Solo'); click('Save current settings'); assert(menu.radio.Solo)
click('Position'); assert(page.hidden and not titled('Position').enabled)
assert(not rawget(titled('Reset position').parent,'hidden') and not rawget(titled('Static test').parent,'hidden'))
assert(titled('Reset position').parent~=titled('Static test').parent)
H.SetNumberFont('healFont','damage')
local linked=H.ExportSettings()
H.SetNumberFont('healFont','wow')
assert(H.ImportSettings(linked) and GrinHitsCharDB.healFont=='damage')
assert(not H.ImportSettings((linked:gsub(';pixel;damage;', ';damage;damage;'))))
H.SetDisplayOption('damage',false)
H.SetDisplayOption('critThickness',2)
H.SetDisplayOption('healCritThickness',2)
local healsOnly=H.ExportSettings()
local previous,count=healsOnly:gsub('^GHS3:([01]+)[01];', 'GHS2:%1;')
assert(count==1 and H.ImportSettings(previous) and GrinHitsCharDB.nativeFallback and not GrinHitsCharDB.damage)
local legacy,count=previous:gsub('^GHS2:([01]+)0;', 'GHS1:%1;')
assert(count==1 and H.ImportSettings(legacy) and GrinHitsCharDB.damage)
assert(H.ImportSettings(healsOnly) and not GrinHitsCharDB.damage and GrinHitsCharDB.healing)
GrinHitsDB.profiles.Legacy=legacy
assert(H.LoadProfile('Legacy') and GrinHitsCharDB.damage)
''')
print('PASS: migration, isolated characters, profiles, export/import and clipboard UI')
