# StatsPro development reference

[Contributor setup](../CONTRIBUTING.md) · [Player guide](../README.md)

## Repository layout

| Location | Contents |
|---|---|
| Root Lua files and TOCs | Shared HUD, fonts, client adapter, Archon snapshot and loading order |
| `scripts/` | Local checks, Lua regressions, locked tool definitions and packaging helpers |
| `fonts/`, `textures/`, `libs/`, `LICENSES/` | Runtime assets, bundled libraries and licenses |
| `screenshots/` | Images used in the player guide |
| `.github/` | Issue templates and workflows |

TOCs, versioned changelogs and the generated Archon file are inputs to the
packaging and update scripts. Check their consumers before moving them.
Run the commands below from the repository root.

## Shared-font source development

Retail and Forever packages include the multilingual baseline. Additional faces
come from the shared collection when it is available in the client.

The optional [Antrakt Fonts project](https://github.com/Antrakt92/AntraktFonts)
contains the collection source, contributor instructions and an independent-addon
integration example. Clone that repository separately when changing the provider.
StatsPro's normal checks and builds use its own committed baseline, catalogue
snapshot and runtime modules; they need no sibling checkout or font regeneration.
Keep the provider optional and preserve the selected font and favorites when it
is unavailable. The core addon must retain a readable fallback.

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

Most runtime code lives in [`StatsPro.lua`](../StatsPro.lua). Important boundaries:

- `Panel:SetTextSafe` renders aligned label, rating, and percentage columns,
  with dedicated repair-row strings and clean measurement caches.
- `FmtRatingPct`, `FmtPctOnly`, and `RouteValueOnly` route display values without
  leaving empty columns when a user changes value-display options.
- `UpdateStats` builds logical Character, Offensive, Tertiary (Utility in
  Forever), Defensive, Item Level, Durability and Repair blocks before routing
  them to panels.
- `LABELS_BY_LOCALE`, `L`, and the label-formatting helpers provide live
  localization and UTF-8-safe label styles.
- `MigrateDB` owns SavedVariables schema upgrades. Changes to defaults need a
  migration that preserves explicit user choices.
- Profile settings and account settings are intentionally separate. Language
  and refresh rate are account-wide; HUD content and presentation are profile-scoped.

Retail and Forever can return restricted values from stat, unit, tooltip and
measurement APIs. Do not assume that a Classic-style stat catalog makes combat
values unrestricted. Only clean finite values may drive comparisons, visibility,
layout arithmetic, or persistent caches. Display-only paths may have narrower
rules. Follow the guarded patterns already used by adjacent code.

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
