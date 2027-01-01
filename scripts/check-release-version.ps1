param(
    [string]$Tag = $env:GITHUB_REF_NAME,
    [switch]$EnforceSemVer,
    [switch]$EnforceSemVerWhenAhead,
    [switch]$AllowSemVerMismatch,
    [switch]$SelfTest,
    [string]$ExportTopChangelogPath,
    [switch]$VerifyPublishedChangelog,
    [string]$Repository = $env:GITHUB_REPOSITORY,
    [string]$RepoRoot = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot ".."))
)

$ErrorActionPreference = "Stop"
. (Join-Path $PSScriptRoot "release-check-contract.ps1")
. (Join-Path $PSScriptRoot "release-tag-contract.ps1")

function Normalize-ReleaseTagName {
    param([string]$Value)

    if ([string]::IsNullOrWhiteSpace($Value)) {
        throw "Missing release tag. Pass -Tag vX.Y.Z or set GITHUB_REF_NAME."
    }
    return ConvertTo-StatsProReleaseTagName -Value $Value -AllowFullRef -AllowBareVersion
}

function Get-ReleaseVersionFromTag {
    param([string]$TagName)

    return (ConvertTo-StatsProReleaseTagParts -Value $TagName).Version
}

function ConvertTo-SemVerParts {
    param([string]$Version)

    $parts = ConvertTo-StatsProReleaseVersionParts -Value $Version
    return @{
        Major = $parts.Major
        Minor = $parts.Minor
        Patch = $parts.Patch
    }
}

function Compare-SemVer {
    param(
        [string]$Left,
        [string]$Right
    )

    $leftParts = ConvertTo-SemVerParts $Left
    $rightParts = ConvertTo-SemVerParts $Right
    foreach ($field in @("Major", "Minor", "Patch")) {
        if ($leftParts[$field] -lt $rightParts[$field]) { return -1 }
        if ($leftParts[$field] -gt $rightParts[$field]) { return 1 }
    }
    return 0
}

function Get-NextSemVer {
    param(
        [string]$PreviousVersion,
        [ValidateSet("major", "minor", "patch")]
        [string]$Bump
    )

    $parts = ConvertTo-SemVerParts $PreviousVersion
    if ($Bump -eq "major") {
        if ($parts.Major -eq [int]::MaxValue) {
            throw "Cannot apply major bump to $PreviousVersion because the major component is already at the supported maximum."
        }
        return "$($parts.Major + 1).0.0"
    }
    if ($Bump -eq "minor") {
        if ($parts.Minor -eq [int]::MaxValue) {
            throw "Cannot apply minor bump to $PreviousVersion because the minor component is already at the supported maximum."
        }
        return "$($parts.Major).$($parts.Minor + 1).0"
    }
    if ($parts.Patch -eq [int]::MaxValue) {
        throw "Cannot apply patch bump to $PreviousVersion because the patch component is already at the supported maximum."
    }
    return "$($parts.Major).$($parts.Minor).$($parts.Patch + 1)"
}

function Get-CommitBump {
    param([string[]]$CommitRecords)

    $hasMinor = $false
    $unknownSubjects = @()
    foreach ($record in $CommitRecords) {
        if ([string]::IsNullOrWhiteSpace($record)) {
            continue
        }
        $parts = $record -split "`n", 2
        $subject = $parts[0].Trim()
        $body = if ($parts.Count -gt 1) { $parts[1] } else { "" }
        if ($subject -match "^[a-z]+(?:\([^)]+\))?!:" -or $body -match "(?m)^BREAKING(?: |-)?CHANGE:") {
            return "major"
        }
        if ($subject -match "^feat(?:\([^)]+\))?:") {
            $hasMinor = $true
            continue
        }
        if ($subject -match "^(fix|perf|refactor|chore|ci|docs|style|test|revert)(?:\([^)]+\))?:") {
            continue
        }
        $unknownSubjects += $subject
    }
    if ($unknownSubjects.Count -gt 0) {
        throw (
            "Cannot derive SemVer bump from non-conventional commit subject(s): " +
            ($unknownSubjects -join "; ") +
            ". Use feat/fix/perf/refactor/chore/ci/docs/style/test/revert or an explicit breaking marker."
        )
    }
    if ($hasMinor) {
        return "minor"
    }
    return "patch"
}

function Assert-AllReleaseTagsCanonical {
    $result = Invoke-Git -Arguments @("tag", "--list", "v*")
    foreach ($tag in $result.Output) {
        $name = $tag.Trim()
        if (-not (Test-StatsProReleaseTag -Value $name)) {
            throw "Repository tag '$name' is not a canonical StatsPro release tag."
        }
    }
}

function Get-LatestReachableReleaseTag {
    param([string]$ExcludeTag)

    Assert-AllReleaseTagsCanonical
    $result = Invoke-Git -Arguments @(
        "tag",
        "--merged",
        "HEAD",
        "--list",
        "v*",
        "--sort=-v:refname"
    )
    $latest = $null
    foreach ($tag in $result.Output) {
        $name = $tag.Trim()
        if (-not (Test-StatsProReleaseTag -Value $name)) {
            throw "Reachable tag '$name' is not a canonical StatsPro release tag."
        }
        if ($null -eq $latest -and $name -cne $ExcludeTag) {
            $latest = $name
        }
    }
    return $latest
}

