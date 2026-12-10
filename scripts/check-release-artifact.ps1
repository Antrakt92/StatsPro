param(
    [string]$ZipPath,
    [string]$ForeverArchivePath,
    [switch]$RequireSelectedFlavors,
    [string]$ReleaseJsonPath,
    [string]$ExpectedTag,
    [string]$PackagerProjectVersion,
    [string]$SourceRoot = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot "..")),
    [int]$ArchonMaxAgeDays = 3,
    [string]$ToolLockPath = (Join-Path $PSScriptRoot "tool-version-locks.json"),
    [switch]$EnforceToolLocks,
    [switch]$RequireExactPackagerProjectVersion,
    [switch]$PackageOnly,
    [switch]$WithReleaseJson,
    [switch]$WriteReleaseJson,
    [switch]$SelfTest
)

$ErrorActionPreference = "Stop"

. (Join-Path $PSScriptRoot "release-check-contract.ps1")
. (Join-Path $PSScriptRoot "tool-version-locks.ps1")
. (Join-Path $PSScriptRoot "third-party-contract.ps1")
. (Join-Path $PSScriptRoot "release-tag-contract.ps1")
. (Join-Path $PSScriptRoot "saved-variables-contract.ps1")
. (Join-Path $PSScriptRoot "flavor-release-contract.ps1")

function Invoke-NativeCapture {
    param(
        [string]$FilePath,
        [string[]]$Arguments = @()
    )

    $previousErrorActionPreference = $ErrorActionPreference
    try {
        $ErrorActionPreference = "Continue"
        $output = @(& $FilePath @Arguments 2>&1)
        $exitCode = $LASTEXITCODE
    }
    finally {
        $ErrorActionPreference = $previousErrorActionPreference
    }
    return @{
        ExitCode = $exitCode
        Output   = $output
    }
}

function Normalize-StatsProZipEntryPath {
    param([string]$Entry)

    if ([string]::IsNullOrWhiteSpace($Entry)) {
        throw "Package contains an empty entry path."
    }
    $path = $Entry -replace "\\", "/"
    if ($path -cne $path.Trim()) {
        throw "Package contains an entry path with leading or trailing whitespace: '$Entry'."
    }
    if ($path.StartsWith("/") -or $path -match "^[A-Za-z]:/" -or $path -match "(^|/)\.\.(/|$)") {
        throw "Package contains unsafe entry path '$Entry'."
    }
    $pathWithoutTrailingSlash = if ($path.EndsWith("/")) { $path.Substring(0, $path.Length - 1) } else { $path }
    if ([string]::IsNullOrWhiteSpace($pathWithoutTrailingSlash)) {
        throw "Package contains an empty entry path."
    }
    foreach ($segment in $pathWithoutTrailingSlash.Split([char[]]@('/'), [System.StringSplitOptions]::None)) {
        if ([string]::IsNullOrEmpty($segment) -or $segment -eq "." -or $segment -eq "..") {
            throw "Package contains unsafe entry path '$Entry'."
        }
    }
    return $path
}

