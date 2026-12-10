[CmdletBinding()]
param(
    [string]$TocPath,
    [string]$CurseForgeVersionsJsonPath,
    [string]$WagoVersionsJsonPath,
    [switch]$SelfTest
)

$ErrorActionPreference = "Stop"
. (Join-Path $PSScriptRoot "release-check-contract.ps1")
. (Join-Path $PSScriptRoot "marketplace-version-contract.ps1")

function Get-MarketplaceProjectIds {
    param([string]$Path)

    $tocText = Get-Content -LiteralPath $Path -Raw -Encoding UTF8
    return Get-StatsProMarketplaceProjectIdsFromToc -Text $tocText
}

function Get-RequiredMarketplaceCredentials {
    param([hashtable]$EnvironmentValues = $null)

    if ($null -eq $EnvironmentValues) {
        $EnvironmentValues = @{
            CF_API_KEY = [Environment]::GetEnvironmentVariable("CF_API_KEY")
            WAGO_API_TOKEN = [Environment]::GetEnvironmentVariable("WAGO_API_TOKEN")
        }
    }

    $credentials = [ordered]@{}
    foreach ($name in @("CF_API_KEY", "WAGO_API_TOKEN")) {
        $value = [string]$EnvironmentValues[$name]
        if ([string]::IsNullOrWhiteSpace($value)) {
            throw "$name is required for the marketplace release preflight."
        }
        if (-not [System.StringComparer]::Ordinal.Equals($value, $value.Trim())) {
            throw "$name must not contain leading or trailing whitespace."
        }
        if ($value -match '[\x00-\x1F\x7F]') {
            throw "$name contains an invalid control character."
        }
        $credentials[$name] = $value
    }
    return $credentials
}

function Get-TocInterfaceValues {
    param([string]$Path)

    $tocText = Get-Content -LiteralPath $Path -Raw -Encoding UTF8
    $matches = [regex]::Matches($tocText, "^##\s+Interface:\s*(.+?)\s*$", [System.Text.RegularExpressions.RegexOptions]::Multiline)
    if ($matches.Count -eq 0) {
        throw "Missing TOC Interface in $Path."
    }
    if ($matches.Count -gt 1) {
        throw "Found multiple TOC Interface lines in $Path."
    }
    $interfaces = @($matches[0].Groups[1].Value -split "," | ForEach-Object { $_.Trim() } | Where-Object { $_ -ne "" })
    if ($interfaces.Count -eq 0) {
        throw "TOC Interface contains no values."
    }
    foreach ($interface in $interfaces) {
        if ($interface -notmatch "^\d{6}$") {
            throw "TOC Interface value '$interface' must be a six-digit Retail interface number."
        }
    }
    return @($interfaces)
}

function Get-RequiredRetailVersionsFromInterfaces {
    param([string[]]$Interfaces)

    $versions = @()
    foreach ($interface in $Interfaces) {
        if ($interface -notmatch "^\d{6}$") {
            throw "Cannot convert interface '$interface' to a Retail version."
        }
        $major = [int]$interface.Substring(0, 2)
        $minor = [int]$interface.Substring(2, 2)
        $patch = [int]$interface.Substring(4, 2)
        $versions += "$major.$minor.$patch"
    }
    return @($versions | Sort-Object { [version]$_ } -Unique)
}

function Get-MarketplaceHttpStatusCode {
    param($Exception)

    if ($null -eq $Exception) { return $null }
    try {
        if ($Exception.Data -and $Exception.Data.Contains("MarketplaceStatusCode")) {
            return [int]$Exception.Data["MarketplaceStatusCode"]
        }
    }
    catch {
    }
    try {
        if ($Exception.Response -and $Exception.Response.StatusCode) {
            return [int]$Exception.Response.StatusCode
        }
    }
    catch {
    }
    return $null
}

function Format-MarketplaceRequestFailure {
    param($Exception)

    $statusCode = Get-MarketplaceHttpStatusCode $Exception
    if ($null -ne $statusCode) {
        return "HTTP $statusCode"
    }
    if ($Exception) {
        return $Exception.GetType().Name
    }
    return "unknown error"
}

