#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0.0' }

BeforeAll {
    $script:Repo = Split-Path -Parent $PSScriptRoot
    . (Join-Path $PSScriptRoot 'TestHelpers.ps1')
    Import-Module (Join-Path $script:Repo 'src/IsoPortal.psd1') -Force
    Add-Type -AssemblyName System.IO.Compression
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $script:Tmp = New-TempDir
    $script:Acme = Join-Path $script:Repo 'examples/acme'
    function script:New-Pkg([string]$name) {
        $p = Join-Path $script:Tmp $name
        $r = Export-AuditPackage -ContentPath $script:Acme -OutputPath $p -AsOf '2026-12-21'
        return $r
    }
    # Copia del paquete base (evita regenerar todo en cada prueba de manipulacion)
    function script:Copy-Pkg([string]$name) {
        $dest = Join-Path $script:Tmp $name
        Copy-Item -LiteralPath $script:Base.Path -Destination $dest -Recurse
        return [pscustomobject]@{ Path = $dest; Seal = $script:Base.Seal }
    }
    $script:Base = New-Pkg 'pkg-base'
}
AfterAll { if ($script:Tmp -and (Test-Path -LiteralPath $script:Tmp)) { Remove-Item -LiteralPath $script:Tmp -Recurse -Force } }

Describe 'Export-AuditPackage (carpeta)' {
    BeforeAll { $script:R = $script:Base }
    It 'crea indice, portal, documentos, registros y manifiesto' {
        $p = $script:R.Path
        foreach ($f in 'index.html', 'portal.html', 'summary.json', 'manifest.json', 'data/soa.csv', 'data/risks.csv', 'data/findings.csv', 'data/tasks.csv', 'documents/POL-001.md', 'documents/POL-001.html', 'documents/PLN-001.md') {
            Test-Path -LiteralPath (Join-Path $p $f) | Should -BeTrue -Because $f
        }
        $script:R.Documents | Should -Be 17
        $script:R.Seal | Should -Match '^[0-9a-f]{64}$'
        $idx = [System.IO.File]::ReadAllText((Join-Path $p 'index.html'), [System.Text.Encoding]::UTF8)
        $idx | Should -Match 'documents/POL-001.html'
        $idx | Should -Match 'datos al <strong>2026-12-21</strong>'
    }
    It 'el manifiesto lista cada archivo con su SHA-256 correcto' {
        $m = [System.IO.File]::ReadAllText((Join-Path $script:R.Path 'manifest.json'), [System.Text.Encoding]::UTF8) | ConvertFrom-Json
        $m.fileCount | Should -Be @($m.files).Count
        $e = @($m.files | Where-Object path -eq 'documents/POL-001.md')[0]
        $real = (Get-FileHash -LiteralPath (Join-Path $script:R.Path 'documents/POL-001.md') -Algorithm SHA256).Hash.ToLowerInvariant()
        $e.sha256 | Should -Be $real
        @($m.files | Where-Object path -eq 'manifest.json').Count | Should -Be 0
    }
    It 'la fuente copiada es identica al original' {
        (Get-FileHash -LiteralPath (Join-Path $script:R.Path 'documents/POL-002.md')).Hash | Should -Be (Get-FileHash -LiteralPath (Join-Path $script:Acme 'documents/POL-002.md')).Hash
    }
    It 'no sobrescribe un paquete existente sin -Force' {
        { Export-AuditPackage -ContentPath $script:Acme -OutputPath $script:R.Path -AsOf '2026-12-21' } | Should -Throw
    }
    It 'un paquete recien creado verifica' {
        $t = Test-AuditPackage -Path $script:R.Path -ExpectedSeal $script:R.Seal
        $t.Valid | Should -BeTrue
        $t.SealMatches | Should -BeTrue
        $t.Checked | Should -BeGreaterThan 30
    }
}

