"""Offline settings regression using the same mock client as the combat replays."""
from pathlib import Path

fixture = Path(__file__).with_name("test_hits.py")
setup, marker, _ = fixture.read_text(encoding="utf-8").partition("lua.execute('''\nassert(SLASH_GRINHITS3")
assert marker, "test_hits.py offline replay boundary missing"
mock = {"__file__": str(fixture)}
exec(compile(setup, str(fixture), "exec"), mock)
mock["lua"].execute("""
local function login() frames[1].scripts.OnEvent(frames[1],'ADDON_LOADED','GrinHits') end
function StaticPopup_Hide() end
function C_Timer.NewTimer() return {Cancel=function() end} end
probeFault='missing'
login()
assert(GrinHitsCharDB.includePets==true and not GrinHitsCharDB.personalOnly)
local initial=H.ExportSettings()
assert(initial==GrinHitsDB.starter and initial:match('^GHS4:'))

-- The General tab depends on both the personal filter and enemy damage visibility.
SlashCmdList.GRINHITS('settings')
local controls={}
for _,f in ipairs(frames) do
    if rawget(f,'Text') and f.Text.value then controls[f.Text.value]=f end
    if rawget(f,'indicator') then controls[f.title]=f end
end
local function click(title,value)
    local f=assert(controls[title],title)
    assert(f.enabled~=false,title)
    if value~=nil then f:SetChecked(value) end
    f.scripts.OnClick(f)
end
local personal='Only my outgoing damage (experimental)'
local title='Include my pets and minions'
local pets=assert(controls[title])
assert(pets.checked and not pets.enabled)
click(personal,true)
assert(pets.enabled and pets.checked)
click(title,false)
assert(GrinHitsCharDB.includePets==false)
for _,parent in ipairs({personal,'Enemies'}) do
    click(parent,false)
    assert(not pets.enabled and not pets.checked)
    click(parent,true)
    assert(pets.enabled and not pets.checked)
end
for _,on in ipairs({false,true}) do
    click('Damage')
    click('Show damage',on)
    click('General')
    assert(pets.enabled==on and not pets.checked)
end
for _,on in ipairs({false,true}) do
    H.SetDisplayOption('enemyDamage',on)
    H.RefreshGroupSettings()
    assert(pets.enabled==on and not pets.checked)
end
settingsPanel:Hide()

local first=GrinHitsCharDB
login()
assert(first==GrinHitsCharDB and first.includePets==false)
assert(H.SaveProfile('Player alone'))
local excluded=H.ExportSettings()
assert(excluded:match('^GHS6:[01]+0;') and excluded:match(';1;1;111111;end$'))
GrinHitsCharDB=nil
login()
assert(H.ExportSettings()==initial and GrinHitsCharDB.includePets and first.includePets==false)
assert(H.LoadProfile('Player alone') and GrinHitsCharDB.personalOnly and not GrinHitsCharDB.includePets)
assert(H.ExportSettings()==excluded)
H.ResetSettings()
assert(GrinHitsCharDB.includePets and H.ExportSettings()==initial)
GrinHitsCharDB={personalOnly=true,scale=1.2}
login()
assert(GrinHitsCharDB.includePets and GrinHitsCharDB.personalOnly and GrinHitsCharDB.scale==1.2)

-- Check each older string format independently, including account profile loads.
H.SetDisplayOption('critThickness',2)
H.SetDisplayOption('healCritThickness',2)
local v3=H.ExportSettings()
local v2=v3:gsub('^GHS3:([01]+)1;', 'GHS2:%1;')
local v1=v2:gsub('^GHS2:([01]+)1;', 'GHS1:%1;')
H.SetDisplayOption('enemyHealing',false)
local v5=H.ExportSettings()
for version,text in ipairs({v1,v2,v3,initial,v5}) do
    assert(text:match('^GHS'..version..':'))
    assert(H.ImportSettings(excluded) and not GrinHitsCharDB.includePets)
    GrinHitsDB.profiles.Old=text
    assert(H.LoadProfile('Old') and GrinHitsCharDB.includePets)
    assert(H.ExportSettings()==(version<3 and v3 or text))
end
H.SetDisplayOption('includePets',false)
local custom=H.ExportSettings()
assert(custom:match(';2;2;101111;end$'))
assert(H.ImportSettings(initial) and H.ImportSettings(custom) and H.ExportSettings()==custom)
local current=GrinHitsCharDB
for _,bad in ipairs({custom:gsub('^GHS6','GHS5'),v5:gsub('^GHS5','GHS6'),
    custom:gsub('0;all;', 'x;all;'),(custom:gsub(';101111;', ';10111;'))}) do
    assert(not H.ImportSettings(bad) and current==GrinHitsCharDB and H.ExportSettings()==custom)
end
""")
print("PASS: pet option gating, per-character persistence, reset and GHS1-6 profiles")