function Get-ZipEntries {
    param([string]$Path)

    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $archive = [System.IO.Compression.ZipFile]::OpenRead($Path)
    try {
        foreach ($entry in $archive.Entries) {
            $isDirectory = $entry.FullName.EndsWith('/') -or $entry.FullName.EndsWith('\')
            $unixType = ($entry.ExternalAttributes -shr 16) -band 0xF000
            $expectedUnixType = if ($isDirectory) { 0x4000 } else { 0x8000 }
            # Platform-neutral archives may omit the Unix type. DOS reparse
            # points and directories without slash are never ordinary files.
            if (($entry.ExternalAttributes -band 0x0400) -or
                (-not $isDirectory -and ($entry.ExternalAttributes -band 0x0010)) -or
                ($unixType -ne 0 -and $unixType -ne $expectedUnixType)) {
                throw "Package contains unsupported ZIP entry type $($entry.FullName)."
            }
            if ($isDirectory -and $entry.Length -ne 0) {
                throw "Package contains directory entry with file data $($entry.FullName)."
            }
            $entry.FullName
        }
    }
    finally {
        $archive.Dispose()
    }
}

function Get-StatsProPackageFileContract {
    $licenseFiles = @(
        Get-StatsProThirdPartyContract |
            Where-Object { -not [string]::IsNullOrWhiteSpace($_.LicenseFile) } |
            ForEach-Object { "StatsPro/$($_.LicenseFile)" }
    )
    $requiredFiles = @(
        "StatsPro/CHANGELOG.md",
        "StatsPro/LICENSE",
        "StatsPro/THIRD-PARTY-NOTICES.md"
    ) + $licenseFiles + @(
        "StatsPro/StatsPro.toc",
        "StatsPro/StatsPro.lua",
        "StatsPro/AntraktWindowLayers.lua",
        "StatsPro/AntraktFontCatalog.lua",
        "StatsPro/AntraktFontNotice.lua",
        "StatsPro/StatsPro_FontsUI.lua",
        "StatsPro/StatsPro_Fonts.lua",
        "StatsPro/StatsPro_ArchonTargets.lua",
        "StatsPro/textures/logo.png",
        "StatsPro/textures/font-star-filled.tga",
        "StatsPro/textures/font-star-outline.tga",
        "StatsPro/libs/LibStub/LibStub.lua",
        "StatsPro/libs/CallbackHandler-1.0/CallbackHandler-1.0.lua",
        "StatsPro/libs/LibSharedMedia-3.0/LibSharedMedia-3.0.lua"
    )
    $requiredFiles += @(Get-StatsProBundledFontFiles | ForEach-Object { "StatsPro/$_" })
    $binaryFiles = @($requiredFiles | Where-Object { $_ -match '\.(png|tga|ttf|otf)$' })
    $textFiles = @($requiredFiles | Where-Object { $_ -notin $binaryFiles })
    return [pscustomobject]@{
        RequiredFiles = $requiredFiles
        AllowedFiles  = $requiredFiles
        TextFiles     = $textFiles
        SourceSubstitutions = @(
            # SYNC: This is the executable build discriminator consumed by StatsPro.lua.
            [pscustomobject]@{
                Path          = "StatsPro/StatsPro.lua"
                Token         = "@project-version@"
                ExpectedCount = 1
            }
        )
    }
}

function Assert-StatsProPackageEntries {
    param([string[]]$Entries)

    $normalized = @($Entries | ForEach-Object { Normalize-StatsProZipEntryPath $_ })
    if ($normalized.Count -eq 0) {
        throw "Package contains no entries."
    }

    $roots = @($normalized | ForEach-Object { ($_ -split "/", 2)[0] } | Sort-Object -Unique)
    if ($roots.Count -ne 1 -or $roots[0] -ne "StatsPro") {
        throw "Package must contain exactly one root directory named StatsPro. Found: $($roots -join ', ')"
    }

    $fileEntries = @($normalized | Where-Object { -not $_.EndsWith("/") })
    $fileSet = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
    foreach ($entry in $fileEntries) {
        if (-not $fileSet.Add($entry)) {
            throw "Package contains duplicate file entry $entry."
        }
    }

    $contract = Get-StatsProPackageFileContract
    foreach ($required in $contract.RequiredFiles) {
        if (-not $fileSet.Contains($required)) {
            throw "Package is missing required file $required."
        }
    }

    $allowedFiles = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
    $allowedDirs = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
    foreach ($allowed in $contract.AllowedFiles) {
        [void]$allowedFiles.Add($allowed)
        $parentEnd = $allowed.LastIndexOf('/')
        while ($parentEnd -gt 0) {
            [void]$allowedDirs.Add($allowed.Substring(0, $parentEnd + 1))
            $parentEnd = $allowed.LastIndexOf('/', $parentEnd - 1)
        }
    }
    $seenDirs = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
    foreach ($entry in $normalized | Where-Object { $_.EndsWith("/") }) {
        if (-not $allowedDirs.Contains($entry)) {
            throw "Package contains unexpected packaged directory $entry."
        }
        if (-not $seenDirs.Add($entry)) {
            throw "Package contains duplicate directory entry $entry."
        }
    }
    foreach ($entry in $fileEntries) {
        if (-not $allowedFiles.Contains($entry)) {
            if ($entry.StartsWith("StatsPro/libs/", [System.StringComparison]::Ordinal)) {
                throw "Package contains unexpected packaged lib file $entry."
            }
            throw "Package contains unexpected packaged file $entry."
        }
    }
}

function Expand-StatsProPackageToTemp {
    param([string]$Path)

    $tempDir = Join-Path ([System.IO.Path]::GetTempPath()) ("statspro-package-" + [System.Guid]::NewGuid().ToString("N"))
    New-Item -ItemType Directory -Path $tempDir | Out-Null
    try {
        Expand-Archive -LiteralPath $Path -DestinationPath $tempDir -Force
        $packageRoot = Join-Path $tempDir "StatsPro"
        if (-not (Test-Path -LiteralPath $packageRoot -PathType Container)) {
            throw "Expanded package is missing StatsPro root directory."
        }
        return [pscustomobject]@{
            TempDir     = $tempDir
            PackageRoot = $packageRoot
        }
    }
    catch {
        if (Test-Path -LiteralPath $tempDir) {
            Remove-Item -LiteralPath $tempDir -Recurse -Force -ErrorAction SilentlyContinue
        }
        throw
    }
}

function Get-TocInterfaceValues {
    param([string]$TocPath)

    $tocText = Get-Content -LiteralPath $TocPath -Raw -Encoding UTF8
    $interfaceText = Get-SingleRegexMatchFromText -Text $tocText -Pattern "^##\s+Interface:\s*(.+?)\s*$" -Description "TOC Interface"
    $interfaces = @($interfaceText -split "," | ForEach-Object { $_.Trim() } | Where-Object { $_ -ne "" })
    if ($interfaces.Count -eq 0) {
        throw "TOC Interface contains no values."
    }
    foreach ($interface in $interfaces) {
        if ($interface -notmatch "^\d+$") {
            throw "TOC Interface value '$interface' is not numeric."
        }
    }
    return @($interfaces | ForEach-Object { [int]$_ })
}

function Assert-PackagedStatsProVersionMetadata {
    param(
        [string]$PackageRoot,
        [string]$ExpectedTag,
        [string]$PackagerProjectVersion
    )

    Assert-StatsProReleaseTag -Value $ExpectedTag
    Assert-PackagerProjectVersion $PackagerProjectVersion
    $expectedVersion = $ExpectedTag.Substring(1)
    $tocPath = Join-Path $PackageRoot "StatsPro.toc"
    $luaPath = Join-Path $PackageRoot "StatsPro.lua"
    $tocText = Get-Content -LiteralPath $tocPath -Raw -Encoding UTF8
    $luaText = Get-Content -LiteralPath $luaPath -Raw -Encoding UTF8

    $tocVersion = Get-SingleRegexMatchFromText -Text $tocText -Pattern "^##\s+Version:\s*([0-9]+\.[0-9]+\.[0-9]+)\s*$" -Description "TOC Version"
    if ($tocVersion -ne $expectedVersion) {
        throw "Packaged TOC Version is $tocVersion, expected $expectedVersion."
    }

    $currentRelease = Get-SingleRegexMatchFromText -Text $luaText -Pattern 'CURRENT_RELEASE\s*=\s*"([0-9]+\.[0-9]+\.[0-9]+)"' -Description "StatsPro.lua CURRENT_RELEASE"
    if ($currentRelease -ne $expectedVersion) {
        throw "Packaged CURRENT_RELEASE is $currentRelease, expected $expectedVersion."
    }

    $packagedBuildVersion = Get-SingleRegexMatchFromText -Text $luaText `
        -Pattern '^local\s+ADDON_VERSION\s*=\s*addon\.ResolveAddonVersion\("([^"]+)",' `
        -Description "StatsPro.lua executable Packager project version"
    if ($packagedBuildVersion -ne $PackagerProjectVersion) {
        throw "Packaged executable Packager project version is $packagedBuildVersion, expected $PackagerProjectVersion."
    }
    if ($luaText.Contains("@project-version@")) {
        throw "Packaged StatsPro.lua still contains an unresolved project-version token."
    }

    return [pscustomobject]@{
        Version    = $expectedVersion
        Interfaces = @(Get-TocInterfaceValues -TocPath $tocPath)
    }
}

function Assert-PackagerProjectVersion {
    param([string]$Value)

    Assert-StatsProPackagerProjectVersion -Value $Value
}

function ConvertTo-StatsProNormalizedText {
    param(
        [string]$Path,
        [string]$ContractPath
    )

    $utf8 = [System.Text.UTF8Encoding]::new($false, $true)
    try {
        $text = $utf8.GetString([System.IO.File]::ReadAllBytes($Path))
    }
    catch {
        throw "Package source-fidelity text file $ContractPath is not valid UTF-8: $($_.Exception.Message)"
    }
    if ($ContractPath -eq "StatsPro/StatsPro.toc" -and $text.Length -gt 0 -and $text[0] -eq [char]0xFEFF) {
        $text = $text.Substring(1)
    }
    return (($text -replace "`r`n", "`n") -replace "`r", "`n")
}

function ConvertTo-StatsProExpectedPackagedText {
    param(
        [string]$SourceText,
        [string]$ContractPath,
        [string]$ProjectVersion,
        [object]$Contract = (Get-StatsProPackageFileContract)
    )

    $expectedText = $SourceText
    foreach ($substitution in @($Contract.SourceSubstitutions | Where-Object { $_.Path -eq $ContractPath })) {
        $parts = $expectedText.Split([string[]]@($substitution.Token), [System.StringSplitOptions]::None)
        $count = $parts.Length - 1
        if ($count -ne $substitution.ExpectedCount) {
            throw "Package source-fidelity contract expected $($substitution.ExpectedCount) '$($substitution.Token)' token(s) in $ContractPath, found $count."
        }
        $expectedText = $expectedText.Replace($substitution.Token, $ProjectVersion)
    }
    return $expectedText
}

function Get-StatsProTopChangelogEntryFromText {
    param([string]$Text)

    # Reproduce the legacy truncated archive for the source-fidelity regression.
    $headingDash = [regex]::Escape([string][char]0x2014)
    $headingPattern = "^##\s+([0-9]+\.[0-9]+\.[0-9]+)\s+-\s+([0-9]{2}-(?:Jan|Feb|Mar|Apr|May|Jun|Jul|Aug|Sep|Oct|Nov|Dec)-[0-9]{4})\s+$headingDash\s+\S.*$"
    $headingMatches = [regex]::Matches($Text, $headingPattern, [System.Text.RegularExpressions.RegexOptions]::Multiline)
    if ($headingMatches.Count -eq 0) {
        throw "Package source-fidelity changelog has no release heading."
    }
    $firstHeading = $headingMatches[0]
    $endIndex = if ($headingMatches.Count -gt 1) { $headingMatches[1].Index } else { $Text.Length }
    $prefix = $Text.Substring(0, $firstHeading.Index).TrimEnd()
    $entry = $Text.Substring($firstHeading.Index, $endIndex - $firstHeading.Index).TrimEnd()
    if (-not [string]::IsNullOrWhiteSpace($prefix)) {
        return "$prefix`n`n$entry`n"
    }
    return "$entry`n"
}

function Get-StatsProBytesSha256 {
    param([byte[]]$Bytes)

    $sha = [System.Security.Cryptography.SHA256]::Create()
    try {
        return [System.BitConverter]::ToString($sha.ComputeHash($Bytes)).Replace("-", "")
    }
    finally {
        $sha.Dispose()
    }
}

function Get-StatsProTextSha256 {
    param([string]$Text)

    return Get-StatsProBytesSha256 -Bytes ([System.Text.Encoding]::UTF8.GetBytes($Text))
}

function Sort-StatsProOrdinalStrings {
    param([string[]]$Values)

    $copy = [string[]]@($Values)
    [System.Array]::Sort($copy, [System.StringComparer]::Ordinal)
    return $copy
}

function Assert-StatsProOrdinalPathSet {
    param(
        [string[]]$Expected,
        [string[]]$Actual,
        [string]$Description
    )

    $expectedSorted = @(Sort-StatsProOrdinalStrings -Values $Expected)
    $actualSorted = @(Sort-StatsProOrdinalStrings -Values $Actual)
    if ($expectedSorted.Count -ne $actualSorted.Count) {
        throw "$Description path count is $($actualSorted.Count), expected $($expectedSorted.Count). Actual: $($actualSorted -join ', ')"
    }
    for ($index = 0; $index -lt $expectedSorted.Count; $index++) {
        if (-not [System.StringComparer]::Ordinal.Equals($expectedSorted[$index], $actualSorted[$index])) {
            throw "$Description path mismatch at entry $($index + 1): '$($actualSorted[$index])', expected '$($expectedSorted[$index])'."
        }
    }
}

function Get-StatsProExpandedPackageFilePaths {
    param([string]$PackageRoot)

    $resolvedRoot = (Resolve-Path -LiteralPath $PackageRoot).Path
    return @(
        Get-ChildItem -LiteralPath $resolvedRoot -Recurse -File |
            ForEach-Object {
                $relative = [System.IO.Path]::GetRelativePath($resolvedRoot, $_.FullName) -replace "\\", "/"
                $contractPath = Normalize-StatsProZipEntryPath "StatsPro/$relative"
                [pscustomobject]@{
                    ContractPath = $contractPath
                    FullName     = $_.FullName
                }
            }
    )
}

function Resolve-StatsProSourceContractFile {
    param(
        [string]$SourceRoot,
        [string]$RelativePath
    )

    $current = Get-Item -LiteralPath (Resolve-Path -LiteralPath $SourceRoot).Path
    foreach ($segment in ($RelativePath -split "/")) {
        $matches = @(Get-ChildItem -LiteralPath $current.FullName -Force | Where-Object {
            [System.StringComparer]::OrdinalIgnoreCase.Equals($_.Name, $segment)
        })
        if ($matches.Count -eq 0) {
            throw "Package source-fidelity source file is missing: StatsPro/$RelativePath."
        }
        if ($matches.Count -gt 1) {
            throw "Package source-fidelity source path is ambiguous at '$segment' in StatsPro/$RelativePath."
        }
        if (-not [System.StringComparer]::Ordinal.Equals($matches[0].Name, $segment)) {
            throw "Package source-fidelity source path case mismatch: '$($matches[0].Name)', expected '$segment' in StatsPro/$RelativePath."
        }
        $current = $matches[0]
    }
    if (-not $current.PSIsContainer -and (Test-Path -LiteralPath $current.FullName -PathType Leaf)) {
        return $current
    }
    throw "Package source-fidelity source file is missing: StatsPro/$RelativePath."
}

function Assert-StatsProPackageSourceFidelity {
    param(
        [string]$PackageRoot,
        [string]$SourceRoot,
        [string]$ProjectVersion
    )

    Assert-PackagerProjectVersion $ProjectVersion
    $contract = Get-StatsProPackageFileContract
    $expectedPaths = @($contract.RequiredFiles)
    $packageFiles = @(Get-StatsProExpandedPackageFilePaths -PackageRoot $PackageRoot)
    $actualPaths = @($packageFiles | ForEach-Object { $_.ContractPath })
    Assert-StatsProOrdinalPathSet -Expected $expectedPaths -Actual $actualPaths -Description "Expanded package source-fidelity"

    $packageByPath = @{}
    foreach ($packageFile in $packageFiles) {
        if ($packageByPath.ContainsKey($packageFile.ContractPath)) {
            throw "Expanded package contains duplicate canonical path $($packageFile.ContractPath)."
        }
        $packageByPath[$packageFile.ContractPath] = $packageFile.FullName
    }
    $textFiles = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
    foreach ($path in $contract.TextFiles) {
        [void]$textFiles.Add($path)
    }

    foreach ($contractPath in $expectedPaths) {
        $relative = $contractPath.Substring("StatsPro/".Length)
        $sourceItem = Resolve-StatsProSourceContractFile -SourceRoot $SourceRoot -RelativePath $relative

        $packagePath = $packageByPath[$contractPath]
        if ($textFiles.Contains($contractPath)) {
            $sourceText = ConvertTo-StatsProNormalizedText -Path $sourceItem.FullName -ContractPath $contractPath
            $expectedText = ConvertTo-StatsProExpectedPackagedText -SourceText $sourceText -ContractPath $contractPath -ProjectVersion $ProjectVersion -Contract $contract
            $actualText = ConvertTo-StatsProNormalizedText -Path $packagePath -ContractPath $contractPath
            if (-not [System.StringComparer]::Ordinal.Equals($expectedText, $actualText)) {
                throw "Package source-fidelity mismatch for ${contractPath}: normalized SHA256 $(Get-StatsProTextSha256 $actualText), expected $(Get-StatsProTextSha256 $expectedText)."
            }
        }
        else {
            $expectedBytes = [System.IO.File]::ReadAllBytes($sourceItem.FullName)
            $actualBytes = [System.IO.File]::ReadAllBytes($packagePath)
            $expectedHash = Get-StatsProBytesSha256 -Bytes $expectedBytes
            $actualHash = Get-StatsProBytesSha256 -Bytes $actualBytes
            if (-not [System.StringComparer]::Ordinal.Equals($expectedHash, $actualHash)) {
                throw "Package source-fidelity mismatch for ${contractPath}: SHA256 $actualHash, expected $expectedHash."
            }
        }
    }
}

function Get-PackagedRuntimeLuaPathsFromToc {
    param([string]$PackageRoot)

    $tocPath = Join-Path $PackageRoot "StatsPro.toc"
    $tocText = ConvertTo-StatsProNormalizedText -Path $tocPath -ContractPath "StatsPro/StatsPro.toc"
    $refs = @()
    foreach ($line in ($tocText -split "`n")) {
        $trimmed = $line.Trim()
        if ([string]::IsNullOrWhiteSpace($trimmed) -or $trimmed.StartsWith("#")) {
            continue
        }
        if ($trimmed -match '(?i)\.lua$') {
            $contractPath = Normalize-StatsProZipEntryPath ("StatsPro/" + ($trimmed -replace "\\", "/"))
            $refs += $contractPath.Substring("StatsPro/".Length)
        }
    }
    if ($refs.Count -eq 0) {
        throw "Packaged StatsPro.toc contains no runtime Lua files."
    }
    return @($refs)
}

function Assert-PackagedStatsProSavedVariablesContract {
    param([string]$PackageRoot)

    $tocPath = Join-Path $PackageRoot "StatsPro.toc"
    $tocText = ConvertTo-StatsProNormalizedText -Path $tocPath -ContractPath "StatsPro/StatsPro.toc"
    Assert-StatsProSavedVariablesContract `
        -TocText $tocText `
        -Description "Packaged StatsPro.toc"
}

function Resolve-Luac51 {
    $candidates = @(
        if ($env:STATSPRO_PINNED_LUA_ROOT) { Join-Path $env:STATSPRO_PINNED_LUA_ROOT "luac5.1.exe" }
        (Get-Command "luac5.1" -ErrorAction SilentlyContinue | Select-Object -First 1 -ExpandProperty Source),
        (Get-Command "luac" -ErrorAction SilentlyContinue | Select-Object -First 1 -ExpandProperty Source),
        "C:\ProgramData\chocolatey\lib\lua51\tools\luac5.1.exe"
    )
    $seen = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    foreach ($candidate in $candidates) {
        if ([string]::IsNullOrWhiteSpace($candidate) -or -not $seen.Add($candidate) -or -not (Test-Path -LiteralPath $candidate -PathType Leaf)) {
            continue
        }
        $result = Invoke-NativeCapture -FilePath $candidate -Arguments @("-v")
        if ($result.ExitCode -eq 0 -and ($result.Output -join "`n") -match 'Lua 5\.1(?:\.|\s|$)') {
            # KNOWN GAP: ambient luac5.1 selection is version string-match only.
            # It is not pinned and its bytes are not checksum-verified here;
            # full enforcement happens only with -EnforceToolLocks via
            # Assert-PackagedRuntimeLuaSyntax. Do not treat this as a locked
            # toolchain proof (notably on Linux runners using apt lua5.1).
            Write-Warning "Resolve-Luac51: using ambient luac5.1 at '$candidate' (ambient binary, string-match only; no pin/checksum enforcement)."
            return $candidate
        }
    }
    throw "luac5.1 is required to syntax-check packaged runtime Lua."
}

function Assert-Luac51VersionLock {
    param([string]$LuacPath, [string]$LockPath)

    $locks = Read-StatsProToolLocks -Path $LockPath
    $result = Invoke-NativeCapture -FilePath $LuacPath -Arguments @("-v")
    if ($result.ExitCode -ne 0) {
        throw "luac5.1 -v exited with code $($result.ExitCode): $($result.Output -join ' ')"
    }
    Assert-StatsProCommandVersionText -Label "luac5.1" -Text ($result.Output -join "`n") -Pattern (Get-StatsProLockedCommandPattern -Locks $locks -CommandName "luac5.1")
}

function Assert-PackagedRuntimeLuaSyntax {
    param(
        [string]$PackageRoot,
        [string]$LuacPath,
        [bool]$CheckToolLocks
    )

    if ($CheckToolLocks) {
        Assert-Luac51VersionLock -LuacPath $LuacPath -LockPath $ToolLockPath
    }
    $refs = @(Get-PackagedRuntimeLuaPathsFromToc -PackageRoot $PackageRoot)
    $packagedLua = @(
        Get-ChildItem -LiteralPath $PackageRoot -Recurse -File -Filter "*.lua" |
            ForEach-Object { [System.IO.Path]::GetRelativePath($PackageRoot, $_.FullName) -replace "\\", "/" }
    )
    Assert-StatsProOrdinalPathSet -Expected $refs -Actual $packagedLua -Description "Packaged runtime Lua"

    foreach ($relative in (Sort-StatsProOrdinalStrings -Values $refs)) {
        $path = Join-Path $PackageRoot ($relative -replace "/", [System.IO.Path]::DirectorySeparatorChar)
        $result = Invoke-NativeCapture -FilePath $LuacPath -Arguments @("-p", $path)
        if ($result.ExitCode -ne 0) {
            throw "Packaged runtime Lua syntax failed for ${relative}: $($result.Output -join ' ')"
        }
    }
}

function Assert-StatsProReleaseJson {
    param(
        [string]$JsonText,
        [string]$ExpectedTag,
        [Parameter(Mandatory)][int[]]$ExpectedInterfaces
    )

    Assert-StatsProReleaseTag -Value $ExpectedTag
    if ($JsonText -cnotmatch '\A\s*\{') {
        throw "release.json must be an object."
    }
    $json = ConvertFrom-JsonCompat $JsonText
    if ($json.releases -isnot [System.Array] -or $json.releases.Count -eq 0) {
        throw "release.json requires a nonempty releases array."
    }
    $release = $json.releases[0]
    if ($json.releases.Count -ne 1 -or $release -isnot [pscustomobject] -or
        $release.name -isnot [string] -or $release.name -cne "StatsPro") {
        throw "release.json must contain exactly one StatsPro release."
    }

    if ($release.version -isnot [string] -or $release.version -cne $ExpectedTag) {
        throw "release.json StatsPro version is '$($release.version)', expected '$ExpectedTag'."
    }
    $expectedZip = "StatsPro-$ExpectedTag.zip"
    if ($release.filename -isnot [string] -or $release.filename -cne $expectedZip) {
        throw "release.json StatsPro filename is '$($release.filename)', expected '$expectedZip'."
    }
    if ($null -eq $release.nolib) {
        throw "release.json StatsPro release is missing nolib state."
    }
    if ($release.nolib -isnot [bool]) {
        throw "release.json StatsPro nolib state must be boolean."
    }
    if ($release.nolib) {
        throw "release.json StatsPro release must be a lib-inclusive package, got nolib=true."
    }

    if ($release.metadata -isnot [System.Array]) {
        throw "release.json requires a metadata array."
    }
    $metadata = $release.metadata
    $expectedSet = [System.Collections.Generic.HashSet[int]]::new()
    foreach ($interface in $ExpectedInterfaces) {
        [void]$expectedSet.Add([int]$interface)
    }
    if ($metadata.Count -ne $expectedSet.Count) {
        throw "release.json metadata entry count is $($metadata.Count), expected $($expectedSet.Count)."
    }
    $actualSet = [System.Collections.Generic.HashSet[int]]::new()
    foreach ($entry in $metadata) {
        if ($entry.flavor -isnot [string] -or $entry.flavor -cne "mainline") {
            throw "release.json metadata flavor is '$($entry.flavor)', expected 'mainline'."
        }
        if ($null -eq $entry.interface) {
            throw "release.json metadata entry is missing interface."
        }
        if (($entry.interface -isnot [int] -and $entry.interface -isnot [long]) -or
            $entry.interface -lt 1 -or $entry.interface -gt [int]::MaxValue) {
            throw "release.json metadata interface must be a positive 32-bit integer."
        }
        [void]$actualSet.Add([int]$entry.interface)
    }
    if ($actualSet.Count -ne $expectedSet.Count) {
        throw "release.json interface count is $($actualSet.Count), expected $($expectedSet.Count)."
    }
    foreach ($interface in $expectedSet) {
        if (-not $actualSet.Contains($interface)) {
            throw "release.json is missing interface $interface."
        }
    }
}

function New-StatsProReleaseJsonText {
    param(
        [string]$ExpectedTag,
        [int[]]$Interfaces
    )

    Assert-StatsProReleaseTag -Value $ExpectedTag
    if ($Interfaces.Count -eq 0) {
        throw "Cannot create release.json without TOC Interface values."
    }
    $metadata = @($Interfaces | ForEach-Object {
        [ordered]@{
            flavor    = "mainline"
            interface = [int]$_
        }
    })
    $document = [ordered]@{
        releases = @(
            [ordered]@{
                name     = "StatsPro"
                version  = $ExpectedTag
                filename = "StatsPro-$ExpectedTag.zip"
                nolib    = $false
                metadata = $metadata
            }
        )
    }
    return ($document | ConvertTo-Json -Depth 8 -Compress)
}

function Write-StatsProReleaseJson {
    param(
        [string]$Path,
        [string]$ExpectedTag,
        [int[]]$Interfaces
    )

    if ([string]::IsNullOrWhiteSpace($Path)) {
        throw "Missing release.json output path."
    }
    $parent = Split-Path -Parent $Path
    if (-not [string]::IsNullOrWhiteSpace($parent) -and -not (Test-Path -LiteralPath $parent)) {
        New-Item -ItemType Directory -Path $parent -Force | Out-Null
    }
    $json = New-StatsProReleaseJsonText -ExpectedTag $ExpectedTag -Interfaces $Interfaces
    [System.IO.File]::WriteAllText($Path, "$json`n", [System.Text.UTF8Encoding]::new($false))
}

function Resolve-Lua51 {
    $command = Get-Command "lua5.1" -ErrorAction SilentlyContinue
    if ($command) {
        return $command.Source
    }
    throw "lua5.1 is required for Archon target validation."
}

function Assert-Lua51VersionLock {
    param([string]$LuaPath, [string]$LockPath)
    $locks = Read-StatsProToolLocks -Path $LockPath
    $result = Invoke-NativeCapture -FilePath $LuaPath -Arguments @("-v")
    if ($result.ExitCode -ne 0) {
        throw "lua5.1 -v exited with code $($result.ExitCode): $($result.Output -join ' ')"
    }
    Assert-StatsProCommandVersionText -Label "lua5.1" -Text ($result.Output -join "`n") -Pattern (Get-StatsProLockedCommandPattern -Locks $locks -CommandName "lua5.1")
}

function Invoke-ArchonTargetValidator {
    param(
        [string]$LuaPath,
        [string]$ValidatorPath,
        [string[]]$Arguments
    )

    $result = Invoke-NativeCapture -FilePath $LuaPath -Arguments (@($ValidatorPath) + $Arguments)
    if ($result.ExitCode -ne 0) {
        throw "Archon target validator failed with code $($result.ExitCode): $($result.Output -join ' ')"
    }
    return @($result.Output)
}

function Get-ArchonSemanticLines {
    param(
        [string]$LuaPath,
        [string]$ValidatorPath,
        [string]$TargetPath,
        [string]$StatsProLuaPath
    )

    $output = Invoke-ArchonTargetValidator -LuaPath $LuaPath -ValidatorPath $ValidatorPath -Arguments @(
        "--path", $TargetPath,
        "--statspro-lua", $StatsProLuaPath,
        "--semantic-lines",
        "--allow-stale"
    )
    return @($output | Where-Object { -not [string]::IsNullOrWhiteSpace([string]$_) })
}

function Assert-PackagedArchonTargets {
    param(
        [string]$PackageRoot,
        [string]$SourceRoot,
        [int]$MaxAgeDays
    )

    $lua = Resolve-Lua51
    if ($EnforceToolLocks) {
        Assert-Lua51VersionLock -LuaPath $lua -LockPath $ToolLockPath
    }
    $validator = Join-Path $SourceRoot "scripts\check-archon-targets.lua"
    if (-not (Test-Path -LiteralPath $validator -PathType Leaf)) {
        throw "Missing Archon target validator: $validator"
    }

    $packageTarget = Join-Path $PackageRoot "StatsPro_ArchonTargets.lua"
    $packageLua = Join-Path $PackageRoot "StatsPro.lua"
    Invoke-ArchonTargetValidator -LuaPath $lua -ValidatorPath $validator -Arguments @(
        "--path", $packageTarget,
        "--statspro-lua", $packageLua,
        "--max-age-days", [string]$MaxAgeDays
    ) | Out-Null

    $sourceTarget = Join-Path $SourceRoot "StatsPro_ArchonTargets.lua"
    $sourceLua = Join-Path $SourceRoot "StatsPro.lua"
    $packageLines = @(Get-ArchonSemanticLines -LuaPath $lua -ValidatorPath $validator -TargetPath $packageTarget -StatsProLuaPath $packageLua)
    $sourceLines = @(Get-ArchonSemanticLines -LuaPath $lua -ValidatorPath $validator -TargetPath $sourceTarget -StatsProLuaPath $sourceLua)
    if ($packageLines.Count -ne $sourceLines.Count) {
        throw "Packaged Archon target semantic line count $($packageLines.Count) does not match source count $($sourceLines.Count)."
    }
    for ($index = 0; $index -lt $sourceLines.Count; $index++) {
        if ($packageLines[$index] -ne $sourceLines[$index]) {
            throw "Packaged Archon target semantic mismatch at entry $($index + 1)."
        }
    }
}

function Assert-StatsProSelectedFlavorArtifacts {
    param([string]$Root, [string]$Tag, [string]$ForeverArchivePath,
        [bool]$RequireSelectedFlavors = $false)

    if (-not $RequireSelectedFlavors -and [string]::IsNullOrWhiteSpace($ForeverArchivePath)) { return }
    $contract = Get-StatsProFlavorReleaseContract -SourceRoot $Root -ExpectedTag $Tag
    if (-not $contract.IncludeForever) {
        if (-not [string]::IsNullOrWhiteSpace($ForeverArchivePath)) {
            throw 'Forever archive supplied but the release tag does not select the Forever TOC version.'
        }
        return
    }
    if ([string]::IsNullOrWhiteSpace($ForeverArchivePath)) {
        throw 'Selected Forever flavor requires -ForeverArchivePath in the final joint artifact gate.'
    }
    if ([System.IO.Path]::GetFileName($ForeverArchivePath) -cne $contract.ForeverArchiveName) {
        throw "Selected Forever archive filename must be '$($contract.ForeverArchiveName)'."
    }
    if (-not (Test-Path -LiteralPath $ForeverArchivePath -PathType Leaf)) {
        throw 'Selected Forever archive is missing.'
    }
    # Import in this function scope: the library's parameter block must not reset
    # the caller's SourceRoot, SelfTest or other release gate parameters.
    . (Join-Path $PSScriptRoot 'test-forever-package.ps1') -SourceRoot $Root -LibraryOnly
    Assert-ForeverArchive -Path $ForeverArchivePath -Root $Root
    $after = Get-StatsProFlavorReleaseContract -SourceRoot $Root -ExpectedTag $Tag
    if (-not $after.IncludeForever) { throw 'Selected Forever TOC changed during artifact verification.' }
}

function Assert-StatsProReleaseArtifact {
    param(
        [string]$ZipPath,
        [string]$ReleaseJsonPath,
        [string]$ExpectedTag,
        [string]$PackagerProjectVersion,
        [string]$SourceRoot,
        [int]$ArchonMaxAgeDays,
        [bool]$RequireExactPackagerProjectVersion,
        [bool]$PackageOnly,
        [bool]$WithReleaseJson,
        [bool]$WriteReleaseJson,
        [string]$ForeverArchivePath,
        [bool]$RequireSelectedFlavors = $false
    )

    if ($PackageOnly -and $WithReleaseJson) {
        throw "Choose only one of -PackageOnly or -WithReleaseJson."
    }
    if (-not $PackageOnly -and -not $WithReleaseJson) {
        $WithReleaseJson = -not [string]::IsNullOrWhiteSpace($ReleaseJsonPath)
        $PackageOnly = -not $WithReleaseJson
    }

    if ([string]::IsNullOrWhiteSpace($ZipPath)) {
        throw "Missing -ZipPath."
    }
    if ([string]::IsNullOrWhiteSpace($ExpectedTag)) {
        throw "Missing -ExpectedTag."
    }
    Assert-StatsProReleaseTag -Value $ExpectedTag
    if ($RequireExactPackagerProjectVersion -and [string]::IsNullOrWhiteSpace($PackagerProjectVersion)) {
        throw "Exact-tag mode requires an explicit -PackagerProjectVersion."
    }
    if ([string]::IsNullOrWhiteSpace($PackagerProjectVersion)) {
        $PackagerProjectVersion = $ExpectedTag
    }
    Assert-PackagerProjectVersion $PackagerProjectVersion
    if ($RequireExactPackagerProjectVersion -and
        -not [System.StringComparer]::Ordinal.Equals($PackagerProjectVersion, $ExpectedTag)) {
        throw "Packager project version '$PackagerProjectVersion' must exactly match release tag '$ExpectedTag' in exact-tag mode."
    }
    $zipFullPath = (Resolve-Path -LiteralPath $ZipPath).Path
    $sourceFullPath = (Resolve-Path -LiteralPath $SourceRoot).Path

    Assert-StatsProSelectedFlavorArtifacts -Root $sourceFullPath -Tag $ExpectedTag `
        -ForeverArchivePath $ForeverArchivePath -RequireSelectedFlavors:$RequireSelectedFlavors

    $entries = Get-ZipEntries -Path $zipFullPath
    Assert-StatsProPackageEntries -Entries $entries

    $expanded = $null
    try {
        $expanded = Expand-StatsProPackageToTemp -Path $zipFullPath
        $luac = Resolve-Luac51
        Assert-PackagedStatsProSavedVariablesContract -PackageRoot $expanded.PackageRoot
        Assert-PackagedRuntimeLuaSyntax -PackageRoot $expanded.PackageRoot -LuacPath $luac -CheckToolLocks:$EnforceToolLocks.IsPresent
        Assert-StatsProPackageSourceFidelity -PackageRoot $expanded.PackageRoot -SourceRoot $sourceFullPath -ProjectVersion $PackagerProjectVersion
        $versionMetadata = Assert-PackagedStatsProVersionMetadata `
            -PackageRoot $expanded.PackageRoot `
            -ExpectedTag $ExpectedTag `
            -PackagerProjectVersion $PackagerProjectVersion
        Assert-StatsProThirdPartyMaterials -Root $expanded.PackageRoot
        Assert-PackagedArchonTargets -PackageRoot $expanded.PackageRoot -SourceRoot $sourceFullPath -MaxAgeDays $ArchonMaxAgeDays
        if ($WithReleaseJson) {
            if ([string]::IsNullOrWhiteSpace($ReleaseJsonPath)) {
                throw "-WithReleaseJson requires -ReleaseJsonPath."
            }
            if ($WriteReleaseJson) {
                Write-StatsProReleaseJson -Path $ReleaseJsonPath -ExpectedTag $ExpectedTag -Interfaces $versionMetadata.Interfaces
            }
            $releaseJsonText = Get-Content -LiteralPath (Resolve-Path -LiteralPath $ReleaseJsonPath).Path -Raw -Encoding UTF8
            Assert-StatsProReleaseJson -JsonText $releaseJsonText -ExpectedTag $ExpectedTag -ExpectedInterfaces $versionMetadata.Interfaces
        }
    }
    finally {
        if ($expanded -and (Test-Path -LiteralPath $expanded.TempDir)) {
            Remove-Item -LiteralPath $expanded.TempDir -Recurse -Force -ErrorAction SilentlyContinue
        }
    }

    Write-Host "StatsPro release artifact checks passed for $ExpectedTag."
}