Describe 'Test-AuditPackage detecta manipulacion (carpeta)' {
    It 'archivo modificado' {
        $r = Copy-Pkg 'tamper-mod'
        Add-Content -LiteralPath (Join-Path $r.Path 'documents/POL-001.md') -Value 'cambio malicioso'
        $t = Test-AuditPackage -Path $r.Path
        $t.Valid | Should -BeFalse
        $t.Modified | Should -Be @('documents/POL-001.md')
        $t.Message | Should -Match 'modificado'
    }
    It 'archivo faltante' {
        $r = Copy-Pkg 'tamper-del'
        Remove-Item -LiteralPath (Join-Path $r.Path 'data/risks.csv')
        $t = Test-AuditPackage -Path $r.Path
        $t.Valid | Should -BeFalse
        $t.Missing | Should -Be @('data/risks.csv')
    }
    It 'archivo agregado que no esta en el manifiesto' {
        $r = Copy-Pkg 'tamper-add'
        Set-Content -LiteralPath (Join-Path $r.Path 'documents/extra.md') -Value 'intruso'
        $t = Test-AuditPackage -Path $r.Path
        $t.Valid | Should -BeFalse
        $t.Unexpected | Should -Be @('documents/extra.md')
    }
    It 'manifiesto reescrito para encubrir el cambio: solo lo delata el sello' {
        $r = Copy-Pkg 'tamper-seal'
        $doc = Join-Path $r.Path 'documents/POL-003.md'
        Add-Content -LiteralPath $doc -Value 'alterado'
        $mp = Join-Path $r.Path 'manifest.json'
        $m = [System.IO.File]::ReadAllText($mp, [System.Text.Encoding]::UTF8) | ConvertFrom-Json
        $e = @($m.files | Where-Object path -eq 'documents/POL-003.md')[0]
        $e.sha256 = (Get-FileHash -LiteralPath $doc).Hash.ToLowerInvariant()
        [System.IO.File]::WriteAllText($mp, ($m | ConvertTo-Json -Depth 5), (New-Object System.Text.UTF8Encoding($false)))
        (Test-AuditPackage -Path $r.Path).Valid | Should -BeTrue                    # sin sello externo no se puede saber
        $t = Test-AuditPackage -Path $r.Path -ExpectedSeal $r.Seal
        $t.Valid | Should -BeFalse
        $t.SealMatches | Should -BeFalse
        $t.Message | Should -Match 'sello'
    }
    It 'paquete inexistente o sin manifiesto' {
        (Test-AuditPackage -Path (Join-Path $script:Tmp 'no-existe')).Valid | Should -BeFalse
        $vacio = Join-Path $script:Tmp 'vacio'; New-Item -ItemType Directory -Path $vacio | Out-Null
        (Test-AuditPackage -Path $vacio).Message | Should -Match 'manifest'
    }
}

Describe 'Paquete en .zip' {
    BeforeAll {
        $script:ZipPath = Join-Path $script:Tmp 'paquete.zip'
        $script:Z = Export-AuditPackage -ContentPath $script:Acme -OutputPath $script:ZipPath -AsOf '2026-12-21'
    }
    It 'crea un zip con rutas con "/" y verifica' {
        $script:Z.IsZip | Should -BeTrue
        $zip = [System.IO.Compression.ZipFile]::OpenRead($script:ZipPath)
        try {
            $names = @($zip.Entries | ForEach-Object FullName)
            $names | Should -Contain 'manifest.json'
            $names | Should -Contain 'documents/POL-001.md'
            @($names | Where-Object { $_.Contains('\') }).Count | Should -Be 0
        } finally { $zip.Dispose() }
        (Test-AuditPackage -Path $script:ZipPath -ExpectedSeal $script:Z.Seal).Valid | Should -BeTrue
    }
    It 'el sello es el SHA-256 del manifest.json y el paquete no deja temporales' {
        $zip = [System.IO.Compression.ZipFile]::OpenRead($script:ZipPath)
        try {
            $s = $zip.GetEntry('manifest.json').Open(); $ms = New-Object System.IO.MemoryStream; $s.CopyTo($ms); $s.Dispose()
            $h = [System.BitConverter]::ToString([System.Security.Cryptography.SHA256]::Create().ComputeHash($ms.ToArray())).Replace('-', '').ToLowerInvariant()
        } finally { $zip.Dispose() }
        $h | Should -Be $script:Z.Seal
        @(Get-ChildItem -LiteralPath $script:Tmp -Filter 'paquete.zip.tmp*').Count | Should -Be 0
        @(Get-ChildItem -LiteralPath ([System.IO.Path]::GetTempPath()) -Filter 'ipg-pkg-*' -ErrorAction SilentlyContinue).Count | Should -Be 0
    }
    It 'detecta un archivo alterado dentro del zip' {
        $copy = Join-Path $script:Tmp 'alterado.zip'
        Copy-Item -LiteralPath $script:ZipPath -Destination $copy
        $zip = [System.IO.Compression.ZipFile]::Open($copy, [System.IO.Compression.ZipArchiveMode]::Update)
        try {
            $zip.GetEntry('documents/POL-004.md').Delete()
            $en = $zip.CreateEntry('documents/POL-004.md')
            $w = New-Object System.IO.StreamWriter($en.Open()); $w.Write('contenido distinto'); $w.Dispose()
        } finally { $zip.Dispose() }
        $t = Test-AuditPackage -Path $copy
        $t.Valid | Should -BeFalse
        $t.Modified | Should -Be @('documents/POL-004.md')
    }
    It 'rechaza entradas de zip con rutas fuera de la carpeta' {
        $bad = Join-Path $script:Tmp 'traversal.zip'
        $zip = [System.IO.Compression.ZipFile]::Open($bad, [System.IO.Compression.ZipArchiveMode]::Create)
        try {
            $en = $zip.CreateEntry('../escape.txt'); $w = New-Object System.IO.StreamWriter($en.Open()); $w.Write('x'); $w.Dispose()
            $en2 = $zip.CreateEntry('manifest.json'); $w2 = New-Object System.IO.StreamWriter($en2.Open()); $w2.Write('{}'); $w2.Dispose()
        } finally { $zip.Dispose() }
        $t = Test-AuditPackage -Path $bad
        $t.Valid | Should -BeFalse
        $t.Message | Should -Match 'no v'
        Test-Path -LiteralPath (Join-Path $script:Tmp 'escape.txt') | Should -BeFalse
    }
}
