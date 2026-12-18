# Support for GrinSplats

Use [GitHub Issues](https://github.com/PSArsenault/GrinSplats/issues/new/choose) for bugs, feature requests and questions. Search open and closed issues first; add information to an existing matching issue instead of making a duplicate. CurseForge comments remain available for casual feedback; actionable reports belong here so their progress is tracked.

Choose the relevant form and submit one problem per issue. Include exact versions, reproduction steps and expected/actual behavior. Redact names, BattleTags, mail contents and credentials. Never attach SavedVariables or contact databases. No response-time guarantee is implied.

## Optional beta report

If a maintainer asks for a short recording, use a GrinSplats beta that supports `/grinsplats debug status`. Recording is off by default. These commands do not start WoW combat logging or upload anything.

1. Type `/grinsplats debug on` just before the problem. Starting a new capture replaces the previous report.
2. Reproduce the problem once. Recording stops after three minutes or 600 events, whichever comes first. Use `/grinsplats debug off` to stop sooner.
3. **Before reloading or logging out**, type `/grinsplats debug export`. This stops the recording and selects the report. Copy it with Ctrl+C, review it, then paste it in the issue if you want to share it. GitHub issues are public.
4. Type `/grinsplats debug clear` to discard the report. Reloading or logging out also discards it.

The report includes the addon version, group mode, selected on/off settings, relative timing, spell IDs when available and decisions GrinSplats made. It omits names, GUIDs, chat, hit amounts and profile contents. It cannot prove who dealt a particular hit or what appeared on your screen. Leave out raw combat logs and SavedVariables.

## Maintainer triage

- New reports receive `needs-triage` plus their type label.
- Review the report, remove `needs-triage`, and request missing details with `needs-information` when needed.
- Use `confirmed` once reproduced, `in-progress` while working, and `blocked` for an external dependency. Remove obsolete status labels as work progresses.
- Link duplicates to the original. Explain declined requests rather than silently closing them.
- Link fixes to the report. When closing a resolved report, state the first fixed version and release channel; distinguish a merged fix from an available release.
- Keep reports open when the problem remains unresolved. Do not automatically close reports solely for inactivity.
