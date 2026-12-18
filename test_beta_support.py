"""Exercise the actual ZIP via the TOC, slash entry and synthetic UI events."""
from pathlib import Path
import shutil
import sys
import tempfile
import unittest
from unittest.mock import patch
from zipfile import ZipFile

import release

sys.path.insert(0, str(Path(__file__).resolve().parent.parent / "test-runtime"))
from lupa import lua51, lua54


class BetaSupport(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        harness = (release.ROOT / "test_hits.py").read_text(encoding="utf-8")
        cls.fixtures = harness.split("# UI smoke test:", 1)[1].split("lua.execute('''", 1)[1].split("'''", 1)[0]
        temp = tempfile.TemporaryDirectory()
        cls.addClassCleanup(temp.cleanup)
        root = Path(temp.name)
        (root / "beta").mkdir()
        for f in ("CHANGELOG.md", "LICENSE.txt", "beta/Support.lua"):
            shutil.copyfile(release.ROOT / f, root / f)
        cls.packages = {}
        with patch.object(release, "ROOT", root), patch.object(release.subprocess, "check_output", return_value="17\n"):
            for ref in ("main", "alpha", "beta"):
                package, version, _ = release.build(ref)
                with ZipFile(package) as z:
                    toc = z.read("GrinHits/GrinHits.toc").decode()
                    scripts = [(f, z.read("GrinHits/" + f).decode()) for f in toc.splitlines() if f.endswith(".lua")]
                    cls.packages[ref] = (scripts, version)

    def launch(self, engine, ref):
        scripts, version = self.packages[ref]
        lua = engine.LuaRuntime(unpack_returned_tuples=True)
        lua.execute(self.fixtures)
        lua.globals().version = version
        lua.execute("""
        H={}; messages={}; calls=0; StaticPopupDialogs={}
        deadlines={}
        function C_Timer.NewTimer(delay, callback)
            local timer={callback=callback}
            function timer:Cancel()
                assert(not self.cancelled and not self.fired)
                self.cancelled=true
            end
            -- Keep cancelled callbacks to exercise delayed delivery and collection.
            if delay==180 then deadlines[#deadlines+1]=timer end
            return timer
        end
        Settings={RegisterCanvasLayoutCategory=function(panel) return {GetID=function() return 42 end} end,
            RegisterAddOnCategory=function() end, OpenToCategory=function() end}
        secret=setmetatable({},{__tostring=function() error('protected') end})
        function issecretvalue(value) return rawequal(value,secret) end
        function print(msg) messages[#messages+1]=msg end
        function LoggingCombat() calls=calls+1 end
        C_AddOns={GetAddOnMetadata=function() return version end}
        C_CVar={GetCVar=function(k) return '1' end, SetCVar=function(k,v)
          if k=='advancedCombatLogging' then calls=calls+1 end
        end}
        """)
        for name, code in scripts:
            lua.execute(code, "GrinHits", lua.globals().H, name=name)
        lua.execute("""
        function event(...) frames[1].scripts.OnEvent(frames[1],...) end
        function run(command) SlashCmdList.GRINHITS(command) end
        event('ADDON_LOADED','GrinHits'); event('PLAYER_ENTERING_WORLD')
        assert(SLASH_GRINHITS3=='/grinsplats')
        event('UNIT_COMBAT','target','WOUND','',55551,1)
        assert(not H.SupportEvent and not GrinHitsMonitorDB and not GrinHitsTraceDB and calls==0)
        assert(#deadlines==0)
        """)
        return lua

    def test_combat_work_budget(self):
        # Count calls rather than timing the mock's Python or UI wrappers.
        for engine in (lua51, lua54):
            for ref in ("main", "alpha", "beta"):
                with self.subTest(engine=engine.__name__, ref=ref):
                    lua = self.launch(engine, ref)
                    calls = lua.execute("""
                    local stats={frames=#frames}
                    local function watch(obj,k)
                        local before=obj[k]
                        obj[k]=function(...)
                            stats[k]=(stats[k] or 0)+1
                            return before(...)
                        end
                    end
                    local lane
                    for _,f in ipairs(frames) do
                        if f.unit=='target' and rawget(f,'slots') then lane=f end
                    end
                    assert(lane)
                    watch(C_NamePlate,'GetNamePlateForUnit')
                    run('off')
                    for i=1,1000 do
                        event('UNIT_COMBAT','target','WOUND','',13,1)
                        event('UNIT_COMBAT','nameplate1','WOUND','',13,1)
                    end
                    stats.disabled=stats.GetNamePlateForUnit or 0
                    run('on')
                    stats.GetNamePlateForUnit=0
                    watch(lane,'SetPoint'); watch(lane,'SetScript')
                    for _,slot in ipairs(lane.slots) do
                        for _,key in ipairs({'SetScale','SetFrameLevel','SetAlpha','SetSize','Show'}) do watch(slot,key) end
                        watch(slot.number,'SetFont')
                        watch(slot.fill[1],'SetVertexColor')
                        watch(slot.border[1],'SetVertexColor')
                    end
                    local n=#fontCalls
                    for i=101,200 do event('UNIT_COMBAT','target','WOUND','',i,1) end
                    stats.text=#fontCalls-n
                    for i=1,100 do assert(fontCalls[n+i]==100+i) end
                    stats.hitLookups=stats.GetNamePlateForUnit
                    stats.GetNamePlateForUnit=nil
                    stats.SetAlpha=0
                    for i=1,75 do
                        now=i/60
                        lane.scripts.OnUpdate(lane,1/60)
                        if now<1.25 then
                            for _,slot in ipairs(lane.slots) do
                                assert(slot.active and math.abs(slot.alpha-H.Alpha(now,false))<.00001)
                            end
                        end
                    end
                    assert(not lane.scripts.OnUpdate)
                    return stats
                    """)
                    self.assertEqual(calls.disabled, 0)
                    self.assertEqual(calls.text, 100)
                    self.assertLessEqual(calls.hitLookups, 100)
                    self.assertLessEqual(calls.frames, 14)
                    for method in ("SetScale", "SetSize", "SetFrameLevel", "SetFont", "Show"):
                        self.assertLessEqual(calls[method] or 0, 4, method)
                    self.assertLessEqual(calls.SetVertexColor, 8)
                    self.assertLessEqual(calls.SetPoint, 1)
                    self.assertEqual(calls.SetScript, 2)
                    self.assertLessEqual(calls.SetAlpha, 80)
                    if ref == "beta":
                        lua.execute("assert(not H.SupportEvent and H.SupportReport()==nil and #deadlines==0)")

    def test_other_channels(self):
        for engine in (lua51, lua54):
            for ref in ("main", "alpha"):
                with self.subTest(engine=engine.__name__, ref=ref):
                    self.launch(engine, ref).execute("""
                    run('debug on')
                    assert(not H.SupportCommand and not H.SupportEvent and not H.SupportReport)
                    """)

    def test_beta_entry_and_privacy(self):
        for engine in (lua51, lua54):
            with self.subTest(engine=engine.__name__):
                lua = self.launch(engine, "beta")
                lua.execute("""
                assert(H.SupportReport()==nil)
                run('debug status'); run('debug export'); run('debug invalid')
                assert(not H.SupportEvent and H.SupportReport()==nil and #deadlines==0)
                GrinHitsCharDB.profileName='PrivateNickname'
                run('DEBUG')
                local recording=H.SupportEvent
                run('debug on'); assert(recording and H.SupportEvent==recording)
                assert(#deadlines==1 and not deadlines[1].cancelled)
                now=.25
                event('UNIT_SPELLCAST_SENT','player','PrivateNickname','Cast-Private',18807)
                event('UNIT_SPELLCAST_SUCCEEDED','player','Cast-Private',18807)
                event('UNIT_SPELLCAST_CHANNEL_UPDATE','player',secret,secret,733821)
                event('UNIT_COMBAT','target','WOUND','CRITICAL',914736,32)
                event('UNIT_COMBAT','player','HEAL','',497516,2)
                H.SupportEvent('PrivateNickname',17)
                H.SupportEvent(secret,secret)
                H.SupportEvent('cast',secret)
                H.SupportEvent('cast','Cast-Private')
                for i=1,25 do H.SupportEvent('auraRestricted',589) end
                H.SupportEvent('auraOther',589)
                now=1.3; H.SupportEvent('auraOther',589)
                local report=H.SupportReport()
                assert(report:find('repeatedAuraReadsOmitted=24'))
                assert(report:find('250 auraOther 589') and report:find('1300 auraOther 589'))
                assert(report:find(version,1,true) and report:find('group=solo'))
                assert(report:find('250 cast 18807') and report:find('250 channelUpdate'))
                assert(report:find('targetReport') and report:find('shown') and report:find('selfReport'))
                for _,private in ipairs({'Private','733821','914736','497516','55551'}) do
                  assert(not report:find(private,1,true))
                end
                run('debug export')
                assert(not H.SupportEvent and H.SupportReport():find('stopped'))
                assert(deadlines[1].cancelled)
                local field
                for _,f in ipairs(frames) do if rawget(f,'EditBox') then field=f.EditBox end end
                assert(field and field:GetText()==H.SupportReport())
                local stopped=H.SupportReport()
                event('UNIT_COMBAT','player','WOUND','',1,1)
                assert(H.SupportReport()==stopped and calls==0)
                run('debug clear')
                assert(not H.SupportReport() and not H.SupportEvent)
                """)

    def test_repeated_captures_release_recorders(self):
        for engine in (lua51, lua54):
            with self.subTest(engine=engine.__name__):
                self.launch(engine, "beta").execute("""
                local records=setmetatable({},{__mode='v'})
                for i=1,100 do
                    run('debug on')
                    assert(#deadlines==i and not deadlines[i].cancelled)
                    records[i]=H.SupportEvent
                    H.SupportEvent('auraUnknown',589)
                    run(i%2==0 and 'debug clear' or 'debug off')
                    assert(deadlines[i].cancelled and not H.SupportEvent)
                end
                collectgarbage('collect')
                assert(not next(records))
                run('debug on')
                for i=1,100 do deadlines[i].callback() end
                assert(H.SupportEvent and not deadlines[101].cancelled)
                run('debug clear')
                assert(deadlines[101].cancelled and not H.SupportReport())
                """)

    def test_deadline_limits_and_rearm(self):
        for engine in (lua51, lua54):
            with self.subTest(engine=engine.__name__):
                self.launch(engine, "beta").execute("""
                run('debug on')
                local old=deadlines[1]
                local stale=H.SupportEvent
                run('debug'); assert(not H.SupportEvent and old.cancelled)
                run('debug on'); old.callback(); stale('cast',998877)
                assert(H.SupportEvent and not H.SupportReport():find('998877'))
                now=180; event('UNIT_COMBAT','target','WOUND','',55,1)
                assert(not H.SupportEvent and H.SupportReport():find('time limit'))
                assert(deadlines[2].cancelled)
                run('debug on')
                for i=1,600 do H.SupportEvent('channelUpdate',2147483647) end
                assert(not H.SupportEvent and H.SupportReport():find('event limit events=600'))
                assert(deadlines[3].cancelled and #H.SupportReport()<32767)
                run('debug export'); run('debug clear'); run('debug on')
                now=360; deadlines[4].fired=true; deadlines[4].callback()
                assert(not H.SupportEvent and H.SupportReport():find('time limit'))
                run('debug on'); run('debug off'); run('debug clear')
                assert(not H.SupportEvent and not H.SupportReport() and calls==0)
                """)


if __name__ == "__main__":
    unittest.main()
