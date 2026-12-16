$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'manage-forever-release.ps1') -LibraryOnly
$checks = 0
function Assert-Test([bool]$Value, [string]$Description) {
    if (-not $Value) { throw "Forever manager self-test failed: $Description" }
    $script:checks++
}
function Assert-Rejected([scriptblock]$Action, [string]$Description) {
    $rejected = $false
    try { & $Action } catch { $rejected = $true }
    Assert-Test $rejected $Description
}
# Production waits remain bounded; the fake API advances on reads instead of time.
$script:visibilityWaits = 0
function Start-Sleep { param([int]$Seconds) $script:visibilityWaits++ }
# Exercise the production resolver before the release-state mock replaces it.
& {
    $script:resolverExitCode = 0
    $script:resolverOutput = 'bounded resolver fixture'
    function Get-Command {
        param([string]$Name, [string]$CommandType, [string]$ErrorAction)
        Assert-Test ($Name -ceq 'gh' -and $CommandType -ceq 'Application') 'resolver requests the GitHub executable'
        return @([pscustomobject]@{ Source = '/usr/bin/gh' }, [pscustomobject]@{ Source = '/bin/gh' })
    }
    function Invoke-StatsProNativeCapture {
        param([string]$FilePath, [string[]]$Arguments, [int]$TimeoutSeconds, [string]$Description)
        Assert-Test ($FilePath -ceq '/usr/bin/gh') 'multiple executable matches resolve to exactly the first path'
        Assert-Test (($Arguments -join ' ') -ceq 'api user' -and $TimeoutSeconds -eq 60) 'resolved executable preserves arguments and timeout'
        return [pscustomobject]@{ ExitCode = $script:resolverExitCode; Output = @($script:resolverOutput) }
    }
    Assert-Test ((Invoke-ForeverGh -Arguments @('api', 'user')) -ceq 'bounded resolver fixture') 'production GitHub invoker accepts multiple PATH matches'
    $script:resolverExitCode = 1
    $script:resolverOutput = 'gh: Not Found (HTTP 404)'
    Assert-Rejected { Invoke-ForeverGh -Arguments @('api', 'user') } 'a failed inventory request never becomes an empty inventory'
}
# REST's release-by-tag endpoint may return 404 for drafts. Exercise the actual
# reader against the same paginated inventory shape used by the stable manager.
& {
    $context = [pscustomobject]@{ Repository = 'Owner/StatsPro'; Tag = 'forever-v1.2.3' }
    $script:inventoryJson = '[[{"id":1,"tag_name":"v1.2.3","draft":false}],[{"id":2,"tag_name":"forever-v1.2.3","draft":true}]]'
    function Invoke-ForeverGh {
        param([string[]]$Arguments, [switch]$AllowMissing)
        if ($Arguments -contains "repos/$($context.Repository)/releases/tags/$($context.Tag)") { return $null }
        Assert-Test ($Arguments -contains '--paginate' -and $Arguments -contains '--slurp' -and $Arguments -contains "repos/$($context.Repository)/releases?per_page=100" -and $Arguments -contains 'Accept: application/vnd.github+json' -and $Arguments -contains 'X-GitHub-Api-Version: 2026-03-10') 'draft lookup uses the supported complete inventory and API version'
        return $script:inventoryJson
    }
    $draft = Get-ForeverRelease $context
    Assert-Test ($null -ne $draft -and $draft.id -eq 2 -and $draft.draft -eq $true) 'draft remains discoverable when the by-tag endpoint is unavailable'
    $script:inventoryJson = '[[{"id":2,"tag_name":"forever-v1.2.3","draft":true}],[{"id":3,"tag_name":"forever-v1.2.3","draft":true}]]'
    Assert-Rejected { Get-ForeverRelease $context } 'duplicate exact tags across pages fail closed'
    foreach ($malformed in @('{}', '[]', '[{}]', '[[null]]', '[[{"id":2,"tag_name":"forever-v1.2.3","draft":"true"}]]')) {
        $script:inventoryJson = $malformed
        Assert-Rejected { Get-ForeverRelease $context } 'malformed release inventory fails closed'
    }
    $script:inventoryJson = '[[]]'
    Assert-Test ($null -eq (Get-ForeverRelease $context)) 'a genuinely empty complete inventory permits initial publication'
}
$fixture = Join-Path ([IO.Path]::GetTempPath()) ("statspro-forever-manager-test-" + [guid]::NewGuid().ToString('N') + '.zip')
[IO.File]::WriteAllText($fixture, 'bounded archive fixture')
try {
    $context = [pscustomobject]@{ Repository = 'Owner/StatsPro'; Tag = 'forever-v1.18.1'; Commit = ('a' * 40)
        Version = '1.18.1'; IsPrerelease = $true; RunId = '123'; RunAttempt = '1'; Notes = "# Forever changelog`n`n## 1.18.1`nCurrent notes`n`n## 1.18.0`nOriginal notes"
        ArchivePath = $fixture; ArchiveName = 'StatsPro-v1.18.1-Forever-beta.zip'; ArchiveSize = (Get-Item $fixture).Length
        ArchiveSha256 = (Get-FileHash $fixture -Algorithm SHA256).Hash.ToLowerInvariant(); CandidateSha256 = ('b' * 64) }
    Assert-Test ((Get-ForeverGitHubNotes $context) -ceq $context.Notes) 'short history is unchanged'
    $hidden = $context.PSObject.Copy()
    $hidden.Notes = "## 1.18.1 - 04-Dec-2026`nNew`n<!--`n## 1.18.0 - 03-Dec-2026`n" + ('x' * 125000) + "`n-->"
    Assert-Rejected { Get-ForeverGitHubNotes $hidden | Out-Null } 'a hidden heading cannot split an oversized day'
    $large = $context.PSObject.Copy()
    $large.Notes = "# Changelog`n`n## 1.18.1 - 04-Dec-2026`nNew`n`n## 1.18.0 - 03-Dec-2026`n" + ('x' * 124900)
    $large.Notes = Get-ForeverGitHubNotes $large
    Assert-Test ($large.Notes.EndsWith("[Continue from 03-Dec-2026](https://github.com/Owner/StatsPro/blob/$($large.Commit)/CHANGELOG-FOREVER.md?plain=1#L6)")) 'the final marker forces a Forever continuation'
    foreach ($phase in 'prepared', 'marketplace-started', 'asset-upload-started') {
        $body = Get-ForeverReleaseBody $large $phase
        Assert-Test ($body.Length -le 120000 -and $body.StartsWith($large.Notes + "`n`n<!--")) 'all phases use the same history'
    }
    $script:remote = $null
    $script:mutations = [Collections.Generic.List[string]]::new()
    $script:attestedCommit = $context.Commit
    $script:remoteCommit = $context.Commit
    $script:remoteType = 'commit'
    $script:remoteTagObjectReads = 0
    $script:tagReadFailuresRemaining = 0
    $script:inventoryReadFailuresRemaining = 0
    $script:failUpload = $false
    $script:attestationFailuresRemaining = 0
    $script:visibilityLagReads = 0
    $script:staleInventory = '[[]]'
    $script:successfulMutationRepliesLost = 0
    $script:loseSuccessfulMutationReply = $true
    $contextBefore = $context | ConvertTo-Json -Depth 5 -Compress
    function Invoke-ForeverGh {
        param([string[]]$Arguments, [switch]$AllowMissing)
        if ($Arguments[0] -eq 'api') {
            if ($Arguments[1] -like '*/git/ref/tags/*') {
                if ($script:tagReadFailuresRemaining -gt 0) {
                    $script:tagReadFailuresRemaining--
                    throw 'tag is temporarily unavailable'
                }
                Assert-Test ($Arguments -contains 'Accept: application/vnd.github+json' -and $Arguments -contains 'X-GitHub-Api-Version: 2026-03-10') 'tag reads use the same supported API version'
                return (@{ object = @{ type = $script:remoteType; sha = $script:remoteCommit } } | ConvertTo-Json -Depth 5)
            }
            if ($Arguments[1] -like '*/git/tags/*') {
                $script:remoteTagObjectReads++
                return (@{ object = @{ type = 'commit'; sha = $context.Commit } } | ConvertTo-Json -Depth 5)
            }
            if ($script:visibilityLagReads -gt 0) { $script:visibilityLagReads--; return $script:staleInventory }
            if ($script:inventoryReadFailuresRemaining -gt 0) {
                $script:inventoryReadFailuresRemaining--
                throw 'release inventory is temporarily unavailable'
            }
            if ($null -eq $script:remote) { return '[[]]' }
            return '[[' + ($script:remote | ConvertTo-Json -Depth 8 -Compress) + ']]'
        }
        $beforeInventory = if ($null -eq $script:remote) { '[[]]' } else { '[[' + ($script:remote | ConvertTo-Json -Depth 8 -Compress) + ']]' }
        switch ($Arguments[1]) {
            'create' {
                $script:mutations.Add('create')
                Assert-Test ($Arguments -contains '--draft' -and ($Arguments -contains '--prerelease') -eq $context.IsPrerelease -and $Arguments -contains '--latest=false' -and $Arguments -contains '--verify-tag') 'draft command preserves beta/latest/tag boundary'
                $body = [IO.File]::ReadAllText($Arguments[[Array]::IndexOf($Arguments, '--notes-file') + 1])
                $script:remote = [pscustomobject]@{ id = 123; tag_name = $context.Tag; name = $Arguments[[Array]::IndexOf($Arguments, '--title') + 1]
                    prerelease = ($Arguments -contains '--prerelease'); draft = $true; body = $body; immutable = $false; assets = @() }
            }
            'edit' {
                $script:mutations.Add('edit')
                if ($Arguments -contains '--notes-file') {
                    $script:remote.body = [IO.File]::ReadAllText($Arguments[[Array]::IndexOf($Arguments, '--notes-file') + 1])
                } else {
                    Assert-Test ($Arguments -contains '--draft=false' -and $Arguments -contains $(if ($context.IsPrerelease) { '--prerelease' } else { '--prerelease=false' }) -and $Arguments -contains '--latest=false') 'publication preserves prerelease and latest=false'
                    $script:remote.draft = $false; $script:remote.immutable = $true
                }
            }
            'upload' {
                $script:mutations.Add('upload')
                if ($script:failUpload) { throw 'unknown upload outcome' }
                Assert-Test (-not ($Arguments -contains '--clobber')) 'asset replacement is forbidden'
                $script:remote.assets = @([pscustomobject]@{ name = $context.ArchiveName; size = $context.ArchiveSize; state = 'uploaded'; digest = "sha256:$($context.ArchiveSha256)" })
            }
            'verify' {
                if ($script:attestationFailuresRemaining -gt 0) { $script:attestationFailuresRemaining--; throw 'attestation not visible yet' }
                return (@{ verificationResult = @{ statement = @{ subject = @(@{ uri = "pkg:github/$($context.Repository)@$($context.Tag)"; digest = @{ sha1 = $script:attestedCommit } }) } } } | ConvertTo-Json -Depth 8)
            }
            'verify-asset' { Assert-Test ($Arguments[2] -ceq $context.Tag -and $Arguments[3] -ceq $fixture) 'exact archive attestation command' }
            'download' {
                $directory = $Arguments[[Array]::IndexOf($Arguments, '--dir') + 1]
                [IO.File]::WriteAllBytes((Join-Path $directory $context.ArchiveName), [IO.File]::ReadAllBytes($fixture))
                Assert-Test ($Arguments -contains $context.ArchiveName -and $Arguments[2] -ceq $context.Tag) 'digest fallback downloads exact tag and asset'
            }
            default { throw "Unexpected mocked GitHub command: $($Arguments -join ' ')" }
        }
        if ($Arguments[1] -in @('create', 'edit', 'upload')) {
            $script:staleInventory = $beforeInventory
            $script:visibilityLagReads = 3
            if ($script:loseSuccessfulMutationReply) {
                $script:successfulMutationRepliesLost++
                throw 'mutation committed but its response was lost'
            }
        }
        return ''
    }
    Invoke-ForeverReleaseMode $context RefuseExisting
    Assert-Test ($mutations.Count -eq 0) 'read-only preflight does not mutate'
    $script:remoteType = 'tag'
    Assert-Rejected { Invoke-ForeverReleaseMode $context RefuseExisting } 'annotated remote tag fails read-only preflight'
    Assert-Rejected { Invoke-ForeverReleaseMode $context CreateDraft } 'annotated remote tag fails before creation'
    Assert-Test ($mutations.Count -eq 0 -and $script:remoteTagObjectReads -eq 0) 'annotated tag is neither peeled nor used for mutation'
    $script:remoteType = 'commit'
    $script:remoteCommit = 'c' * 40
    Assert-Rejected { Invoke-ForeverReleaseMode $context CreateDraft } 'wrong remote commit fails before creation'
    Assert-Test ($mutations.Count -eq 0) 'wrong commit has no effects'
    $script:remoteCommit = $context.Commit
    Invoke-ForeverReleaseMode $context CreateDraft
    Assert-Test ($mutations.Count -eq 1 -and $script:visibilityLagReads -eq 0) 'invisible draft becomes visible without repeating create'
    Assert-Rejected { Invoke-ForeverReleaseMode $context RefuseExisting } 'existing draft prevents restart'
    Assert-Rejected { Invoke-ForeverReleaseMode $context CreateDraft } 'existing draft cannot be claimed'
    Assert-Rejected { Invoke-ForeverReleaseMode $context AttachAssets } 'assets cannot bypass marketplace boundary'
    $script:remote.prerelease = $false
    Assert-Rejected { Invoke-ForeverReleaseMode $context MarkMarketplaceStarted } 'stable release state is rejected'
    $script:remote.prerelease = $true
    Invoke-ForeverReleaseMode $context MarkMarketplaceStarted
    Assert-Test ($mutations.Count -eq 2 -and $script:visibilityLagReads -eq 0) 'stale phase becomes visible without repeating its edit'
    Assert-Rejected { Invoke-ForeverReleaseMode $context MarkMarketplaceStarted } 'marketplace-started state cannot be replayed'
    $script:failUpload = $true
    $before = $mutations.Count
    Assert-Rejected { Invoke-ForeverReleaseMode $context AttachAssets } 'unknown upload fails closed'
    Assert-Test ($mutations.Count -eq $before + 2) 'unknown upload performs one boundary mutation and one upload attempt'
    $before = $mutations.Count
    Assert-Rejected { Invoke-ForeverReleaseMode $context AttachAssets } 'unknown upload cannot be replayed even with zero assets'
    Assert-Test ($mutations.Count -eq $before) 'rejected unknown upload retry has no effects'
    $script:failUpload = $false
    # Build a separate pristine mock scenario; production never rewinds a boundary marker.
    $script:remote.body = Get-ForeverReleaseBody -Context $context -Phase marketplace-started
    Invoke-ForeverReleaseMode $context AttachAssets
    Assert-Test ($script:visibilityLagReads -eq 0) 'delayed asset inventory is attested before publication can proceed'
    Assert-Rejected { Invoke-ForeverReleaseMode $context AttachAssets } 'asset upload cannot be replayed after success'
    $script:remote.assets[0].digest = 'sha256:' + ('c' * 64)
    Assert-Rejected { Invoke-ForeverReleaseMode $context Publish } 'wrong asset digest blocks publication'
    $script:remote.assets[0].digest = "sha256:$($context.ArchiveSha256)"
    $script:remote.assets += $script:remote.assets[0]
    Assert-Rejected { Invoke-ForeverReleaseMode $context Publish } 'extra assets block publication'
    $script:remote.assets = @($script:remote.assets[0])
    $script:remote.assets[0].digest = $null
    Assert-ForeverRelease -Context $context -Release $script:remote -Phase asset-upload-started -AssetCount 1
    Assert-ForeverRemoteAsset -Context $context -Release $script:remote
    $script:remote.assets[0].digest = "sha256:$($context.ArchiveSha256)"
    [IO.File]::AppendAllText($fixture, ' changed')
    Assert-Rejected { Invoke-ForeverReleaseMode $context Publish } 'changed local archive blocks publication'
    [IO.File]::WriteAllText($fixture, 'bounded archive fixture')
    $savedRun = $context.RunAttempt
    $context.RunAttempt = '2'
    Assert-Rejected { Invoke-ForeverReleaseMode $context Publish } 'different run attempt cannot claim started transaction'
    $context.RunAttempt = $savedRun
    $script:attestationFailuresRemaining = 1
    $before = $mutations.Count
    Invoke-ForeverReleaseMode $context Publish
    Assert-Test ($mutations.Count -eq $before + 1) 'attestation visibility retries never repeat publication'
    $script:tagReadFailuresRemaining = 1
    $script:inventoryReadFailuresRemaining = 1
    $before = $mutations.Count
    Invoke-ForeverReleaseMode $context Verify
    Assert-Test ($script:tagReadFailuresRemaining -eq 0 -and $script:inventoryReadFailuresRemaining -eq 0) 'Verify retries transient inventory and tag read failures'
    Assert-Test ($mutations.Count -eq $before) 'Verify never issues publication mutations'
    $script:attestedCommit = 'c' * 40
    Assert-Rejected { Invoke-ForeverReleaseMode $context Verify } 'wrong attested commit fails verification'
    $script:attestedCommit = $context.Commit
    $script:remote.immutable = $false
    Assert-Rejected { Invoke-ForeverReleaseMode $context Verify } 'mutable publication is rejected'
    $script:remote.immutable = $true
    $script:remote.body += ' changed'
    Assert-Rejected { Invoke-ForeverReleaseMode $context Verify } 'notes and protocol marker cannot change'
    Assert-Rejected { & (Join-Path $PSScriptRoot 'manage-github-release.ps1') -Mode Verify } 'stable dispatcher rejects beta-only Verify'
    Assert-Test ($script:successfulMutationRepliesLost -ge 5) 'all mutation kinds reconcile committed outcomes after a lost response'
    Assert-Test ($script:visibilityWaits -ge 15) 'read barriers cover create, both phase markers, upload and publication'
    Assert-Test (($context | ConvertTo-Json -Depth 5 -Compress) -ceq $contextBefore) 'complete release chain preserves the exact candidate context'
    $diagnostic = Get-ForeverStateDiagnostic $context $script:remote prepared $false 0
    Assert-Test (-not $diagnostic.Contains('Current notes') -and -not $diagnostic.Contains('statspro-forever-release:')) 'state diagnostics expose no notes or protocol payload'
    $context.IsPrerelease = $false
    $context.ArchiveName = 'StatsPro-v1.18.1-Forever.zip'
    $script:remote = $null
    Invoke-ForeverReleaseMode $context CreateDraft
    Assert-Test (-not $script:remote.prerelease -and $script:remote.name -ceq 'StatsPro 1.18.1 — Forever') 'stable draft identifies the Forever release'
    $altered = $script:remote.PSObject.Copy()
    $altered.body = $altered.body.Insert(2, [string][char]0x200B)
    Assert-Rejected { Assert-ForeverRelease $context $altered prepared } 'invisible edits invalidate release notes'
    Assert-Test ((Get-ForeverStateDiagnostic $context $altered prepared $false 0).Contains('bodyMatch=False')) 'diagnostic uses the same exact comparison'
    Invoke-ForeverReleaseMode $context MarkMarketplaceStarted
    Invoke-ForeverReleaseMode $context AttachAssets
    Invoke-ForeverReleaseMode $context Publish
    Invoke-ForeverReleaseMode $context Verify
    Assert-Test (-not $script:remote.prerelease -and $script:remote.immutable) 'Forever stable publication remains separate and immutable'
    foreach ($mutation in @(
        @{ Field = 'draft'; Value = 'false' },
        @{ Field = 'prerelease'; Value = 'false' },
        @{ Field = 'immutable'; Value = 'true' }
    )) {
        $malformed = $script:remote.PSObject.Copy()
        $malformed.($mutation.Field) = $mutation.Value
        Assert-Rejected {
            Assert-ForeverRelease $context $malformed -Phase asset-upload-started -Published $true -AssetCount 1
        } "non-boolean $($mutation.Field) is rejected"
    }
    $malformed = $script:remote.PSObject.Copy()
    $asset = $malformed.assets[0].PSObject.Copy()
    $asset.size = [string]$asset.size
    $malformed.assets = @($asset)
    Assert-Rejected {
        Assert-ForeverRelease $context $malformed -Phase asset-upload-started -Published $true -AssetCount 1
    } 'string asset size is rejected'
    Write-Host "Forever release manager self-test: PASS ($checks checks)."
} finally { Remove-Item -LiteralPath $fixture -Force }
