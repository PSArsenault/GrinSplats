# Release channels

GrinSplats targets WoW Forever 1.60.1. The public project uses GitHub Actions for packaging and CurseForge project 1850720 for distribution. Keep CurseForge’s separate packager off. Store the CurseForge author token only in the repository’s `CF_API_TOKEN` Actions secret.

1. Follow the moderation review in [AGENTS.md](AGENTS.md) before publishing. Update the newest entry in [CHANGELOG.md](CHANGELOG.md) with the changes players will receive.
2. Validate with `python -m pip install lupa==2.6`, `python test_hits.py`, and `python release.py --ref beta`. Inspect the built ZIP. The game folder inside it must be named `GrinHits`.
3. Push a reviewed addon change to `alpha` or `beta` to publish that channel. The prerelease suffix uses the number of commits touching the runtime. A retry of the same revision produces the same version. Check the publisher’s result and the portal before retrying any upload whose response was lost.
4. The `main` branch validates. To promote to stable, set the intended base version in the TOC, merge to main, then push its matching `vX.Y.Z` tag. GitHub prereleases use tags without the stable `v` prefix.
5. Check the uploaded file’s type, game version and moderation status on CurseForge. Public visibility may follow moderator approval.

## First beta review

On December 4, 2026, the 0.6.17-beta.1 package at source commit `f95bf57` was reviewed against the October 22, 2026 revision of the [moderation policies](https://support.curseforge.com/support/solutions/articles/9000197279-moderation-policies). The listing identifies the functionality and experimental limitations in English, uses the Combat category, and links to the issue tracker. The 400 × 400 avatar uses the addon's original artwork. The gallery shows actual gameplay and settings. The ZIP contains the runtime, original fonts and textures, and license. Both offline Lua test runs passed against the extracted ZIP. The changelog covers the first public beta and the archived builds.

## Beta publication review for 0.6.18-beta.4

Reviewed on December 4, 2026. The runtime revision is `1c713944b67f15040de60fa93583b3c98de2fef9`. The reviewed archive is `GrinSplats-0.6.18-beta.4.zip`, SHA-256 `8cccbc09378cca8481a416b95edb467d46b59832aab2e8a5ec00a32b7898788a`. The target is CurseForge Beta for WoW Forever 1.60.1.

Checked the [CurseForge Moderation Policies, revised October 22, 2026](https://support.curseforge.com/support/solutions/articles/9000197279-moderation-policies), the [Blizzard UI Add-On Development Policy](https://us.forums.blizzard.com/en/wow/t/ui-add-on-development-policy/24534), the [Blizzard EULA](https://www.blizzard.com/en-us/legal/simple/2c72a35c-bf1b-4ae6-99ec-80624e1b429c/blizzard-end-user-license-agreement) and the [Blizzard legal FAQ](https://www.blizzard.com/en-us/legal/28d5ebbf-c245-4408-8ba9-043dd5f056bf/legal-faq). Checked the English project name and description against the release scope, GitHub support links, changelog and project media. The existing original 400 × 400 avatar and author-supplied gameplay gallery are unchanged. The gallery documents the addon's functionality and includes views from the earlier UI. No new promotional media accompanies this upload.

Inspected the ZIP entries, packaged manifest, license and release notes. Both packaged Lua 5.1 and 5.4 test runs passed. The project distributes readable code for free. It includes no ads, paid features, external game controls, credentials, SavedVariables or test dependencies. No outstanding issue was identified in this review.

Regenerated all 21 texture layers from the maintained polygon generators and original archived masks. They match the runtime textures byte for byte. The included numeric font matches the first beta's original Grin Pixel Fine font. Other font choices refer to fonts supplied by the client. The ZIP has no extracted game font, third-party sprite or development combat recorder. Tests covered character settings migration, profile sharing, healing and damage rendering, restricted values and command compatibility. Testing was offline.

## Beta publication review for 0.6.19-beta.5

Reviewed the packaged runtime from commit `232f787` on December 5, 2026 against the [CurseForge moderation policies](https://support.curseforge.com/support/solutions/articles/9000197279-moderation-policies), revised October 22, 2026. Reviewed the English listing via its public metadata mirror, the existing project avatar and gameplay gallery from the repository, the release notes and all 40 package entries. The seven new fills derive from the project's existing silhouettes. The package contains numeric spell metadata and credits its pinned source. The development fight recorder and local combat logs are excluded. No issue requiring an upload change was identified.

The archive SHA-256 is `c4ca1b50513bb59d1e94d24b5ec1502d46dffad7bf8a5f0ade12b72e05830007`. The extracted addon passed its Lua 5.1 and 5.4 regression suites and periodic spell tests offline.

## Beta publication review for 0.6.19-beta.6

Reviewed runtime commit `27394fb` on December 5, 2026 under the [CurseForge moderation policies](https://support.curseforge.com/support/solutions/articles/9000197279-moderation-policies), revised October 22, 2026. Checked the public listing through its metadata mirror, the release notes and the 40 archive entries. The avatar, gallery and runtime artwork match the reviewed beta. The build includes numeric school metadata from the previously credited pinned source. No moderation issue identified.

Archive SHA-256 is `a705892af4da4fd99dd5128c400f188fa5fea71f4b2cbb0e84540523e7640a71`. The extracted build passed the Lua 5.1 and 5.4 regression suites and periodic spell tests, including replay coverage for the Bloodfury proc overlap.

## Beta publication review for 0.6.19-beta.7

Reviewed December 9, 2026 against the October 22, 2026 CurseForge moderation policies. Checked the English project description, experimental limitations, gallery, original 400 × 400 avatar, changelog and packaged manifest. The 40-entry archive for runtime commit da4ad33 passed integrity checks and the extracted hitsplat and periodic suites on Lua 5.1 and 5.4. The public package excludes the development monitor and player logs. Archive SHA-256 6e59240e9516aff3d4c3ea4a3ce8497118d9f141b54e6fde39ef8068357264ed.

## Beta publication review for 0.6.19-beta.8

Reviewed December 14, 2026 for [GrinSplats 1850720](https://www.curseforge.com/wow/addons/grinsplats), Forever 1.60.1, Combat, Beta. The runtime revision is `3efb18b36adb166d72e70bc8e0272b320fc4feaa`. The local archive `GrinSplats-0.6.19-beta.8.zip` has SHA-256 `8bfd2aefefef734540791f1093babcbd13bd4efcbb6510e425bc3aa74c52cc73`.

Read the [moderation policies](https://support.curseforge.com/support/solutions/articles/9000197279-moderation-policies) revised October 22, 2026. Checked the English name, summary, description, attribution limitations, support links and changelog against this functional update. Reviewed the original 400 × 400 avatar and all nine author-supplied gameplay and style crops in [media](media). Two settings images show the earlier interface. The listing acknowledges the previous name. The media is unchanged and no misleading generated showcase or new media is part of this submission.

Checked the [WoW UI add-on rules](https://us.forums.blizzard.com/en/wow/t/ui-add-on-development-policy/24534), [Blizzard license and platform terms](https://www.blizzard.com/en-us/legal/simple/2c72a35c-bf1b-4ae6-99ec-80624e1b429c/blizzard-end-user-license-agreement) and [legal FAQ](https://www.blizzard.com/en-us/legal/28d5ebbf-c245-4408-8ba9-043dd5f056bf/legal-faq). The free, readable UI code uses reported impacts and checks for restricted data. It has no external controller, advertising, solicitation or payment requirement. All 40 ZIP entries matched the commit with the beta version substituted. Only the manifest, nine Lua modules, original numeric font, 28 textures and license ship. Development logging, test dependencies and player data are excluded.

Verified all texture pixels and the font's outlines, metrics and character mapping against [project sources](artwork/README.md). Client icons and optional fonts remain in-game references. The generated tables matched the generator run on the [pinned spell cards](https://github.com/wowsims/gamedata/tree/a608ab818d8596a5739697cfb958744ba8292f0d/spells). They use numeric spell facts grouped by our own matching rules. No third-party card prose, source files, code, artwork or libraries are bundled. No unresolved publication issue was identified.

The extracted package passed both suites on Lua 5.1 and 5.4. Across 25 offline dungeon scenarios it matched the development build's hit selections and fallback decisions without duplicate renders. The personal filter can still miss hits or count another player's damage, especially with shared targets. Live validation and moderator approval remain separate.
