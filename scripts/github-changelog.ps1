# Keep offsets into the original Markdown. A release example in a comment or
# fenced code block is neither a publishable version nor a safe cut point.
function Get-ChangelogHeadings([string]$Text, [switch]$AllowInitialDraft) {
    $tokens = '(?m)^ {0,3}(?<fence>`{3,}|~{3,})(?=(?<tail>[^\r\n]*))|(?<!\\)(?:(?<open><!--)|(?<inline>`+))|(?<close>-->)|^ {0,3}##[ \t]+(?=(?<title>[^\r\n]+))'
    $fence = ''
    $comment = $false
    $inline = ''
    $endOfLine = -1
    foreach ($token in [regex]::Matches($Text, $tokens)) {
        $delimiter = $token.Groups['fence'].Value
        if ($inline -and $token.Index -ge $endOfLine) { $inline = '' }
        if ($comment) {
            if ($token.Groups['close'].Success) { $comment = $false }
        } elseif ($fence) {
            if ($delimiter.StartsWith($fence) -and !$token.Groups['tail'].Value.Trim()) { $fence = '' }
        } elseif ($delimiter -and ($delimiter.StartsWith('~') -or !$token.Groups['tail'].Value.Contains('`'))) {
            $fence = $delimiter
        } elseif ($inline) {
            if ($token.Groups['inline'].Value -ceq $inline) { $inline = '' }
        } elseif ($token.Groups['inline'].Success) {
            $inline = $token.Value
            $endOfLine = $Text.IndexOf([char]10, $token.Index)
            if ($endOfLine -lt 0) { $endOfLine = $Text.Length }
        } elseif ($token.Groups['open'].Success) {
            $comment = $true
        } elseif ($token.Groups['title'].Success) {
            if ($token.Groups['title'].Value.Trim() -match '^\[?Unreleased\b') {
                if (!$AllowInitialDraft) { throw 'Unreleased section inside released history.' }
                $AllowInitialDraft = $false
                continue
            }
            $AllowInitialDraft = $false
            $token
        }
    }
    if ($comment -or $fence) { throw 'Unclosed HTML comment or code fence in changelog.' }
}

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
    $headings = @(Get-ChangelogHeadings $Notes)
    $firstRaw = [regex]::Match($Notes, '(?m)^ {0,3}##[ \t]+')
    if ($firstRaw.Success -and (!$headings.Count -or $headings[0].Index -ne $firstRaw.Index)) {
        throw 'The first changelog heading is hidden inside a comment or code example.'
    }
    if ($Notes.Length + $Reserved -le 125000) { return $Notes }

    $pattern = '^(?:v?\d+\.\d+\.\d+[ \t]+[-\u2013\u2014][ \t]+(?<date>\d{2}-[A-Za-z]{3}-\d{4}|\d{4}-\d{2}-\d{2})\b|(?<legacy>Loot Rolls Inspector upstream history)\b|(?<unknown>v?\d+\.\d+\.\d+\b))'
    $entries = [Collections.Generic.List[object]]::new()
    $first = @{}
    foreach ($heading in $headings) {
        $match = [regex]::Match($heading.Groups['title'].Value, $pattern)
        if (!$match.Success) { continue }
        if ($match.Groups['unknown'].Success) {
            throw "Cannot identify a release date at character $($heading.Index) of $ChangelogPath."
        }
        $label = $match.Groups['date'].Value
        if (!$label) { $label = 'upstream history' }
        $day = $label
        if ($match.Groups['date'].Success) {
            $day = [datetime]::ParseExact($label, [string[]]@('dd-MMM-yyyy','yyyy-MM-dd'),
                [Globalization.CultureInfo]::InvariantCulture, [Globalization.DateTimeStyles]::None).Date
        }
        if (!$first.ContainsKey($day)) { $first[$day] = $entries.Count }
        $entries.Add([pscustomobject]@{ Day = $day; Label = $label; Index = $heading.Index })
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
