# Frontmatter YAML (subconjunto): clave: valor, listas en linea [a, b] y listas con guiones.

function Split-InlineList {
    param([string]$Inner)
    $items = New-Object System.Collections.Generic.List[string]
    $cur = New-Object System.Text.StringBuilder
    $quote = [char]0
    foreach ($c in $Inner.ToCharArray()) {
        if ($quote -ne [char]0) {
            if ($c -eq $quote) { $quote = [char]0 } else { [void]$cur.Append($c) }
        } elseif ($c -eq '"' -or $c -eq [char]39) { $quote = $c }
        elseif ($c -eq ',') { $items.Add($cur.ToString().Trim()); [void]$cur.Clear() }
        else { [void]$cur.Append($c) }
    }
    $last = $cur.ToString().Trim()
    if ($last.Length -gt 0 -or $items.Count -gt 0) { $items.Add($last) }
    return @($items.ToArray() | Where-Object { $_ -ne '' })
}

function ConvertFrom-YamlScalar {
    param([string]$Raw)
    $v = $Raw.Trim()
    $q = [regex]::Match($v, '^"((?:[^"\\]|\\.)*)"\s*(?:#.*)?$')
    if ($q.Success) { return $q.Groups[1].Value.Replace('\"', '"').Replace('\\', '\') }
    $q = [regex]::Match($v, '^''((?:[^'']|'''')*)''\s*(?:#.*)?$')
    if ($q.Success) { return $q.Groups[1].Value.Replace('''''', '''') }
    # comentario al final de un valor sin comillas
    $v = [regex]::Replace($v, '\s+#.*$', '')
    return $v.Trim()
}

function ConvertFrom-Frontmatter {
    <#
    .SYNOPSIS
    Separa el frontmatter YAML del cuerpo Markdown.
    .OUTPUTS
    PSCustomObject con Meta (ordered: claves en minusculas, "-" y espacios -> "_"), Body y HasFrontmatter.
    #>
    [CmdletBinding()]
    param([AllowEmptyString()][Parameter(Mandatory)][string]$Text)
    $t = $Text.Replace("`r`n", "`n").Replace("`r", "`n")
    if ($t.Length -gt 0 -and $t[0] -eq [char]0xFEFF) { $t = $t.Substring(1) }
    $meta = [ordered]@{}
    if (-not $t.StartsWith("---`n")) {
        return [pscustomobject]@{ Meta = $meta; Body = $t; HasFrontmatter = $false }
    }
    $lines = $t.Split("`n")
    $end = -1
    for ($i = 1; $i -lt $lines.Count; $i++) { if ($lines[$i].TrimEnd() -eq '---') { $end = $i; break } }
    if ($end -lt 0) { return [pscustomobject]@{ Meta = $meta; Body = $t; HasFrontmatter = $false } }
    $i = 1
    while ($i -lt $end) {
        $line = $lines[$i]
        if ($line.Trim().Length -eq 0 -or $line.TrimStart().StartsWith('#')) { $i++; continue }
        if ($line -match '^([A-Za-z_][\w\- ]*?)\s*:\s*(.*)$') {
            $key = ($Matches[1].Trim().ToLowerInvariant() -replace '[\s\-]+', '_')
            $val = $Matches[2]
            if ($val.Trim().Length -eq 0) {
                $list = New-Object System.Collections.Generic.List[string]
                $j = $i + 1
                while ($j -lt $end -and $lines[$j] -match '^\s+-\s+(.*)$') { $list.Add((ConvertFrom-YamlScalar $Matches[1])); $j++ }
                if ($list.Count -gt 0) { $meta[$key] = @($list.ToArray()); $i = $j; continue }
                $meta[$key] = ''
            } elseif ($val.Trim().StartsWith('[') -and $val.Trim().EndsWith(']')) {
                $inner = $val.Trim(); $inner = $inner.Substring(1, $inner.Length - 2)
                $meta[$key] = @(Split-InlineList $inner)
            } else {
                $meta[$key] = ConvertFrom-YamlScalar $val
            }
        }
        $i++
    }
    $body = if ($end + 1 -lt $lines.Count) { ($lines[($end + 1)..($lines.Count - 1)] -join "`n") } else { '' }
    return [pscustomobject]@{ Meta = $meta; Body = $body.TrimStart("`n"); HasFrontmatter = $true }
}

function ConvertFrom-MarkdownTable {
    <# Lee la primera tabla Markdown (| a | b |) de un texto y la devuelve como objetos. #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Text)
    $lines = $Text.Replace("`r`n", "`n").Split("`n")
    $rows = New-Object System.Collections.Generic.List[object]
    $hdr = $null
    $i = 0
    while ($i -lt $lines.Count) {
        if ($null -eq $hdr) {
            if ($i + 1 -lt $lines.Count -and $lines[$i].Contains('|') -and $lines[$i + 1] -match '^\s*\|?\s*:?-{2,}') {
                $hdr = @(Split-TableRow $lines[$i]); $i += 2; continue
            }
        } else {
            if (-not $lines[$i].Contains('|')) { break }
            $cells = @(Split-TableRow $lines[$i])
            $o = [ordered]@{}
            for ($c = 0; $c -lt $hdr.Count; $c++) { $o[$hdr[$c]] = if ($c -lt $cells.Count) { $cells[$c] } else { '' } }
            $rows.Add([pscustomobject]$o)
        }
        $i++
    }
    return @($rows.ToArray())
}

function Split-TableRow {
    param([string]$Line)
    $t = $Line.Trim()
    if ($t.StartsWith('|')) { $t = $t.Substring(1) }
    if ($t.EndsWith('|') -and -not $t.EndsWith('\|')) { $t = $t.Substring(0, $t.Length - 1) }
    $mark = [string][char]1
    $t = $t.Replace('\|', $mark)
    return @($t.Split('|') | ForEach-Object { $_.Replace($mark, '|').Trim() })
}
