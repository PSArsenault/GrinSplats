# GrinSplats changelog

## 0.6.19-beta.14

### Personal damage in dungeons

- Wand shots and hunter Auto Shot now check the timing and damage type of nearby hits more closely. A stray melee swing is less likely to take the place of your shot. The filter also holds back disputed killing blows in parties.
- Channels such as Mind Flay now handle early pushback and changes to the cast bar more reliably, even when another spell is ticking on the same target.
- Spreading effects such as Devouring Plague can show more ticks on secondary targets, including a partial final tick when the damage and healing line up. The filter skips uncertain chains.
- Repeated life-steal effects can now appear alongside direct attacks in more solo and party fights. The filter looks for matching heals and rejects competing attacks.
- Added support for the cloud effect from an item when WoW identifies you as the source of the active effect.

**Only my outgoing damage** remains experimental. WoW can hide who hit a shared target. You may still miss some hits or see another player's damage. Your settings and profiles carry over.

To report a problem, run `/grinsplats debug on` before the fight, then `/grinsplats debug off` and `/grinsplats debug export` before reloading or logging out. Support capture is optional. This beta leaves WoW combat logging under your control.

## 0.6.19-beta.13

### Pets and minions

Open `/grinsplats` and go to **General → Only my outgoing damage → Include my pets and minions**. The new option defaults to on when you use the personal damage filter. Turn it off to exclude companion damage from the filter. Saved profiles and export strings now remember your choice. Older profiles still load.

- GrinSplats can show a killing blow when the game identifies your pet or guardian as the killer.
- In solo and party dungeons, the filter can also match some Bite, Claw and Lash of Pain hits. In parties, your pet must be tanking the target with no competing attack detected.
- Ordinary swings from unidentified summons remain excluded.

### Fewer missed and misplaced hits

- Improved matching for wand shots, hunter Auto Shot and projectiles that land close to another attack.
- Improved channel tracking when the cast bar changes or ends early. Two effects from the same spell school can now keep ticking together when both schedules match.
- Improved tracking of Devouring Plague after it spreads and of life-steal effects that land alongside another hit.
- Added checks to reject competing hits near a killing blow or the end of a channel.

**Only my outgoing damage** is still experimental. On shared targets, WoW can hide who dealt the damage. You may still miss hits or see another player's damage.

For bug reports, `/grinsplats debug on` starts an optional support capture. Use `/grinsplats debug off` to stop it and `/grinsplats debug export` to copy the report before you reload or log out. This beta leaves WoW combat logging under your control.

## 0.6.19-beta.12

### Combat fixes

- Fixed a recurring Lua error when checking pet targets in a group. GrinSplats now compares those targets against visible nameplates without asking the nameplate API to look up a pet target directly.
- Improved matching for consecutive ranged shots, delayed projectiles and life-steal effects that land alongside a weapon or spell hit.
- Improved the final ticks of shortened channels and damage-over-time effects. When WoW identifies another player as the killer, the filter rejects a matching tick on that enemy.

### Spreading damage over time

- Across classes, the personal filter can track shortened copies of your debuffs when the game confirms ownership and timing on both enemies.
- All six ranks of Devouring Plague can also use evidence from the original target's death. If party targets are hidden, GrinSplats waits for repeated matching ticks or matching self-heals. Competing hits or changes in the affected enemies can stop the match.

**Only my outgoing damage** remains experimental. On shared targets, the game can hide who caused a hit. You may still miss some ticks or see another player's damage.

For a bug report, use `/grinsplats debug on` to start an optional support capture. This beta leaves combat logging under your control.

## 0.6.19-beta.11

### Combat feedback

- Delayed main-hand and off-hand swings can now match the original enemy, including when a target change follows the hit. A melee opener that kills immediately can also show with the personal filter off.
- The experimental **Only my outgoing damage** filter can separate overlapping debuffs, direct hits and shortened channels when the reports agree. It also handles quick recasts and delayed projectiles from Arcane Missiles.
- In solo play, a matching player channel bar can recover missed starts for Blizzard, Hurricane, Rain of Fire and Volley. A simultaneous self-heal can help confirm a separate life-steal hit on an uncontested enemy.
- Final hits can finish fading on the original nameplate or at its last readable position. When the game identifies your kill, GrinSplats can match it to an otherwise unclaimed hit without drawing the same number twice.
- The personal filter still makes estimates. Missing combat information can hide hits, and another player's damage can look like yours on shared targets.