function Get-CommitRecordsSinceTag {
    param([string]$PreviousTag)

    # Already published to main without a conventional prefix. These classifications
    # cover only the exact reviewed commits. Unknown subjects still fail closed.
    $reviewedTypes = @{
        'a1336ae39e16f58e097aa66188f33d6d808cec27' = 'feat'     # Shared font comparison
        'bdd7ca1d55835de20ee4fbf229d6f61dda5192bb' = 'fix'      # Gear readings during equipment changes
        'fd2fbef66eb12e4d85b0d5b4b7aa56c39b0cc5a8' = 'fix'      # Forever character setup and reset
        '72351e5c2fc8853b8684a3ff5528e9aaaff3e0e8' = 'fix'      # Profile import focus
        '039538f27bbe8c5cdbd6bdf5c103ab3c41d2555d' = 'fix'      # Settings result selection
        'cd6c45196b2a33da766f026c65bf0d7c29ae9844' = 'fix'      # Font notice
        '5f7c271c0b0911c66774f7a5936a2669611d39b5' = 'docs'     # README link
        '08791604bade8c2d1ca1e7ab602a05d76c45213d' = 'feat'     # Shared HUD draft
        'd6b63169362c835faeb0f2ff218f1cc5b2ac7b65' = 'fix'      # Split row drag
        'ab10cf4b808977c05cb5a5f5af67be5f3a4fd498' = 'fix'      # Draft and profile guards
        '39754b7b95fa8747a7f90f0d53264d5037771165' = 'fix'      # Forever regeneration
        '22b58a1fa3b7eb80d49355e264c7deefd61e0918' = 'refactor' # Button state cleanup
        'e177ee5df59360e6d76453bb7d3e63ab6cf5dcea' = 'feat'     # Horizontal sizing and panel dragging
        '9fee40674da156ff730d833d9a77d62143266581' = 'fix'      # Draft rollback and exported colors
        'c099d6f5455d3d5e1e32295d785278d3358d3f0c' = 'fix'      # Late equipment updates
        '4d5b8b3758884add09de41e96302f089080411f2' = 'fix'      # Crit reference comparisons
        'ca0a0dbab1992160af6c0115e5e4c744d646d6d4' = 'fix'      # Preview sizing and repair row reflow
        '6a5e6108174534d8d0d2c678e636c5acba553ed9' = 'fix'      # Legacy profile migration
        '43a5f64c66d7f927f15f1479f4cef3c8d3070895' = 'fix'      # Forever movement and regeneration units
        'c917f345c1a5bc922393ed05603228199bf5906a' = 'fix'      # Color and refresh rate undo
        '02103dcb40766ad95965911c23f44a8e300e671b' = 'fix'      # Retail Crit source selection
        '49e4814f28340b5555390206e3c07f15ab1afe22' = 'fix'      # Profile size and edit rollback
        '2f204112dcfe65da75a9be524af00db6a8385259' = 'fix'      # Crit diagnostics during spec changes
        '4406a897c3076348a33650c337e216b5f4ea3a12' = 'fix'      # Color previews and combat controls
        '03e176a4d2873433e06b6c3374b720e168d819de' = 'fix'      # Profile registry ownership
        '326124e1401a42aaa946a721cb3569d705ee09e0' = 'fix'           # Combat guards for profiles and fonts
        '0b41451e41affec4eb8a6c981b31b63123068447' = 'fix'           # Paused appearance drafts
        '806d4b46b129c6147b51291cbadbadfc24fff2a4' = 'fix'           # Settings actions at login and in combat
        '746addb1f23dcd6892085078e1e00487c68c0008' = 'test'          # Isolated fixture execution
        'd9e538e10c9d2d2c7d7e9add27b3b60cc76307ae' = 'fix'           # Deferred font and diagnostic actions
        '59b5c66e3a3318346638c3c42e3d8036e2767c6b' = 'fix'           # Repair quote after combat
        '50d9d5f4ce86de6c349f1b21d198fa42fea9e814' = 'fix'           # Forever effective-level invalidation
        'd8a2d301004b78f79e45184356439cb7897a4926' = 'fix'           # Retail Critical Strike fallback
        '578d1f1b0664a2e04eaa1d159642f16861326e18' = 'fix'           # Shared gear and repair observations
        '716ced7522aa0002a22628107c144025b8ec650d' = 'fix'           # Split anchors and label alignment
        '926dea19fec660a3f30811a27475dcb89573c7cd' = 'fix'           # Late Retail specialization writes
        '30e963f9c2f39ad8e37516c9c38c7045811a6a1f' = 'fix'           # Bounded specialization retries
        'a283a6a650cf7911fba31a1fbb7a6cb7a7df8da4' = 'fix'           # Draft protection during font activation
        '8e4325410d92f77f4cc205df5285c13e9766d687' = 'fix'           # Restore anchors after previews
        '886cd05640a20292f63b7cd6eadaf00990987819' = 'fix'           # Preserve accepted panel positions
        '2e8c3785b1c95a4041b1c9b54455b399b58cb58b' = 'fix'           # Role choices and late class resolution
        '196d60816cd73fb7b44e1750134bbd76e6a92faa' = 'fix'           # Editable unbound fallback
        '619461305449a688af6d718d3e43252ae99d58be' = 'refactor'      # Explicit anchor guard and raid regression
        '2bdef4cd710d43f434876b8747b01f2d58e3e038' = 'fix'           # Context-specific visibility hints
        '5a40fecad3346d6c87a53a03aba5271fa92a3deb' = 'fix'           # Character-specific reset confirmation
        'ce64978e877f9dfcd996edf92c5d969b2fcc8791' = 'fix'           # Late viewport measurement
        '311f846722d512606ad6cab0bce5a155c1cb06ba' = 'fix'           # Font fallback for multilingual names
        'c184e9a2b08e0c0611de924dc4c189452784762c' = 'fix'           # Font provider arrival and combat exit
        '33b8a54139fa2bf20b499a2f1f5bd485abf9b179' = 'fix'           # Archon legacy difficulty fallback
        '494afc5c7088b832e4ebcb0c9236443dc15c9e02' = 'refactor'      # Translation registration and impact notices
        '03b680cbc9d2ab10b8ad9219cf73bc45febad9b7' = 'fix'           # Forever MP5 in Stats Search
        '171abff9e46ff725f66254572f64445883692c2b' = 'fix'           # Specialization transition consistency
        '25097444fb555acf13d2d661aae7ea699598f35e' = 'refactor'      # Profile rollback and retry handling
        'a9b00aa64518962e8385b12ded11108e57349cb3' = 'fix'           # HUD draft status across Settings tabs
        '6ded9bdefc72e1ed9c3eda2da8a176b96664138d' = 'fix'           # First repair quote through wear retries
        'ddeff8064ab559470dff3e4cd42291505c228fe9' = 'fix'           # Late repair corrections after probe exhaustion
    }
    $separator = [string][char]0x1e
    $result = Invoke-Git -Arguments @(
        "log",
        "--no-merges",
        "--format=%H%n%s%n%b%x1e",
        "$PreviousTag..HEAD"
    )
    $raw = $result.Output -join "`n"
    return @(
        $raw -split [regex]::Escape($separator) |
            ForEach-Object { $_.Trim() } |
            Where-Object { $_ } |
            ForEach-Object {
                $commit, $message = $_ -split "`n", 2
                if ($reviewedTypes.ContainsKey($commit)) {
                    $message = "$($reviewedTypes[$commit]): $message"
                }
                $message
            }
    )
}

