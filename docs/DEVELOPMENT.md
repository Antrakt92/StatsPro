# StatsPro development reference

[Contributor setup](../CONTRIBUTING.md) · [Player guide](../README.md)

## Repository layout

| Location | Contents |
|---|---|
| Root Lua files and TOCs | Shared HUD, fonts, client adapter, Archon snapshot and loading order |
| `scripts/` | Local checks, Lua regressions, locked tool definitions and packaging helpers |
| `textures/`, `libs/`, `LICENSES/` | Runtime assets, bundled libraries and licenses |
| `screenshots/` | Images used in the player guide |
| `.github/` | Issue templates and workflows |

TOCs, versioned changelogs and the generated Archon file are inputs to the
packaging and update scripts. Check their consumers before moving them.
Run the commands below from the repository root.

## Shared-font source development

Both clients load Antrakt UI Sans and the additional faces from
[Antrakt Fonts](https://github.com/Antrakt92/AntraktFonts). StatsPro ships
[a catalog snapshot](../AntraktFontCatalog.lua). The provider supplies the
font files. The game can load StatsPro with the provider disabled, so keep
font IDs and favorites intact while using a readable game font.

[`StatsPro_Fonts.lua`](../StatsPro_Fonts.lua) resolves the catalog and legacy
paths. [`StatsPro_FontsUI.lua`](../StatsPro_FontsUI.lua) registers settings
text and applies font changes. Snapshot each region before changing a shared
font object. A region can retain a private override even when it reports the
same parent. Verify the effective font before restoring text on rollback.

Clone the provider separately when working on its font collection.
StatsPro checks and builds run without a sibling checkout.

## Updating the smoke contract

The smoke harness has a tracked reachability contract in
[`scripts/smoke-contract.json`](../scripts/smoke-contract.json). It records exact
suite counts and fingerprints of unique assertion IDs, so deleting, renaming,
moving, or adding a check requires an intentional contract update. Regenerate it
only after reviewing the test change with:

```powershell
.\scripts\check-lua.ps1 -UpdateSmokeContract -EnforceToolLocks
```

The update is written only after the complete verification gate passes. Review
both the test and contract diffs, then rerun the normal `-EnforceToolLocks`
command before committing.

## Architecture

Start with [`StatsPro.lua`](../StatsPro.lua) for the runtime and profile operations.

- `Panel:SetTextSafe` renders aligned label, rating, and percentage columns,
  with dedicated repair-row strings and clean measurement caches.
- `FmtRatingPct`, `FmtPctOnly`, and `RouteValueOnly` route display values without
  leaving empty columns when a user changes value-display options.
- `UpdateStats` builds logical Character, Offensive, Tertiary (Utility in
  Forever), Defensive, Item Level, Durability and Repair blocks before routing
  them to panels.
- `LABELS_BY_LOCALE`, `L`, and the label-formatting helpers provide live
  localization and UTF-8-safe label styles.
- `MigrateDB` validates the candidate before writing the schema version.
  Preserve explicit user choices when changing defaults.
- `profileControls` builds the profile dialogs. Keep changes to saved data in
  `profileOps` so failed operations can restore the original tables. Language
  and refresh rate apply to the account. Each profile owns its HUD content
  and presentation.
- [`StatsPro_Layout.lua`](../StatsPro_Layout.lua) owns the HUD draft and its
  undo history. Validate an edit before recording it. A snapshot must retain
  whether the side panel shares the main layout, even if both look identical.
  Use `route:BindSlider` to group changes from a single press into one undo
  step. Hiding the control finishes the edit and blocks late values from it.
- `InstallPanelPositions` in the same file attaches the shared placement
  methods to the panel class. `Panel:ReadAnchor` accepts complete coordinates
  relative to the UI root. A smaller viewport can require a temporary position
  on one axis. Keep the saved corner for a larger screen and scale the other
  axis independently, even when the visible top is zero.
- Use `Panel:RestoreEditorPosition` to redraw the current draft. A failed
  redraw retries with the latest position. Profile activation calls
  `Panel:LoadPosition` directly so a failed placement rolls back the transaction.
  Exercise both paths in [the geometry tests](../scripts/test-panel-geometry.lua).

Retail and Forever can return restricted values from stat, unit, tooltip and
measurement APIs. Do not assume that a Classic-style stat catalog makes combat
values unrestricted. Only clean finite values may drive comparisons, visibility,
layout arithmetic, or persistent caches. Display-only paths may have narrower
rules. Follow the guarded patterns already used by adjacent code.

## Editing and previewing a HUD

In Quick Setup, hovering over a collection previews it. Clicking the card
pins the choice. Its arrow applies the collection in one step.
All three use the same preset builder. Players with a shared profile
confirm changes with **Use this setup**. `hudPresets.PreviewImpact` counts
configured stats, including ones that are temporarily zero. The first visit
describes the result. Later visits compare the selection with the saved
profile. Check `/ss setup` and `/ss collections` in
[the welcome tests](../scripts/test-forever-hud.lua).

**My HUD**, **Stats** and **Appearance** share a draft. Use the search
button in the title bar to find a setting or stat. Try a translated name
and a short alias, move to the result, then return to the other tabs.
Adding a stat from a disabled group should enable just that row. The
group switch in Stats is the explicit way to enable several rows at once.

Hover over a collection to preview it. Click a collection or role to keep
that choice while editing other tabs. Apply saves the draft and Discard
restores the original. Closing a changed draft with Escape, the close
button or the slash command offers both choices and a way back to editing.
Check all three outcomes, including a failed save followed by another try.

Right-click a setting that offers a default to reset it independently.
Check the change count, Undo and Redo. Reset Layout also lets you reset
spacing on the active panel without replacing custom names or ordering.
While typing a name or editing a color or target, make a preceding stat
appear and disappear. The editor must follow the stat ID, never the pooled
row. If the edited stat disappears, a late Enter must have no effect.

Holding **Before** displays the saved
positions, styles and fonts with current readings. Releasing the button
restores the draft with its undo history intact. Check focus loss and combat
during the comparison.
On a narrow screen, check the saved view over the editor as well as the
separate preview on a wide screen. In `/ss edit`, a corner changes HUD
scale. In Horizontal, drag the free edge to adjust wrapping. Keep each drag
to one undo step. Keep the same anchor during mode changes, resizing and
Apply. Test a bottom-anchored drop after Undo, before the next refresh.
See [the editor tests](../scripts/test-designer.lua),
[the preview tests](../scripts/test-layout-workspace.lua), and
[the geometry tests](../scripts/test-panel-geometry.lua).

A missing row and a zero are different states. Check the All, Enabled
and Hidden stats filters against the current draft. Follow the explanation
to the rule or switch without changing it. Repeat after changing
specialization while the search is open.
Check [visibility](../scripts/test-situations.lua) and the
[search layout](../scripts/test-settings-stats-discovery.lua) after switching
languages and clearing a query.

Check profiles with two characters. Sharing a code gives the other player
a copy. Copying settings between characters also keeps later edits separate.
Linking characters to the same profile shares future edits. Check all three
paths in [the transfer tests](../scripts/test-profile-transfer-portability.lua)
and the [profile menus](../scripts/test-settings-menus.lua).

For live change markers, match consecutive clean samples by stat ID and
unit across row insertions. Only an observed zero can supply the baseline
for a newly visible row. Discard history after a profile or context change.
Use the same rounded reading for a personal goal and its tooltip. A Retail
rating example needs a valid curve for the actual rating source.

## Releases

Run commands from the repository root. Build a local Forever archive with
`scripts/build-forever-package.ps1` and validate it with
`scripts/test-forever-package.ps1 -ArchivePath <path>`. These commands do not publish.
Forever changes also need login, combat, stat, Settings, profile and reload checks
in that client; Retail checks do not establish Forever behavior.

Retail and Forever use separate installable archives with the same `StatsPro/`
root folder. The Forever archive uses its flavor-specific TOC and stat module;
it excludes the Retail Archon dataset. Each package retains the full changelog
and required license notices. Keep client flavor and release channel clear in
file names and marketplace metadata, and do not mark Classic Era compatibility.

Retail-only updates publish the Retail package. Keep Forever download links in
the player guide and marketplace descriptions on a Forever-filtered file list.
For a direct GitHub download, link to the matching `forever-vX.Y.Z` release.
GitHub's `releases/latest` link serves Retail.

Maintainers publish releases through the tag-triggered workflow. A normal pull
request does not need a release tag. Release tags must be lightweight so their
Git ref and release attestation name the same commit. Use
`git -c tag.gpgSign=false tag vX.Y.Z`; do not use annotated or signed tags.
Run `scripts/check-release-ancestry.ps1 -Tag vX.Y.Z` before pushing a release
tag. Published tags and assets must never be rewritten. Failed release tags that
never published receive no CHANGELOG heading.

Forever-only maintenance uses lightweight `forever-vX.Y.Z` tags and the separate
Forever release workflow. Its version comes from `StatsPro_Forever.toc`,
and its cumulative notes live in [`CHANGELOG-FOREVER.md`](../CHANGELOG-FOREVER.md).
These stable GitHub releases contain only the Forever archive and leave
Retail's latest release unchanged. If an upload fails or its outcome is
uncertain, recover under a new Forever version. The original upload attempt
and tag stay immutable.
