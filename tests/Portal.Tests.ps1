#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0.0' }

BeforeAll {
    $script:Repo = Split-Path -Parent $PSScriptRoot
    . (Join-Path $PSScriptRoot 'TestHelpers.ps1')
    Import-Module (Join-Path $script:Repo 'src/IsoPortal.psd1') -Force
    $script:Tmp = New-TempDir
    $script:Out = Join-Path $script:Tmp 'acme.html'
    $script:Res = New-CompliancePortal -ContentPath (Join-Path $script:Repo 'examples/acme') -OutputPath $script:Out -AsOf '2026-12-21'
    $script:Html = [System.IO.File]::ReadAllText($script:Out, [System.Text.Encoding]::UTF8)
}
AfterAll { if ($script:Tmp -and (Test-Path -LiteralPath $script:Tmp)) { Remove-Item -LiteralPath $script:Tmp -Recurse -Force } }

Describe 'Portal generado' {
    It 'es un solo archivo HTML con las secciones del portal' {
        $script:Res.Changed | Should -BeTrue
        $script:Html | Should -Match '(?s)^<!doctype html>'
        $script:Html | Should -Match 'id="portal-data"'
        $script:Html | Should -Match 'id="sidenav"'
        $script:Html | Should -Match 'role="combobox"'                  # buscador global
        foreach ($v in 'viewHome', 'viewDocs', 'viewDoc', 'viewSoa', 'viewControl', 'viewRisks', 'viewFindings', 'viewTasks', 'viewTrace', 'viewSearch') {
            $script:Html | Should -Match "function $v\("
        }
        foreach ($label in 'Documentos', 'Controles \(SoA\)', 'Riesgos', 'Hallazgos', 'Tareas', 'Trazabilidad', 'Mapa de calor', 'Requiere atención') {
            $script:Html | Should -Match $label
        }
        $script:Html | Should -Match 'prefers-color-scheme: dark'          # claro/oscuro
        $script:Html | Should -Match '@media \(max-width: 860px\)'          # responsive
        $script:Html | Should -Match 'class="skip"'                         # accesibilidad: salto al contenido
    }
    It 'no tiene referencias externas ni recursos que requieran red' {
        $script:Html | Should -Not -Match '<link\b'
        $script:Html | Should -Not -Match '<script[^>]+\bsrc='
        $script:Html | Should -Not -Match '<img\b'
        $script:Html | Should -Not -Match '@import'
        $script:Html | Should -Not -Match 'url\(\s*["'']?https?:'
        $script:Html | Should -Not -Match '(?i)\b(src|action)\s*=\s*["'']https?://'
        $script:Html | Should -Not -Match '\bfetch\(|XMLHttpRequest|WebSocket|sendBeacon'
        ([regex]::Matches($script:Html, '<script\b')).Count | Should -Be 2   # datos + codigo, nada mas
    }
    It 'embebe un JSON valido con todos los datos' {
        $d = Get-EmbeddedData -HtmlPath $script:Out
        $d.meta.organization | Should -Be 'Acme Corp'
        $d.meta.asOf | Should -Be '2026-12-21'
        @($d.documents).Count | Should -Be 17
        @($d.controls).Count | Should -Be 93
        @($d.risks).Count | Should -Be 13
        $d.scale.high | Should -Be 15
        @($d.documents | Where-Object { @($_.controls).Count -eq 0 }).Count | Should -Be 0   # las listas vacias no se vuelven null
        @($d.controls | Where-Object { $null -eq $_.docs }).Count | Should -Be 0
    }
    It 'es reproducible: misma entrada y fecha, mismos bytes; el segundo intento no reescribe' {
        $b1 = [System.IO.File]::ReadAllBytes($script:Out)
        $again = New-CompliancePortal -ContentPath (Join-Path $script:Repo 'examples/acme') -OutputPath $script:Out -AsOf '2026-12-21'
        $again.Changed | Should -BeFalse
        [System.IO.File]::ReadAllBytes($script:Out).Length | Should -Be $b1.Length
        $other = New-CompliancePortal -ContentPath (Join-Path $script:Repo 'examples/acme') -OutputPath (Join-Path $script:Tmp 'otra-fecha.html') -AsOf '2027-03-01'
        $other.Changed | Should -BeTrue
    }
    It 'escribe UTF-8 sin BOM y con saltos LF' {
        $bytes = [System.IO.File]::ReadAllBytes($script:Out)
        ($bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB) | Should -BeFalse
        $script:Html.Contains("`r") | Should -BeFalse
        $script:Html | Should -Match 'Política de seguridad de la información'
    }
    It 'no deja candados ni temporales junto a la salida' {
        @(Get-ChildItem -LiteralPath $script:Tmp -Filter '*.lock').Count | Should -Be 0
        @(Get-ChildItem -LiteralPath $script:Tmp -Filter '*.tmp*').Count | Should -Be 0
    }
}

