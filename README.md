# GrinSplats

GrinSplats displays damage, healing, and avoided attacks as pixel-art hitsplats in World of Warcraft: Forever. Open **Settings → AddOns → GrinSplats** or type **/grinsplats**. **/grinhits** and **/grinhitsplats** also work.

| Your character | Friendly unit | Enemy |
| --- | --- | --- |
| ![Incoming hits on the player portrait](media/player-portrait.png) | ![A critical hit on a friendly unit](media/critical-hit.png) | ![Damage and an avoided attack on an enemy](media/enemy-hits.png) |

Choose **Number font** in **Damage** to compare Grin Pixel and the fonts available in your WoW client. Each row shows a **1234** sample. Healing defaults to **Same as Damage hitsplats** and follows later font changes. To give heals their own font, choose one in **Healing**. Enable spell-school colors in **Damage** to edit each school's swatch. Avoided hits can display a word such as **Resist** in the selected font or a blue zero.

In **Healing hitsplats**, choose **Plus** (default), **Spark**, or **Heart**. Healing defaults to purple. Turn off **Use healing color** for a neutral gray fill. The healing swatch stays editable either way.

Damage and healing each have their own critical border width (Thin, Medium or Thick), border color, and optional size increase. Both border colors stay editable when their outlines are off. Critical hits and heals draw in front. **General** controls the normal size and lets you reset all colors.

| Shaded (default) | Stepped | Starburst | Round |
| --- | --- | --- | --- |
| ![Shaded](media/style-shaded.png) | ![Stepped](media/style-stepped.png) | ![Starburst](media/style-starburst.png) | ![Round](media/style-round.png) |

## Visibility

In **General → Visibility**, choose damage and healing independently for **Enemies**, **Friendly units** and **My character**. For example, you can show only damage on enemy nameplates, only healing on friendly nameplates and both on your portrait or personal nameplate. Profiles remember the six choices. The **Damage** and **Healing** tabs still have global switches. Turning off damage also hides missed and avoided attacks.

Use the **Solo**, **Party** and **Raid** switches to choose where GrinSplats runs. A dungeon group using a raid roster follows the Raid switch.

The preview stays on the right across all settings tabs. Select **Damage**, **Healing**, or **Both**, then enable either or both preview loops. **Static test** plays in the settings panel. **Nameplates and portrait** uses visible units and your chosen self anchor. Occasional five-hit bursts show how a larger incoming number replaces the smallest of four visible hits. Closing settings stops both tests.

In **Position**, select **Enemy**, **Friendly**, or **Self**. Move **X** right or **Y** up with positive values. The self adjustment applies to both the portrait and personal nameplate. **Reset position** restores the selected group's original placement.

**Only my outgoing damage** is experimental and off by default. Forever can report a hit without identifying the attacker. GrinSplats compares the target, spell school and timing with your swings, casts and periodic effects. It can also check your cast bar for a missed channel start. Unreadable timing and simultaneous attacks on shared targets can cause missed or misattributed hits. Enable **Use Blizzard damage as a fallback in groups** if you want the game's numbers when tracking is lost. Final hits can finish fading at the last readable nameplate position when the client allows it.

## Profiles

Open **Profiles** in the GrinSplats settings. Enter a name and click **Save current settings**. On an alt, choose that profile and click **Load**. Each character keeps its own copy. To update the saved profile, save over its name again.

Click **Export** to open a dialog with your settings string already selected for copying. To use someone else's settings, click **Import**, paste their string, then click **Apply settings**. The string includes appearance, visibility, group modes, scrolling combat text preferences and positioning. A font unavailable on the receiving client falls back to Grin Pixel.

## Installation and feedback

Install via CurseForge or extract the release ZIP into the Forever client's `Interface/AddOns` directory. The folder is named `GrinHits` for compatibility with previous settings. Use `/grinsplats` or `/grinhits` to open the controls.

Include the addon version, group mode, and experimental-filter setting in a bug report. [Report an issue](https://github.com/PSArsenault/GrinSplats/issues) · [Full changelog](CHANGELOG.md) · [CurseForge project](https://www.curseforge.com/wow/addons/grinsplats)

## Report a problem or request help

**Beta testers** can use `/grinsplats debug on` to record a short example. Reproduce the issue, then use `/grinsplats debug export` **before reloading**. Copy and review the selected text. Sharing is optional. See the [beta report instructions](.github/SUPPORT.md#optional-beta-report) for limits and privacy details.

Use the [issue forms](https://github.com/PSArsenault/GrinSplats/issues/new/choose) for bugs, feature requests and questions. See [support guidance](.github/SUPPORT.md) for details and privacy precautions. CurseForge comments are for casual feedback.

## Name and command compatibility

Formerly GrinHitsplats. Use `/grinsplats` to open settings. `/grinhitsplats` and `/grinhits` remain aliases. The internal `GrinHits` folder and saved settings identifiers are retained for upgrades.
