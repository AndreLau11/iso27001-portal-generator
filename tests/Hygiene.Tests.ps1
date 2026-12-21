#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0.0' }

# Higiene del repositorio: nada de datos de ninguna organizacion real en el codigo, el contenido ni la demo.
# Los patrones se arman por fragmentos para que este archivo no se detecte a si mismo.

BeforeDiscovery {
    $script:Repo = Split-Path -Parent $PSScriptRoot
}

BeforeAll {
    $script:Repo = Split-Path -Parent $PSScriptRoot
    $script:Files = @(Get-ChildItem -LiteralPath $script:Repo -Recurse -File -Force |
            Where-Object { $_.FullName -notmatch '[\\/]\.git[\\/]' -and $_.Name -ne 'forbidden.local.txt' -and $_.Extension -notin @('.zip', '.png', '.jpg', '.ico') })
    # Patrones genericos (sirven para cualquier repo). Los terminos propios de una organizacion
    # real NO se versionan: van en tests/forbidden.local.txt (ignorado por git), una regex por linea.
    $script:Forbidden = [ordered]@{
        'arn' = 'arn:' + 'aws'
        'access-key' = '\b(AK|AS)' + 'IA[0-9A-Z]{16}\b'
        'ruta-usuario' = 'C:\\+Users'
        'ruta-perfil' = 'App' + 'Data'
        'cuenta-12-digitos' = '(?<![\w.-])\d{12}(?![\w-])'
        'ip' = '\b(?:\d{1,3}\.){3}\d{1,3}\b'
    }
    $local = Join-Path $PSScriptRoot 'forbidden.local.txt'
    if (Test-Path -LiteralPath $local) {
        $i = 0
        foreach ($line in [System.IO.File]::ReadAllLines($local)) {
            if ($line.Trim() -and -not $line.StartsWith('#')) { $i++; $script:Forbidden["local-$i"] = $line.Trim() }
        }
    }
}

Describe 'Higiene del repositorio' {
    It 'no contiene terminos de ninguna organizacion real ni datos sensibles' {
        $hits = foreach ($f in $script:Files) {
            $text = [System.IO.File]::ReadAllText($f.FullName)
            foreach ($k in $script:Forbidden.Keys) {
                $rx = [regex]::new($script:Forbidden[$k], 'IgnoreCase')
                foreach ($m in $rx.Matches($text)) { '{0}: [{1}] "{2}"' -f $f.FullName.Substring($script:Repo.Length + 1), $k, $m.Value }
            }
        }
        @($hits) | Should -BeNullOrEmpty -Because (@($hits) -join "`n")
    }
    It 'el contenido de ejemplo usa solo la organizacion ficticia' {
        $cfg = Get-Content -LiteralPath (Join-Path $script:Repo 'examples/acme/portal.json') -Raw -Encoding UTF8 | ConvertFrom-Json
        $cfg.organization | Should -Be 'Acme Corp'
    }
    It 'los codigos de documento de la demo son los ficticios propios' {
        $codes = Get-ChildItem -LiteralPath (Join-Path $script:Repo 'examples/acme/documents') -Filter *.md | ForEach-Object { $_.BaseName }
        $codes.Count | Should -BeGreaterOrEqual 10
        foreach ($c in $codes) { $c | Should -Match '^(POL|PRO|GUI|PLN|REG)-\d{3}$' }
    }
    It 'no hay LICENSE (decision del autor) ni archivos de datos locales' {
        @(Get-ChildItem -LiteralPath $script:Repo -Force | Where-Object { $_.Name -match '^(LICENSE|COPYING)' }).Count | Should -Be 0
        @($script:Files | Where-Object { $_.Name -match '\.(xlsx|xls|pdf|pfx|pem|key|env)$|^config\.local' }).Count | Should -Be 0
    }
    It 'los scripts con caracteres no ASCII llevan BOM UTF-8 (Windows PowerShell 5.1 los lee bien)' {
        $bad = foreach ($f in ($script:Files | Where-Object { $_.Extension -in '.ps1', '.psm1', '.psd1' })) {
            $b = [System.IO.File]::ReadAllBytes($f.FullName)
            $non = $false; foreach ($x in $b) { if ($x -gt 127) { $non = $true; break } }
            $bom = ($b.Length -ge 3 -and $b[0] -eq 0xEF -and $b[1] -eq 0xBB -and $b[2] -eq 0xBF)
            if ($non -and -not $bom) { $f.Name }
        }
        @($bad) | Should -BeNullOrEmpty -Because ('Ejecute scripts/Add-Bom.ps1: ' + (@($bad) -join ', '))
    }
    It 'el README enlaza la demo en vivo y la firma' {
        $r = Get-Content -LiteralPath (Join-Path $script:Repo 'README.md') -Raw -Encoding UTF8
        $r | Should -Match ([regex]::Escape('https://andrelau11.github.io/iso27001-portal-generator/'))
        $r | Should -Match ([regex]::Escape('Hecho por **Hector Lau**'))
        $r | Should -Match 'TL;DR'
    }
}
