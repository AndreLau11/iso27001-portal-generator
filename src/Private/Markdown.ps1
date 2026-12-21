# Convertidor Markdown propio, pequeno y seguro (sin dependencias).
# Soporta: encabezados, parrafos, negrita/cursiva/tachado, codigo en linea y en bloque, enlaces,
# listas (anidadas, ordenadas, con casillas), citas, tablas con alineacion y reglas horizontales.
# Todo el texto se escapa antes de convertirlo: el HTML crudo del Markdown nunca llega al resultado.
# Las imagenes NO se incrustan (se muestra su texto alternativo): el portal no tiene referencias externas.

function Test-SafeUrl {
    param([string]$Url)
    $u = $Url.Trim()
    if ($u -match '[\x00-\x1f\s]') { return $false }
    if ($u -match '^(?i)(https?://|mailto:)') { return $true }
    if ($u.StartsWith('#')) { return $true }
    if ($u.Contains(':')) { return $false }
    return $true
}

function ConvertTo-InlineHtml {
    param([AllowEmptyString()][string]$Text, $Context, [switch]$NoAutoLink)
    $stash = New-Object System.Collections.Generic.List[string]
    $c1 = [string][char]1; $c2 = [string][char]2
    $t = $Text.Replace($c1, '').Replace($c2, '')

    # 1) codigo en linea
    $t = [regex]::Replace($t, '(`+)(.+?)\1', [System.Text.RegularExpressions.MatchEvaluator] {
            param($m)
            $stash.Add('<code>' + (ConvertTo-HtmlText $m.Groups[2].Value.Trim()) + '</code>')
            $c1 + ($stash.Count - 1) + $c2
        })
    # 2) imagenes: solo el texto alternativo
    $t = [regex]::Replace($t, '!\[([^\]]*)\]\(([^)]*)\)', [System.Text.RegularExpressions.MatchEvaluator] {
            param($m)
            $stash.Add('<span class="md-img">' + (ConvertTo-HtmlText $m.Groups[1].Value) + '</span>')
            $c1 + ($stash.Count - 1) + $c2
        })
    # 3) enlaces [texto](url)
    $t = [regex]::Replace($t, '\[([^\]]+)\]\(([^)\s]+)(?:\s+"[^"]*")?\)', [System.Text.RegularExpressions.MatchEvaluator] {
            param($m)
            $label = ConvertTo-InlineHtml -Text $m.Groups[1].Value -Context $Context -NoAutoLink
            $url = $m.Groups[2].Value
            if (Test-SafeUrl $url) {
                $ext = ($url -match '^(?i)(https?://|mailto:)')
                $extra = if ($ext) { ' target="_blank" rel="noopener noreferrer"' } else { '' }
                $stash.Add('<a href="' + (ConvertTo-HtmlText $url) + '"' + $extra + '>' + $label + '</a>')
            } else {
                $stash.Add($label)
            }
            $c1 + ($stash.Count - 1) + $c2
        })
    # 4) escapar todo lo demas
    $t = ConvertTo-HtmlText $t
    # 5) enfasis
    $t = [regex]::Replace($t, '\*\*(?=\S)(.+?)(?<=\S)\*\*', '<strong>$1</strong>')
    $t = [regex]::Replace($t, '(?<![\w])__(?=\S)(.+?)(?<=\S)__(?![\w])', '<strong>$1</strong>')
    $t = [regex]::Replace($t, '(?<![\w*])\*(?=[^\s*])(.+?)(?<=[^\s*])\*(?![\w*])', '<em>$1</em>')
    $t = [regex]::Replace($t, '(?<![\w])_(?=[^\s_])(.+?)(?<=[^\s_])_(?![\w])', '<em>$1</em>')
    $t = [regex]::Replace($t, '~~(?=\S)(.+?)(?<=\S)~~', '<del>$1</del>')
    # 6) referencias cruzadas a documentos y controles conocidos
    if (-not $NoAutoLink -and $null -ne $Context) {
        if ($Context.Docs) {
            $t = [regex]::Replace($t, '\b[A-Z]{2,5}-\d{3}\b', [System.Text.RegularExpressions.MatchEvaluator] {
                    param($m)
                    if ($Context.Docs.Contains($m.Value)) { '<a href="#/doc/' + $m.Value + '" class="xref">' + $m.Value + '</a>' } else { $m.Value }
                })
        }
        if ($Context.Controls) {
            $t = [regex]::Replace($t, '\bA\.\d{1,2}\.\d{1,2}\b', [System.Text.RegularExpressions.MatchEvaluator] {
                    param($m)
                    $id = ConvertTo-ControlId $m.Value
                    if ($id -and $Context.Controls.Contains($id)) { '<a href="#/control/' + $id + '" class="xref">' + $m.Value + '</a>' } else { $m.Value }
                })
        }
    }
    # 7) restaurar
    $t = [regex]::Replace($t, '\x01(\d+)\x02', [System.Text.RegularExpressions.MatchEvaluator] { param($m) $stash[[int]$m.Groups[1].Value] })
    return $t
}

