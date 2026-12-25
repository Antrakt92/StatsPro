param(
    [switch]$SelfTest,
    [switch]$ListRuntimeLuaRefs,
    [string]$RepoRoot = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot "..")),
    [string]$TocPath = "StatsPro.toc"
)

$ErrorActionPreference = "Stop"

. (Join-Path $PSScriptRoot "release-check-contract.ps1")
. (Join-Path $PSScriptRoot "third-party-contract.ps1")
. (Join-Path $PSScriptRoot "release-tag-contract.ps1")
. (Join-Path $PSScriptRoot "saved-variables-contract.ps1")
. (Join-Path $PSScriptRoot "marketplace-version-contract.ps1")

function Assert-TocBrandContract {
    param([string]$TocPath)

    $text = [System.IO.File]::ReadAllText($TocPath)
    $headers = [regex]::Matches($text, '(?im)^##[ \t]+(?<key>Category(?:-[^:\r\n]+)?|Group)[ \t]*:[ \t]*(?<value>[^\r\n]*)')
    if (@($headers | Where-Object { $_.Groups['key'].Value -like 'Category-*' }).Count -gt 0) {
        throw 'TOC brand category forbids localized Category overrides.'
    }
    foreach ($key in @('Category', 'Group')) {
        $values = @($headers | Where-Object { $_.Groups['key'].Value -ieq $key })
        if ($values.Count -ne 1) { throw "TOC $key requires exactly one brand directive." }
        $expected = if ($key -eq 'Category') { 'Antrakt92' } else { 'StatsPro' }
        if ($values[0].Groups['value'].Value.Trim() -cne $expected) {
            throw "TOC $key must be '$expected'."
        }
    }
}

function Assert-TocFontDependency {
    param([string]$TocText, [string]$Description)

    # CurseForge installs the collection, but WoW must load the HUD without it.
    # Check raw lines before the metadata dictionary can hide duplicate keys.
    $headers = [regex]::Matches($TocText, '(?im)^[ \t]*##[ \t]*(OptionalDeps|Dependencies|RequiredDeps|RequiredDependencies)[ \t]*:([^\r\n]*)')
    $optionalCount = 0
    foreach ($line in $headers) {
        $names = $line.Groups[2].Value -split '[, \t]+'
        if ($line.Groups[1].Value -ieq 'OptionalDeps') {
            $optionalCount++
            $fonts = @($names | Where-Object { $_ -ieq 'AntraktFonts' })
            if ($fonts.Count -ne 1 -or $fonts[0] -cne 'AntraktFonts') {
                throw "$Description must list AntraktFonts exactly once under OptionalDeps."
            }
        } elseif ($names -icontains 'AntraktFonts') {
            throw "$Description must not require AntraktFonts at runtime."
        }
    }
    if ($optionalCount -ne 1) {
        throw "$Description must declare exactly one OptionalDeps directive for AntraktFonts."
    }
}

function Get-ExpectedTocNotes {
    return [ordered]@{
        "Notes"      = "Stats and gear HUD: item level, durability, repair cost and Archon stat targets."
        "Notes-deDE" = "HUD für Werte und Ausrüstung: Gegenstandsstufe, Haltbarkeit, Reparaturkosten und Archon-Stat-Ziele."
        "Notes-esES" = "HUD de estadísticas y equipo: nivel de objeto, durabilidad, coste de reparación y objetivos de estadísticas de Archon."
        "Notes-esMX" = "HUD de estadísticas y equipo: nivel de objeto, durabilidad, costo de reparación y objetivos de estadísticas de Archon."
        "Notes-frFR" = "HUD de caractéristiques et d'équipement : niveau d'objet, durabilité, coût de réparation et objectifs de caractéristiques Archon."
        "Notes-itIT" = "HUD di statistiche ed equipaggiamento: livello oggetto, durabilità, costo di riparazione e obiettivi statistiche Archon."
        "Notes-koKR" = "능력치·장비 HUD: 아이템 레벨, 내구도, 수리 비용, Archon 능력치 목표."
        "Notes-ptBR" = "HUD de atributos e equipamento: nível de item, durabilidade, custo de reparo e metas de atributos do Archon."
        "Notes-ruRU" = "HUD характеристик и экипировки: уровень предметов, прочность, стоимость ремонта и цели характеристик Archon."
        "Notes-zhCN" = "属性与装备 HUD：装等、耐久度、修理费用及 Archon 属性目标。"
        "Notes-zhTW" = "屬性與裝備 HUD：裝等、耐久度、修理費用及 Archon 屬性目標。"
    }
}

