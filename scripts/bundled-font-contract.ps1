$ErrorActionPreference = 'Stop'

function Get-StatsProFontTextHash {
    param([string]$Text)
    $sha = [System.Security.Cryptography.SHA256]::Create()
    try {
        return (($sha.ComputeHash([System.Text.Encoding]::UTF8.GetBytes($Text)) |
            ForEach-Object { $_.ToString('x2') }) -join '')
    }
    finally { $sha.Dispose() }
}

function Get-StatsProFontMaterialHash {
    param([string]$Path, [bool]$Text)
    if (-not $Text) { return (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToLowerInvariant() }
    $content = [System.IO.File]::ReadAllText($Path).Replace("`r`n", "`n").Replace("`r", "`n")
    return Get-StatsProFontTextHash -Text $content
}

function Assert-StatsProBundledFontCatalog {
    param([Parameter(Mandatory)]$Manifest, [Parameter(Mandatory)][string]$SourceText)
    if ($Manifest.schemaVersion -ne 2 -or $Manifest.catalogSha256 -cnotmatch '^[a-f0-9]{64}$') {
        throw 'Invalid baseline catalogue manifest.'
    }
    $normalized = $SourceText.Replace("`r`n", "`n").Replace("`r", "`n")
    $hash = Get-StatsProFontTextHash -Text $normalized
    if ($hash -cne $Manifest.catalogSha256) { throw 'Shared font catalogue differs from its approved SHA256.' }
}

function Assert-StatsProBundledFontMaterials {
    param([Parameter(Mandatory)][string]$Root)
    $manifest = [System.IO.File]::ReadAllText((Join-Path $PSScriptRoot 'bundled-fonts.json')) | ConvertFrom-Json
    Assert-StatsProBundledFontCatalog -Manifest $manifest -SourceText ([System.IO.File]::ReadAllText((Join-Path $Root 'AntraktFontCatalog.lua')))
    if (Test-Path -LiteralPath (Join-Path $Root 'fonts')) {
        throw 'StatsPro source must obtain fonts from Antrakt Fonts.'
    }
    $export = [System.IO.File]::ReadAllText((Join-Path $PSScriptRoot 'shared-font-export.json')) | ConvertFrom-Json
    foreach ($module in $export.modules.PSObject.Properties) {
        if ((Get-StatsProFontMaterialHash -Path (Join-Path $Root $module.Name) -Text $true) -cne $module.Value) {
            throw "Portable shared font module differs: $($module.Name)"
        }
    }
}