function Test-BlockStart {
    param([string]$Line, [string]$Next)
    if ($Line -match '^\s*(```|~~~)') { return $true }
    if ($Line -match '^#{1,6}\s+\S') { return $true }
    if ($Line -match '^\s*([-*_])(\s*\1){2,}\s*$') { return $true }
    if ($Line -match '^\s*>') { return $true }
    if ($Line -match '^\s*([-*+]|\d+[.)])\s+\S') { return $true }
    if ($Line.Contains('|') -and $Next -match '^\s*\|?\s*:?-{2,}:?\s*(\|\s*:?-{2,}:?\s*)*\|?\s*$') { return $true }
    return $false
}

function ConvertTo-ListHtml {
    param([string[]]$Lines, $Context)
    $marker = '^(\s*)([-*+]|\d+[.)])\s+(.*)$'
    $first = [regex]::Match($Lines[0], $marker)
    $base = $first.Groups[1].Value.Length
    $ordered = $first.Groups[2].Value -match '^\d'
    $items = New-Object System.Collections.Generic.List[object]
    foreach ($ln in $Lines) {
        $m = [regex]::Match($ln, $marker)
        if ($m.Success -and $m.Groups[1].Value.Length -le $base) {
            $items.Add([pscustomobject]@{ Text = $m.Groups[3].Value; Sub = (New-Object System.Collections.Generic.List[string]) })
        } elseif ($items.Count -gt 0) {
            $items[$items.Count - 1].Sub.Add($ln)
        }
    }
    $tag = if ($ordered) { 'ol' } else { 'ul' }
    $sb = New-Object System.Text.StringBuilder
    [void]$sb.Append("<$tag>")
    foreach ($it in $items) {
        $text = $it.Text
        $subs = @($it.Sub | Where-Object { $_.Trim().Length -gt 0 })
        $cont = New-Object System.Collections.Generic.List[string]
        $nested = New-Object System.Collections.Generic.List[string]
        foreach ($s in $subs) {
            if ($nested.Count -eq 0 -and $s -notmatch $marker) { $cont.Add($s.Trim()) } else { $nested.Add($s) }
        }
        if ($cont.Count -gt 0) { $text = $text + ' ' + ($cont -join ' ') }
        $prefix = ''
        $cls = ''
        if ($text -match '^\[([ xX])\]\s+(.*)$') {
            $done = ($Matches[1] -ne ' ')
            $text = $Matches[2]; $cls = ' class="task"'
            $prefix = if ($done) { '<span class="chk done" aria-label="hecho">&#9745;</span> ' } else { '<span class="chk" aria-label="pendiente">&#9744;</span> ' }
        }
        [void]$sb.Append("<li$cls>" + $prefix + (ConvertTo-InlineHtml -Text $text -Context $Context))
        if ($nested.Count -gt 0) {
            $minIndent = ($nested | ForEach-Object { $_.Length - $_.TrimStart().Length } | Measure-Object -Minimum).Minimum
            $ded = @($nested | ForEach-Object { if ($_.Length -ge $minIndent) { $_.Substring($minIndent) } else { $_ } })
            [void]$sb.Append((ConvertTo-BlockHtml -Lines $ded -Context $Context))
        }
        [void]$sb.Append('</li>')
    }
    [void]$sb.Append("</$tag>")
    return $sb.ToString()
}