function Assert-TocNotesContract {
    param(
        [System.Collections.IDictionary]$Metadata,
        [string]$TocPath
    )

    $expected = Get-ExpectedTocNotes
    $actualKeys = @($Metadata.Keys | Where-Object { $_ -eq "Notes" -or $_ -like "Notes-*" })
    $missing = @($expected.Keys | Where-Object { $actualKeys -cnotcontains $_ })
    $unexpected = @($actualKeys | Where-Object { $expected.Keys -cnotcontains $_ })
    if ($missing.Count -gt 0 -or $unexpected.Count -gt 0) {
        throw "TOC Notes locale set mismatch. Missing: $($missing -join ', '); unexpected: $($unexpected -join ', ')."
    }

    foreach ($key in $expected.Keys) {
        $actual = Get-SingleRegexMatch `
            -Path $TocPath `
            -Pattern ("^##\s+" + [regex]::Escape($key) + ":\s*(.+?)\s*$") `
            -Description "TOC $key"
        if ([string]::IsNullOrWhiteSpace($actual)) {
            throw "TOC $key must not be empty."
        }
        if ($actual -cne $expected[$key]) {
            throw "TOC $key is '$actual', expected '$($expected[$key])'."
        }
    }
}

function Assert-BugReportTemplateContract {
    param([string]$Path)

    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) {
        throw "Missing GitHub bug report template: $Path"
    }

    $text = Get-Content -LiteralPath $Path -Raw -Encoding UTF8
    $frontMatter = [regex]::Match(
        $text,
        "\A---\r?\n(?<front>.*?)\r?\n---\r?\n",
        [System.Text.RegularExpressions.RegexOptions]::Singleline)
    if (-not $frontMatter.Success) {
        throw "GitHub bug report template must begin with a closed YAML front-matter block."
    }

    $front = $frontMatter.Groups["front"].Value
    $frontMatterFields = [ordered]@{
        "name"   = "(?m)^name:\s*Bug report\s*$"
        "about"  = "(?m)^about:\s*\S.+$"
        "title"  = '(?m)^title:\s*"\[bug\] "\s*$'
        "labels" = "(?m)^labels:\s*bug\s*$"
    }
    foreach ($field in $frontMatterFields.Keys) {
        if (-not [regex]::IsMatch($front, $frontMatterFields[$field])) {
            throw "GitHub bug report template has invalid or missing '$field' front matter."
        }
    }

    $body = $text.Substring($frontMatter.Length)
    if ([regex]::IsMatch($body, "(?<![A-Za-z0-9])v?\d+\.\d+\.\d+(?![A-Za-z0-9])")) {
        throw "GitHub bug report template must not contain a hard-coded SemVer example."
    }

    $requiredBodyContracts = [ordered]@{
        "What happened heading"      = "(?m)^## What happened\s*$"
        "How to reproduce heading"   = "(?m)^## How to reproduce\s*$"
        "Environment heading"        = "(?m)^## Environment\s*$"
        "Debug output heading"       = "(?m)^## Debug output\s*$"
        "Screenshot heading"         = "(?m)^## Screenshot or error output\s*$"
        "Privacy heading"            = "(?m)^## Privacy\s*$"
        "WoW client version"         = "WoW client version/build"
        "WoW client locale"          = "WoW client locale"
        "neutral addon version"      = "vX\.Y\.Z"
        "Settings version source"    = "Settings window header"
        "unique debug alias"         = "/statspro debug"
        "short debug alias"          = "/ss debug"
        "unique live debug alias"    = "/statspro debug live"
        "short live debug alias"     = "/ss debug live"
        "combat/Archon live guidance" = "(?is)combat stat.*Archon-hover.*?/ss debug live"
        "visual evidence guidance"   = "(?is)screenshot.*visual.*layout.*localization"
        "error output guidance"      = "BugSack"
        "public issue warning"       = "GitHub issues are public"
    }
    foreach ($contract in $requiredBodyContracts.Keys) {
        if (-not [regex]::IsMatch($body, $requiredBodyContracts[$contract], [System.Text.RegularExpressions.RegexOptions]::IgnoreCase)) {
            throw "GitHub bug report template is missing $contract."
        }
    }
}

function Assert-PublicChangelogContract {
    param(
        [string]$ChangelogPath,
        [string]$ReadmePath
    )

    foreach ($path in @($ChangelogPath, $ReadmePath)) {
        if (-not (Test-Path -LiteralPath $path -PathType Leaf)) {
            throw "Missing public documentation file: $path"
        }
    }

    $changelog = Get-Content -LiteralPath $ChangelogPath -Raw -Encoding UTF8
    if (-not [regex]::IsMatch($changelog, "\A# Changelog(?:\r?\n|$)")) {
        throw "CHANGELOG.md must begin with '# Changelog'."
    }

    $versionHeadings = [regex]::Matches($changelog, "(?m)^##(?!#)\s+.*$")
    if ($versionHeadings.Count -eq 0) {
        throw "CHANGELOG.md must contain at least one version heading."
    }
    $versionPattern = (Get-StatsProReleaseTagContract).VersionPattern
    $versionHeadingPattern = "^##\s+(?<version>$versionPattern)\s+-\s+\d{2}-(?:Jan|Feb|Mar|Apr|May|Jun|Jul|Aug|Sep|Oct|Nov|Dec)-\d{4}\s+—\s+\S.+$"
    $unreleased = @($versionHeadings | Where-Object { $_.Value.Trim() -ceq "## Unreleased" })
    if ($unreleased.Count -gt 1 -or ($unreleased.Count -eq 1 -and $versionHeadings[0].Value.Trim() -cne "## Unreleased")) {
        throw "Unreleased must be a single leading section."
    }
    $versionHeadings = @($versionHeadings | Where-Object { $_.Value.Trim() -cne "## Unreleased" })
    if ($versionHeadings.Count -eq 0) { throw "Changelog needs released version history." }
    foreach ($heading in $versionHeadings) {
        $headingMatch = [regex]::Match($heading.Value, $versionHeadingPattern)
        if (-not $headingMatch.Success) {
            throw "Invalid historical changelog version heading: $($heading.Value)"
        }
        try {
            Assert-StatsProReleaseVersion -Value $headingMatch.Groups['version'].Value
        }
        catch {
            throw "Invalid historical changelog version heading: $($heading.Value) $($_.Exception.Message)"
        }
    }

    # WHY: Historical version headings are immutable release records; prose cleanup
    # must not rename headings that may contain an old code symbol.
    $publicProse = [regex]::Replace($changelog, "(?m)^##(?!#).*?(?:\r?\n|$)", "")
    $forbiddenPatterns = [ordered]@{
        "raw internal identifier" = "(?i)(?<![A-Za-z0-9_])(?:StatsProDB|SwiftStatsDB|SwiftStatsLocalDB|dbVersion|CURRENT_DB_VERSION|MigrateDB|JoinLinesSecretSafe|RGBToHex|Panel:Unlock|CopyTable)(?![A-Za-z0-9_])"
        "internal pipeline prose" = "(?i)\binternal pipeline\b"
        "process-only release/CI bullet" = "(?im)^-\s+\*\*(?:Release (?:checks|preflight|automation|workflow|publishing|metadata|packaging checks|packages)|CI logs|Local (?:addon checks|verification)|Smoke coverage|Fresh-machine check setup|Static diagnostics|Marketplace compatibility checks|Windows release preflight)\b"
    }
    foreach ($description in $forbiddenPatterns.Keys) {
        if ([regex]::IsMatch($publicProse, $forbiddenPatterns[$description])) {
            throw "CHANGELOG.md contains $description; describe the user-visible outcome instead."
        }
    }

    $readme = Get-Content -LiteralPath $ReadmePath -Raw -Encoding UTF8
    if (-not [regex]::IsMatch($readme, '\[(?:`)?CHANGELOG\.md(?:`)?\]\(CHANGELOG\.md\)')) {
        throw "README.md must include a repo-relative CHANGELOG.md link."
    }
}

function Get-PkgmetaListItems {
    param(
        [string]$Path,
        [string]$Section
    )

    $items = @()
    $phase = $null
    foreach ($line in Get-Content -LiteralPath $Path -Encoding UTF8) {
        if ($line -match "^\s*#") {
            continue
        }
        if ($line -match "^([^\s:#][^:]*)\s*:") {
            $phase = $Matches[1].Trim()
            continue
        }
        if ($phase -eq $Section -and $line -match "^\s*-\s+(.+?)\s*$") {
            $item = $Matches[1].Trim()
            $item = $item.Trim("'`"")
            $items += $item
        }
    }
    return @($items)
}

function Assert-RequiredPkgmetaIgnores {
    param([string]$Path)

    $expectedIgnores = @(
        ".gitattributes",
        "TODO.md",
        "CURSEFORGE_DESCRIPTION.md",
        "libs/LibStub/tests",
        "libs/LibStub/*.toc",
        "libs/CallbackHandler-1.0/*.xml",
        "libs/LibSharedMedia-3.0/*.xml"
    )
    $actualIgnores = @(Get-PkgmetaListItems -Path $Path -Section "ignore")
    $actualLookup = @{}
    foreach ($item in $actualIgnores) {
        $actualLookup[$item] = $true
    }
    $missing = @($expectedIgnores | Where-Object { -not $actualLookup.ContainsKey($_) })
    if ($missing.Count -gt 0) {
        throw ".pkgmeta ignore is missing package-external guard(s): $($missing -join ', ')"
    }
}

function Get-PkgmetaMappingKeys {
    param(
        [string]$Path,
        [string]$Section
    )

    $items = @()
    $phase = $null
    foreach ($line in Get-Content -LiteralPath $Path -Encoding UTF8) {
        if ($line -match "^\s*#") {
            continue
        }
        if ($line -match "^([^\s:#][^:]*)\s*:") {
            $phase = $Matches[1].Trim()
            continue
        }
        if ($phase -eq $Section -and $line -match "^\s{2,}([^:#]+?)\s*:") {
            $item = $Matches[1].Trim()
            $item = $item.Trim("'`"")
            $items += $item
        }
    }
    return @($items)
}

function Assert-NoRuntimeLibExternals {
    param([string]$Path)

    $runtimeLibRoots = @(
        "libs/LibStub",
        "libs/CallbackHandler-1.0",
        "libs/LibSharedMedia-3.0"
    )
    $externalKeys = @(Get-PkgmetaMappingKeys -Path $Path -Section "externals")
    foreach ($externalKey in $externalKeys) {
        $normalized = ($externalKey -replace "\\", "/").TrimEnd("/")
        foreach ($runtimeLibRoot in $runtimeLibRoots) {
            if ($normalized.Equals($runtimeLibRoot, [System.StringComparison]::OrdinalIgnoreCase) -or
                $normalized.StartsWith("$runtimeLibRoot/", [System.StringComparison]::OrdinalIgnoreCase)) {
                throw ".pkgmeta must not declare runtime lib external '$externalKey'; bundled runtime libraries must be vendored and covered by THIRD-PARTY-NOTICES.md."
            }
        }
    }
}

function Assert-PathExists {
    param(
        [string]$Description,
        [string]$Path
    )

    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) {
        throw "Missing $Description`: $Path"
    }
}