function Test-MarketplaceAuthFailure {
    param($Exception)

    $statusCode = Get-MarketplaceHttpStatusCode $Exception
    return $null -ne $statusCode -and @(401, 403) -contains [int]$statusCode
}

function Test-MarketplaceRequestRetryable {
    param($Exception)

    $statusCode = Get-MarketplaceHttpStatusCode $Exception
    if ($null -eq $statusCode) { return $true }
    return @(408, 429, 500, 502, 503, 504) -contains [int]$statusCode
}

function Invoke-MarketplaceWebRequest {
    param(
        [string]$Uri,
        [hashtable]$Headers = @{},
        [string]$Description,
        [int]$TimeoutSec = 30,
        [int]$MaxAttempts = 3,
        [int]$InitialDelaySeconds = 2,
        [int]$MaxDelaySeconds = 10,
        [scriptblock]$Request = $null,
        [scriptblock]$Sleep = $null
    )

    if ([string]::IsNullOrWhiteSpace($Uri)) { throw "Marketplace request URI is required." }
    if ([string]::IsNullOrWhiteSpace($Description)) { throw "Marketplace request description is required." }
    if ($TimeoutSec -le 0) { throw "TimeoutSec must be positive." }
    if ($MaxAttempts -lt 1) { throw "MaxAttempts must be at least 1." }
    if ($InitialDelaySeconds -lt 0) { throw "InitialDelaySeconds must be non-negative." }
    if ($MaxDelaySeconds -lt 0) { throw "MaxDelaySeconds must be non-negative." }

    if ($null -eq $Request) {
        $Request = {
            param([string]$RequestUri, [hashtable]$RequestHeaders, [int]$RequestTimeoutSec)
            Invoke-WebRequest -Uri $RequestUri -Headers $RequestHeaders -UseBasicParsing -TimeoutSec $RequestTimeoutSec -MaximumRedirection 0
        }
    }
    if ($null -eq $Sleep) {
        $Sleep = {
            param([int]$Seconds)
            Start-Sleep -Seconds $Seconds
        }
    }

    for ($attempt = 1; $attempt -le $MaxAttempts; $attempt++) {
        try {
            return (& $Request $Uri $Headers $TimeoutSec)
        }
        catch {
            $failure = Format-MarketplaceRequestFailure $_.Exception
            if (Test-MarketplaceAuthFailure $_.Exception) {
                throw ("Failed to fetch {0} from {1}: auth/permission failure: {2}" -f $Description, $Uri, $failure)
            }
            if (-not (Test-MarketplaceRequestRetryable $_.Exception)) {
                throw ("Failed to fetch {0} from {1}: {2}" -f $Description, $Uri, $failure)
            }
            if ($attempt -ge $MaxAttempts) {
                throw ("Failed to fetch {0} from {1} after {2} attempt(s): {3}" -f $Description, $Uri, $MaxAttempts, $failure)
            }

            $delaySeconds = [int][Math]::Min($MaxDelaySeconds, $InitialDelaySeconds * [Math]::Pow(2, $attempt - 1))
            Write-Warning ("Marketplace request attempt {0}/{1} failed for {2}: {3}. Retrying in {4} second(s)." -f $attempt, $MaxAttempts, $Description, $failure, $delaySeconds)
            if ($delaySeconds -gt 0) {
                & $Sleep $delaySeconds
            }
        }
    }
}

function Invoke-CurseForgeCredentialProbe {
    param(
        [string]$ApiKey,
        [scriptblock]$Request = $null
    )

    return Invoke-MarketplaceWebRequest `
        -Uri "https://wow.curseforge.com/api/game/wow/versions" `
        -Headers @{ "x-api-token" = $ApiKey } `
        -Description "CurseForge credential probe" `
        -Request $Request
}

function Invoke-WagoProjectExistenceProbe {
    param(
        [string]$ProjectId,
        [scriptblock]$Request = $null
    )

    $response = Invoke-MarketplaceWebRequest `
        -Uri "https://addons.wago.io/addons/$ProjectId" `
        -Description "Wago public project existence probe" `
        -Request $Request
    Assert-StatsProWagoProjectPage -Html ([string]$response.Content) -ExpectedProjectId $ProjectId
    return $response
}

function Read-JsonTextOrFetch {
    param(
        [string]$Path,
        [string]$Uri,
        [hashtable]$Headers = @{},
        [string]$Description
    )

    if (-not [string]::IsNullOrWhiteSpace($Path)) {
        return Get-Content -LiteralPath $Path -Raw -Encoding UTF8
    }

    try {
        $response = Invoke-MarketplaceWebRequest -Uri $Uri -Headers $Headers -Description $Description
        return [string]$response.Content
    }
    catch {
        throw "Failed to fetch $Description from $Uri`: $($_.Exception.Message)"
    }
}