function Assert-SemVerMatchesCommits {
    param(
        [string]$CurrentTagName,
        [string]$RequestedVersion,
        [bool]$PermitMismatch
    )

    $previousTag = Get-LatestReachableReleaseTag -ExcludeTag $CurrentTagName
    if (-not $previousTag) {
        Write-Warning "Skipping SemVer-from-commits check: no previous vX.Y.Z tag is reachable from HEAD."
        return
    }

    $commitRecords = Get-CommitRecordsSinceTag -PreviousTag $previousTag
    if ($commitRecords.Count -eq 0) {
        Write-Warning "Skipping SemVer-from-commits check: no commits found after $previousTag."
        return
    }

    $previousVersion = Get-ReleaseVersionFromTag $previousTag
    $requiredBump = Get-CommitBump -CommitRecords $commitRecords
    $expectedVersion = Get-NextSemVer -PreviousVersion $previousVersion -Bump $requiredBump
    if ($RequestedVersion -eq $expectedVersion) {
        Write-Host "SemVer check passed: $previousTag + $requiredBump commits -> $RequestedVersion"
        return
    }

    $message = (
        "Release tag $CurrentTagName requests $RequestedVersion, but commits since " +
        "$previousTag require $requiredBump bump $expectedVersion."
    )
    if ($PermitMismatch) {
        Write-Warning "$message Proceeding only because -AllowSemVerMismatch is set."
        return
    }
    throw "$message Pass -AllowSemVerMismatch only for an intentional exceptional release."
}

function Assert-SemVerWhenAhead {
    param(
        [string]$CurrentTagName,
        [string]$RequestedVersion,
        [bool]$PermitMismatch
    )

    $latestTag = Get-LatestReachableReleaseTag
    if (-not $latestTag) {
        Write-Warning "Skipping prepared-release SemVer check: no vX.Y.Z tag is reachable from HEAD."
        return
    }

    $latestVersion = Get-ReleaseVersionFromTag $latestTag
    $comparison = Compare-SemVer -Left $RequestedVersion -Right $latestVersion
    if ($comparison -lt 0) {
        throw "Release tag $CurrentTagName requests $RequestedVersion, older than latest reachable release tag $latestTag."
    }
    if ($comparison -eq 0) {
        Write-Host "Prepared-release SemVer check skipped: $RequestedVersion equals latest reachable release tag $latestTag."
        return
    }

    Assert-SemVerMatchesCommits `
        -CurrentTagName $CurrentTagName `
        -RequestedVersion $RequestedVersion `
        -PermitMismatch:$PermitMismatch
}

function Get-FirstRegexObject {
    param(
        [string]$Path,
        [string]$Pattern,
        [string]$Description
    )

    $Text = Get-Content -LiteralPath $Path -Raw -Encoding UTF8
    $Match = [regex]::Match($Text, $Pattern, [System.Text.RegularExpressions.RegexOptions]::Multiline)
    if (-not $Match.Success) {
        throw "Missing or malformed $Description in $Path"
    }
    return $Match
}

function Get-ChangelogHeadingPattern {
    $HeadingDash = [regex]::Escape([string][char]0x2014)
    return "^##\s+([0-9]+\.[0-9]+\.[0-9]+)\s+-\s+([0-9]{2}-(?:Jan|Feb|Mar|Apr|May|Jun|Jul|Aug|Sep|Oct|Nov|Dec)-[0-9]{4})\s+$HeadingDash\s+\S.*$"
}

function ConvertFrom-GhSlurpReleasePages {
    param([string]$Json)

    try {
        $parsed = ConvertFrom-Json $Json
    }
    catch {
        throw "GitHub release inventory contained invalid JSON."
    }

    $items = @()
    foreach ($page in @($parsed)) {
        if ($null -eq $page) {
            throw "GitHub release inventory contains a null page."
        }
        if ($null -ne $page.PSObject.Properties["tag_name"]) {
            $items += $page
            continue
        }
        if ($page -isnot [System.Array]) {
            throw "GitHub release inventory contains a malformed page."
        }
        $items += @($page)
    }
    return @($items)
}

function Get-GitHubReleaseInventory {
    param([string]$RepositoryName)

    if ([string]::IsNullOrWhiteSpace($RepositoryName) -or $RepositoryName -notmatch '^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$') {
        throw "Published changelog verification requires a canonical owner/repository name."
    }
    if (-not (Get-Command gh -ErrorAction SilentlyContinue)) {
        throw "Published changelog verification requires GitHub CLI (gh)."
    }

    $previousErrorActionPreference = $ErrorActionPreference
    try {
        $ErrorActionPreference = "Continue"
        $output = @(& gh api --paginate --slurp `
            -H "Accept: application/vnd.github+json" `
            -H "X-GitHub-Api-Version: 2026-03-10" `
            "repos/$RepositoryName/releases?per_page=100" 2>&1)
        $exitCode = $LASTEXITCODE
    }
    finally {
        $ErrorActionPreference = $previousErrorActionPreference
    }
    if ($exitCode -ne 0) {
        throw "Could not fetch the paginated GitHub release inventory for $RepositoryName (gh exit $exitCode)."
    }
    return @(ConvertFrom-GhSlurpReleasePages -Json ($output -join "`n"))
}

function ConvertTo-PublishedReleaseDate {
    param(
        $Value,
        [string]$TagName
    )

    $publishedAt = [DateTimeOffset]::MinValue
    if ($Value -is [DateTimeOffset]) {
        $publishedAt = $Value
    }
    elseif ($Value -is [DateTime]) {
        $publishedAt = [DateTimeOffset]$Value
    }
    elseif (-not [DateTimeOffset]::TryParse(
        [string]$Value,
        [System.Globalization.CultureInfo]::InvariantCulture,
        [System.Globalization.DateTimeStyles]::AllowWhiteSpaces -bor [System.Globalization.DateTimeStyles]::AssumeUniversal,
        [ref]$publishedAt
    )) {
        throw "Published release $TagName has an invalid published_at value."
    }
    return $publishedAt.UtcDateTime.ToString(
        "dd-MMM-yyyy",
        [System.Globalization.CultureInfo]::InvariantCulture)
}