### Performance

- Area attacks check each new recipient's nameplate once during matching. If the channel bar disappears, nearby enemies share one failed check until the next frame or player channel event.
- GrinSplats loads settings controls the first time you open the panel. Disabled group modes skip combat-report nameplate lookups.
- Repeated hits reuse fonts, colors, sizes and positioning when they match. Animations still run every frame during fades.
- Combat reports shared by direct and periodic attacks reuse the same result. Stopping or clearing a support recording cancels its timer.

### Optional support reports

- Type **/grinsplats debug on**, reproduce the issue, then type **/grinsplats debug export** before reloading. Review the selected text and copy it if you want to share it. Nothing is sent automatically.
- Recording starts only on request. It stops after three minutes or 600 events. Use **/grinsplats debug off** to stop early, **status** to check progress or **clear** to discard the report.
- The report omits character names, GUIDs, chat, damage amounts and profile contents. GrinSplats leaves WoW combat logging and its advanced setting untouched on the beta.

[Pre-upload checks](https://github.com/PSArsenault/GrinSplats/blob/beta/RELEASING.md) passed for beta.11 runtime `9ca52c1` under the October 22, 2026 CurseForge moderation policy.

## 0.6.19-beta.10

### Preview fonts before choosing one

- Open **/grinsplats** and select **Damage** or **Healing**. The **Number font** menu shows each name and a **1234** sample in that font. The selected font also appears when the menu is closed.
- **Same as Damage hitsplats** follows your damage font in the healing menu and in combat.
- Grin Pixel now has matching letters for **Miss**, **Resist**, **Dodge** and seven other combat outcomes. The original number shapes are unchanged. The preview can show all ten outcomes. **Show 0 for misses and avoids** still displays a zero.
- If the game cannot load the new lettering immediately, GrinSplats retries and uses the same pixel shapes for the menu labels. Combat words fall back to Arial Narrow while the font is unavailable.

Existing profiles and settings carry over. **Only my outgoing damage** remains experimental. It can still miss hits or include another player's damage on shared targets.

## 0.6.19-beta.9

### Fewer missing hits when spells overlap

- **Only my outgoing damage** can now show both hits when a channel and a damage-over-time spell tick close together on the same enemy. This includes Shadow Word: Pain with Mind Flay and Corruption with Drain Life. The order of the two reports can vary.
- When incoming damage shortens a channel, GrinSplats can keep tracking its ticks if the game confirms the same cast bar. This also applies to channels such as Arcane Missiles.
- Non-damaging control spells such as Psychic Scream, Shackle Undead and Howl of Terror no longer trigger a switch to Blizzard damage numbers.

The personal filter remains experimental and off by default. It can still miss hits, especially the first tick of a channel, or show another player's damage on a shared target.

## 0.6.19-beta.8

### Choose damage and healing for each unit

Open **General → Visibility** to choose damage and healing separately for enemies, friendly units and your character. You can show enemy damage, friendly heals and both on your portrait. Profiles and exported settings remember these choices. Older profiles still load.

### Fewer gaps in personal damage

- GrinSplats can pick up a missed channel start from your cast bar when WoW exposes it. This helps spells such as Mind Flay, Arcane Missiles and Drain Life. Interrupted channels stop tracking earlier, and a shortened channel can show its final tick when the game reports the hit.
- The filter now uses timing and spell school to match more solo openings, weapon abilities, projectiles and periodic damage across classes. Two instant impacts from separate casts can both appear when they land together.
- Dungeon groups of up to ten players can use the improved matching, including Upper Blackrock Spire. The **Raid** switch still controls visibility for raid groups. Utility spells are less likely to interrupt tracking.

**Only my outgoing damage** remains experimental and off by default. Missing information can still hide some hits. When several players hit the same enemy, the filter can mistake another player's damage for yours. You can enable **Use Blizzard damage as a fallback in groups** in General.

## 0.6.19-beta.7

In parties and raids, the experimental personal damage filter can now resume custom hitsplats during the same fight after switching to Blizzard damage numbers. A successful targeted cast with a confirmed nameplate or a player swing on a visible enemy can restore the display. For damage-over-time spells across classes, a fresh, readable debuff on the selected enemy can also restore it when the game identifies you as its caster. Older debuffs and another player's debuffs do not qualify. If the game withholds the needed information, Blizzard fallback remains available.

Fixed the experimental personal damage filter dropping a second solo projectile when two queued spells finish together but their impacts arrive more than 150 ms apart, such as Frostbolt followed by Ice Lance. Each observed impact can now display once within the existing projectile window. A spell with no reported impact still produces no splat.

## 0.6.19-beta.6

Enemy hitsplats now sit 18 UI units lower to leave room for the default nameplate cast bar. Custom position offsets still apply.

The experimental personal damage filter now checks the damage school of known direct spells when the client exposes it. This fixes cases where a simultaneous proc, such as Touch of the Grave, hid a Frostbolt or Ice Lance hitsplat. Overlapping attacks of the same school can still be ambiguous.

## 0.6.19-beta.5

Choose Thin, Medium or Thick critical outlines independently for damage and healing. Thin is the default. Existing settings and shared profiles retain their selected widths.

The experimental personal damage filter now handles more direct, periodic, channeled and area spells across classes, including ranged auto-attacks. On shared targets, attribution can still be ambiguous. In parties and raids, the new Blizzard damage fallback can show native outgoing numbers when the addon cannot identify a cast recipient.

## 0.6.18 beta

Open the renamed GrinSplats settings with `/grinsplats`. The previous commands and saved settings still work.

Settings opens on General, followed by Damage, Healing, Position and Profiles. The preview and test controls stay on the right, and switching tabs keeps a running test going.

Added **Show damage** alongside the independent healing switch. Turning it off hides damage and avoided attacks in combat and previews. Existing characters and older settings strings start with damage enabled.

Healing fonts now default to **Same as Damage hitsplats**. Existing font choices carry over. Stepped hits and Starburst crits have more space around their numbers. Both preview loops occasionally send five hits in quick succession to demonstrate how the four largest amounts stay visible.

Added account-wide named profiles and settings sharing under **Profiles**. Export and Import open a centered dialog with a large, scrollable text field. Each character starts with the previous shared setup and saves subsequent changes independently. Loading or applying an import updates the current character.

Static and nameplate/portrait tests can loop independently or together. Damage, Healing, and Both select the sample type. Test hits use staggered, randomized timing. Added separate horizontal and vertical placement controls for enemy, friendly, and self splats.

The damage and healing font dropdowns offer built-in Blizzard fonts alongside Grin Pixel (Default). Existing WoW UI selections carry over as Arial Narrow.

Damage and healing now have separate settings and independent number fonts. Heals can appear as a Plus (default), Spark, or Heart. Players can preview damage, healing, or both.

Spark has a wider center and a thinner outline to give four-digit heals more room.

Spell-school swatches unlock when damage coloring is enabled. The healing fill, damage crit border, and healing crit border each have an enabled-by-default toggle and an always-editable swatch. Critical damage and healing also have separate size increases. Existing profiles inherit their previous shared critical settings for both types. Disabling the healing color gives heals a neutral gray fill.

The second hitsplat style is now called **Stepped**. Existing selections carry forward.

In normal mode, a reported killing hit on a recently engaged enemy can still display when the enemy's threat and hostility have cleared. Duplicate target and nameplate reports from the same frame draw once.

## 0.6.17 beta · First public beta

This beta brings the current development build to CurseForge. Shadow Word: Pain ticks can follow enemies after a target change, and the last hit gets time to fade after a nameplate disappears. The Enemies switch now applies in every enabled group mode. Removed the development combat recorder, its saved variable, debug commands, and tracing hooks. Existing GrinHits settings carry forward.

## Development history

These entries cover the archived alpha builds. The early iterations below were local development versions.

| Build | Changes |
| --- | --- |
| 0.6.17 | Added support for all eight ranks of Shadow Word: Pain in experimental mode, including extra ticks from Improved Shadow Word: Pain, target changes and resisted applications. Retained the last active hit for at least 0.9 seconds with a 0.4-second fade when the anchor permits. Removed the redundant grouped-enemies switch and migrated existing visibility settings. |
| 0.6.16 | Added **Keep scrolling combat text** for players who use Blizzard feedback or a separate scrolling-text addon alongside hitsplats. |
| 0.6.15 | Kept matched finishing hits associated with the original enemy as selection or hostility cleared. Handled impacts arriving through the original nameplate token. |
| 0.6.14 | Drew isolated matches at full opacity on the next frame. Removed the fixed on-screen fallback and used recent, readable coordinates from the original nameplate when available. |
| 0.6.13 | Extended the solo projectile window for delayed impacts and slower ranged swings. Confirmed an isolated earlier impact before matching the next attack. |
| 0.6.12 | Paired same-frame swing and cast reports for solo shots. Refined the display of a matched finishing hit when its nameplate vanished. |
| 0.6.11 | Paired duplicate target and nameplate impact reports, accepted unnamed harmful casts against an engaged solo target, and added temporary local diagnostics to investigate missed hits. |
| 0.6.10 | Changed the default Fire swatch to a brighter orange. |
| 0.6.9 | Added independent Solo, Party and Raid switches, native combat feedback in inactive modes, and the experimental outgoing damage matcher. Added a choice between avoided-attack labels and zero, and adjusted portrait placement. |
| 0.6.8 | Filtered unrelated fights by default and added a switch to include damage in other players’ fights. |
| 0.6.7 | Added color pickers for seven damage schools and the critical border, a palette reset, and a confirmed full settings reset. |
| 0.6.6 | Combined settings into a scrolling page with an always-accessible preview. Showed both ordinary and critical sizes during a replay. |
| 0.6.5 | Grouped appearance, visibility and preview controls. Supported mixed-school colors and applied spell-school colors to direct and periodic damage. |
| 0.6.4 | Added a self-contained settings preview that works without a visible nameplate. |
| 0.6.3 | World previews use the enabled enemy, friendly and self anchors and honor current visibility settings. |
| 0.6.2 | Shuffled preview examples so each enabled school appears before the sample sequence repeats. |
| 0.6.1 | Added optional school-based damage colors alongside the existing heal and avoidance colors. |
| 0.6.0 | Added independent enemy, friendly and self visibility, feedback on multiple visible nameplates, and the player portrait or personal nameplate as the self anchor. |
| 0.5.0 | Added four selectable styles. Shaded became the default alongside three alternate silhouettes. |
| 0.4.15 | Added directional edge shading and a more irregular silhouette to separate overlapping splats from each other and the scene. |
| 0.4.14 | Added a dedicated critical fill so the colored border stays continuous. |
| 0.4.13 | Increased clearance between critical numbers and the outline. |
| 0.4.12 | Reworked the silhouette toward a square with uneven spikes while retaining equal width and height. |
| 0.4.11 | Reduced burst sizes and revised the compact, rounded pixel shape. |
| 0.4.10 | Restored equal width and height as numbers change size. |
| 0.4.9 | Added width tiers for readable amounts and space for four digits when the amount is restricted. |
| 0.4.8 | Widened the burst and revised the artwork to fit longer numbers. |
| 0.4.7 | Spread the four positions in the cluster and revised the sprite masks. |
| 0.4.6 | Darkened the palette, increased numeral size, and revised the fill and outline. |
| 0.4.5 | Removed the position measurement that could fail on restricted nameplate regions and interrupt rendering. |
| 0.4.4 | Replaced geometry strips with original pixel textures. Introduced the first experiment with retaining a finishing hit after its nameplate disappeared. |
| 0.4.3 | Added finer pixel numerals to improve readability in tight clusters. |
| 0.4.2 | Added an original pixel-number font for sharper damage values. |
| 0.4.1 | Renamed the addon to GrinSplats, with the GrinHits folder and slash alias retained for existing users. |
| 0.4.0 | Added the settings panel, size controls, independently adjustable critical enlargement, and repeating tests. Critical hits draw above other splats, and overflow prioritizes higher readable amounts. |
| 0.3.1 | Arranged simultaneous hits in a compact diamond cluster. |
| 0.3.0 | Added critical-hit styling and management of Blizzard floating combat text while hitsplats are enabled. |
| 0.2.0 | Attached live feedback to visible unit nameplates and cleared it when plates were removed or recycled. |
| 0.1.0 | First playable build. Displayed incoming and selected-target combat feedback with separate colors for damage, healing and avoids, and up to four active hits per unit. |