function New-TestPackageZip {
    param(
        [string]$SourceRoot,
        [string]$ZipPath,
        [string]$PackagerProjectVersion
    )

    Assert-PackagerProjectVersion $PackagerProjectVersion
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    if (Test-Path -LiteralPath $ZipPath) {
        Remove-Item -LiteralPath $ZipPath -Force
    }
    $archive = [System.IO.Compression.ZipFile]::Open($ZipPath, [System.IO.Compression.ZipArchiveMode]::Create)
    try {
        $contract = Get-StatsProPackageFileContract
        $textFiles = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
        foreach ($textFile in $contract.TextFiles) {
            [void]$textFiles.Add($textFile)
        }
        foreach ($file in $contract.RequiredFiles) {
            $relative = $file.Substring("StatsPro/".Length)
            $sourceFile = Join-Path $SourceRoot ($relative -replace "/", [System.IO.Path]::DirectorySeparatorChar)
            if ($textFiles.Contains($file)) {
                $sourceText = ConvertTo-StatsProNormalizedText -Path $sourceFile -ContractPath $file
                $packagedText = ConvertTo-StatsProExpectedPackagedText -SourceText $sourceText -ContractPath $file -ProjectVersion $PackagerProjectVersion -Contract $contract
                $packagedText = $packagedText -replace "`n", "`r`n"
                $bytes = [System.Text.UTF8Encoding]::new($false).GetBytes($packagedText)
                $entry = $archive.CreateEntry($file)
                $stream = $entry.Open()
                try {
                    $stream.Write($bytes, 0, $bytes.Length)
                }
                finally {
                    $stream.Dispose()
                }
            }
            else {
                [System.IO.Compression.ZipFileExtensions]::CreateEntryFromFile($archive, $sourceFile, $file) | Out-Null
            }
        }
    }
    finally {
        $archive.Dispose()
    }
}

