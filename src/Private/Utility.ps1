# Utilidades puras (sin E/S): escape HTML, JSON determinista, fechas, ids de control.
# Compatible con Windows PowerShell 5.1 y PowerShell 7+.

function ConvertTo-HtmlText {
    <# Escapa &, <, >, " y ' para texto y atributos HTML. Nunca devuelve markup activo. #>
    param([AllowNull()][AllowEmptyString()][string]$Text)
    if ([string]::IsNullOrEmpty($Text)) { return '' }
    return $Text.Replace('&', '&amp;').Replace('<', '&lt;').Replace('>', '&gt;').Replace('"', '&quot;').Replace([string][char]39, '&#39;')
}

$script:JsonNeedsEscape = New-Object System.Text.RegularExpressions.Regex('[\x00-\x1f"\\<>&\x27\u2028\u2029]')

function ConvertTo-JsonString {
    param([AllowNull()][AllowEmptyString()][string]$Text)
    if ($null -eq $Text) { return '""' }
    if (-not $script:JsonNeedsEscape.IsMatch($Text)) { return '"' + $Text + '"' }   # camino rapido: casi todos los textos
    $s = $Text.Replace('\', '\\').Replace('"', '\"').Replace("`r", '\r').Replace("`n", '\n').Replace("`t", '\t')
    # <, >, & y ' se escapan: el JSON queda seguro dentro de <script> (no puede cerrarlo con </script>).
    $bs = [string][char]92
    $s = $s.Replace('<', $bs + 'u003c').Replace('>', $bs + 'u003e').Replace('&', $bs + 'u0026').Replace([string][char]39, $bs + 'u0027')
    $s = $s.Replace([string][char]0x2028, $bs + 'u2028').Replace([string][char]0x2029, $bs + 'u2029')
    $ev = [System.Text.RegularExpressions.MatchEvaluator] { param($m) ($bs + 'u' + ('{0:x4}' -f [int][char]$m.Value)) }
    $s = [regex]::Replace($s, '[\x00-\x1f]', $ev)
    return '"' + $s + '"'
}

function ConvertTo-PortalJson {
    <# Serializador JSON propio: salida identica en 5.1 y 7 (ConvertTo-Json difiere entre versiones). #>
    [CmdletBinding()]
    param([AllowNull()]$InputObject)
    $sb = New-Object System.Text.StringBuilder
    Write-JsonValue -Value $InputObject -Builder $sb
    return $sb.ToString()
}

function Write-JsonValue {
    param($Value, [System.Text.StringBuilder]$Builder)
    $inv = [System.Globalization.CultureInfo]::InvariantCulture
    if ($null -eq $Value) { [void]$Builder.Append('null'); return }
    if ($Value -is [string]) { [void]$Builder.Append((ConvertTo-JsonString $Value)); return }
    if ($Value -is [bool]) { [void]$Builder.Append($(if ($Value) { 'true' } else { 'false' })); return }
    if ($Value -is [datetime]) { [void]$Builder.Append('"' + $Value.ToString('yyyy-MM-dd', $inv) + '"'); return }
    if ($Value -is [int] -or $Value -is [long] -or $Value -is [int16] -or $Value -is [byte]) { [void]$Builder.Append($Value.ToString($inv)); return }
    if ($Value -is [double] -or $Value -is [decimal] -or $Value -is [single]) {
        [void]$Builder.Append(([double]$Value).ToString('0.####', $inv)); return
    }
    if ($Value -is [System.Collections.IDictionary]) {
        $keys = New-Object 'string[]' $Value.Count
        $ki = 0
        foreach ($kk in $Value.Keys) { $keys[$ki] = [string]$kk; $ki++ }
        if ($Value -isnot [System.Collections.Specialized.OrderedDictionary]) { [Array]::Sort($keys, [StringComparer]::Ordinal) }
        [void]$Builder.Append('{')
        $first = $true
        foreach ($k in $keys) {
            if (-not $first) { [void]$Builder.Append(',') }
            $first = $false
            if ($k -cmatch '^[A-Za-z0-9_]+$') { [void]$Builder.Append('"').Append($k).Append('":') }
            else { [void]$Builder.Append((ConvertTo-JsonString $k)); [void]$Builder.Append(':') }
            $v = $Value[$k]
            # caminos rapidos en linea (evitan una llamada de funcion por valor)
            if ($v -is [string]) {
                if ($script:JsonNeedsEscape.IsMatch($v)) { [void]$Builder.Append((ConvertTo-JsonString $v)) } else { [void]$Builder.Append('"').Append($v).Append('"') }
            }
            elseif ($v -is [int]) { [void]$Builder.Append($v.ToString($inv)) }
            elseif ($v -is [bool]) { [void]$Builder.Append($(if ($v) { 'true' } else { 'false' })) }
            elseif ($null -eq $v) { [void]$Builder.Append('null') }
            else { Write-JsonValue -Value $v -Builder $Builder }
        }
        [void]$Builder.Append('}'); return
    }
    if ($Value -is [System.Collections.IEnumerable]) {
        [void]$Builder.Append('[')
        $first = $true
        foreach ($item in $Value) {
            if (-not $first) { [void]$Builder.Append(',') }
            $first = $false
            if ($item -is [string]) {
                if ($script:JsonNeedsEscape.IsMatch($item)) { [void]$Builder.Append((ConvertTo-JsonString $item)) } else { [void]$Builder.Append('"').Append($item).Append('"') }
            }
            elseif ($item -is [int]) { [void]$Builder.Append($item.ToString($inv)) }
            else { Write-JsonValue -Value $item -Builder $Builder }
        }
        [void]$Builder.Append(']'); return
    }
    if ($Value -is [pscustomobject]) {
        [void]$Builder.Append('{')
        $first = $true
        foreach ($p in $Value.PSObject.Properties) {
            if (-not $first) { [void]$Builder.Append(',') }
            $first = $false
            [void]$Builder.Append((ConvertTo-JsonString $p.Name)); [void]$Builder.Append(':')
            Write-JsonValue -Value $p.Value -Builder $Builder
        }
        [void]$Builder.Append('}'); return
    }
    [void]$Builder.Append((ConvertTo-JsonString ([string]$Value)))
}

function ConvertTo-PortalDate {
    <# Fecha ISO (yyyy-MM-dd, tambien yyyy/MM/dd). Devuelve $null si esta vacia o es invalida. #>
    [CmdletBinding()]
    param([AllowNull()][AllowEmptyString()]$Value)
    if ($null -eq $Value) { return $null }
    if ($Value -is [datetime]) { return $Value.Date }
    $s = ([string]$Value).Trim()
    if ($s.Length -eq 0) { return $null }
    $d = [datetime]::MinValue
    $fmts = [string[]]@('yyyy-MM-dd', 'yyyy/MM/dd', 'yyyy-M-d')
    if ([datetime]::TryParseExact($s, $fmts, [System.Globalization.CultureInfo]::InvariantCulture, [System.Globalization.DateTimeStyles]::None, [ref]$d)) { return $d.Date }
    return $null
}

function Format-PortalDate {
    param([AllowNull()]$Date)
    if ($null -eq $Date) { return '' }
    return ([datetime]$Date).ToString('yyyy-MM-dd', [System.Globalization.CultureInfo]::InvariantCulture)
}

function Remove-Diacritics {
    [CmdletBinding()]
    param([AllowNull()][AllowEmptyString()][string]$Text)
    if ([string]::IsNullOrEmpty($Text)) { return '' }
    $d = $Text.Normalize([System.Text.NormalizationForm]::FormD)
    $sb = New-Object System.Text.StringBuilder
    foreach ($c in $d.ToCharArray()) {
        if ([System.Globalization.CharUnicodeInfo]::GetUnicodeCategory($c) -ne [System.Globalization.UnicodeCategory]::NonSpacingMark) { [void]$sb.Append($c) }
    }
    return $sb.ToString().Normalize([System.Text.NormalizationForm]::FormC)
}

function ConvertTo-Slug {
    param([AllowNull()][string]$Text)
    $s = (Remove-Diacritics $Text).ToLowerInvariant().Trim()
    return ([regex]::Replace($s, '[^a-z0-9]+', '-')).Trim('-')
}

function ConvertTo-ControlId {
    <# "A.5.1", "a.5.1" o "5.1" -> "5.1". Devuelve '' si no parece un control. #>
    [CmdletBinding()]
    param([AllowNull()][string]$Value)
    if ([string]::IsNullOrWhiteSpace($Value)) { return '' }
    $s = $Value.Trim()
    if ($s -match '^(?i:A\.?)?\s*(\d{1,2})\.(\d{1,2})$') { return ('{0}.{1}' -f [int]$Matches[1], [int]$Matches[2]) }
    return ''
}

function Get-ControlSortKey {
    param([string]$Id)
    $p = $Id.Split('.')
    return ('{0:D2}.{1:D2}' -f [int]$p[0], [int]$p[1])
}

function Split-ListValue {
    <# Acepta un arreglo (frontmatter) o texto "a; b, c" (CSV). #>
    param($Value)
    if ($null -eq $Value) { return @() }
    $items = New-Object System.Collections.Generic.List[string]
    if ($Value -is [string]) {
        foreach ($x in ($Value -split '[;,|]')) { $t = $x.Trim(); if ($t) { $items.Add($t) } }
    } else {
        foreach ($v in $Value) { foreach ($x in (([string]$v) -split '[;,|]')) { $t = $x.Trim(); if ($t) { $items.Add($t) } } }
    }
    return , @($items.ToArray())
}

function Sort-Ordinal {
    <# Ordena objetos por una clave de texto con comparacion ordinal (estable entre SO y culturas). #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][AllowEmptyCollection()][object[]]$Items, [Parameter(Mandatory)][scriptblock]$Key)
    if ($Items.Count -le 1) { return , @($Items) }
    $pairs = New-Object 'System.Collections.Generic.List[object]'
    for ($i = 0; $i -lt $Items.Count; $i++) {
        $pairs.Add([pscustomobject]@{ K = [string](& $Key $Items[$i]); I = $i; V = $Items[$i] })
    }
    $cmp = [System.Comparison[object]] {
        param($a, $b)
        $c = [string]::CompareOrdinal($a.K, $b.K)
        if ($c -ne 0) { return $c }
        return ($a.I - $b.I)
    }
    $pairs.Sort($cmp)
    $sorted = New-Object 'object[]' $pairs.Count
    for ($i = 0; $i -lt $pairs.Count; $i++) { $sorted[$i] = $pairs[$i].V }
    return , $sorted
}

function Test-Truthy {
    param($Value)
    if ($null -eq $Value) { return $false }
    $s = (Remove-Diacritics ([string]$Value)).Trim().ToLowerInvariant()
    return ($s -in @('si', 'yes', 'y', 'true', '1', 'aplica', 'x', 'applicable'))
}

function Get-Sha256Hex {
    param([Parameter(Mandatory)][string]$Path)
    $sha = [System.Security.Cryptography.SHA256]::Create()
    try {
        $fs = [System.IO.File]::OpenRead($Path)
        try { $h = $sha.ComputeHash($fs) } finally { $fs.Dispose() }
    } finally { $sha.Dispose() }
    return (($h | ForEach-Object { $_.ToString('x2') }) -join '')
}

function Get-Sha256HexOfBytes {
    param([byte[]]$Bytes)
    $sha = [System.Security.Cryptography.SHA256]::Create()
    try { $h = $sha.ComputeHash($Bytes) } finally { $sha.Dispose() }
    return (($h | ForEach-Object { $_.ToString('x2') }) -join '')
}

function Read-TextFile {
    param([Parameter(Mandatory)][string]$Path)
    $t = [System.IO.File]::ReadAllText($Path, (New-Object System.Text.UTF8Encoding($false)))
    if ($t.Length -gt 0 -and $t[0] -eq [char]0xFEFF) { $t = $t.Substring(1) }
    return $t.Replace("`r`n", "`n").Replace("`r", "`n")
}

function Write-TextFileAtomic {
    <# Escritura atomica (temporal + reemplazo), UTF-8 sin BOM y saltos LF. Devuelve $true si cambio el archivo. #>
    param([Parameter(Mandatory)][string]$Path, [Parameter(Mandatory)][string]$Text)
    $bytes = (New-Object System.Text.UTF8Encoding($false)).GetBytes($Text.Replace("`r`n", "`n"))
    $dir = Split-Path -Parent $Path
    if ($dir -and -not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
    if (Test-Path -LiteralPath $Path -PathType Leaf) {
        if ((Get-Sha256HexOfBytes $bytes) -eq (Get-Sha256Hex -Path $Path)) { return $false }
    }
    $tmp = '{0}.tmp{1}' -f $Path, $PID
    [System.IO.File]::WriteAllBytes($tmp, $bytes)
    Move-Item -LiteralPath $tmp -Destination $Path -Force
    return $true
}