function Assert-MarketplaceVersions {
    param(
        [string]$TocPath,
        [string]$CurseForgeVersionsJsonPath,
        [string]$WagoVersionsJsonPath
    )

    $projectIds = Get-MarketplaceProjectIds -Path $TocPath
    $credentials = Get-RequiredMarketplaceCredentials
    $interfaces = @(Get-TocInterfaceValues -Path $TocPath)
    $requiredVersions = @(Get-RequiredRetailVersionsFromInterfaces -Interfaces $interfaces)

    $cfApiKey = $credentials.CF_API_KEY

    $curseForgeProbe = Invoke-CurseForgeCredentialProbe -ApiKey $cfApiKey
    if ([string]::IsNullOrWhiteSpace([string]$curseForgeProbe.Content)) {
        throw "CurseForge credential probe returned an empty response."
    }
    $curseForgeJson = if ([string]::IsNullOrWhiteSpace($CurseForgeVersionsJsonPath)) {
        [string]$curseForgeProbe.Content
    }
    else {
        Read-JsonTextOrFetch `
            -Path $CurseForgeVersionsJsonPath `
            -Uri "https://wow.curseforge.com/api/game/wow/versions" `
            -Description "CurseForge game versions"
    }
    [void](Resolve-StatsProCurseForgeVersionIdMap -Json $curseForgeJson -RequiredVersions $requiredVersions)
    [void](Invoke-WagoProjectExistenceProbe -ProjectId $projectIds.Wago)

    $wagoJson = Read-JsonTextOrFetch `
        -Path $WagoVersionsJsonPath `
        -Uri "https://addons.wago.io/api/data/game" `
        -Description "Wago game versions"
    [void](Resolve-StatsProWagoVersionSelection -Json $wagoJson -RequiredVersions $requiredVersions -RequireDirectCompatibilityMatch)

    Write-Host "Marketplace preflight passed for Retail $($requiredVersions -join ', '): required keys are present, the CurseForge token is valid, and Wago project existence is valid."
    Write-Warning "CurseForge does not publish a read-only upload-permission probe, and Wago does not publish a read-only API-key validation endpoint. This gate does not make mutation-shaped requests to either service."
}

function Invoke-SelfTest {
    $versions = Get-RequiredRetailVersionsFromInterfaces -Interfaces @("120100")
    if (($versions -join ",") -ne "12.1.0") {
        throw "Expected TOC interface conversion to 12.1.0; got $($versions -join ',')"
    }
    $dualVersions = Get-RequiredRetailVersionsFromInterfaces -Interfaces @("120100", "120105")
    if (($dualVersions -join ",") -ne "12.1.0,12.1.5") {
        throw "Expected Retail and PTR interface conversion; got $($dualVersions -join ',')"
    }

    $validCredentials = @{
        CF_API_KEY = "cf-self-test-secret"
        WAGO_API_TOKEN = "wago-self-test-secret"
        WOWI_API_TOKEN = "wowi-self-test-secret"
    }
    $resolvedCredentials = Get-RequiredMarketplaceCredentials -EnvironmentValues $validCredentials
    if ($resolvedCredentials.Count -ne 2) {
        throw "Marketplace credential set should contain exactly two values."
    }
    foreach ($missingName in @("CF_API_KEY", "WAGO_API_TOKEN")) {
        foreach ($missingValue in @($null, "", "   ")) {
            $case = $validCredentials.Clone()
            $case[$missingName] = $missingValue
            Assert-ThrowsMatch "$missingName missing value rejected" {
                [void](Get-RequiredMarketplaceCredentials -EnvironmentValues $case)
            } $missingName
        }
    }
    Assert-ThrowsMatch "multiple missing credentials fail closed" {
        [void](Get-RequiredMarketplaceCredentials -EnvironmentValues @{
            CF_API_KEY = " "
            WAGO_API_TOKEN = ""
        })
    } "CF_API_KEY"
    Assert-ThrowsMatch "credential control character rejected" {
        [void](Get-RequiredMarketplaceCredentials -EnvironmentValues @{
            CF_API_KEY = "cf`nsecret"
            WAGO_API_TOKEN = "wago-self-test-secret"
        })
    } "CF_API_KEY.*control"
    Assert-ThrowsMatch "credential surrounding whitespace rejected" {
        [void](Get-RequiredMarketplaceCredentials -EnvironmentValues @{
            CF_API_KEY = "cf-self-test-secret"
            WAGO_API_TOKEN = " wago-self-test-secret "
        })
    } "WAGO_API_TOKEN.*whitespace"

    $tocFixture = @'
## Interface: 120100
## X-Curse-Project-ID: 1525100
## X-Wago-ID: EGPemEN1
## X-WoWI-ID: 27130
'@
    $localFixturePath = Join-Path ([System.IO.Path]::GetTempPath()) ("statspro-marketplace-[literal]-" + [guid]::NewGuid().ToString("N") + ".tmp")
    try {
        Set-Content -LiteralPath $localFixturePath -Value $tocFixture -Encoding UTF8
        $projectIds = Get-MarketplaceProjectIds -Path $localFixturePath
        if ($projectIds.CurseForge -ne "1525100" -or $projectIds.Wago -ne "EGPemEN1" -or $projectIds.WowInterface -ne "27130") {
            throw "Marketplace project ID mapping mismatch."
        }
        Set-Content -LiteralPath $localFixturePath -Value '[{"id":120100,"gameVersionTypeID":517,"name":"12.1.0"}]' -Encoding UTF8
        $localJson = Read-JsonTextOrFetch -Path $localFixturePath -Description 'local version fixture'
        $localVersions = @(Resolve-StatsProCurseForgeVersionIdMap -Json $localJson -RequiredVersions '12.1.0')
        if ($localVersions.Count -ne 1 -or $localVersions[0] -ne 120100) {
            throw "Marketplace version fixture did not resolve from its literal path."
        }
    }
    finally {
        Remove-Item -LiteralPath $localFixturePath -Force -ErrorAction SilentlyContinue
    }
    Assert-ThrowsMatch "duplicate marketplace ID rejected" {
        [void](Get-RequiredTocMetadataValue `
            -TocText ($tocFixture + "`n## X-Wago-ID: EGPemEN1") `
            -Key "X-Wago-ID" `
            -ExpectedValue "EGPemEN1" `
            -ValuePattern '^[A-Za-z0-9]{8}$')
    } "exactly one X-Wago-ID"
    Assert-ThrowsMatch "empty duplicate marketplace ID rejected" {
        [void](Get-StatsProMarketplaceProjectIdsFromToc -Text ($tocFixture + "`n## x-wago-id:"))
    } "exactly one X-Wago-ID"
    Assert-ThrowsMatch "missing Retail marketplace ID rejected" {
        [void](Get-StatsProMarketplaceProjectIdsFromToc -Text ($tocFixture -replace 'X-Curse-Project-ID', 'Other'))
    } "exactly one X-Curse-Project-ID"
    Assert-ThrowsMatch "wrong marketplace ID rejected" {
        [void](Get-RequiredTocMetadataValue `
            -TocText "## X-WoWI-ID: 99999" `
            -Key "X-WoWI-ID" `
            -ExpectedValue "27130" `
            -ValuePattern '^\d+$')
    } "configured StatsPro project '27130'"
    Assert-ThrowsMatch "malformed marketplace ID rejected" {
        [void](Get-RequiredTocMetadataValue `
            -TocText "## X-Curse-Project-ID: not-a-number" `
            -Key "X-Curse-Project-ID" `
            -ExpectedValue "1525100" `
            -ValuePattern '^\d+$')
    } "invalid format"

    $cfValid = @'
[
  {"id": 120100, "gameVersionTypeID": 517, "name": "12.1.0"},
  {"id": 120105, "gameVersionTypeID": 517, "name": "12.1.5"},
  {"id": 1, "gameVersionTypeID": 732, "name": "12.0.7"}
]
'@
    $wagoExactValid = @'
{"patches":{"retail":["12.1.0"],"classic":["1.15.8"]}}
'@
    $wagoAggregateValid = @'
{"patches":{"retail":["12.0.0"],"classic":["1.15.8"]}}
'@
    $wagoRequestedVersionFallbackValid = @'
{"patches":{"retail":["12.1.0","12.0.0"],"classic":["1.15.8"]}}
'@

    $cfProbeState = @{ Attempts = 0; Header = $null; Uri = $null }
    $cfProbe = Invoke-CurseForgeCredentialProbe `
        -ApiKey $validCredentials.CF_API_KEY `
        -Request {
            param([string]$RequestUri, [hashtable]$RequestHeaders, [int]$RequestTimeoutSec)
            $cfProbeState.Attempts++
            $cfProbeState.Header = $RequestHeaders["x-api-token"]
            $cfProbeState.Uri = $RequestUri
            return [pscustomobject]@{ Content = $cfValid }
        }
    if ($cfProbeState.Attempts -ne 1 -or $cfProbeState.Header -ne $validCredentials.CF_API_KEY -or
        $cfProbeState.Uri -ne "https://wow.curseforge.com/api/game/wow/versions" -or
        $cfProbeState.Uri.Contains($validCredentials.CF_API_KEY) -or [string]::IsNullOrWhiteSpace([string]$cfProbe.Content)) {
        throw "CurseForge credential probe request binding failed."
    }

    $wagoProbeState = @{ Attempts = 0; HeaderCount = -1; Uri = $null }
    [void](Invoke-WagoProjectExistenceProbe `
        -ProjectId "EGPemEN1" `
        -Request {
            param([string]$RequestUri, [hashtable]$RequestHeaders, [int]$RequestTimeoutSec)
            $wagoProbeState.Attempts++
            $wagoProbeState.HeaderCount = $RequestHeaders.Count
            $wagoProbeState.Uri = $RequestUri
            return [pscustomobject]@{ Content = '<meta property="og:url" content="https://addons.wago.io/addons/EGPemEN1" />' }
        })
    if ($wagoProbeState.Attempts -ne 1 -or $wagoProbeState.HeaderCount -ne 0 -or
        $wagoProbeState.Uri -ne "https://addons.wago.io/addons/EGPemEN1" -or
        $wagoProbeState.Uri.Contains($validCredentials.WAGO_API_TOKEN)) {
        throw "Wago non-mutating project-existence probe request binding failed."
    }
    Assert-ThrowsMatch "wrong Wago project page rejected" {
        Assert-StatsProWagoProjectPage `
            -Html '<meta property="og:url" content="https://addons.wago.io/addons/notstats" />' `
            -ExpectedProjectId "EGPemEN1"
    } "does not identify"
    $curseForgeIds = @(Resolve-StatsProCurseForgeVersionIdMap -Json $cfValid -RequiredVersions $versions)
    if (($curseForgeIds -join ',') -ne '120100') {
        throw "CurseForge version mapping returned unexpected IDs '$($curseForgeIds -join ',')'."
    }
    $dualCurseForgeIds = @(Resolve-StatsProCurseForgeVersionIdMap -Json $cfValid -RequiredVersions $dualVersions)
    if (($dualCurseForgeIds -join ',') -ne '120100,120105') {
        throw "Retail and PTR CurseForge version mapping returned unexpected IDs '$($dualCurseForgeIds -join ',')'."
    }
    [void](Resolve-StatsProWagoVersionSelection -Json $wagoExactValid -RequiredVersions $versions -RequireDirectCompatibilityMatch)
    [void](Resolve-StatsProWagoVersionSelection -Json $wagoAggregateValid -RequiredVersions $versions -RequireDirectCompatibilityMatch)
    [void](Resolve-StatsProWagoVersionSelection -Json $wagoRequestedVersionFallbackValid -RequiredVersions $versions -RequireDirectCompatibilityMatch)

    Assert-ThrowsMatch "missing CurseForge version rejected" {
        [void](Resolve-StatsProCurseForgeVersionIdMap -Json '[{"id":1,"gameVersionTypeID":517,"name":"12.0.7"}]' -RequiredVersions $versions)
    } "12\.1\.0"
    Assert-ThrowsMatch "duplicate CurseForge version rejected" {
        [void](Resolve-StatsProCurseForgeVersionIdMap -Json '[{"id":1,"gameVersionTypeID":517,"name":"12.1.0"},{"id":2,"gameVersionTypeID":517,"name":"12.1.0"}]' -RequiredVersions $versions)
    } "12\.1\.0"
    Assert-ThrowsMatch "distinct CurseForge versions cannot share a canonical ID" {
        [void](Resolve-StatsProCurseForgeVersionIdMap `
            -Json '[{"id":120100,"gameVersionTypeID":517,"name":"12.1.0"},{"id":"120100","gameVersionTypeID":517,"name":"12.1.5"}]' `
            -RequiredVersions $dualVersions)
    } "duplicate game version ID"
    foreach ($invalidId in @('1.5', 'true', '1e3')) {
        Assert-ThrowsMatch "non-Int32 CurseForge version id '$invalidId' rejected" {
            [void](Resolve-StatsProCurseForgeVersionIdMap `
                -Json "[{`"id`":$invalidId,`"gameVersionTypeID`":517,`"name`":`"12.1.0`"}]" `
                -RequiredVersions @('12.1.0'))
        } "invalid positive Int32 id"
    }
    foreach ($case in @(
        @{ Flavor = 'Retail'; Version = '12.1.0'; TypeId = 517; OtherTypeId = 88568 },
        @{ Flavor = 'Forever'; Version = '1.60.1'; TypeId = 88568; OtherTypeId = 517 }
    )) {
        $typeId = $case.TypeId
        $version = $case.Version
        $flavor = $case.Flavor
        $entryFormat = '{{"id":{0},"gameVersionTypeID":{1},"name":"{2}"}}'
        $entry = $entryFormat -f 120100, ('"{0}"' -f $typeId), $version
        $otherFlavorEntry = $entryFormat -f 1, $case.OtherTypeId, $version
        $ids = @(Resolve-StatsProCurseForgeVersionIdMap -Json "[$otherFlavorEntry,$entry]" -RequiredVersions @($version) -Flavor $flavor)
        if ($ids.Count -ne 1 -or $ids[0] -ne 120100) {
            throw "$flavor must select only the exact game version category."
        }
        Assert-ThrowsMatch "$flavor CurseForge response must be an array" {
            [void](Resolve-StatsProCurseForgeVersionIdMap -Json $entry -RequiredVersions @($version) -Flavor $flavor)
        } "must be an array"
        Assert-ThrowsMatch "$flavor Wago response must be an object" {
            $wrapped = '[{{"patches":{{"{0}":["{1}"]}}}}]' -f $flavor.ToLowerInvariant(), $version
            [void](Resolve-StatsProWagoVersionSelection -Json $wrapped -RequiredVersions @($version) -Flavor $flavor)
        } "must contain a patches object"
        Assert-ThrowsMatch "$flavor Wago patches must be an array" {
            $scalar = '{{"patches":{{"{0}":"{1}"}}}}' -f $flavor.ToLowerInvariant(), $version
            [void](Resolve-StatsProWagoVersionSelection -Json $scalar -RequiredVersions @($version) -Flavor $flavor)
        } "must contain patches\..* as an array"
        foreach ($invalidTypeId in @("${typeId}.25", 'true', 'null', '2147483648')) {
            $invalidEntry = $entryFormat -f 2, $invalidTypeId, $version
            foreach ($json in @("[$invalidEntry]", "[$entry,$invalidEntry]")) {
                Assert-ThrowsMatch "$flavor invalid category '$invalidTypeId' rejected" {
                    [void](Resolve-StatsProCurseForgeVersionIdMap -Json $json -RequiredVersions @($version) -Flavor $flavor)
                } "invalid positive Int32 gameVersionTypeID"
            }
        }
    }
    Assert-ThrowsMatch "missing Wago version and aggregate rejected" {
        [void](Resolve-StatsProWagoVersionSelection -Json '{"patches":{"retail":["12.0.7"]}}' -RequiredVersions $versions -RequireDirectCompatibilityMatch)
    } "12\.1\.0"
    Assert-ThrowsMatch "ignored Wago Retail versions rejected" {
        [void](Resolve-StatsProWagoVersionSelection -Json '{"patches":{"retail":[]}}' -RequiredVersions $versions -RequireDirectCompatibilityMatch)
    } "ignore Retail"
    Assert-ThrowsMatch "duplicate Wago version rejected" {
        [void](Resolve-StatsProWagoVersionSelection -Json '{"patches":{"retail":["12.0.7","12.0.7","12.1.0"]}}' -RequiredVersions $versions -RequireDirectCompatibilityMatch)
    } "duplicate version '12\.0\.7'"
    Assert-ThrowsMatch "unexpected Wago Packager fallback rejected" {
        [void](Resolve-StatsProWagoVersionSelection -Json '{"patches":{"retail":["12.0.9","12.0.7","12.0.0"]}}' -RequiredVersions $versions -RequireDirectCompatibilityMatch)
    } "unexpected fallback '12\.0\.9'"
    Assert-ThrowsMatch "bad interface rejected" {
        [void](Get-RequiredRetailVersionsFromInterfaces -Interfaces @("12005"))
    } "12005"

    $retryState = @{ Attempts = 0; Delays = @(); Timeouts = @(); SawTokenHeader = $false }
    $retryResponse = Invoke-MarketplaceWebRequest `
        -Uri "https://example.invalid/retry" `
        -Headers @{ "x-api-token" = "secret-value" } `
        -Description "retry self-test" `
        -TimeoutSec 17 `
        -MaxAttempts 3 `
        -InitialDelaySeconds 1 `
        -MaxDelaySeconds 5 `
        -Request {
            param([string]$RequestUri, [hashtable]$RequestHeaders, [int]$RequestTimeoutSec)
            $retryState.Attempts = [int]$retryState.Attempts + 1
            $retryState.Timeouts += $RequestTimeoutSec
            if ($RequestHeaders["x-api-token"] -eq "secret-value") {
                $retryState.SawTokenHeader = $true
            }
            if ($RequestUri -ne "https://example.invalid/retry") {
                throw "retry request URI binding failed"
            }
            if ($retryState.Attempts -lt 3) {
                $ex = [System.Exception]::new("transient marketplace self-test")
                $ex.Data["MarketplaceStatusCode"] = 503
                throw $ex
            }
            return [pscustomobject]@{ Content = "ok" }
        } `
        -Sleep {
            param([int]$Seconds)
            $retryState.Delays += $Seconds
        }
    if ($retryResponse.Content -ne "ok") {
        throw "Marketplace retry response content mismatch."
    }
    if ($retryState.Attempts -ne 3) {
        throw "Marketplace retry should use 3 attempts, got $($retryState.Attempts)."
    }
    if (($retryState.Delays -join ",") -ne "1,2") {
        throw "Marketplace retry delays should be 1,2; got $($retryState.Delays -join ',')."
    }
    if (($retryState.Timeouts | Sort-Object -Unique) -join "," -ne "17") {
        throw "Marketplace retry should pass the configured timeout to every request."
    }
    if (-not $retryState.SawTokenHeader) {
        throw "Marketplace retry should pass request headers to the transport."
    }

    $authState = @{ Attempts = 0; Delays = @() }
    Assert-ThrowsMatch "auth failure is not retried" {
        [void](Invoke-MarketplaceWebRequest `
            -Uri "https://example.invalid/auth" `
            -Headers @{ "x-api-token" = "secret-value" } `
            -Description "auth self-test" `
            -MaxAttempts 3 `
            -InitialDelaySeconds 1 `
            -Request {
                param([string]$RequestUri, [hashtable]$RequestHeaders, [int]$RequestTimeoutSec)
                $authState.Attempts = [int]$authState.Attempts + 1
                $ex = [System.Exception]::new("forbidden marketplace self-test")
                $ex.Data["MarketplaceStatusCode"] = 403
                throw $ex
            } `
            -Sleep {
                param([int]$Seconds)
                $authState.Delays += $Seconds
            })
    } "auth/permission.*HTTP 403"
    if ($authState.Attempts -ne 1) {
        throw "Marketplace auth failure should not retry, got $($authState.Attempts) attempt(s)."
    }
    if ($authState.Delays.Count -ne 0) {
        throw "Marketplace auth failure should not sleep before failing."
    }

    $exhaustionState = @{ Attempts = 0; Delays = @() }
    Assert-ThrowsMatch "retry exhaustion reports attempts" {
        [void](Invoke-MarketplaceWebRequest `
            -Uri "https://example.invalid/exhaustion" `
            -Description "exhaustion self-test" `
            -MaxAttempts 3 `
            -InitialDelaySeconds 1 `
            -MaxDelaySeconds 5 `
            -Request {
                param([string]$RequestUri, [hashtable]$RequestHeaders, [int]$RequestTimeoutSec)
                $exhaustionState.Attempts = [int]$exhaustionState.Attempts + 1
                $ex = [System.Exception]::new("still unavailable marketplace self-test")
                $ex.Data["MarketplaceStatusCode"] = 503
                throw $ex
            } `
            -Sleep {
                param([int]$Seconds)
                $exhaustionState.Delays += $Seconds
            })
    } "after 3 attempt\(s\).*HTTP 503"
    if ($exhaustionState.Attempts -ne 3) {
        throw "Marketplace retry exhaustion should use 3 attempts, got $($exhaustionState.Attempts)."
    }
    if (($exhaustionState.Delays -join ",") -ne "1,2") {
        throw "Marketplace retry exhaustion delays should be 1,2; got $($exhaustionState.Delays -join ',')."
    }

    $terminalState = @{ Attempts = 0 }
    $terminalSecret = "T2-76-TERMINAL-SECRET-CANARY"
    $terminalMessage = $null
    try {
        [void](Invoke-MarketplaceWebRequest `
            -Uri "https://example.invalid/terminal" `
            -Headers @{ "x-api-token" = $terminalSecret } `
            -Description "terminal self-test" `
            -MaxAttempts 3 `
            -Request {
                param([string]$RequestUri, [hashtable]$RequestHeaders, [int]$RequestTimeoutSec)
                $terminalState.Attempts++
                $ex = [System.Exception]::new("API token is malformed. Token provided: $terminalSecret")
                $ex.Data["MarketplaceStatusCode"] = 400
                throw $ex
            })
    }
    catch {
        $terminalMessage = $_.Exception.Message
    }
    if ($terminalState.Attempts -ne 1 -or [string]::IsNullOrWhiteSpace($terminalMessage) -or
        $terminalMessage -notmatch "HTTP 400" -or $terminalMessage.Contains($terminalSecret)) {
        throw "Terminal marketplace failures must fail once with a redacted status-only diagnostic."
    }

    $retrySecret = "T2-76-RETRY-SECRET-CANARY"
    $redactionOutput = & {
        try {
            [void](Invoke-MarketplaceWebRequest `
                -Uri "https://example.invalid/redaction" `
                -Headers @{ "Authorization" = "Bearer $retrySecret" } `
                -Description "redaction self-test" `
                -MaxAttempts 2 `
                -InitialDelaySeconds 0 `
                -Request {
                    param([string]$RequestUri, [hashtable]$RequestHeaders, [int]$RequestTimeoutSec)
                    $ex = [System.Exception]::new("reflected credential $retrySecret")
                    $ex.Data["MarketplaceStatusCode"] = 503
                    throw $ex
                } `
                -Sleep { param([int]$Seconds) })
        }
        catch {
            $_.Exception.Message
        }
    } 3>&1 | Out-String
    if ($redactionOutput.Contains($retrySecret) -or $redactionOutput -notmatch "HTTP 503") {
        throw "Marketplace retry diagnostics must redact reflected credential values."
    }
    Write-Host "Marketplace version self-test passed."
}

if ($SelfTest) {
    Invoke-SelfTest
    return
}

if (-not $PSBoundParameters.ContainsKey('TocPath')) {
    $TocPath = Join-Path (Split-Path -Parent $PSScriptRoot) "StatsPro.toc"
}
Assert-MarketplaceVersions `
    -TocPath $TocPath `
    -CurseForgeVersionsJsonPath $CurseForgeVersionsJsonPath `
    -WagoVersionsJsonPath $WagoVersionsJsonPath