function Normalize-RepoRelativePath {
    param([string]$Value)

    return (($Value -replace "[/\\]", "\").Trim())
}

function Resolve-RepoFileRef {
    param(
        [string]$Root,
        [string]$RelativePath,
        [int]$LineNumber,
        [string]$Description
    )

    if ([string]::IsNullOrWhiteSpace($RelativePath)) {
        throw "$Description on line $LineNumber is empty."
    }
    if ($RelativePath -match "^[a-zA-Z][a-zA-Z0-9+.-]*:") {
        throw "$Description '$RelativePath' on line $LineNumber must be a repo-relative path, not a URI or drive path."
    }
    if ([System.IO.Path]::IsPathRooted($RelativePath)) {
        throw "$Description '$RelativePath' on line $LineNumber must be repo-relative, not rooted."
    }
    if ($RelativePath.IndexOfAny([char[]]"*?") -ge 0) {
        throw "$Description '$RelativePath' on line $LineNumber must not contain wildcards."
    }

    $normalized = Normalize-RepoRelativePath $RelativePath
    $fullPath = [System.IO.Path]::GetFullPath((Join-Path $Root $normalized))
    $rootFull = [System.IO.Path]::GetFullPath($Root).TrimEnd("\", "/")
    $rootPrefix = $rootFull + [System.IO.Path]::DirectorySeparatorChar
    if ($fullPath -ne $rootFull -and -not $fullPath.StartsWith($rootPrefix, [System.StringComparison]::OrdinalIgnoreCase)) {
        throw "$Description '$RelativePath' on line $LineNumber escapes the repository root."
    }
    if (-not (Test-Path -LiteralPath $fullPath -PathType Leaf)) {
        throw "Missing $Description '$RelativePath' on line $LineNumber`: $fullPath"
    }
    return [pscustomobject]@{
        RelativePath = $normalized
        FullPath     = $fullPath
        LineNumber   = $LineNumber
        Extension    = [System.IO.Path]::GetExtension($normalized).ToLowerInvariant()
        IsVendored   = $normalized.StartsWith("libs\", [System.StringComparison]::OrdinalIgnoreCase)
        IsGenerated  = $normalized.Equals("StatsPro_ArchonTargets.lua", [System.StringComparison]::OrdinalIgnoreCase)
    }
}

function Get-TocRuntimeContract {
    param(
        [string]$RepoRoot,
        [string]$TocPath
    )

    $root = (Resolve-Path -LiteralPath $RepoRoot).Path
    $tocFullPath = if ([System.IO.Path]::IsPathRooted($TocPath)) {
        (Resolve-Path -LiteralPath $TocPath).Path
    }
    else {
        (Resolve-Path -LiteralPath (Join-Path $root $TocPath)).Path
    }
    $metadata = [ordered]@{}
    $loadRefs = @()
    $seenRefs = @{}
    $tocText = Get-Content -LiteralPath $tocFullPath -Raw -Encoding UTF8
    Assert-StatsProSavedVariablesContract -TocText $tocText -Description "StatsPro.toc"
    Assert-TocFontDependency -TocText $tocText -Description 'StatsPro.toc'
    $lines = Get-Content -LiteralPath $tocFullPath -Encoding UTF8

    for ($index = 0; $index -lt $lines.Count; $index++) {
        $lineNumber = $index + 1
        $trimmed = $lines[$index].Trim()
        if ($trimmed -eq "") {
            continue
        }
        if ($trimmed.StartsWith("##")) {
            if ($trimmed -match "^##\s*([^:]+):\s*(.*?)\s*$") {
                $metadata[$Matches[1]] = $Matches[2]
            }
            continue
        }
        if ($trimmed.StartsWith("#")) {
            throw "Unsupported TOC comment on line ${lineNumber}: use blank lines or ## metadata only."
        }
        if ($trimmed -match "\s+#") {
            throw "Unsupported inline comment in TOC file reference on line ${lineNumber}."
        }

        $ref = Resolve-RepoFileRef -Root $root -RelativePath $trimmed -LineNumber $lineNumber -Description "TOC file reference"
        $key = $ref.RelativePath.ToLowerInvariant()
        if ($seenRefs.ContainsKey($key)) {
            throw "Duplicate TOC file reference '$($ref.RelativePath)' on line $lineNumber."
        }
        $seenRefs[$key] = $true
        $loadRefs += $ref
    }

    if ($loadRefs.Count -eq 0) {
        throw "No file references found in $tocFullPath."
    }

    $expectedRuntimeRefs = @(
        "libs\LibStub\LibStub.lua",
        "libs\CallbackHandler-1.0\CallbackHandler-1.0.lua",
        "libs\LibSharedMedia-3.0\LibSharedMedia-3.0.lua",
        "AntraktWindowLayers.lua",
        "AntraktFontCatalog.lua",
        "AntraktFontNotice.lua",
        "StatsPro_Fonts.lua",
        "StatsPro_FontsUI.lua",
        "StatsPro_ArchonTargets.lua",
        "StatsPro_Layout.lua",
        "StatsPro.lua"
    )
    $actualRuntimeRefs = @($loadRefs | ForEach-Object { $_.RelativePath })
    if ($actualRuntimeRefs.Count -ne $expectedRuntimeRefs.Count) {
        throw "StatsPro.toc must contain exactly $($expectedRuntimeRefs.Count) runtime file reference(s): $($expectedRuntimeRefs -join ', ')."
    }
    for ($index = 0; $index -lt $expectedRuntimeRefs.Count; $index++) {
        if ($actualRuntimeRefs[$index] -cne $expectedRuntimeRefs[$index]) {
            throw "StatsPro.toc runtime ref $($index + 1) is '$($actualRuntimeRefs[$index])', expected '$($expectedRuntimeRefs[$index])'."
        }
    }

    return [pscustomobject]@{
        RepoRoot       = $root
        TocPath        = $tocFullPath
        Metadata       = $metadata
        LoadRefs       = $loadRefs
        RuntimeLuaRefs = @($loadRefs | Where-Object { $_.Extension -eq ".lua" })
    }
}

function Assert-RepoForeverRuntimeContract {
    param([string]$Root)

    # Isolate the package script's parameter variables from this command.
    & {
        param([string]$Source)
        . (Join-Path $PSScriptRoot "test-forever-package.ps1") -LibraryOnly
        $path = Join-Path $Source "StatsPro_Forever.toc"
        $text = [IO.File]::ReadAllText($path)
        Assert-ForeverToc $text (Get-ForeverSourceVersion $Source)
        Assert-TocFontDependency -TocText $text -Description 'StatsPro_Forever.toc'
        [void](Get-StatsProMarketplaceProjectIdsFromToc -Text $text -Flavor Forever)
    } $Root
}

function New-TestRuntimeFiles {
    param([string]$Root)

    New-Item -ItemType Directory -Path (Join-Path $Root "libs\LibStub") | Out-Null
    New-Item -ItemType Directory -Path (Join-Path $Root "libs\CallbackHandler-1.0") | Out-Null
    New-Item -ItemType Directory -Path (Join-Path $Root "libs\LibSharedMedia-3.0") | Out-Null
    Set-Content -LiteralPath (Join-Path $Root "libs\LibStub\LibStub.lua") -Value "" -Encoding UTF8
    Set-Content -LiteralPath (Join-Path $Root "libs\CallbackHandler-1.0\CallbackHandler-1.0.lua") -Value "" -Encoding UTF8
    Set-Content -LiteralPath (Join-Path $Root "libs\LibSharedMedia-3.0\LibSharedMedia-3.0.lua") -Value "" -Encoding UTF8
    Set-Content -LiteralPath (Join-Path $Root "AntraktWindowLayers.lua") -Value "" -Encoding UTF8
    foreach ($name in @("AntraktFontCatalog.lua", "AntraktFontNotice.lua", "StatsPro_FontsUI.lua")) {
        Copy-Item -LiteralPath (Join-Path $PSScriptRoot "../$name") -Destination (Join-Path $Root $name)
    }
    Set-Content -LiteralPath (Join-Path $Root "StatsPro_Fonts.lua") -Value "" -Encoding UTF8
    Set-Content -LiteralPath (Join-Path $Root "StatsPro_ArchonTargets.lua") -Value "" -Encoding UTF8
    Set-Content -LiteralPath (Join-Path $Root "StatsPro_Layout.lua") -Value "" -Encoding UTF8
    Set-Content -LiteralPath (Join-Path $Root "StatsPro.lua") -Value "" -Encoding UTF8
}

function Set-TestToc {
    param(
        [string]$Root,
        [string[]]$Refs,
        [string[]]$SavedVariablesLines = @("## SavedVariables: StatsProDB")
    )

    $content = @("## Interface: 120100", "## OptionalDeps: AntraktFonts") + $SavedVariablesLines + $Refs
    Set-Content -LiteralPath (Join-Path $Root "StatsPro.toc") -Value ($content -join "`n") -Encoding UTF8
}

function Write-TestTocNotes {
    param(
        [string]$Root,
        [System.Collections.IDictionary]$Notes
    )

    $path = Join-Path $Root "notes-contract.toc"
    $lines = @($Notes.Keys | ForEach-Object { "## ${_}: $($Notes[$_])" })
    Set-Content -LiteralPath $path -Value $lines -Encoding UTF8
    return $path
}

function Write-TestThirdPartyNotices {
    param([string]$Root)

    New-Item -ItemType Directory -Path (Join-Path $Root "LICENSES") -Force | Out-Null
    Set-Content -LiteralPath (Join-Path $Root "LICENSES\CallbackHandler.txt") -Value "callback license" -Encoding UTF8
    Set-Content -LiteralPath (Join-Path $Root "LICENSES\LibSharedMedia.txt") -Value "lsm license" -Encoding UTF8

    $entries = @(
        [pscustomobject][ordered]@{
            Path = "libs/LibStub/LibStub.lua"; Project = "LibStub"; Source = "https://example.test/libstub"; SourceRevision = "r1"
            SourceArtifact = ""; SourceArtifactSha256 = ""; RuntimeSha256 = Get-StatsProNormalizedTextSha256 -Path (Join-Path $Root "libs\LibStub\LibStub.lua")
            License = "Public Domain"; LicenseFile = ""; LicenseTextSource = ""; LicenseTextSha256 = ""
            LicenseDeclarationSource = ""; LicenseDeclarationSha256 = ""; CopyrightNoticeSource = ""; CopyrightNoticeSha256 = ""
            LicenseTemplateSource = ""; LicenseTemplateSha256 = ""
        },
        [pscustomobject][ordered]@{
            Path = "libs/CallbackHandler-1.0/CallbackHandler-1.0.lua"; Project = "CallbackHandler-1.0"; Source = "https://example.test/callback"; SourceRevision = "r2"
            SourceArtifact = "callback.zip"; SourceArtifactSha256 = ("A" * 64); RuntimeSha256 = Get-StatsProNormalizedTextSha256 -Path (Join-Path $Root "libs\CallbackHandler-1.0\CallbackHandler-1.0.lua")
            License = "BSD-2-Clause"; LicenseFile = "LICENSES/CallbackHandler.txt"; LicenseTextSource = ""; LicenseTextSha256 = Get-StatsProNormalizedTextSha256 -Path (Join-Path $Root "LICENSES\CallbackHandler.txt")
            LicenseDeclarationSource = "https://example.test/callback.toc"; LicenseDeclarationSha256 = ("B" * 64); CopyrightNoticeSource = "https://example.test/copyright"; CopyrightNoticeSha256 = ("C" * 64)
            LicenseTemplateSource = "https://example.test/bsd"; LicenseTemplateSha256 = ("D" * 64)
        },
        [pscustomobject][ordered]@{
            Path = "libs/LibSharedMedia-3.0/LibSharedMedia-3.0.lua"; Project = "LibSharedMedia-3.0"; Source = "https://example.test/lsm"; SourceRevision = "r3"
            SourceArtifact = "lsm.zip"; SourceArtifactSha256 = ("E" * 64); RuntimeSha256 = Get-StatsProNormalizedTextSha256 -Path (Join-Path $Root "libs\LibSharedMedia-3.0\LibSharedMedia-3.0.lua")
            License = "LGPL-2.1-only"; LicenseFile = "LICENSES/LibSharedMedia.txt"; LicenseTextSource = "https://example.test/lgpl"; LicenseTextSha256 = Get-StatsProNormalizedTextSha256 -Path (Join-Path $Root "LICENSES\LibSharedMedia.txt")
            LicenseDeclarationSource = "https://example.test/lsm.lua"; LicenseDeclarationSha256 = ("F" * 64); CopyrightNoticeSource = ""; CopyrightNoticeSha256 = ""
            LicenseTemplateSource = ""; LicenseTemplateSha256 = ""
        }
    )
    $lines = @("# Third-Party Notices", "")
    foreach ($entry in $entries) {
        $lines += "## $($entry.Path)"
        $lines += ""
        $fields = @(
            @{ Name = "Project"; Value = $entry.Project }, @{ Name = "Source"; Value = $entry.Source },
            @{ Name = "Source revision"; Value = $entry.SourceRevision }, @{ Name = "Source artifact"; Value = $entry.SourceArtifact },
            @{ Name = "Source artifact SHA256"; Value = $entry.SourceArtifactSha256 }, @{ Name = "License"; Value = $entry.License },
            @{ Name = "License declaration"; Value = $entry.LicenseDeclarationSource }, @{ Name = "License declaration SHA256"; Value = $entry.LicenseDeclarationSha256 },
            @{ Name = "Copyright notice"; Value = $entry.CopyrightNoticeSource }, @{ Name = "Copyright notice SHA256"; Value = $entry.CopyrightNoticeSha256 },
            @{ Name = "License template"; Value = $entry.LicenseTemplateSource }, @{ Name = "License template SHA256"; Value = $entry.LicenseTemplateSha256 },
            @{ Name = "License text"; Value = $entry.LicenseFile }, @{ Name = "License text source"; Value = $entry.LicenseTextSource },
            @{ Name = "License text SHA256"; Value = $entry.LicenseTextSha256 }, @{ Name = "SHA256"; Value = $entry.RuntimeSha256 }
        )
        foreach ($field in $fields) {
            if (-not [string]::IsNullOrWhiteSpace($field.Value)) {
                $lines += "- $($field.Name): $($field.Value)"
            }
        }
        $lines += ""
    }
    Set-Content -LiteralPath (Join-Path $Root "THIRD-PARTY-NOTICES.md") -Value $lines -Encoding UTF8
    return @($entries)
}

function Invoke-SelfTest {
    Assert-StatsProReleaseTagContractSelfTest
    $root = Join-Path ([System.IO.Path]::GetTempPath()) ("statspro-metadata-[literal]-" + [System.Guid]::NewGuid().ToString("N"))
    New-Item -ItemType Directory -Path $root | Out-Null
    try {
        New-TestRuntimeFiles -Root $root
        $brandPath = Join-Path $root 'brand.toc'
        foreach ($interface in @('120105', '16001')) {
            $validBrand = "## Interface: $interface`n## Category: Antrakt92`n## Group: StatsPro`n## X-Category: Combat`n"
            [System.IO.File]::WriteAllText($brandPath, $validBrand)
            Assert-TocBrandContract -TocPath $brandPath
            $invalidBrands = [ordered]@{
                'missing category' = $validBrand.Replace("## Category: Antrakt92`n", '')
                'old category' = $validBrand.Replace('## Category: Antrakt92', '## Category: Combat')
                'duplicate category' = $validBrand + "## Category: Antrakt92`n"
                'duplicate category case' = $validBrand + "## category: Antrakt92`n"
                'localized category' = $validBrand + "## Category-deDE: Kampf`n"
                'missing group' = $validBrand.Replace("## Group: StatsPro`n", '')
                'wrong parent group' = $validBrand.Replace('## Group: StatsPro', '## Group: AntraktFonts')
                'duplicate group' = $validBrand + "## Group: StatsPro`n"
                'duplicate group case' = $validBrand + "## group: StatsPro`n"
            }
            foreach ($case in $invalidBrands.Keys) {
                [System.IO.File]::WriteAllText($brandPath, $invalidBrands[$case])
                Assert-ThrowsMatch "brand $interface $case rejected" {
                    Assert-TocBrandContract -TocPath $brandPath
                } 'TOC (Category|Group|brand category)'
            }
        }
        Write-Host 'TOC brand self-test passed: both flavors, localized overrides, missing/wrong/duplicate category and self-group.'
        $validRefs = @(
            "libs\LibStub\LibStub.lua",
            "libs\CallbackHandler-1.0\CallbackHandler-1.0.lua",
            "libs\LibSharedMedia-3.0\LibSharedMedia-3.0.lua",
            "AntraktWindowLayers.lua",
        "AntraktFontCatalog.lua",
        "AntraktFontNotice.lua",
        "StatsPro_Fonts.lua",
        "StatsPro_FontsUI.lua",
            "StatsPro_ArchonTargets.lua",
            "StatsPro_Layout.lua",
            "StatsPro.lua"
        )
        Set-TestToc -Root $root -Refs $validRefs
        Set-TestToc -Root $root -Refs @($validRefs | Where-Object { $_ -ne "AntraktWindowLayers.lua" })
        Assert-ThrowsMatch "missing window layer runtime rejected" {
            [void](Get-TocRuntimeContract -RepoRoot $root -TocPath (Join-Path $root "StatsPro.toc"))
        } "exactly 11 runtime"
        Set-TestToc -Root $root -Refs @($validRefs | Where-Object { $_ -ne "StatsPro_Layout.lua" })
        Assert-ThrowsMatch "missing Layout runtime rejected" {
            [void](Get-TocRuntimeContract -RepoRoot $root -TocPath (Join-Path $root "StatsPro.toc"))
        } "exactly 11 runtime"
        $lateLayout = @($validRefs)
        $lateLayout[-2], $lateLayout[-1] = $lateLayout[-1], $lateLayout[-2]
        Set-TestToc -Root $root -Refs $lateLayout
        Assert-ThrowsMatch "Retail Layout loaded after core rejected" {
            [void](Get-TocRuntimeContract -RepoRoot $root -TocPath (Join-Path $root "StatsPro.toc"))
        } "expected 'StatsPro_Layout\.lua'"
        $reorderedLayers = @($validRefs)
        $reorderedLayers[3], $reorderedLayers[4] = $reorderedLayers[4], $reorderedLayers[3]
        Set-TestToc -Root $root -Refs $reorderedLayers
        Assert-ThrowsMatch "window layers loaded after font runtime rejected" {
            [void](Get-TocRuntimeContract -RepoRoot $root -TocPath (Join-Path $root "StatsPro.toc"))
        } "expected 'AntraktWindowLayers\.lua'"
        $wrongCaseRefs = @($validRefs)
        $wrongCaseRefs[-1] = "statspro.lua"
        Set-TestToc -Root $root -Refs $wrongCaseRefs
        Assert-ThrowsMatch "case mismatch in Retail runtime path rejected on every host" {
            [void](Get-TocRuntimeContract -RepoRoot $root -TocPath (Join-Path $root "StatsPro.toc"))
        } "Missing TOC file reference 'statspro\.lua'|expected 'StatsPro\.lua'"
        $testForeverTocPath = Join-Path $root "StatsPro_Forever.toc"
        $realForeverToc = [IO.File]::ReadAllText((Join-Path $PSScriptRoot "../StatsPro_Forever.toc"))
        Set-TestToc -Root $root -Refs $validRefs
        $retailPath = Join-Path $root 'StatsPro.toc'
        $retail = [IO.File]::ReadAllText($retailPath)
        $optionalFonts = '## OptionalDeps: AntraktFonts'
        Assert-TocFontDependency -Description 'Combined list' -TocText "## OptionalDeps: Other, AntraktFonts`r`n## Dependencies: AntraktFontsExtra"
        $invalidFonts = [ordered]@{
            'missing' = ''
            'wrong provider' = '## OptionalDeps: AntraktFontsExtra'
            'wrong folder case' = '## OptionalDeps: antraktfonts'
            'duplicate directive' = "$optionalFonts`n## optionaldeps: AntraktFonts"
            'duplicate provider' = "$optionalFonts, AntraktFonts"
            'required instead' = '## Dependencies: AntraktFonts'
            'also required' = "$optionalFonts`n## Dependencies: Other, AntraktFonts"
            'required alias' = "$optionalFonts`n## RequiredDeps: AntraktFonts"
            'mixed case' = "$optionalFonts`r`n## requireddependencies: antraktfonts, Other"
        }
        foreach ($case in $invalidFonts.Keys) {
            [IO.File]::WriteAllText($retailPath, $retail.Replace($optionalFonts, $invalidFonts[$case]))
            $forever = [regex]::Replace($realForeverToc, '(?im)^##[ \t]+OptionalDeps:[^\r\n]*', $invalidFonts[$case])
            [IO.File]::WriteAllText($testForeverTocPath, $forever)
            Assert-ThrowsMatch "Retail font dependency $case rejected" {
                [void](Get-TocRuntimeContract -RepoRoot $root -TocPath $retailPath)
            } 'StatsPro\.toc must .*AntraktFonts'
            Assert-ThrowsMatch "Forever font dependency $case rejected" {
                Assert-RepoForeverRuntimeContract -Root $root
            } 'StatsPro_Forever\.toc must .*AntraktFonts'
        }
        [IO.File]::WriteAllText($testForeverTocPath, $realForeverToc)
        Assert-RepoForeverRuntimeContract -Root $root
        $wrongForeverOrder = [regex]::Replace($realForeverToc, 'StatsPro_Forever\.lua\r?\nStatsPro_Layout\.lua\r?\nStatsPro\.lua', "StatsPro_Layout.lua`nStatsPro.lua`nStatsPro_Forever.lua")
        if ($wrongForeverOrder -ceq $realForeverToc) { throw "Forever runtime-order fixture was not changed." }
        [IO.File]::WriteAllText($testForeverTocPath, $wrongForeverOrder)
        Assert-ThrowsMatch "Forever core loaded before its adapter rejected by metadata gate" {
            Assert-RepoForeverRuntimeContract -Root $root
        } "Forever runtime load order mismatch"
        Set-TestToc -Root $root -Refs $validRefs
        $noticeRequirements = @(Write-TestThirdPartyNotices -Root $root)
        $fontSourceRoot = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
        $fontManifest = [System.IO.File]::ReadAllText((Join-Path $PSScriptRoot 'bundled-fonts.json')) | ConvertFrom-Json
        $fontRuntime = [System.IO.File]::ReadAllText((Join-Path $fontSourceRoot 'AntraktFontCatalog.lua'))
        Assert-StatsProBundledFontCatalog -Manifest $fontManifest -SourceText $fontRuntime
        Assert-ThrowsMatch 'shared catalogue drift rejected' {
            Assert-StatsProBundledFontCatalog -Manifest $fontManifest -SourceText $fontRuntime.Replace('DejaVu Sans', 'Incorrect Font Name')
        } 'approved SHA256'
        New-Item -ItemType Directory -Path (Join-Path $root 'scripts') -Force | Out-Null
        Copy-Item -LiteralPath (Join-Path $fontSourceRoot 'scripts/bundled-fonts.json') -Destination (Join-Path $root 'scripts/bundled-fonts.json')
        Copy-Item -LiteralPath (Join-Path $fontSourceRoot 'scripts/shared-font-export.json') -Destination (Join-Path $root 'scripts/shared-font-export.json')

        $contract = Get-TocRuntimeContract -RepoRoot $root -TocPath (Join-Path $root "StatsPro.toc")
        if ($contract.RuntimeLuaRefs.Count -ne 11) {
            throw "expected eleven runtime Lua refs, got $($contract.RuntimeLuaRefs.Count)"
        }
        $listed = & $PSCommandPath -RepoRoot $root -TocPath (Join-Path $root 'StatsPro.toc') -ListRuntimeLuaRefs
        $listedRefs = @(ConvertFrom-JsonCompat $listed)
        if ($listedRefs.Count -ne $validRefs.Count -or $listedRefs[-2].RelativePath -cne "StatsPro_Layout.lua" -or
            $listedRefs[-1].RelativePath -cne "StatsPro.lua") {
            throw "metadata entry point must list the complete runtime in load order under a literal root"
        }
        if (-not $contract.RuntimeLuaRefs[0].IsVendored) {
            throw "expected first runtime ref to be marked vendored"
        }
        if (-not $contract.RuntimeLuaRefs[8].IsGenerated) {
            throw "expected Archon target file to be marked generated"
        }

        Set-TestToc -Root $root -Refs $validRefs -SavedVariablesLines @()
        Assert-ThrowsMatch "missing SavedVariables directive rejected" {
            [void](Get-TocRuntimeContract -RepoRoot $root -TocPath (Join-Path $root "StatsPro.toc"))
        } "exactly one SavedVariables directive; found 0"
        Set-TestToc -Root $root -Refs $validRefs -SavedVariablesLines @("## SavedVariables: StatsProData")
        Assert-ThrowsMatch "renamed SavedVariables root rejected" {
            [void](Get-TocRuntimeContract -RepoRoot $root -TocPath (Join-Path $root "StatsPro.toc"))
        } "must name only StatsProDB"
        Set-TestToc -Root $root -Refs $validRefs -SavedVariablesLines @(
            "## SavedVariables: StatsProDB",
            "## SavedVariables: StatsProDB")
        Assert-ThrowsMatch "duplicate SavedVariables directive rejected" {
            [void](Get-TocRuntimeContract -RepoRoot $root -TocPath (Join-Path $root "StatsPro.toc"))
        } "exactly one SavedVariables directive; found 2"
        Set-TestToc -Root $root -Refs $validRefs -SavedVariablesLines @("## SavedVariables: StatsProDB, ExtraDB")
        Assert-ThrowsMatch "extra SavedVariables root rejected" {
            [void](Get-TocRuntimeContract -RepoRoot $root -TocPath (Join-Path $root "StatsPro.toc"))
        } "must name only StatsProDB"
        Set-TestToc -Root $root -Refs $validRefs -SavedVariablesLines @(
            "## SavedVariables: StatsProDB",
            "## SavedVariablesPerCharacter: ExtraDB")
        Assert-ThrowsMatch "per-character SavedVariables root rejected" {
            [void](Get-TocRuntimeContract -RepoRoot $root -TocPath (Join-Path $root "StatsPro.toc"))
        } "must not contain a SavedVariablesPerCharacter directive"
        Set-TestToc -Root $root -Refs $validRefs -SavedVariablesLines @("## SavedVariables:`nStatsProDB")
        Assert-ThrowsMatch "line-split SavedVariables directive rejected" {
            [void](Get-TocRuntimeContract -RepoRoot $root -TocPath (Join-Path $root "StatsPro.toc"))
        } "must name only StatsProDB"
        Set-TestToc -Root $root -Refs $validRefs

        $expectedNotes = Get-ExpectedTocNotes
        $newNotesFixture = {
            $copy = [ordered]@{}
            foreach ($key in $expectedNotes.Keys) {
                $copy[$key] = $expectedNotes[$key]
            }
            return $copy
        }

        $notesFixture = & $newNotesFixture
        $notesPath = Write-TestTocNotes -Root $root -Notes $notesFixture
        Assert-TocNotesContract -Metadata $notesFixture -TocPath $notesPath

        $notesFixture = & $newNotesFixture
        $notesFixture.Remove("Notes-zhTW")
        $notesPath = Write-TestTocNotes -Root $root -Notes $notesFixture
        Assert-ThrowsMatch "missing Notes locale rejected" {
            Assert-TocNotesContract -Metadata $notesFixture -TocPath $notesPath
        } "Missing: Notes-zhTW"

        $notesFixture = & $newNotesFixture
        $notesFixture["Notes-enGB"] = $notesFixture["Notes"]
        $notesPath = Write-TestTocNotes -Root $root -Notes $notesFixture
        Assert-ThrowsMatch "unexpected Notes locale rejected" {
            Assert-TocNotesContract -Metadata $notesFixture -TocPath $notesPath
        } "unexpected: Notes-enGB"

        $notesFixture = & $newNotesFixture
        $notesFixture["Notes"] = "On-screen secondary, defensive stats, durability and repair cost"
        $notesPath = Write-TestTocNotes -Root $root -Notes $notesFixture
        Assert-ThrowsMatch "stale Notes copy rejected" {
            Assert-TocNotesContract -Metadata $notesFixture -TocPath $notesPath
        } "TOC Notes is .* expected"

        $validBugReportTemplate = @"
---
name: Bug report
about: Something does not work
title: "[bug] "
labels: bug
---

## What happened
## How to reproduce
## Environment
- WoW client version/build:
- WoW client locale:
- StatsPro version: vX.Y.Z from the Settings window header or /statspro debug (/ss debug).
## Debug output
For combat stat or Archon-hover issues, include /statspro debug live (/ss debug live).
## Screenshot or error output
Attach a screenshot for visual, layout, and localization problems. Include BugSack output.
## Privacy
GitHub issues are public.
"@
        $bugReportPath = Join-Path $root "bug-report.md"
        Set-Content -LiteralPath $bugReportPath -Value $validBugReportTemplate -Encoding UTF8
        Assert-BugReportTemplateContract -Path $bugReportPath

        Set-Content -LiteralPath $bugReportPath `
            -Value $validBugReportTemplate.Replace("vX.Y.Z", "1.3.2") -Encoding UTF8
        Assert-ThrowsMatch "hard-coded bug-report version rejected" {
            Assert-BugReportTemplateContract -Path $bugReportPath
        } "hard-coded SemVer"

        $missingLiveDebug = $validBugReportTemplate.Replace("/statspro debug live", "live diagnostics").Replace("/ss debug live", "live diagnostics")
        Set-Content -LiteralPath $bugReportPath -Value $missingLiveDebug -Encoding UTF8
        Assert-ThrowsMatch "missing live debug guidance rejected" {
            Assert-BugReportTemplateContract -Path $bugReportPath
        } "live debug"

        $missingVisualEvidence = $validBugReportTemplate.Replace(
            "Attach a screenshot for visual, layout, and localization problems. Include BugSack output.",
            "Include BugSack output.")
        Set-Content -LiteralPath $bugReportPath -Value $missingVisualEvidence -Encoding UTF8
        Assert-ThrowsMatch "missing visual evidence guidance rejected" {
            Assert-BugReportTemplateContract -Path $bugReportPath
        } "visual evidence"

        $unclosedFrontMatter = $validBugReportTemplate -replace "(?m)^---\r?\n\r?\n## What happened", "## What happened"
        Set-Content -LiteralPath $bugReportPath -Value $unclosedFrontMatter -Encoding UTF8
        Assert-ThrowsMatch "unclosed bug-report front matter rejected" {
            Assert-BugReportTemplateContract -Path $bugReportPath
        } "closed YAML front-matter"

        $validChangelog = @"
# Changelog

## 1.0.1 - 02-Jan-2026 — Display fix

### Fixed

- **The HUD remains visible** after login.

## 1.0.0 - 01-Jan-2026 — Initial release

### Added

- **Compact secondary-stat HUD.**
"@
        $changelogPath = Join-Path $root "CHANGELOG.md"
        $readmePath = Join-Path $root "README.md"
        Set-Content -LiteralPath $changelogPath -Value $validChangelog -Encoding UTF8
        Set-Content -LiteralPath $readmePath -Value 'See [`CHANGELOG.md`](CHANGELOG.md).' -Encoding UTF8
        Assert-PublicChangelogContract -ChangelogPath $changelogPath -ReadmePath $readmePath

        $unreleasedChangelog = $validChangelog.Replace("# Changelog", "# Changelog`n`n## Unreleased`n`n- Pending font changes.")
        Set-Content -LiteralPath $changelogPath -Value $unreleasedChangelog -Encoding UTF8
        Assert-PublicChangelogContract -ChangelogPath $changelogPath -ReadmePath $readmePath
        foreach ($invalidUnreleased in @(
            ($unreleasedChangelog + "`n## Unreleased`n"),
            ($validChangelog + "`n## Unreleased`n")
        )) {
            Set-Content -LiteralPath $changelogPath -Value $invalidUnreleased -Encoding UTF8
            Assert-ThrowsMatch "duplicate or misplaced Unreleased rejected" {
                Assert-PublicChangelogContract -ChangelogPath $changelogPath -ReadmePath $readmePath
            } "single leading section"
        }

        $malformedHistoricalHeading = $validChangelog.Replace(
            "## 1.0.0 - 01-Jan-2026 — Initial release",
            "## v1.0.0 (01-Jan-2026) — Initial release")
        Set-Content -LiteralPath $changelogPath -Value $malformedHistoricalHeading -Encoding UTF8
        Assert-ThrowsMatch "malformed historical changelog heading rejected" {
            Assert-PublicChangelogContract -ChangelogPath $changelogPath -ReadmePath $readmePath
        } "version heading"

        $leadingZeroHistoricalHeading = $validChangelog.Replace(
            "## 1.0.0 - 01-Jan-2026 — Initial release",
            "## 01.0.0 - 01-Jan-2026 — Initial release")
        Set-Content -LiteralPath $changelogPath -Value $leadingZeroHistoricalHeading -Encoding UTF8
        Assert-ThrowsMatch "leading-zero historical changelog heading rejected" {
            Assert-PublicChangelogContract -ChangelogPath $changelogPath -ReadmePath $readmePath
        } "version heading"

        $overflowHistoricalHeading = $validChangelog.Replace(
            "## 1.0.0 - 01-Jan-2026 — Initial release",
            "## 2147483648.0.0 - 01-Jan-2026 — Initial release")
        Set-Content -LiteralPath $changelogPath -Value $overflowHistoricalHeading -Encoding UTF8
        Assert-ThrowsMatch "overflow historical changelog heading rejected" {
            Assert-PublicChangelogContract -ChangelogPath $changelogPath -ReadmePath $readmePath
        } "version heading"

        Set-Content -LiteralPath $changelogPath `
            -Value ($validChangelog + "`n- **Release checks now expose tool versions.**") -Encoding UTF8
        Assert-ThrowsMatch "process-only changelog bullet rejected" {
            Assert-PublicChangelogContract -ChangelogPath $changelogPath -ReadmePath $readmePath
        } "process-only release/CI bullet"

        Set-Content -LiteralPath $changelogPath `
            -Value ($validChangelog + "`n- **Settings fixed** through StatsProDB.") -Encoding UTF8
        Assert-ThrowsMatch "raw changelog DB identifier rejected" {
            Assert-PublicChangelogContract -ChangelogPath $changelogPath -ReadmePath $readmePath
        } "raw internal identifier"

        Set-Content -LiteralPath $changelogPath -Value $validChangelog -Encoding UTF8
        Set-Content -LiteralPath $readmePath -Value "See the release history." -Encoding UTF8
        Assert-ThrowsMatch "missing README changelog link rejected" {
            Assert-PublicChangelogContract -ChangelogPath $changelogPath -ReadmePath $readmePath
        } "repo-relative CHANGELOG.md link"

        Set-TestToc -Root $root -Refs @(
            "libs/LibStub/LibStub.lua",
            "libs/CallbackHandler-1.0/CallbackHandler-1.0.lua",
            "libs/LibSharedMedia-3.0/LibSharedMedia-3.0.lua",
            "AntraktWindowLayers.lua",
        "AntraktFontCatalog.lua",
        "AntraktFontNotice.lua",
        "StatsPro_Fonts.lua",
        "StatsPro_FontsUI.lua",
            "StatsPro_ArchonTargets.lua",
            "StatsPro_Layout.lua",
            "StatsPro.lua"
        )
        [void](Get-TocRuntimeContract -RepoRoot $root -TocPath (Join-Path $root "StatsPro.toc"))

        Set-TestToc -Root $root -Refs @(
            "libs\LibStub\LibStub.lua",
            "libs\LibSharedMedia-3.0\LibSharedMedia-3.0.lua",
            "AntraktWindowLayers.lua",
        "AntraktFontCatalog.lua",
        "AntraktFontNotice.lua",
        "StatsPro_Fonts.lua",
        "StatsPro_FontsUI.lua",
            "libs\CallbackHandler-1.0\CallbackHandler-1.0.lua",
            "StatsPro_ArchonTargets.lua",
            "StatsPro_Layout.lua",
            "StatsPro.lua"
        )
        Assert-ThrowsMatch "swapped library order rejected" {
            [void](Get-TocRuntimeContract -RepoRoot $root -TocPath (Join-Path $root "StatsPro.toc"))
        } "expected 'libs\\CallbackHandler-1\.0\\CallbackHandler-1\.0\.lua'"

        Set-TestToc -Root $root -Refs @(
            "libs\LibStub\LibStub.lua",
            "libs\CallbackHandler-1.0\CallbackHandler-1.0.lua",
            "libs\LibSharedMedia-3.0\LibSharedMedia-3.0.lua",
            "AntraktWindowLayers.lua",
        "AntraktFontCatalog.lua",
        "AntraktFontNotice.lua",
        "StatsPro_Fonts.lua",
        "StatsPro_FontsUI.lua",
            "StatsPro_Layout.lua",
            "StatsPro.lua",
            "StatsPro_ArchonTargets.lua"
        )
        Assert-ThrowsMatch "generated data after addon rejected" {
            [void](Get-TocRuntimeContract -RepoRoot $root -TocPath (Join-Path $root "StatsPro.toc"))
        } "expected 'StatsPro_ArchonTargets\.lua'"

        Set-TestToc -Root $root -Refs @(
            "libs\LibStub\LibStub.lua",
            "libs\CallbackHandler-1.0\CallbackHandler-1.0.lua",
            "libs\LibSharedMedia-3.0\LibSharedMedia-3.0.lua",
            "AntraktWindowLayers.lua",
        "AntraktFontCatalog.lua",
        "AntraktFontNotice.lua",
        "StatsPro_Fonts.lua",
        "StatsPro_FontsUI.lua",
            "StatsPro_Layout.lua",
            "StatsPro.lua"
        )
        Assert-ThrowsMatch "missing generated data rejected" {
            [void](Get-TocRuntimeContract -RepoRoot $root -TocPath (Join-Path $root "StatsPro.toc"))
        } "exactly 11 runtime"

        Set-TestToc -Root $root -Refs @(
            "libs\LibStub\LibStub.lua",
            "libs\CallbackHandler-1.0\CallbackHandler-1.0.lua",
            "libs\LibSharedMedia-3.0\LibSharedMedia-3.0.lua",
            "AntraktWindowLayers.lua",
        "AntraktFontCatalog.lua",
        "AntraktFontNotice.lua",
        "StatsPro_Fonts.lua",
        "StatsPro_FontsUI.lua",
            "StatsPro_ArchonTargets.lua",
            "StatsPro_Layout.lua",
            "..\outside.lua"
        )
        Assert-ThrowsMatch "path traversal rejected" {
            [void](Get-TocRuntimeContract -RepoRoot $root -TocPath (Join-Path $root "StatsPro.toc"))
        } "escapes the repository root"

        Set-TestToc -Root $root -Refs @(
            "libs\LibStub\LibStub.lua",
            "libs\CallbackHandler-1.0\CallbackHandler-1.0.lua",
            "libs\LibSharedMedia-3.0\LibSharedMedia-3.0.lua",
            "AntraktWindowLayers.lua",
        "AntraktFontCatalog.lua",
        "AntraktFontNotice.lua",
        "StatsPro_Fonts.lua",
        "StatsPro_FontsUI.lua",
            "StatsPro_ArchonTargets.lua",
            "StatsPro_Layout.lua",
            "C:\Temp\StatsPro.lua"
        )
        Assert-ThrowsMatch "absolute path rejected" {
            [void](Get-TocRuntimeContract -RepoRoot $root -TocPath (Join-Path $root "StatsPro.toc"))
        } "repo-relative"

        Set-TestToc -Root $root -Refs @(
            "libs\LibStub\LibStub.lua",
            "libs\CallbackHandler-1.0\CallbackHandler-1.0.lua",
            "libs\LibSharedMedia-3.0\LibSharedMedia-3.0.lua",
            "AntraktWindowLayers.lua",
        "AntraktFontCatalog.lua",
        "AntraktFontNotice.lua",
        "StatsPro_Fonts.lua",
        "StatsPro_FontsUI.lua",
            "StatsPro_ArchonTargets.lua",
            "StatsPro_Layout.lua",
            "StatsPro.lua # inline comment"
        )
        Assert-ThrowsMatch "inline comments rejected" {
            [void](Get-TocRuntimeContract -RepoRoot $root -TocPath (Join-Path $root "StatsPro.toc"))
        } "inline comment"

        Set-Content -LiteralPath (Join-Path $root ".pkgmeta") -Value @"
ignore:
  - .github
  - .gitattributes
  - TODO.md
  - CURSEFORGE_DESCRIPTION.md
  - libs/LibStub/tests
  - libs/LibStub/*.toc
  - libs/CallbackHandler-1.0/*.xml
  - libs/LibSharedMedia-3.0/*.xml
"@ -Encoding UTF8
        Assert-RequiredPkgmetaIgnores -Path (Join-Path $root ".pkgmeta")
        Assert-NoRuntimeLibExternals -Path (Join-Path $root ".pkgmeta")
        Assert-StatsProThirdPartyMaterials -Root $root -Requirements $noticeRequirements

        Set-Content -LiteralPath (Join-Path $root ".pkgmeta") -Value @"
ignore:
  - .github
  - .gitattributes
  - libs/LibStub/tests
  - libs/LibStub/*.toc
"@ -Encoding UTF8
        Assert-ThrowsMatch "missing external ignore rejected" {
            Assert-RequiredPkgmetaIgnores -Path (Join-Path $root ".pkgmeta")
        } "LibSharedMedia-3\.0/\*\.xml"

        Set-Content -LiteralPath (Join-Path $root ".pkgmeta") -Value @"
ignore:
  - .github
  - .gitattributes
  - libs/LibStub/tests
  - libs/LibStub/*.toc
  - libs/CallbackHandler-1.0/*.xml
  - libs/LibSharedMedia-3.0/*.xml
externals:
  libs/LibStub:
    url: https://repos.curseforge.com/wow/libstub/trunk
    tag: latest
"@ -Encoding UTF8
        Assert-ThrowsMatch "runtime lib externals rejected" {
            Assert-NoRuntimeLibExternals -Path (Join-Path $root ".pkgmeta")
        } "runtime lib external"

        Remove-Item -LiteralPath (Join-Path $root "THIRD-PARTY-NOTICES.md")
        Assert-ThrowsMatch "missing third-party notices rejected" {
            Assert-StatsProThirdPartyMaterials -Root $root -Requirements $noticeRequirements
        } "THIRD-PARTY-NOTICES"

        $noticeRequirements = @(Write-TestThirdPartyNotices -Root $root)
        Remove-Item -LiteralPath (Join-Path $root "LICENSES\CallbackHandler.txt")
        Assert-ThrowsMatch "missing third-party license rejected" {
            Assert-StatsProThirdPartyMaterials -Root $root -Requirements $noticeRequirements
        } "Missing license text"

        $noticeRequirements = @(Write-TestThirdPartyNotices -Root $root)
        Set-Content -LiteralPath (Join-Path $root "LICENSES\LibSharedMedia.txt") -Value "modified" -Encoding UTF8
        Assert-ThrowsMatch "modified third-party license rejected" {
            Assert-StatsProThirdPartyMaterials -Root $root -Requirements $noticeRequirements
        } "License text.*SHA256"

        $noticeRequirements = @(Write-TestThirdPartyNotices -Root $root)
        Set-Content -LiteralPath (Join-Path $root "libs\CallbackHandler-1.0\CallbackHandler-1.0.lua") -Value "modified" -Encoding UTF8
        Assert-ThrowsMatch "modified runtime library rejected" {
            Assert-StatsProThirdPartyMaterials -Root $root -Requirements $noticeRequirements
        } "runtime library.*SHA256"
    }
    finally {
        if (Test-Path -LiteralPath $root) {
            Remove-Item -LiteralPath $root -Recurse -Force
        }
    }
    Write-Host "Metadata self-test passed."
}

if ($SelfTest) {
    Invoke-SelfTest
    return
}

$RepoRoot = (Resolve-Path -LiteralPath $RepoRoot).Path
Push-Location -LiteralPath $RepoRoot
try {
    $contract = Get-TocRuntimeContract -RepoRoot $RepoRoot -TocPath $TocPath
    if ($ListRuntimeLuaRefs) {
        $contract.RuntimeLuaRefs | ConvertTo-Json -Depth 4 -Compress
        return
    }

    Write-Host "== Metadata =="

    $PkgmetaPath = ".pkgmeta"
    $PackageName = Get-SingleRegexMatch `
        -Path $PkgmetaPath `
        -Pattern "^package-as:\s*(\S+)\s*$" `
        -Description ".pkgmeta package-as"

    if ($PackageName -ne "StatsPro") {
        throw ".pkgmeta package-as is '$PackageName', expected 'StatsPro'."
    }

    $ManualChangelog = Get-SingleRegexMatch `
        -Path $PkgmetaPath `
        -Pattern "^\s*filename:\s*(\S+)\s*$" `
        -Description ".pkgmeta manual changelog filename"
    Assert-PathExists ".pkgmeta manual changelog" $ManualChangelog

    Assert-RequiredPkgmetaIgnores -Path $PkgmetaPath
    Assert-NoRuntimeLibExternals -Path $PkgmetaPath
    Assert-StatsProThirdPartyMaterials -Root $RepoRoot

    $InterfaceText = Get-SingleRegexMatch `
        -Path $contract.TocPath `
        -Pattern "^##\s+Interface:\s*(.+?)\s*$" `
        -Description "TOC Interface"
    $ExpectedInterfaceText = "120107"
    if ($InterfaceText -ne $ExpectedInterfaceText) {
        throw "TOC Interface is '$InterfaceText', expected '$ExpectedInterfaceText'."
    }

    $IconTexture = Get-SingleRegexMatch `
        -Path $contract.TocPath `
        -Pattern "^##\s+IconTexture:\s*(.+?)\s*$" `
        -Description "TOC IconTexture"
    $ExpectedIconPrefix = "Interface\AddOns\$PackageName\"
    if (-not $IconTexture.StartsWith($ExpectedIconPrefix, [System.StringComparison]::OrdinalIgnoreCase)) {
        throw "TOC IconTexture '$IconTexture' must start with '$ExpectedIconPrefix'."
    }
    $LocalIconPath = $IconTexture.Substring($ExpectedIconPrefix.Length)
    $IconRef = Resolve-RepoFileRef -Root $RepoRoot -RelativePath $LocalIconPath -LineNumber 0 -Description "TOC IconTexture target"
    Assert-PathExists "TOC IconTexture target" $IconRef.FullPath

    Assert-TocBrandContract -TocPath $contract.TocPath
    [void](Get-StatsProMarketplaceProjectIdsFromToc -Text ([IO.File]::ReadAllText($contract.TocPath)))
    $foreverTocPath = Join-Path $RepoRoot 'StatsPro_Forever.toc'
    Assert-PathExists 'Forever TOC brand metadata' $foreverTocPath
    Assert-TocBrandContract -TocPath $foreverTocPath
    Assert-RepoForeverRuntimeContract -Root $RepoRoot

    Assert-TocNotesContract -Metadata $contract.Metadata -TocPath $contract.TocPath
    Assert-BugReportTemplateContract -Path (Join-Path $RepoRoot ".github\ISSUE_TEMPLATE\bug_report.md")
    Assert-PublicChangelogContract `
        -ChangelogPath (Join-Path $RepoRoot "CHANGELOG.md") `
        -ReadmePath (Join-Path $RepoRoot "README.md")

    $LegacyCategory = Get-SingleRegexMatch `
        -Path $contract.TocPath `
        -Pattern "^##\s+X-Category:\s*(.+?)\s*$" `
        -Description "TOC X-Category"
    if ($LegacyCategory -ne "Combat") {
        throw "TOC X-Category is '$LegacyCategory', expected 'Combat'."
    }

    Write-Host "Metadata checks passed."
}
finally {
    Pop-Location
}