function Assert-PublishedChangelogReleaseParity {
    param(
        [string]$ChangelogText,
        [object[]]$Releases,
        [string]$AllowedUnpublishedTag
    )

    $normalized = ($ChangelogText -replace "`r`n", "`n") -replace "`r", "`n"
    if (-not $normalized.StartsWith("# Changelog`n`n", [System.StringComparison]::Ordinal)) {
        throw "CHANGELOG.md must begin with the canonical changelog heading."
    }

    $headingPattern = Get-ChangelogHeadingPattern
    $allHeadings = @([regex]::Matches($normalized, '(?m)^##(?!#)\s+.*$'))
    $canonicalHeadings = @([regex]::Matches(
        $normalized,
        $headingPattern,
        [System.Text.RegularExpressions.RegexOptions]::Multiline))
    if ($canonicalHeadings.Count -eq 0 -or $canonicalHeadings.Count -ne $allHeadings.Count) {
        throw "CHANGELOG.md contains a missing or malformed release heading."
    }

    $headingByTag = @{}
    $headingRecords = @()
    $previousVersion = $null
    foreach ($heading in $canonicalHeadings) {
        $version = $heading.Groups[1].Value
        $tagName = ConvertTo-StatsProReleaseTagName -Value "v$version"
        if ($headingByTag.ContainsKey($tagName)) {
            throw "CHANGELOG.md contains duplicate release heading $tagName."
        }
        if ($null -ne $previousVersion -and (Compare-SemVer -Left $version -Right $previousVersion) -ne -1) {
            throw "CHANGELOG.md release headings must be unique and strictly descending; found $tagName after v$previousVersion."
        }
        $record = [pscustomobject]@{
            Tag = $tagName
            Version = $version
            Date = $heading.Groups[2].Value
        }
        $headingByTag[$tagName] = $record
        $headingRecords += $record
        $previousVersion = $version
    }

    $allowedTag = $null
    if (-not [string]::IsNullOrWhiteSpace($AllowedUnpublishedTag)) {
        $allowedTag = ConvertTo-StatsProReleaseTagName -Value $AllowedUnpublishedTag
        if ($headingRecords[0].Tag -ne $allowedTag) {
            throw "Allowed unpublished tag $allowedTag must match the top changelog heading $($headingRecords[0].Tag)."
        }
    }

    $publishedByTag = @{}
    foreach ($release in @($Releases)) {
        if ($null -eq $release) {
            throw "GitHub release inventory contains a null release."
        }
        $draftProperty = $release.PSObject.Properties["draft"]
        $prereleaseProperty = $release.PSObject.Properties["prerelease"]
        if ($null -eq $draftProperty -or $draftProperty.Value -isnot [bool] -or
            $null -eq $prereleaseProperty -or $prereleaseProperty.Value -isnot [bool]) {
            throw "GitHub release inventory contains a release with malformed draft/prerelease state."
        }
        if ($draftProperty.Value -or $prereleaseProperty.Value) {
            continue
        }

        $tagProperty = $release.PSObject.Properties["tag_name"]
        $publishedProperty = $release.PSObject.Properties["published_at"]
        if ($null -eq $tagProperty -or $tagProperty.Value -isnot [string] -or
            [string]::IsNullOrWhiteSpace($tagProperty.Value) -or $null -eq $publishedProperty) {
            throw "GitHub release inventory contains malformed published release metadata."
        }
        if ($tagProperty.Value.StartsWith('forever-', [System.StringComparison]::Ordinal)) {
            Assert-StatsProReleaseTag -Value $tagProperty.Value.Substring('forever-'.Length)
            continue
        }
        $tagName = ConvertTo-StatsProReleaseTagName -Value $tagProperty.Value
        if (-not [System.StringComparer]::Ordinal.Equals($tagName, $tagProperty.Value)) {
            throw "Published release tag '$($tagProperty.Value)' is not canonical."
        }
        if ($publishedByTag.ContainsKey($tagName)) {
            throw "GitHub release inventory contains duplicate published release $tagName."
        }
        $publishedByTag[$tagName] = ConvertTo-PublishedReleaseDate `
            -Value $publishedProperty.Value `
            -TagName $tagName
    }
    if ($publishedByTag.Count -eq 0) {
        throw "GitHub release inventory contains no published stable releases."
    }

    foreach ($tagName in $publishedByTag.Keys) {
        if (-not $headingByTag.ContainsKey($tagName)) {
            throw "Published release $tagName has no changelog heading."
        }
    }
    foreach ($record in $headingRecords) {
        if ($publishedByTag.ContainsKey($record.Tag)) {
            $publishedDate = [string]$publishedByTag[$record.Tag]
            if ($record.Date -ne $publishedDate) {
                throw "Changelog heading $($record.Tag) uses $($record.Date), expected published date $publishedDate."
            }
            continue
        }
        if ($record -eq $headingRecords[0] -and $record.Tag -eq $allowedTag) {
            continue
        }
        throw "Unpublished historical changelog heading $($record.Tag) must be reassigned to the recovery release that actually ships it."
    }

    Write-Host "Published changelog parity passed: $($publishedByTag.Count) stable release(s), $($headingRecords.Count) heading(s)."
}

function Get-TopChangelogEntry {
    param([string]$Path)

    $text = Get-Content -LiteralPath $Path -Raw -Encoding UTF8
    $headingMatches = [regex]::Matches(
        $text,
        (Get-ChangelogHeadingPattern),
        [System.Text.RegularExpressions.RegexOptions]::Multiline
    )
    if ($headingMatches.Count -eq 0) {
        throw "Missing top changelog heading in $Path"
    }

    $firstHeading = $headingMatches[0]
    $endIndex = if ($headingMatches.Count -gt 1) { $headingMatches[1].Index } else { $text.Length }
    $prefix = $text.Substring(0, $firstHeading.Index).TrimEnd()
    $entry = $text.Substring($firstHeading.Index, $endIndex - $firstHeading.Index).TrimEnd()
    if (-not [string]::IsNullOrWhiteSpace($prefix)) {
        return "$prefix`n`n$entry`n"
    }
    return "$entry`n"
}