function ConvertTo-BlockHtml {
    param([string[]]$Lines, $Context)
    $out = New-Object System.Text.StringBuilder
    $n = $Lines.Count
    $i = 0
    $sepRx = '^\s*\|?\s*:?-{2,}:?\s*(\|\s*:?-{2,}:?\s*)*\|?\s*$'
    while ($i -lt $n) {
        $line = $Lines[$i]
        $next = if ($i + 1 -lt $n) { $Lines[$i + 1] } else { '' }
        if ($line.Trim().Length -eq 0) { $i++; continue }

        if ($line -match '^\s*(```|~~~)') {
            $fence = $Matches[1]
            $i++
            $code = New-Object System.Collections.Generic.List[string]
            while ($i -lt $n -and -not $Lines[$i].Trim().StartsWith($fence)) { $code.Add($Lines[$i]); $i++ }
            $i++
            [void]$out.Append('<pre><code>' + (ConvertTo-HtmlText ($code -join "`n")) + '</code></pre>')
            continue
        }
        if ($line -match '^(#{1,6})\s+(.*?)\s*#*\s*$') {
            $lvl = [Math]::Max(2, [Math]::Min(6, $Matches[1].Length + $Context.HeadingOffset))   # el titulo del documento es h1
            [void]$out.Append("<h$lvl>" + (ConvertTo-InlineHtml -Text $Matches[2] -Context $Context) + "</h$lvl>")
            $i++; continue
        }
        if ($line -match '^\s*([-*_])(\s*\1){2,}\s*$') { [void]$out.Append('<hr>'); $i++; continue }
        if ($line -match '^\s*>') {
            $q = New-Object System.Collections.Generic.List[string]
            while ($i -lt $n -and $Lines[$i] -match '^\s*>') { $q.Add(([regex]::Replace($Lines[$i], '^\s*>\s?', ''))); $i++ }
            [void]$out.Append('<blockquote>' + (ConvertTo-BlockHtml -Lines $q.ToArray() -Context $Context) + '</blockquote>')
            continue
        }
        if ($line.Contains('|') -and $next -match $sepRx) {
            $hdr = @(Split-TableRow $line)
            $aligns = @(Split-TableRow $next | ForEach-Object {
                    if ($_ -match '^:-+:$') { 'center' } elseif ($_ -match '^-+:$') { 'right' } elseif ($_ -match '^:-+$') { 'left' } else { '' } })
            $i += 2
            $sb = New-Object System.Text.StringBuilder
            [void]$sb.Append('<div class="table-wrap"><table><thead><tr>')
            for ($c = 0; $c -lt $hdr.Count; $c++) {
                $al = if ($c -lt $aligns.Count -and $aligns[$c]) { ' style="text-align:' + $aligns[$c] + '"' } else { '' }
                [void]$sb.Append('<th scope="col"' + $al + '>' + (ConvertTo-InlineHtml -Text $hdr[$c] -Context $Context) + '</th>')
            }
            [void]$sb.Append('</tr></thead><tbody>')
            while ($i -lt $n -and $Lines[$i].Contains('|') -and $Lines[$i].Trim().Length -gt 0) {
                $cells = @(Split-TableRow $Lines[$i])
                [void]$sb.Append('<tr>')
                for ($c = 0; $c -lt $hdr.Count; $c++) {
                    $al = if ($c -lt $aligns.Count -and $aligns[$c]) { ' style="text-align:' + $aligns[$c] + '"' } else { '' }
                    $cell = if ($c -lt $cells.Count) { $cells[$c] } else { '' }
                    [void]$sb.Append('<td' + $al + '>' + (ConvertTo-InlineHtml -Text $cell -Context $Context) + '</td>')
                }
                [void]$sb.Append('</tr>')
                $i++
            }
            [void]$sb.Append('</tbody></table></div>')
            [void]$out.Append($sb.ToString())
            continue
        }
        if ($line -match '^\s*([-*+]|\d+[.)])\s+\S') {
            $l = New-Object System.Collections.Generic.List[string]
            $itemRx = '^(\s*)([-*+]|\d+[.)])\s+\S'
            $first = [regex]::Match($line, $itemRx)
            $baseIndent = $first.Groups[1].Value.Length
            $firstOrdered = ($first.Groups[2].Value -match '^\d')
            while ($i -lt $n) {
                $cur = $Lines[$i]
                if ($cur.Trim().Length -eq 0) {
                    # una linea en blanco no corta la lista si sigue un elemento del mismo tipo o texto sangrado
                    $nx = if ($i + 1 -lt $n) { $Lines[$i + 1] } else { '' }
                    $mx = [regex]::Match($nx, $itemRx)
                    if ($mx.Success -and $mx.Groups[1].Value.Length -le $baseIndent -and (($mx.Groups[2].Value -match '^\d') -ne $firstOrdered)) { break }
                    if ($mx.Success -or $nx -match '^\s{2,}\S') { $i++; continue }
                    break
                }
                $mc = [regex]::Match($cur, $itemRx)
                if ($l.Count -gt 0 -and -not $mc.Success -and $cur -notmatch '^\s') { break }
                if ($l.Count -gt 0 -and $mc.Success -and $mc.Groups[1].Value.Length -le $baseIndent -and (($mc.Groups[2].Value -match '^\d') -ne $firstOrdered)) { break }
                $l.Add($cur); $i++
            }
            [void]$out.Append((ConvertTo-ListHtml -Lines $l.ToArray() -Context $Context))
            continue
        }
        # parrafo
        $p = New-Object System.Collections.Generic.List[string]
        while ($i -lt $n) {
            $cur = $Lines[$i]
            $nx = if ($i + 1 -lt $n) { $Lines[$i + 1] } else { '' }
            if ($cur.Trim().Length -eq 0) { break }
            if ($p.Count -gt 0 -and (Test-BlockStart $cur $nx)) { break }
            $p.Add($cur.Trim()); $i++
        }
        [void]$out.Append('<p>' + (ConvertTo-InlineHtml -Text ($p -join ' ') -Context $Context) + '</p>')
    }
    return $out.ToString()
}

