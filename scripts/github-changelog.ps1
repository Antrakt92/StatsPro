# Build only the GitHub view of an already validated, newest-first history.
# Source files, marketplace uploads and archive manifests always use the full text.
function Get-GitHubChangelog {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$Notes,
        [Parameter(Mandatory)][ValidatePattern('^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+\z')][string]$Repository,
        [Parameter(Mandatory)][ValidatePattern('^[0-9a-f]{40}\z')][string]$Commit,
        [Parameter(Mandatory)][ValidateSet('CHANGELOG.md','CHANGELOG-FOREVER.md', IgnoreCase=$false)][string]$ChangelogPath,
        [ValidateRange(0, 2147483647)][int]$LineOffset = 0,
        [ValidateRange(0, 124999)][int]$Reserved = 0
    )

    # Include the longest transaction marker and any newline added by the caller.
    # .Length conservatively counts both UTF-16 units of a supplementary character.
    if ($Notes.Length + $Reserved -le 125000) { return $Notes }

    $pattern = '(?m)^ {0,3}(?<fence>`{3,}|~{3,})(?<tail>[^\r\n]*)|^##[ \t]+(?:v?\d+\.\d+\.\d+[ \t]+[-\u2013\u2014][ \t]+(?<date>\d{2}-[A-Za-z]{3}-\d{4}|\d{4}-\d{2}-\d{2})\b|(?<legacy>Loot Rolls Inspector upstream history)\b|(?<unknown>v?\d+\.\d+\.\d+\b))'
    $fence = ''
    $entries = [Collections.Generic.List[object]]::new()
    $first = @{}
    foreach ($match in [regex]::Matches($Notes, $pattern)) {
        $delimiter = $match.Groups['fence'].Value
        if ($delimiter) {
            if (!$fence) { $fence = $delimiter }
            elseif ($delimiter.StartsWith($fence) -and !$match.Groups['tail'].Value.Trim()) { $fence = '' }
            continue
        }
        if ($fence) { continue }
        if ($match.Groups['unknown'].Success) {
            throw "Cannot identify a release date at character $($match.Index) of $ChangelogPath."
        }
        $label = $match.Groups['date'].Value
        if (!$label) { $label = 'upstream history' }
        $day = $label
        if ($match.Groups['date'].Success) {
            $day = [datetime]::ParseExact($label, [string[]]@('dd-MMM-yyyy','yyyy-MM-dd'),
                [Globalization.CultureInfo]::InvariantCulture, [Globalization.DateTimeStyles]::None).Date
        }
        if (!$first.ContainsKey($day)) { $first[$day] = $entries.Count }
        $entries.Add([pscustomobject]@{ Day = $day; Label = $label; Index = $match.Index })
        # Older imported versions have no dates. Keep the entire archive together.
        if ($match.Groups['legacy'].Success) { break }
    }

    # Even a date repeated after an out-of-order backfill must stay on one side.
    $earliest = $entries.Count
    $fallback = $null
    for ($i = $entries.Count - 1; $i -gt 0; $i--) {
        $entry = $entries[$i]
        $earliest = [Math]::Min($earliest, [int]$first[$entry.Day])
        if ($earliest -lt $i -or $entry.Index -gt 125000) { continue }
        $prefix = $Notes.Substring(0, $entry.Index)
        $line = 1L + $LineOffset + [regex]::Matches($prefix, '\n|\r(?!\n)').Count
        $link = "https://github.com/$Repository/blob/$Commit/${ChangelogPath}?plain=1#L$line"
        $view = $prefix.TrimEnd([char[]]"`r`n") + "`n`n[Continue from $($entry.Label)]($link)"
        if ($Notes.EndsWith("`n")) { $view += "`n" }
        $size = $view.Length + $Reserved
        if ($size -le 120000) { return $view }
        if (!$fallback -and $size -le 125000) { $fallback = $view }
    }
    # Keep an exceptionally large newest day when it still fits the hard limit.
    if ($fallback) { return $fallback }
    throw "Cannot fit a complete release day and continuation link in the GitHub limit of 125000 characters."
}