function Export-TopChangelogEntry {
    param(
        [string]$SourcePath,
        [string]$DestinationPath
    )

    if ([string]::IsNullOrWhiteSpace($DestinationPath)) {
        return
    }
    $entry = Get-TopChangelogEntry -Path $SourcePath
    $destinationFullPath = [System.IO.Path]::GetFullPath($DestinationPath)
    [System.IO.File]::WriteAllText($destinationFullPath, $entry, [System.Text.UTF8Encoding]::new($false))
    Write-Host "Exported top changelog entry to $destinationFullPath"
}

function Assert-StatsProFlavorVersions {
    param([string]$Root, [string]$RetailVersion)

    Assert-StatsProReleaseVersion -Value $RetailVersion
    $path = Join-Path $Root 'StatsPro_Forever.toc'
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { return }
    $text = [System.IO.File]::ReadAllText($path)
    $matches = [regex]::Matches($text, '(?m)^##[ \t]+Version:[ \t]*([^\r\n]+)[ \t]*\r?$')
    if ($matches.Count -ne 1 -or [regex]::Matches($text, '(?m)^##[ \t]+Version:').Count -ne 1) {
        throw 'Forever TOC requires exactly one Version directive.'
    }
    $version = $matches[0].Groups[1].Value.Trim()
    Assert-StatsProReleaseVersion -Value $version
}