function ConvertTo-PlainText {
    <# Texto plano del Markdown (para el buscador). #>
    param([AllowEmptyString()][string]$Markdown)
    $t = $Markdown.Replace("`r", '')
    $t = [regex]::Replace($t, '(?m)^\s*(```|~~~).*$', '')
    $t = [regex]::Replace($t, '!\[([^\]]*)\]\([^)]*\)', '$1')
    $t = [regex]::Replace($t, '\[([^\]]+)\]\([^)]*\)', '$1')
    $t = [regex]::Replace($t, '(?m)^\s*\|?\s*:?-{2,}[-:|\s]*$', '')
    $t = [regex]::Replace($t, '(?m)^\s{0,3}(#{1,6}|>|[-*+]|\d+[.)])\s+', '')
    $t = $t -replace '[*_`~|]', ' '
    return ([regex]::Replace($t, '\s+', ' ')).Trim()
}

function ConvertFrom-SimpleMarkdown {
    <#
    .SYNOPSIS
    Convierte Markdown a HTML seguro y a texto plano.
    .PARAMETER KnownDocs
    Codigos de documento que se enlazan automaticamente (#/doc/CODIGO).
    .PARAMETER KnownControls
    Ids de control (p. ej. 5.1) que se enlazan cuando el texto dice A.5.1.
    #>
    [CmdletBinding()]
    param(
        [AllowEmptyString()][Parameter(Mandatory)][string]$Markdown,
        [string[]]$KnownDocs = @(),
        [string[]]$KnownControls = @(),
        [ValidateRange(0, 1)][int]$HeadingOffset = 1
    )
    $docs = New-Object 'System.Collections.Generic.HashSet[string]'
    foreach ($d in $KnownDocs) { [void]$docs.Add($d) }
    $ctls = New-Object 'System.Collections.Generic.HashSet[string]'
    foreach ($c in $KnownControls) { [void]$ctls.Add($c) }
    $ctx = @{ Docs = $docs; Controls = $ctls; HeadingOffset = $HeadingOffset }
    $lines = $Markdown.Replace("`r`n", "`n").Replace("`r", "`n").Split("`n")
    return [pscustomobject]@{
        Html = (ConvertTo-BlockHtml -Lines $lines -Context $ctx)
        Text = (ConvertTo-PlainText $Markdown)
    }
}