function Get-SourceVersionTag {
    param([string]$Root)

    $tocText = Get-Content -LiteralPath (Join-Path $Root "StatsPro.toc") -Raw -Encoding UTF8
    $version = Get-SingleRegexMatchFromText -Text $tocText -Pattern "^##\s+Version:\s*([0-9]+\.[0-9]+\.[0-9]+)\s*$" -Description "TOC Version"
    Assert-StatsProReleaseVersion -Value $version
    return "v$version"
}

function Invoke-SelfTest {
    Assert-StatsProReleaseTagContractSelfTest
    if ((Get-StatsProBytesSha256 -Bytes ([byte[]]@())) -cne "E3B0C44298FC1C149AFBF4C8996FB92427AE41E4649B934CA495991B7852B855") {
        throw "SHA256 empty-input vector must preserve exact uppercase hexadecimal."
    }
    if ((Get-StatsProTextSha256 -Text "abc") -cne "BA7816BF8F01CFEA414140DE5DAE2223B00361A396177A9CB410FF61F20015AD") {
        throw "SHA256 abc vector must preserve exact uppercase hexadecimal."
    }
    $sourceRoot = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot "..")).Path
    $tag = Get-SourceVersionTag -Root $sourceRoot
    $interfaces = @(Get-TocInterfaceValues -TocPath (Join-Path $sourceRoot "StatsPro.toc"))
    $tempDir = Join-Path ([System.IO.Path]::GetTempPath()) ("statspro-artifact-test-[literal]-" + [System.Guid]::NewGuid().ToString("N"))
    New-Item -ItemType Directory -Path $tempDir | Out-Null
    try {
        [void](Normalize-StatsProZipEntryPath "StatsPro/StatsPro.lua")
        $packageContract = Get-StatsProPackageFileContract
        Assert-StatsProPackageEntries -Entries $packageContract.RequiredFiles
        Assert-StatsProPackageEntries -Entries @($packageContract.RequiredFiles + 'StatsPro/' + 'StatsPro/libs/LibStub/')
        foreach ($unknownDir in @('StatsPro/.git/', 'StatsPro/private-audit/', 'StatsPro/StatsPro.lua/')) {
            Assert-ThrowsMatch "unexpected ZIP directory rejected" {
                Assert-StatsProPackageEntries -Entries @($packageContract.RequiredFiles + $unknownDir)
            } "unexpected packaged directory"
        }
        Assert-ThrowsMatch "duplicate ZIP directory rejected" {
            Assert-StatsProPackageEntries -Entries @($packageContract.RequiredFiles + 'StatsPro/libs/' + 'StatsPro/libs/')
        } "duplicate directory entry"
        Assert-ThrowsMatch "obsolete language artwork rejected" {
            Assert-StatsProPackageEntries -Entries @($packageContract.RequiredFiles + "StatsPro/textures/language-flags.tga")
        } "language-flags\.tga"
        foreach ($fontFile in @(Get-StatsProBundledFontFiles)) {
            $contractPath = "StatsPro/$fontFile"
            if ($fontFile -match '\.(ttf|otf)$' -and $contractPath -in $packageContract.TextFiles) {
                throw "Bundled font must be treated as binary: $fontFile"
            }
            Assert-ThrowsMatch "missing bundled font material $fontFile rejected" {
                Assert-StatsProPackageEntries -Entries @($packageContract.RequiredFiles | Where-Object { $_ -cne $contractPath })
            } ([regex]::Escape($contractPath))
        }
        Assert-ThrowsMatch "unsafe zip path rejected" {
            [void](Normalize-StatsProZipEntryPath "StatsPro/../evil.lua")
        } "unsafe"

        $zip = Join-Path $tempDir "StatsPro-$tag.zip"
        New-TestPackageZip -SourceRoot $sourceRoot -ZipPath $zip -PackagerProjectVersion $tag
        $directoryPayloadZip = Join-Path $tempDir 'directory-payload.zip'
        [System.IO.File]::Copy($zip, $directoryPayloadZip)
        $directoryArchive = [System.IO.Compression.ZipFile]::Open(
            $directoryPayloadZip, [System.IO.Compression.ZipArchiveMode]::Update)
        try {
            $directoryStream = $directoryArchive.CreateEntry('StatsPro/libs/LibStub/').Open()
            try { $directoryStream.WriteByte(33) } finally { $directoryStream.Dispose() }
        }
        finally { $directoryArchive.Dispose() }
        Assert-ThrowsMatch "nonempty directory entry rejected" {
            [void](Get-ZipEntries -Path $directoryPayloadZip)
        } "directory entry with file data"
        foreach ($attributes in @(0xA0000000, 0x0400, 0x40000000, 0x0010)) {
            $nonFileZip = Join-Path $tempDir 'nonfile-entry.zip'
            [System.IO.File]::Copy($zip, $nonFileZip, $true)
            $nonFileArchive = [System.IO.Compression.ZipFile]::Open(
                $nonFileZip, [System.IO.Compression.ZipArchiveMode]::Update)
            try { $nonFileArchive.GetEntry('StatsPro/StatsPro.toc').ExternalAttributes = $attributes }
            finally { $nonFileArchive.Dispose() }
            Assert-ThrowsMatch "non-file ZIP entry metadata rejected" {
                [void](Get-ZipEntries -Path $nonFileZip)
            } "unsupported ZIP entry type"
        }
        $jsonPath = Join-Path $tempDir "release.json"
        Assert-ThrowsMatch "leading-zero artifact tag rejected" {
            Assert-StatsProReleaseArtifact -ZipPath $zip -ExpectedTag "v01.2.3" -PackagerProjectVersion $tag -SourceRoot $sourceRoot -ArchonMaxAgeDays 99999 -PackageOnly:$true -WithReleaseJson:$false
        } "Malformed StatsPro release tag"
        Assert-ThrowsMatch "leading-zero artifact Packager base rejected" {
            Assert-StatsProReleaseArtifact -ZipPath $zip -ExpectedTag $tag -PackagerProjectVersion "v1.02.3-4-gabcdef0" -SourceRoot $sourceRoot -ArchonMaxAgeDays 99999 -PackageOnly:$true -WithReleaseJson:$false
        } "Malformed StatsPro Packager project version"
        Assert-StatsProReleaseArtifact -ZipPath $zip -ReleaseJsonPath $jsonPath -ExpectedTag $tag -PackagerProjectVersion $tag -SourceRoot $sourceRoot -ArchonMaxAgeDays 99999 -RequireExactPackagerProjectVersion:$true -PackageOnly:$false -WithReleaseJson:$true -WriteReleaseJson:$true
        $expectedJson = New-StatsProReleaseJsonText -ExpectedTag $tag -Interfaces $interfaces
        if ((Get-Content -LiteralPath $jsonPath -Raw -Encoding UTF8).Trim() -ne $expectedJson) {
            throw "Generated release.json is not deterministic."
        }
        Assert-StatsProReleaseArtifact -ZipPath $zip -ExpectedTag $tag -SourceRoot $sourceRoot -ArchonMaxAgeDays 99999 -PackageOnly:$true -WithReleaseJson:$false -WriteReleaseJson:$false
        # Retail-only package checks remain valid before the separate beta build.
        Assert-StatsProSelectedFlavorArtifacts -Root $sourceRoot -Tag $tag
        $flavorRoot = Join-Path $tempDir 'forever-source'
        $flavorOutput = Join-Path $tempDir 'forever-output'
        New-Item -ItemType Directory -Path $flavorRoot | Out-Null
        Assert-StatsProSelectedFlavorArtifacts -Root $flavorRoot -Tag $tag -RequireSelectedFlavors:$true
        # Library parameter declarations stay in this test-only function scope.
        & {
            param($Root, $Fixture, $Output, $Tag)
            . (Join-Path $PSScriptRoot 'test-forever-package.ps1') -SourceRoot $Root -LibraryOnly
            $fixtureFiles = @((Get-ForeverPackageMap).Values) + @(
                (Get-StatsProPackageFileContract).RequiredFiles | ForEach-Object { $_.Substring('StatsPro/'.Length) }
            ) + @('scripts/check-archon-targets.lua')
            foreach ($relative in @($fixtureFiles | Select-Object -Unique)) {
                $destination = Join-Path $Fixture $relative
                New-Item -ItemType Directory -Path (Split-Path -Parent $destination) -Force | Out-Null
                Copy-Item -LiteralPath (Join-Path $Root $relative) -Destination $destination
            }
            $tocPath = Join-Path $Fixture 'StatsPro_Forever.toc'
            $toc = [System.IO.File]::ReadAllText($tocPath)
            $toc = [regex]::Replace($toc, '(?m)^## Version:[^\r\n]+', "## Version: $($Tag.Substring(1))")
            # Keep the legacy joint-release fixture on the beta channel.
            $toc = [regex]::Replace($toc, '(?m)^## X-StatsPro-Channel:[^\r\n]+', '## X-StatsPro-Channel: beta')
            $toc = [regex]::Replace($toc, '(?m)^## X-StatsPro-Release-Policy:[^\r\n]+', '## X-StatsPro-Release-Policy: joint')
            [System.IO.File]::WriteAllText($tocPath, $toc)
            & (Join-Path $PSScriptRoot 'build-forever-package.ps1') -SourceRoot $Fixture -OutputRoot $Output
        } $sourceRoot $flavorRoot $flavorOutput $tag
        $foreverZip = Join-Path $flavorOutput "StatsPro-$tag-Forever-beta.zip"
        Assert-ThrowsMatch 'selected Forever archive missing from joint gate' {
            Assert-StatsProSelectedFlavorArtifacts -Root $flavorRoot -Tag $tag -RequireSelectedFlavors:$true
        } 'requires -ForeverArchivePath'
        Assert-ThrowsMatch 'selected Forever nonexistent archive rejected' {
            Assert-StatsProSelectedFlavorArtifacts -Root $flavorRoot -Tag $tag `
                -ForeverArchivePath (Join-Path $tempDir "StatsPro-$tag-Forever-beta.zip") -RequireSelectedFlavors:$true
        } 'archive is missing'
        Assert-ThrowsMatch 'selected Forever wrong archive filename rejected' {
            Assert-StatsProSelectedFlavorArtifacts -Root $flavorRoot -Tag $tag -ForeverArchivePath $zip -RequireSelectedFlavors:$true
        } 'archive filename must'
        Assert-StatsProReleaseArtifact -ZipPath $zip -ExpectedTag $tag -SourceRoot $flavorRoot `
            -ArchonMaxAgeDays 99999 -PackageOnly:$true -ForeverArchivePath $foreverZip -RequireSelectedFlavors:$true
        Assert-StatsProSelectedFlavorArtifacts -Root $flavorRoot -Tag $tag -ForeverArchivePath $foreverZip
        $tampered = Join-Path $tempDir 'tampered-forever'
        New-Item -ItemType Directory -Path $tampered | Out-Null
        $tamperedZip = Join-Path $tampered "StatsPro-$tag-Forever-beta.zip"
        Copy-Item -LiteralPath $foreverZip -Destination $tamperedZip
        $mutated = [System.IO.Compression.ZipFile]::Open($tamperedZip, [System.IO.Compression.ZipArchiveMode]::Update)
        try {
            $entry = $mutated.GetEntry('StatsPro/StatsPro_Forever.lua')
            $entry.Delete()
            $entry = $mutated.CreateEntry('StatsPro/StatsPro_Forever.lua')
            $writer = [System.IO.StreamWriter]::new($entry.Open())
            try { $writer.Write('altered runtime') } finally { $writer.Dispose() }
        }
        finally { $mutated.Dispose() }
        Assert-ThrowsMatch 'selected Forever altered bytes rejected' {
            Assert-StatsProSelectedFlavorArtifacts -Root $flavorRoot -Tag $tag -ForeverArchivePath $tamperedZip -RequireSelectedFlavors:$true
        } 'Archive/source mismatch'
        $olderOnlyTag = 'v0.0.0'
        if ($tag -ceq $olderOnlyTag) { $olderOnlyTag = 'v0.0.1' }
        Assert-StatsProSelectedFlavorArtifacts -Root $flavorRoot -Tag $olderOnlyTag -RequireSelectedFlavors:$true
        Assert-ThrowsMatch 'unselected Forever archive rejected' {
            Assert-StatsProSelectedFlavorArtifacts -Root $flavorRoot -Tag $olderOnlyTag -ForeverArchivePath $foreverZip
        } 'does not select'

        $writeMutatedTocZip = {
            param([string]$Destination, [scriptblock]$Mutation)

            Copy-Item -LiteralPath $zip -Destination $Destination
            $archive = [System.IO.Compression.ZipFile]::Open(
                $Destination,
                [System.IO.Compression.ZipArchiveMode]::Update)
            try {
                $tocEntry = $archive.GetEntry("StatsPro/StatsPro.toc")
                if ($null -eq $tocEntry) {
                    throw "Self-test package is missing StatsPro/StatsPro.toc."
                }
                $reader = [System.IO.StreamReader]::new($tocEntry.Open(), [System.Text.Encoding]::UTF8, $true)
                try {
                    $packagedToc = $reader.ReadToEnd()
                }
                finally {
                    $reader.Dispose()
                }
                $mutatedToc = & $Mutation $packagedToc
                if ($mutatedToc -isnot [string]) {
                    throw "Self-test TOC mutation did not return text."
                }
                $tocEntry.Delete()
                $replacementEntry = $archive.CreateEntry("StatsPro/StatsPro.toc")
                $writer = [System.IO.StreamWriter]::new(
                    $replacementEntry.Open(),
                    [System.Text.UTF8Encoding]::new($false))
                try {
                    $writer.Write($mutatedToc)
                }
                finally {
                    $writer.Dispose()
                }
            }
            finally {
                $archive.Dispose()
            }
        }

        $missingSavedVariablesZip = Join-Path $tempDir "StatsPro-$tag-missing-saved-variables.zip"
        & $writeMutatedTocZip -Destination $missingSavedVariablesZip -Mutation {
            param([string]$Text)
            return [regex]::Replace(
                $Text,
                '(?m)^##[ \t]+SavedVariables[ \t]*:[^\r\n]*\r?\n?',
                '')
        }
        Assert-ThrowsMatch "packaged TOC missing SavedVariables rejected" {
            Assert-StatsProReleaseArtifact `
                -ZipPath $missingSavedVariablesZip `
                -ExpectedTag $tag `
                -PackagerProjectVersion $tag `
                -SourceRoot $sourceRoot `
                -ArchonMaxAgeDays 99999 `
                -PackageOnly:$true `
                -WithReleaseJson:$false
        } "Packaged StatsPro\.toc must contain exactly one SavedVariables directive; found 0"

        $perCharacterSavedVariablesZip = Join-Path $tempDir "StatsPro-$tag-per-character-saved-variables.zip"
        & $writeMutatedTocZip -Destination $perCharacterSavedVariablesZip -Mutation {
            param([string]$Text)
            return $Text + "## SavedVariablesPerCharacter: ExtraDB`r`n"
        }
        Assert-ThrowsMatch "packaged TOC per-character SavedVariables rejected" {
            Assert-StatsProReleaseArtifact `
                -ZipPath $perCharacterSavedVariablesZip `
                -ExpectedTag $tag `
                -PackagerProjectVersion $tag `
                -SourceRoot $sourceRoot `
                -ArchonMaxAgeDays 99999 `
                -PackageOnly:$true `
                -WithReleaseJson:$false
        } "Packaged StatsPro\.toc must not contain a SavedVariablesPerCharacter directive"
        Assert-ThrowsMatch "missing explicit Packager version rejected in exact-tag mode" {
            Assert-StatsProReleaseArtifact -ZipPath $zip -ExpectedTag $tag -SourceRoot $sourceRoot -ArchonMaxAgeDays 99999 -RequireExactPackagerProjectVersion:$true -PackageOnly:$true -WithReleaseJson:$false
        } "explicit -PackagerProjectVersion"
        $branchProjectVersion = "$tag-12-gabcdef0"
        $branchZip = Join-Path $tempDir "StatsPro-$branchProjectVersion.zip"
        New-TestPackageZip -SourceRoot $sourceRoot -ZipPath $branchZip -PackagerProjectVersion $branchProjectVersion
        Assert-StatsProReleaseArtifact -ZipPath $branchZip -ExpectedTag $tag -PackagerProjectVersion $branchProjectVersion -SourceRoot $sourceRoot -ArchonMaxAgeDays 99999 -PackageOnly:$true -WithReleaseJson:$false
        Assert-ThrowsMatch "branch Packager version rejected in exact-tag mode" {
            Assert-StatsProReleaseArtifact -ZipPath $branchZip -ExpectedTag $tag -PackagerProjectVersion $branchProjectVersion -SourceRoot $sourceRoot -ArchonMaxAgeDays 99999 -RequireExactPackagerProjectVersion:$true -PackageOnly:$true -WithReleaseJson:$false
        } "must exactly match release tag"

        if ((Normalize-StatsProZipEntryPath "StatsPro\StatsPro.lua") -ne "StatsPro/StatsPro.lua") {
            throw "Backslash package path normalization failed."
        }
        Assert-ThrowsMatch "unsafe dot-segment zip path rejected" {
            [void](Normalize-StatsProZipEntryPath "StatsPro/./StatsPro.lua")
        } "unsafe"
        Assert-ThrowsMatch "unsafe duplicate-separator zip path rejected" {
            [void](Normalize-StatsProZipEntryPath "StatsPro//StatsPro.lua")
        } "unsafe"
        Assert-ThrowsMatch "rooted zip path rejected" {
            [void](Normalize-StatsProZipEntryPath "/StatsPro/StatsPro.lua")
        } "unsafe"
        Assert-ThrowsMatch "drive zip path rejected" {
            [void](Normalize-StatsProZipEntryPath "C:/StatsPro/StatsPro.lua")
        } "unsafe"
        Assert-ThrowsMatch "whitespace zip path rejected" {
            [void](Normalize-StatsProZipEntryPath " StatsPro/StatsPro.lua")
        } "whitespace"
        Assert-ThrowsMatch "duplicate zip file entry rejected" {
            Assert-StatsProPackageEntries -Entries ((Get-StatsProPackageFileContract).RequiredFiles + "StatsPro/StatsPro.lua")
        } "duplicate"
        Assert-ThrowsMatch "malformed Packager project version rejected" {
            Assert-PackagerProjectVersion "v1.2.3-dirty"
        } "Malformed"
        Assert-ThrowsMatch "source substitution token count drift rejected" {
            [void](ConvertTo-StatsProExpectedPackagedText -SourceText "@project-version@ @project-version@" -ContractPath "StatsPro/StatsPro.lua" -ProjectVersion "v1.2.3")
        } "expected 1"

        $mutationPackage = Expand-StatsProPackageToTemp -Path $zip
        try {
            $mutationRoot = $mutationPackage.PackageRoot
            $luac = Resolve-Luac51
            Assert-PackagedRuntimeLuaSyntax -PackageRoot $mutationRoot -LuacPath $luac -CheckToolLocks:$false
            Assert-StatsProPackageSourceFidelity -PackageRoot $mutationRoot -SourceRoot $sourceRoot -ProjectVersion $tag

            $corePath = Join-Path $mutationRoot "StatsPro.lua"
            $coreBytes = [System.IO.File]::ReadAllBytes($corePath)
            [System.IO.File]::AppendAllText($corePath, "`r`n-- syntactically valid mutation", [System.Text.UTF8Encoding]::new($false))
            Assert-ThrowsMatch "core source-fidelity mutation rejected" {
                Assert-StatsProPackageSourceFidelity -PackageRoot $mutationRoot -SourceRoot $sourceRoot -ProjectVersion $tag
            } "source-fidelity mismatch.*StatsPro/StatsPro\.lua"
            [System.IO.File]::WriteAllBytes($corePath, $coreBytes)

            $coreText = [System.IO.File]::ReadAllText($corePath)
            $inconsistentVersionText = ([regex]::new([regex]::Escape($tag))).Replace($coreText, "v9.9.9", 1)
            [System.IO.File]::WriteAllText($corePath, $inconsistentVersionText, [System.Text.UTF8Encoding]::new($false))
            Assert-ThrowsMatch "inconsistent executable Packager version rejected" {
                [void](Assert-PackagedStatsProVersionMetadata `
                    -PackageRoot $mutationRoot `
                    -ExpectedTag $tag `
                    -PackagerProjectVersion $tag)
            } "Packaged executable Packager project version is v9\.9\.9"
            Assert-ThrowsMatch "inconsistent project-version substitution rejected" {
                Assert-StatsProPackageSourceFidelity -PackageRoot $mutationRoot -SourceRoot $sourceRoot -ProjectVersion $tag
            } "source-fidelity mismatch.*StatsPro/StatsPro\.lua"
            [System.IO.File]::WriteAllBytes($corePath, $coreBytes)

            [System.IO.File]::WriteAllText($corePath, "local =`n", [System.Text.UTF8Encoding]::new($false))
            Assert-ThrowsMatch "invalid packaged core Lua rejected" {
                Assert-PackagedRuntimeLuaSyntax -PackageRoot $mutationRoot -LuacPath $luac -CheckToolLocks:$false
            } "syntax failed.*StatsPro\.lua"
            [System.IO.File]::WriteAllBytes($corePath, $coreBytes)

            $nestedLuaPath = Join-Path (Join-Path $mutationRoot "libs") "CallbackHandler-1.0"
            $nestedLuaPath = Join-Path $nestedLuaPath "CallbackHandler-1.0.lua"
            $nestedLuaBytes = [System.IO.File]::ReadAllBytes($nestedLuaPath)
            [System.IO.File]::WriteAllText($nestedLuaPath, "local =`n", [System.Text.UTF8Encoding]::new($false))
            Assert-ThrowsMatch "invalid packaged nested Lua rejected" {
                Assert-PackagedRuntimeLuaSyntax -PackageRoot $mutationRoot -LuacPath $luac -CheckToolLocks:$false
            } "syntax failed.*CallbackHandler-1\.0/CallbackHandler-1\.0\.lua"
            [System.IO.File]::WriteAllBytes($nestedLuaPath, $nestedLuaBytes)

            $changelogPath = Join-Path $mutationRoot "CHANGELOG.md"
            $fullChangelogBytes = [System.IO.File]::ReadAllBytes($changelogPath)
            $sourceChangelogPath = Join-Path $sourceRoot "CHANGELOG.md"
            $sourceChangelogText = ConvertTo-StatsProNormalizedText -Path $sourceChangelogPath -ContractPath "StatsPro/CHANGELOG.md"
            $topChangelogText = (Get-StatsProTopChangelogEntryFromText -Text $sourceChangelogText) -replace "`n", "`r`n"
            [System.IO.File]::WriteAllText($changelogPath, $topChangelogText, [System.Text.UTF8Encoding]::new($false))
            Assert-ThrowsMatch "truncated changelog history rejected" {
                Assert-StatsProPackageSourceFidelity -PackageRoot $mutationRoot -SourceRoot $sourceRoot -ProjectVersion $tag
            } "StatsPro/CHANGELOG\.md"
            [System.IO.File]::AppendAllText($changelogPath, "mutation`r`n", [System.Text.UTF8Encoding]::new($false))
            Assert-ThrowsMatch "trimmed changelog drift rejected" {
                Assert-StatsProPackageSourceFidelity -PackageRoot $mutationRoot -SourceRoot $sourceRoot -ProjectVersion $tag
            } "StatsPro/CHANGELOG\.md"
            [System.IO.File]::WriteAllBytes($changelogPath, $fullChangelogBytes)

            foreach ($relativeMutationPath in @(
                "StatsPro.toc",
                "CHANGELOG.md",
                "LICENSE",
                "LICENSES/CallbackHandler-1.0-BSD-2-Clause.txt",
                "LICENSES/LibSharedMedia-3.0-LGPL-2.1.txt"
            ) + @(Get-StatsProBundledFontFiles | Where-Object { $_ -like 'fonts/licenses/*' })) {
                $mutationPath = Join-Path $mutationRoot ($relativeMutationPath -replace "/", [System.IO.Path]::DirectorySeparatorChar)
                $originalBytes = [System.IO.File]::ReadAllBytes($mutationPath)
                [System.IO.File]::AppendAllText($mutationPath, "`nmutation", [System.Text.UTF8Encoding]::new($false))
                Assert-ThrowsMatch "$relativeMutationPath source-fidelity mutation rejected" {
                    Assert-StatsProPackageSourceFidelity -PackageRoot $mutationRoot -SourceRoot $sourceRoot -ProjectVersion $tag
                } ([regex]::Escape("StatsPro/$relativeMutationPath"))
                [System.IO.File]::WriteAllBytes($mutationPath, $originalBytes)
            }

            foreach ($binaryName in @("textures/logo.png", "textures/font-star-filled.tga", "textures/font-star-outline.tga") + @(Get-StatsProBundledFontFiles | Where-Object { $_ -match '\.(ttf|otf)$' })) {
                $binaryPath = Join-Path $mutationRoot $binaryName
                $originalBytes = [System.IO.File]::ReadAllBytes($binaryPath)
                if ($originalBytes.Length -eq 0) { throw "Self-test binary fixture is empty: $binaryName" }
                $mutatedBytes = [byte[]]$originalBytes.Clone()
                $mutatedBytes[0] = $mutatedBytes[0] -bxor 0x01
                [System.IO.File]::WriteAllBytes($binaryPath, $mutatedBytes)
                Assert-ThrowsMatch "binary $binaryName source-fidelity mutation rejected" {
                    Assert-StatsProPackageSourceFidelity -PackageRoot $mutationRoot -SourceRoot $sourceRoot -ProjectVersion $tag
                } ([regex]::Escape("StatsPro/$binaryName"))
                [System.IO.File]::WriteAllBytes($binaryPath, $originalBytes)
            }

            $extraPath = Join-Path $mutationRoot "debug.lua"
            [System.IO.File]::WriteAllText($extraPath, "return true`n", [System.Text.UTF8Encoding]::new($false))
            Assert-ThrowsMatch "extra package source-fidelity file rejected" {
                Assert-StatsProPackageSourceFidelity -PackageRoot $mutationRoot -SourceRoot $sourceRoot -ProjectVersion $tag
            } "path count"
            Remove-Item -LiteralPath $extraPath -Force

            Remove-Item -LiteralPath $corePath -Force
            Assert-ThrowsMatch "missing package source-fidelity file rejected" {
                Assert-StatsProPackageSourceFidelity -PackageRoot $mutationRoot -SourceRoot $sourceRoot -ProjectVersion $tag
            } "path count"
            [System.IO.File]::WriteAllBytes($corePath, $coreBytes)
        }
        finally {
            if ($mutationPackage -and (Test-Path -LiteralPath $mutationPackage.TempDir)) {
                Remove-Item -LiteralPath $mutationPackage.TempDir -Recurse -Force -ErrorAction SilentlyContinue
            }
        }

        Assert-ThrowsMatch "release json mismatch rejected" {
            Assert-StatsProReleaseJson -JsonText '{"releases":[{"name":"Other"}]}' -ExpectedTag "v1.2.3" -ExpectedInterfaces @(120007)
        } "StatsPro"
        $validReleaseEntry = '{"name":"StatsPro","version":"v1.2.3","filename":"StatsPro-v1.2.3.zip","nolib":false,"metadata":[{"flavor":"mainline","interface":120007}]}'
        Assert-ThrowsMatch "release json with an unrelated second release rejected" {
            $document = '{"releases":[{"name":"Other"},' + $validReleaseEntry + ']}'
            Assert-StatsProReleaseJson -JsonText $document -ExpectedTag "v1.2.3" -ExpectedInterfaces @(120007)
        } "exactly one StatsPro release"
        Assert-ThrowsMatch "release json wrapped in a singleton array rejected" {
            $document = '[{"releases":[' + $validReleaseEntry + ']}]'
            Assert-StatsProReleaseJson -JsonText $document -ExpectedTag "v1.2.3" -ExpectedInterfaces @(120007)
        } "must be an object"
        Assert-ThrowsMatch "release json wrong version rejected" {
            Assert-StatsProReleaseJson -JsonText '{"releases":[{"name":"StatsPro","version":"v1.2.2","filename":"StatsPro-v1.2.3.zip","nolib":false,"metadata":[{"flavor":"mainline","interface":120007}]}]}' -ExpectedTag "v1.2.3" -ExpectedInterfaces @(120007)
        } "version"
        Assert-ThrowsMatch "release json wrong filename rejected" {
            Assert-StatsProReleaseJson -JsonText '{"releases":[{"name":"StatsPro","version":"v1.2.3","filename":"StatsPro-v1.2.3-1-gabc.zip","nolib":false,"metadata":[{"flavor":"mainline","interface":120007}]}]}' -ExpectedTag "v1.2.3" -ExpectedInterfaces @(120007)
        } "filename"
        Assert-ThrowsMatch "release json missing nolib rejected" {
            Assert-StatsProReleaseJson -JsonText '{"releases":[{"name":"StatsPro","version":"v1.2.3","filename":"StatsPro-v1.2.3.zip","metadata":[{"flavor":"mainline","interface":120007}]}]}' -ExpectedTag "v1.2.3" -ExpectedInterfaces @(120007)
        } "nolib"
        Assert-ThrowsMatch "release json nolib true rejected" {
            Assert-StatsProReleaseJson -JsonText '{"releases":[{"name":"StatsPro","version":"v1.2.3","filename":"StatsPro-v1.2.3.zip","nolib":true,"metadata":[{"flavor":"mainline","interface":120007}]}]}' -ExpectedTag "v1.2.3" -ExpectedInterfaces @(120007)
        } "nolib=true"
        Assert-ThrowsMatch "release json wrong flavor rejected" {
            Assert-StatsProReleaseJson -JsonText '{"releases":[{"name":"StatsPro","version":"v1.2.3","filename":"StatsPro-v1.2.3.zip","nolib":false,"metadata":[{"flavor":"classic","interface":120007}]}]}' -ExpectedTag "v1.2.3" -ExpectedInterfaces @(120007)
        } "flavor"
        Assert-ThrowsMatch "release json missing interface rejected" {
            Assert-StatsProReleaseJson -JsonText '{"releases":[{"name":"StatsPro","version":"v1.2.3","filename":"StatsPro-v1.2.3.zip","nolib":false,"metadata":[{"flavor":"mainline"}]}]}' -ExpectedTag "v1.2.3" -ExpectedInterfaces @(120007)
        } "interface"
        foreach ($badReleaseJson in @(
            '{"releases":{"name":"StatsPro","version":"v1.2.3","filename":"StatsPro-v1.2.3.zip","nolib":false,"metadata":[{"flavor":"mainline","interface":120007}]}}',
            '{"releases":[{"name":["StatsPro"],"version":"v1.2.3","filename":"StatsPro-v1.2.3.zip","nolib":false,"metadata":[{"flavor":"mainline","interface":120007}]}]}',
            '{"releases":[{"name":"StatsPro","version":[],"filename":"StatsPro-v1.2.3.zip","nolib":false,"metadata":[{"flavor":"mainline","interface":120007}]}]}',
            '{"releases":[{"name":"StatsPro","version":"v1.2.3","filename":[],"nolib":false,"metadata":[{"flavor":"mainline","interface":120007}]}]}',
            '{"releases":[{"name":"StatsPro","version":"v1.2.3","filename":"StatsPro-v1.2.3.zip","nolib":0,"metadata":[{"flavor":"mainline","interface":120007}]}]}',
            '{"releases":[{"name":"StatsPro","version":"v1.2.3","filename":"StatsPro-v1.2.3.zip","nolib":false,"metadata":{"flavor":"mainline","interface":120007}}]}',
            '{"releases":[{"name":"StatsPro","version":"v1.2.3","filename":"StatsPro-v1.2.3.zip","nolib":false,"metadata":[{"flavor":[],"interface":120007}]}]}',
            '{"releases":[{"name":"StatsPro","version":"v1.2.3","filename":"StatsPro-v1.2.3.zip","nolib":false,"metadata":[{"flavor":"mainline","interface":"120007"}]}]}',
            '{"releases":[{"name":"StatsPro","version":"v1.2.3","filename":"StatsPro-v1.2.3.zip","nolib":false,"metadata":[{"flavor":"mainline","interface":120006.7}]}]}'
        )) {
            Assert-ThrowsMatch "release json malformed field types rejected" {
                Assert-StatsProReleaseJson -JsonText $badReleaseJson -ExpectedTag "v1.2.3" -ExpectedInterfaces @(120007)
            } "release\.json"
        }

        Assert-ThrowsMatch "release json duplicate metadata rejected" {
            Assert-StatsProReleaseJson -JsonText '{"releases":[{"name":"StatsPro","version":"v1.2.3","filename":"StatsPro-v1.2.3.zip","nolib":false,"metadata":[{"flavor":"mainline","interface":120007},{"flavor":"mainline","interface":120007}]}]}' -ExpectedTag "v1.2.3" -ExpectedInterfaces @(120007)
        } "entry count"

        $noticeRoot = Join-Path $tempDir "notice-root"
        $noticeRequirements = @(Get-StatsProThirdPartyContract)
        foreach ($requirement in $noticeRequirements) {
            $runtimeSource = Join-Path $sourceRoot ($requirement.Path -replace "/", [System.IO.Path]::DirectorySeparatorChar)
            $runtimeTarget = Join-Path $noticeRoot ($requirement.Path -replace "/", [System.IO.Path]::DirectorySeparatorChar)
            New-Item -ItemType Directory -Path (Split-Path -Parent $runtimeTarget) -Force | Out-Null
            Copy-Item -LiteralPath $runtimeSource -Destination $runtimeTarget
            if (-not [string]::IsNullOrWhiteSpace($requirement.LicenseFile)) {
                $licenseSource = Join-Path $sourceRoot ($requirement.LicenseFile -replace "/", [System.IO.Path]::DirectorySeparatorChar)
                $licenseTarget = Join-Path $noticeRoot ($requirement.LicenseFile -replace "/", [System.IO.Path]::DirectorySeparatorChar)
                New-Item -ItemType Directory -Path (Split-Path -Parent $licenseTarget) -Force | Out-Null
                Copy-Item -LiteralPath $licenseSource -Destination $licenseTarget
            }
        }
        foreach ($relative in @("AntraktFontCatalog.lua", "AntraktFontNotice.lua") + @(Get-StatsProBundledFontFiles)) {
            $destination = Join-Path $noticeRoot $relative
            New-Item -ItemType Directory -Path (Split-Path -Parent $destination) -Force | Out-Null
            Copy-Item -LiteralPath (Join-Path $sourceRoot $relative) -Destination $destination
        }
        $noticePath = Join-Path $noticeRoot "THIRD-PARTY-NOTICES.md"
        Copy-Item -LiteralPath (Join-Path $sourceRoot "THIRD-PARTY-NOTICES.md") -Destination $noticePath
        $validNotice = Get-Content -LiteralPath $noticePath -Raw -Encoding UTF8
        Assert-StatsProThirdPartyMaterials -Root $noticeRoot

        Set-Content -LiteralPath $noticePath -Value ($validNotice -replace "(?ms)^## libs/LibStub/LibStub\.lua.*?(?=^## |\z)", "") -Encoding UTF8
        Assert-ThrowsMatch "notice missing library section rejected" {
            Assert-StatsProThirdPartyMaterials -Root $noticeRoot
        } "missing section"

        Set-Content -LiteralPath $noticePath -Value ($validNotice -replace "License: BSD-2-Clause", "License: MIT") -Encoding UTF8
        Assert-ThrowsMatch "notice wrong license rejected" {
            Assert-StatsProThirdPartyMaterials -Root $noticeRoot
        } "License: BSD-2-Clause"

        Set-Content -LiteralPath $noticePath -Value ($validNotice -replace $noticeRequirements[2].RuntimeSha256, ("0" * 64)) -Encoding UTF8
        Assert-ThrowsMatch "notice stale hash rejected" {
            Assert-StatsProThirdPartyMaterials -Root $noticeRoot
        } "SHA256"

        Set-Content -LiteralPath $noticePath -Value ($validNotice -replace $noticeRequirements[1].LicenseDeclarationSha256, ("0" * 64)) -Encoding UTF8
        Assert-ThrowsMatch "notice stale provenance hash rejected" {
            Assert-StatsProThirdPartyMaterials -Root $noticeRoot
        } "License declaration SHA256"

        Set-Content -LiteralPath $noticePath -Value $validNotice -Encoding UTF8
        Remove-Item -LiteralPath (Join-Path $noticeRoot $noticeRequirements[1].LicenseFile)
        Assert-ThrowsMatch "missing packaged license rejected" {
            Assert-StatsProThirdPartyMaterials -Root $noticeRoot
        } "Missing license text"

        Copy-Item -LiteralPath (Join-Path $sourceRoot $noticeRequirements[1].LicenseFile) -Destination (Join-Path $noticeRoot $noticeRequirements[1].LicenseFile)
        Set-Content -LiteralPath (Join-Path $noticeRoot $noticeRequirements[2].LicenseFile) -Value "modified" -Encoding UTF8
        Assert-ThrowsMatch "modified packaged license rejected" {
            Assert-StatsProThirdPartyMaterials -Root $noticeRoot
        } "License text.*SHA256"

        Copy-Item -LiteralPath (Join-Path $sourceRoot $noticeRequirements[2].LicenseFile) -Destination (Join-Path $noticeRoot $noticeRequirements[2].LicenseFile) -Force
        Set-Content -LiteralPath (Join-Path $noticeRoot $noticeRequirements[1].Path) -Value "modified" -Encoding UTF8
        Assert-ThrowsMatch "modified packaged runtime rejected" {
            Assert-StatsProThirdPartyMaterials -Root $noticeRoot
        } "runtime library.*SHA256"

        Assert-ThrowsMatch "missing package file rejected" {
            Assert-StatsProPackageEntries -Entries @(
                "StatsPro/CHANGELOG.md",
                "StatsPro/LICENSE",
                "StatsPro/StatsPro.toc",
                "StatsPro/StatsPro.lua",
                "StatsPro/StatsPro_ArchonTargets.lua",
                "StatsPro/textures/logo.png",
                "StatsPro/libs/LibStub/LibStub.lua",
                "StatsPro/libs/CallbackHandler-1.0/CallbackHandler-1.0.lua",
                "StatsPro/libs/LibSharedMedia-3.0/LibSharedMedia-3.0.lua"
            )
        } "THIRD-PARTY-NOTICES"
        foreach ($licenseFile in @($noticeRequirements | Where-Object { -not [string]::IsNullOrWhiteSpace($_.LicenseFile) } | ForEach-Object { "StatsPro/$($_.LicenseFile)" })) {
            Assert-ThrowsMatch "missing packaged license entry rejected" {
                Assert-StatsProPackageEntries -Entries @((Get-StatsProPackageFileContract).RequiredFiles | Where-Object { $_ -ne $licenseFile })
            } ([regex]::Escape($licenseFile))
        }
        Assert-ThrowsMatch "unexpected lib file rejected" {
            Assert-StatsProPackageEntries -Entries ((Get-StatsProPackageFileContract).RequiredFiles + "StatsPro/libs/LibStub/tests/test.lua")
        } "unexpected packaged lib file"
    }
    finally {
        if (Test-Path -LiteralPath $tempDir) {
            Remove-Item -LiteralPath $tempDir -Recurse -Force -ErrorAction SilentlyContinue
        }
    }
    Write-Host "Release artifact self-test passed."
}

if ($SelfTest) {
    Invoke-SelfTest
    return
}

if ($WriteReleaseJson) {
    $WithReleaseJson = $true
}

Assert-StatsProReleaseArtifact `
    -ZipPath $ZipPath `
    -ReleaseJsonPath $ReleaseJsonPath `
    -ExpectedTag $ExpectedTag `
    -PackagerProjectVersion $PackagerProjectVersion `
    -SourceRoot $SourceRoot `
    -ArchonMaxAgeDays $ArchonMaxAgeDays `
    -RequireExactPackagerProjectVersion:$RequireExactPackagerProjectVersion.IsPresent `
    -PackageOnly:$PackageOnly.IsPresent `
    -WithReleaseJson:$WithReleaseJson.IsPresent `
    -WriteReleaseJson:$WriteReleaseJson.IsPresent `
    -ForeverArchivePath $ForeverArchivePath `
    -RequireSelectedFlavors:$RequireSelectedFlavors.IsPresent