Describe 'Caracteres especiales y XSS' {
    BeforeAll {
        $script:Hostile = New-MiniContent
        $evil = '<script>alert("t")</script>'
        Write-Utf8 (Join-Path $script:Hostile 'documents/EVIL-001.md') @"
---
code: EVIL-001
title: $evil & "comillas" 'simples' ñ Ω 😀
type: política
owner: '"><img src=x onerror=alert(1)>'
approved: 2026-01-01
next_review: 2027-12-01
controls: [A.5.1]
---
# Titulo

<script>alert('cuerpo')</script> <iframe src="http://example.org"></iframe>

[clic](javascript:alert(1)) y [ok](https://example.org/a?x=1&y=2)

| <b>col</b> | `a|b` |
|---|---|
| </script><script>alert(2)</script> | x |
"@
        Add-Content -LiteralPath (Join-Path $script:Hostile 'risks.csv') -Value '"R-9","</script><script>alert(3)</script>","a ""comilla"" y, coma","<img src=x onerror=alert(4)>",3,3,,,mitigar,abierto,"o<b>",A.5.1' -Encoding UTF8
        $script:HostileOut = Join-Path $script:Tmp 'hostile.html'
        $null = New-CompliancePortal -ContentPath $script:Hostile -OutputPath $script:HostileOut -AsOf '2026-12-21'
        $script:HostileHtml = [System.IO.File]::ReadAllText($script:HostileOut, [System.Text.Encoding]::UTF8)
    }
    AfterAll { Remove-Item -LiteralPath $script:Hostile -Recurse -Force }

    It 'ningun texto del contenido llega como marcado activo' {
        $script:HostileHtml | Should -Not -Match '<script>alert'
        $script:HostileHtml | Should -Not -Match '</script><script>'
        $script:HostileHtml | Should -Not -Match '<iframe'
        $script:HostileHtml | Should -Not -Match '<img'
        ([regex]::Matches($script:HostileHtml, '<script\b')).Count | Should -Be 2
        ([regex]::Matches($script:HostileHtml, '</script>')).Count | Should -Be 2
        $script:HostileHtml | Should -Not -Match 'href="javascript:'
    }
    It 'los datos conservan el texto original (ida y vuelta) y el cuerpo va escapado' {
        $d = Get-EmbeddedData -HtmlPath $script:HostileOut
        $doc = @($d.documents | Where-Object code -eq 'EVIL-001')[0]
        $doc.title | Should -Match '^<script>alert\("t"\)</script> & "comillas" ''simples'' ñ Ω'
        $doc.owner | Should -Be '"><img src=x onerror=alert(1)>'
        $doc.html | Should -Match '&lt;script&gt;alert'
        $doc.html | Should -Not -Match '<script'
        $doc.html | Should -Not -Match 'href="javascript'
        $doc.html | Should -Match 'href="https://example.org/a\?x=1&amp;y=2"'
        $risk = @($d.risks | Where-Object id -eq 'R-9')[0]
        $risk.title | Should -Be '</script><script>alert(3)</script>'
        $risk.asset | Should -Be 'a "comilla" y, coma'
    }
    It 'el JS del portal siempre escapa antes de insertar (revision estatica)' {
        $js = [System.IO.File]::ReadAllText((Join-Path $script:Repo 'src/template/portal.js'), [System.Text.Encoding]::UTF8)
        $js | Should -Match 'const esc = '
        $js | Should -Not -Match '\beval\('
        $js | Should -Not -Match 'new Function\('
        $js | Should -Not -Match 'document\.write'
        # el unico HTML sin escapar es el cuerpo de los documentos, que ya viene sanitizado desde el generador
        ([regex]::Matches($js, 'd\.html')).Count | Should -Be 1
    }
}

Describe 'Modo -Watch' {
    It 'detecta cambios en el contenido (huella)' {
        $c = New-MiniContent
        try {
            $f1 = InModuleScope IsoPortal -Parameters @{ C = $c } { Get-ContentFingerprint -ContentPath $C }
            $f2 = InModuleScope IsoPortal -Parameters @{ C = $c } { Get-ContentFingerprint -ContentPath $C }
            $f1 | Should -Be $f2
            Add-Content -LiteralPath (Join-Path $c 'tasks.csv') -Value 'T-9,Nueva,Luis,2027-01-01,pendiente,baja,'
            $f3 = InModuleScope IsoPortal -Parameters @{ C = $c } { Get-ContentFingerprint -ContentPath $C }
            $f3 | Should -Not -Be $f1
        } finally { Remove-Item -LiteralPath $c -Recurse -Force }
    }
    It 'regenera el portal cuando cambia un archivo mientras vigila' {
        $c = New-MiniContent
        $out = Join-Path $script:Tmp 'watch.html'
        try {
            $job = Start-Job -ArgumentList $c -ScriptBlock {
                param($c)
                Start-Sleep -Milliseconds 1800
                [System.IO.File]::AppendAllText((Join-Path $c 'tasks.csv'), "T-9,Tarea nueva en vivo,Luis,2027-01-01,pendiente,baja,`n")
            }
            $null = New-CompliancePortal -ContentPath $c -OutputPath $out -AsOf '2026-12-21' -Watch -WatchIntervalSeconds 1 -MaxWatchCycles 6 6>$null
            Wait-Job $job | Out-Null; Remove-Job $job
            [System.IO.File]::ReadAllText($out, [System.Text.Encoding]::UTF8) | Should -Match 'Tarea nueva en vivo'
        } finally { Remove-Item -LiteralPath $c -Recurse -Force }
    }
}