function Assert-ReleaseVersion {
    param(
        [string]$Root,
        [string]$TagValue,
        [bool]$ShouldEnforceSemVer,
        [bool]$ShouldEnforceSemVerWhenAhead,
        [bool]$PermitSemVerMismatch,
        [string]$ExportTopChangelogPath,
        [bool]$ShouldVerifyPublishedChangelog = $false,
        [string]$RepositoryName = $null
    )

    $TagName = Normalize-ReleaseTagName $TagValue
    $TagVersion = Get-ReleaseVersionFromTag $TagName
    $changelogPath = Join-Path $Root "CHANGELOG.md"

    $TocVersion = Get-SingleRegexMatch `
        -Path (Join-Path $Root "StatsPro.toc") `
        -Pattern "^##\s+Version:\s*([0-9]+\.[0-9]+\.[0-9]+)\s*$" `
        -Description "TOC Version"

    $CurrentRelease = Get-SingleRegexMatch `
        -Path (Join-Path $Root "StatsPro.lua") `
        -Pattern '^\s*local\s+CURRENT_RELEASE\s*=\s*"([0-9]+\.[0-9]+\.[0-9]+)"\s*$' `
        -Description "CURRENT_RELEASE"

    $HeadingPattern = Get-ChangelogHeadingPattern
    $ChangelogHeading = Get-FirstRegexObject `
        -Path $changelogPath `
        -Pattern $HeadingPattern `
        -Description "top changelog heading (`## X.Y.Z - DD-MMM-YYYY [em dash] Title`)"

    $ChangelogVersion = $ChangelogHeading.Groups[1].Value
    $ChangelogDate = $ChangelogHeading.Groups[2].Value
    [void][datetime]::ParseExact(
        $ChangelogDate,
        "dd-MMM-yyyy",
        [System.Globalization.CultureInfo]::InvariantCulture,
        [System.Globalization.DateTimeStyles]::None
    )

    $Errors = @()
    if ($TocVersion -ne $TagVersion) {
        $Errors += "StatsPro.toc ## Version is $TocVersion, expected $TagVersion from tag $TagName."
    }
    if ($CurrentRelease -ne $TagVersion) {
        $Errors += "StatsPro.lua CURRENT_RELEASE is $CurrentRelease, expected $TagVersion from tag $TagName."
    }
    if ($ChangelogVersion -ne $TagVersion) {
        $Errors += "CHANGELOG.md top entry is $ChangelogVersion, expected $TagVersion from tag $TagName."
    }

    if ($Errors.Count -gt 0) {
        throw ($Errors -join "`n")
    }

    Assert-StatsProFlavorVersions -Root $Root -RetailVersion $TocVersion

    if ($ShouldVerifyPublishedChangelog) {
        $releases = @(Get-GitHubReleaseInventory -RepositoryName $RepositoryName)
        $changelogText = Get-Content -LiteralPath $changelogPath -Raw -Encoding UTF8
        Assert-PublishedChangelogReleaseParity `
            -ChangelogText $changelogText `
            -Releases $releases `
            -AllowedUnpublishedTag $TagName
    }

    if ($ShouldEnforceSemVer) {
        Assert-SemVerMatchesCommits `
            -CurrentTagName $TagName `
            -RequestedVersion $TagVersion `
            -PermitMismatch:$PermitSemVerMismatch
    }
    elseif ($ShouldEnforceSemVerWhenAhead) {
        Assert-SemVerWhenAhead `
            -CurrentTagName $TagName `
            -RequestedVersion $TagVersion `
            -PermitMismatch:$PermitSemVerMismatch
    }

    Export-TopChangelogEntry -SourcePath $changelogPath -DestinationPath $ExportTopChangelogPath

    Write-Host "Release version check passed: $TagName -> $TagVersion"
}

function Invoke-SelfTest {
    Assert-StatsProReleaseTagContractSelfTest
    if ((Normalize-ReleaseTagName -Value "refs/tags/v1.2.3") -cne "v1.2.3" -or
        (Normalize-ReleaseTagName -Value "1.2.3") -cne "v1.2.3") {
        throw "Release version tag adapters did not preserve canonical inputs."
    }
    foreach ($invalidTag in @("v01.2.3", "V1.2.3", ("v1.2.3" + [char]10))) {
        Assert-ThrowsMatch "release version rejects noncanonical tag '$invalidTag'" {
            [void](Normalize-ReleaseTagName -Value $invalidTag)
        } "Malformed StatsPro release tag"
    }
    Assert-ThrowsMatch "major bump overflow rejected" {
        [void](Get-NextSemVer -PreviousVersion "2147483647.0.0" -Bump major)
    } "major component.*maximum"
    Assert-ThrowsMatch "minor bump overflow rejected" {
        [void](Get-NextSemVer -PreviousVersion "1.2147483647.0" -Bump minor)
    } "minor component.*maximum"
    Assert-ThrowsMatch "patch bump overflow rejected" {
        [void](Get-NextSemVer -PreviousVersion "1.2.2147483647" -Bump patch)
    } "patch component.*maximum"

    $publishedReleases = @([pscustomobject]@{
        tag_name = "v1.0.0"
        draft = $false
        prerelease = $false
        published_at = "2026-01-01T12:00:00Z"
    })
    $publishedChangelog = "# Changelog`n`n## 1.0.0 - 01-Jan-2026 $([char]0x2014) Initial`n"
    Assert-PublishedChangelogReleaseParity `
        -ChangelogText $publishedChangelog `
        -Releases $publishedReleases `
        -AllowedUnpublishedTag "v1.0.0"

    $reassignedRecoveryChangelog = "# Changelog`n`n## 1.0.2 - 03-Jan-2026 $([char]0x2014) Recovery`n`n## 1.0.0 - 01-Jan-2026 $([char]0x2014) Initial`n"
    Assert-PublishedChangelogReleaseParity `
        -ChangelogText $reassignedRecoveryChangelog `
        -Releases $publishedReleases `
        -AllowedUnpublishedTag "v1.0.2"

    $duplicatedFailedHeading = "# Changelog`n`n## 1.0.2 - 03-Jan-2026 $([char]0x2014) Recovery`n`n## 1.0.1 - 02-Jan-2026 $([char]0x2014) Failed`n`n## 1.0.0 - 01-Jan-2026 $([char]0x2014) Initial`n"
    Assert-ThrowsMatch "failed prepared heading must be reassigned instead of duplicated" {
        Assert-PublishedChangelogReleaseParity `
            -ChangelogText $duplicatedFailedHeading `
            -Releases $publishedReleases `
            -AllowedUnpublishedTag "v1.0.2"
    } "unpublished historical changelog heading.*v1\.0\.1"

    $draftState = @($publishedReleases) + [pscustomobject]@{
        tag_name = "v1.0.1"
        draft = $true
        prerelease = $false
        published_at = $null
    }
    Assert-ThrowsMatch "draft release does not legitimize a changelog heading" {
        Assert-PublishedChangelogReleaseParity `
            -ChangelogText $duplicatedFailedHeading `
            -Releases $draftState `
            -AllowedUnpublishedTag "v1.0.2"
    } "unpublished historical changelog heading.*v1\.0\.1"

    $missingHeadingState = @($publishedReleases) + [pscustomobject]@{
        tag_name = "v0.9.0"
        draft = $false
        prerelease = $false
        published_at = "2025-12-31T12:00:00Z"
    }
    Assert-ThrowsMatch "published release without changelog heading rejected" {
        Assert-PublishedChangelogReleaseParity `
            -ChangelogText $publishedChangelog `
            -Releases $missingHeadingState `
            -AllowedUnpublishedTag "v1.0.0"
    } "published release.*v0\.9\.0.*has no changelog heading"

    $wrongDateChangelog = $publishedChangelog.Replace("01-Jan-2026", "02-Jan-2026")
    Assert-ThrowsMatch "published release date mismatch rejected" {
        Assert-PublishedChangelogReleaseParity `
            -ChangelogText $wrongDateChangelog `
            -Releases $publishedReleases `
            -AllowedUnpublishedTag "v1.0.0"
    } "v1\.0\.0.*02-Jan-2026.*01-Jan-2026"

    $ignoredNonStableState = @($publishedReleases) + @(
        [pscustomobject]@{ tag_name = "v1.0.1"; draft = $true; prerelease = $false; published_at = $null },
        [pscustomobject]@{ tag_name = "v1.1.0"; draft = $false; prerelease = $true; published_at = "2026-01-04T12:00:00Z" },
        [pscustomobject]@{ tag_name = "forever-v1.2.0"; draft = $false; prerelease = $false; published_at = "2026-01-04T12:00:00Z" }
    )
    Assert-PublishedChangelogReleaseParity `
        -ChangelogText $publishedChangelog `
        -Releases $ignoredNonStableState `
        -AllowedUnpublishedTag "v1.0.0"

    Assert-ThrowsMatch "duplicate published release rejected" {
        Assert-PublishedChangelogReleaseParity `
            -ChangelogText $publishedChangelog `
            -Releases (@($publishedReleases) + @($publishedReleases)) `
            -AllowedUnpublishedTag "v1.0.0"
    } "duplicate published release v1\.0\.0"

    $stringDraftState = @([pscustomobject]@{
        tag_name = "v1.0.0"
        draft = "false"
        prerelease = $false
        published_at = "2026-01-01T12:00:00Z"
    })
    Assert-ThrowsMatch "non-boolean release state rejected" {
        Assert-PublishedChangelogReleaseParity `
            -ChangelogText $publishedChangelog `
            -Releases $stringDraftState `
            -AllowedUnpublishedTag "v1.0.0"
    } "malformed draft/prerelease state"

    $duplicateHeadingChangelog = $publishedChangelog + "`n## 1.0.0 - 01-Jan-2026 $([char]0x2014) Duplicate`n"
    Assert-ThrowsMatch "duplicate changelog heading rejected" {
        Assert-PublishedChangelogReleaseParity `
            -ChangelogText $duplicateHeadingChangelog `
            -Releases $publishedReleases `
            -AllowedUnpublishedTag "v1.0.0"
    } "duplicate release heading v1\.0\.0"

    $ascendingChangelog = "# Changelog`n`n## 1.0.0 - 01-Jan-2026 $([char]0x2014) Initial`n`n## 1.0.1 - 02-Jan-2026 $([char]0x2014) Later`n"
    Assert-ThrowsMatch "non-descending changelog rejected" {
        Assert-PublishedChangelogReleaseParity `
            -ChangelogText $ascendingChangelog `
            -Releases $publishedReleases `
            -AllowedUnpublishedTag "v1.0.0"
    } "strictly descending"

    $pageOne = @(1..100 | ForEach-Object { [pscustomobject]@{ tag_name = "v1.0.$_" } })
    $pageTwo = @([pscustomobject]@{ tag_name = "v1.1.0" })
    $pageList = [System.Collections.Generic.List[object]]::new()
    $pageList.Add($pageOne)
    $pageList.Add($pageTwo)
    $slurpJson = ConvertTo-Json -InputObject $pageList.ToArray() -Depth 4 -Compress
    $slurpReleases = @(ConvertFrom-GhSlurpReleasePages -Json $slurpJson)
    if ($slurpReleases.Count -ne 101) {
        throw "Paginated GitHub release inventory must retain every page; expected 101 releases, got $($slurpReleases.Count)."
    }

    $root = Join-Path ([System.IO.Path]::GetTempPath()) ("statspro-version-[literal]-" + [System.Guid]::NewGuid().ToString("N"))
    New-Item -ItemType Directory -Path $root | Out-Null
    Push-Location -LiteralPath $root
    try {
        $flavorRoot = Join-Path $root 'flavor-fixtures'
        New-Item -ItemType Directory -Path $flavorRoot | Out-Null
        Assert-StatsProFlavorVersions -Root $flavorRoot -RetailVersion '1.2.3'
        $flavorToc = Join-Path $flavorRoot 'StatsPro_Forever.toc'
        # Independent beta tags can advance Forever beyond the stable Retail version.
        foreach ($version in @('1.2.2', '1.2.3', '1.2.4')) {
            [System.IO.File]::WriteAllText($flavorToc, "## Version: $version`n")
            Assert-StatsProFlavorVersions -Root $flavorRoot -RetailVersion '1.2.3'
        }
        [System.IO.File]::WriteAllText($flavorToc, "## Version: 1.18.3`n")
        Assert-StatsProFlavorVersions -Root $flavorRoot -RetailVersion '1.18.2'
        foreach ($bad in @('01.2.3', '1.2.3-beta', '2147483648.0.0')) {
            [System.IO.File]::WriteAllText($flavorToc, "## Version: $bad`n")
            Assert-ThrowsMatch 'Forever noncanonical version rejected' {
                Assert-StatsProFlavorVersions -Root $flavorRoot -RetailVersion '1.2.3'
            } 'Malformed|supported range'
        }
        [System.IO.File]::WriteAllText($flavorToc, "## Version: 1.2.3`n## Version: 1.2.3`n")
        Assert-ThrowsMatch 'Forever duplicate Version rejected' {
            Assert-StatsProFlavorVersions -Root $flavorRoot -RetailVersion '1.2.3'
        } 'exactly one'
        [System.IO.File]::WriteAllText($flavorToc, "## Version: 1.2.3`n## Version:`n")
        Assert-ThrowsMatch 'Forever empty duplicate Version rejected' {
            Assert-StatsProFlavorVersions -Root $flavorRoot -RetailVersion '1.2.3'
        } 'exactly one'
        Remove-Item -LiteralPath $flavorToc
        [void](Invoke-Git -Arguments @("init"))
        [void](Invoke-Git -Arguments @("config", "user.email", "statspro-tests@example.invalid"))
        [void](Invoke-Git -Arguments @("config", "user.name", "StatsPro Tests"))

        Set-Content -LiteralPath (Join-Path $root "StatsPro.toc") -Value "## Version: 1.0.0" -Encoding UTF8
        Set-Content -LiteralPath (Join-Path $root "StatsPro.lua") -Value 'local CURRENT_RELEASE = "1.0.0"' -Encoding UTF8
        Set-Content -LiteralPath (Join-Path $root "CHANGELOG.md") -Value "# Changelog`n`n## 1.0.0 - 01-Jan-2026 $([char]0x2014) Initial`n" -Encoding UTF8
        [void](Invoke-Git -Arguments @("add", "."))
        [void](Invoke-Git -Arguments @("commit", "-m", "chore: initial release"))
        [void](Invoke-Git -Arguments @("tag", "v1.0.0"))
        if ((Get-LatestReachableReleaseTag) -cne "v1.0.0" -or
            $null -ne (Get-LatestReachableReleaseTag -ExcludeTag "v1.0.0")) {
            throw "Release tag discovery must honor the optional exclusion."
        }

        Set-Content -LiteralPath (Join-Path $root "StatsPro.toc") -Value "## Version: 1.0.1" -Encoding UTF8
        Set-Content -LiteralPath (Join-Path $root "StatsPro.lua") -Value 'local CURRENT_RELEASE = "1.0.1"' -Encoding UTF8
        Set-Content -LiteralPath (Join-Path $root "CHANGELOG.md") -Value "# Changelog`n`n## 1.0.1 - 02-Jan-2026 $([char]0x2014) Fix`n`n### Fixed`n`n- Release gate regression.`n`n## 1.0.0 - 01-Jan-2026 $([char]0x2014) Initial`n" -Encoding UTF8
        [void](Invoke-Git -Arguments @("add", "."))
        [void](Invoke-Git -Arguments @("commit", "-m", "fix: repair release gate"))
        $fixtureTree = (Invoke-Git -Arguments @("write-tree")).Output[0]
        $unreachableCommit = (Invoke-Git -Arguments @("commit-tree", $fixtureTree, "-m", "unreachable invalid-tag fixture")).Output[0]
        [void](Invoke-Git -Arguments @("tag", "v01.0.0", $unreachableCommit))
        Assert-ThrowsMatch "previous release discovery rejects noncanonical unreachable tag" {
            [void](Get-LatestReachableReleaseTag -ExcludeTag "v1.0.1")
        } "not a canonical StatsPro release tag"
        Assert-ThrowsMatch "latest release discovery rejects noncanonical unreachable tag" {
            [void](Get-LatestReachableReleaseTag)
        } "not a canonical StatsPro release tag"
        [void](Invoke-Git -Arguments @("tag", "-d", "v01.0.0"))
        $topChangelogPath = Join-Path $root "TOP-CHANGELOG.md"
        & $PSCommandPath -RepoRoot $root -Tag "v1.0.1" -EnforceSemVerWhenAhead -ExportTopChangelogPath $topChangelogPath
        $topChangelog = Get-Content -LiteralPath $topChangelogPath -Raw -Encoding UTF8
        if (-not $topChangelog.StartsWith("# Changelog`n`n## 1.0.1 - 02-Jan-2026 $([char]0x2014) Fix")) {
            throw "exported top changelog must preserve the H1 and current release heading, got: $topChangelog"
        }
        $topHeadingPattern = "(?m)^##\s+$((Get-StatsProReleaseTagContract).VersionPattern)\s+-\s+"
        if ([regex]::Matches($topChangelog, $topHeadingPattern).Count -ne 1) {
            throw "exported top changelog must contain exactly one version heading, got: $topChangelog"
        }
        Assert-ReleaseVersion -Root $root -TagValue "v1.0.1" -ShouldEnforceSemVer:$true -PermitSemVerMismatch:$false

        Set-Content -LiteralPath (Join-Path $root "StatsPro.toc") -Value "## Version: 1.1.0" -Encoding UTF8
        Set-Content -LiteralPath (Join-Path $root "StatsPro.lua") -Value 'local CURRENT_RELEASE = "1.1.0"' -Encoding UTF8
        Set-Content -LiteralPath (Join-Path $root "CHANGELOG.md") -Value "# Changelog`n`n## 1.1.0 - 03-Jan-2026 $([char]0x2014) Feature`n" -Encoding UTF8
        Assert-ThrowsMatch "patch commit cannot release minor without override" {
            Assert-ReleaseVersion -Root $root -TagValue "v1.1.0" -ShouldEnforceSemVer:$true -PermitSemVerMismatch:$false
        } "require patch bump 1\.0\.1"
        Assert-ThrowsMatch "when-ahead rejects wrong prepared minor bump" {
            Assert-ReleaseVersion -Root $root -TagValue "v1.1.0" -ShouldEnforceSemVer:$false -ShouldEnforceSemVerWhenAhead:$true -PermitSemVerMismatch:$false
        } "require patch bump 1\.0\.1"
        Assert-ReleaseVersion -Root $root -TagValue "v1.1.0" -ShouldEnforceSemVer:$true -PermitSemVerMismatch:$true

        [void](Invoke-Git -Arguments @("commit", "-am", "feat: add target panel"))
        Assert-ReleaseVersion -Root $root -TagValue "refs/tags/v1.1.0" -ShouldEnforceSemVer:$true -PermitSemVerMismatch:$false
        [void](Invoke-Git -Arguments @("tag", "v1.1.0"))

        Set-Content -LiteralPath (Join-Path $root "notes.txt") -Value "unreleased follow-up" -Encoding UTF8
        [void](Invoke-Git -Arguments @("add", "notes.txt"))
        [void](Invoke-Git -Arguments @("commit", "-m", "fix: unreleased follow-up"))
        Assert-ReleaseVersion -Root $root -TagValue "v1.1.0" -ShouldEnforceSemVer:$false -ShouldEnforceSemVerWhenAhead:$true -PermitSemVerMismatch:$false

        Set-Content -LiteralPath (Join-Path $root "StatsPro.toc") -Value "## Version: 1.0.9" -Encoding UTF8
        Set-Content -LiteralPath (Join-Path $root "StatsPro.lua") -Value 'local CURRENT_RELEASE = "1.0.9"' -Encoding UTF8
        Set-Content -LiteralPath (Join-Path $root "CHANGELOG.md") -Value "# Changelog`n`n## 1.0.9 - 04-Jan-2026 $([char]0x2014) Regression`n" -Encoding UTF8
        Assert-ThrowsMatch "when-ahead rejects version behind latest tag" {
            Assert-ReleaseVersion -Root $root -TagValue "v1.0.9" -ShouldEnforceSemVer:$false -ShouldEnforceSemVerWhenAhead:$true -PermitSemVerMismatch:$false
        } "older than latest reachable release tag v1\.1\.0"

        Set-Content -LiteralPath (Join-Path $root "StatsPro.toc") -Value "## Version: 2.0.0" -Encoding UTF8
        Set-Content -LiteralPath (Join-Path $root "StatsPro.lua") -Value 'local CURRENT_RELEASE = "2.0.0"' -Encoding UTF8
        Set-Content -LiteralPath (Join-Path $root "CHANGELOG.md") -Value "# Changelog`n`n## 2.0.0 - 05-Jan-2026 $([char]0x2014) Breaking`n" -Encoding UTF8
        [void](Invoke-Git -Arguments @("add", "."))
        [void](Invoke-Git -Arguments @("commit", "-m", "fix!: change saved variables contract"))
        Assert-ReleaseVersion -Root $root -TagValue "v2.0.0" -ShouldEnforceSemVer:$true -PermitSemVerMismatch:$false

        Assert-ThrowsMatch "unknown conventional prefix rejected" {
            Get-CommitBump -CommitRecords @("misc: unclear release impact")
        } "Cannot derive SemVer"
        $ciBump = Get-CommitBump -CommitRecords @("ci: update workflow action")
        if ($ciBump -ne "patch") {
            throw "ci prefix should require patch bump, got $ciBump."
        }
        $revertBump = Get-CommitBump -CommitRecords @("revert(config): remove a feature safely")
        if ($revertBump -ne "patch") {
            throw "revert prefix should require patch bump, got $revertBump."
        }
    }
    finally {
        Pop-Location
        if (Test-Path -LiteralPath $root) {
            Remove-Item -LiteralPath $root -Recurse -Force
        }
    }
    Write-Host "Release version self-test passed."
}

if ($SelfTest) {
    Invoke-SelfTest
    return
}

$RepoRoot = (Resolve-Path -LiteralPath $RepoRoot).Path
Push-Location -LiteralPath $RepoRoot
try {
    Assert-ReleaseVersion `
        -Root $RepoRoot `
        -TagValue $Tag `
        -ShouldEnforceSemVer:$EnforceSemVer.IsPresent `
        -ShouldEnforceSemVerWhenAhead:$EnforceSemVerWhenAhead.IsPresent `
        -PermitSemVerMismatch:$AllowSemVerMismatch.IsPresent `
        -ExportTopChangelogPath $ExportTopChangelogPath `
        -ShouldVerifyPublishedChangelog:$VerifyPublishedChangelog.IsPresent `
        -RepositoryName $Repository
}
finally {
    Pop-Location
}
