#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0.0' }

BeforeAll {
    $script:Repo = Split-Path -Parent $PSScriptRoot
    . (Join-Path $PSScriptRoot 'TestHelpers.ps1')
    Import-Module (Join-Path $script:Repo 'src/IsoPortal.psd1') -Force
    $script:Today = [datetime]'2026-12-21'
}

Describe 'Estado documental (fecha inyectable)' {
    It 'clasifica segun los dias que faltan para la revision' -ForEach @(
        @{ Next = '2027-06-01'; Expected = 'vigente'; Days = 162 }
        @{ Next = '2027-02-04'; Expected = 'por-revisar'; Days = 45 }   # limite exacto: 45 dias
        @{ Next = '2027-02-05'; Expected = 'vigente'; Days = 46 }
        @{ Next = '2026-12-21'; Expected = 'por-revisar'; Days = 0 }
        @{ Next = '2026-12-20'; Expected = 'vencido'; Days = -1 }
    ) {
        InModuleScope IsoPortal -Parameters $_ {
            $r = Get-DocumentReviewState -NextReview ([datetime]$Next) -Today ([datetime]'2026-12-21') -WarnDays 45
            $r.State | Should -Be $Expected
            $r.DaysToReview | Should -Be $Days
        }
    }
    It 'calcula la revision desde la aprobacion cuando no hay fecha explicita' {
        InModuleScope IsoPortal {
            $r = Get-DocumentReviewState -Approved ([datetime]'2025-12-01') -ReviewMonths 12 -Today ([datetime]'2026-12-21')
            $r.State | Should -Be 'vencido'
            $r.NextReview.ToString('yyyy-MM-dd') | Should -Be '2026-12-01'
            (Get-DocumentReviewState -Today ([datetime]'2026-12-21')).State | Should -Be 'sin-fecha'
        }
    }
    It 'borrador y obsoleto ganan sobre la fecha' {
        InModuleScope IsoPortal {
            (Get-DocumentReviewState -Status borrador -NextReview ([datetime]'2020-01-01') -Today ([datetime]'2026-12-21')).State | Should -Be 'borrador'
            (Get-DocumentReviewState -Status obsoleto -NextReview ([datetime]'2020-01-01') -Today ([datetime]'2026-12-21')).State | Should -Be 'obsoleto'
        }
    }
    It 'el mismo contenido cambia de estado segun la fecha de referencia' {
        $c = New-MiniContent
        try {
            $a = Get-ComplianceModel -ContentPath $c -AsOf '2026-12-21'
            $b = Get-ComplianceModel -ContentPath $c -AsOf '2027-02-15'
            ($a.documents | Where-Object code -eq 'POL-001').state | Should -Be 'vigente'
            ($b.documents | Where-Object code -eq 'POL-001').state | Should -Be 'por-revisar'   # warnDays = 30 en portal.json
            ($a.documents | Where-Object code -eq 'PRO-001').state | Should -Be 'vencido'
        } finally { Remove-Item -LiteralPath $c -Recurse -Force }
    }
}

Describe 'Documentos' {
    It 'omite del cuerpo el titulo de nivel 1 porque el portal ya lo muestra' {
        $c = New-MiniContent
        try {
            $m = Get-ComplianceModel -ContentPath $c -AsOf '2026-12-21'
            $d = $m.documents | Where-Object code -eq 'POL-001'
            $d.html | Should -Not -Match 'Politica de prueba'
            $d.html | Should -Match '<strong>negrita</strong>'
            $d.html | Should -Match 'href="#/doc/PRO-001"'
            $d.html | Should -Match 'href="#/control/5.1"'
            $d.text | Should -Not -Match 'Politica de prueba'
        } finally { Remove-Item -LiteralPath $c -Recurse -Force }
    }
}

Describe 'Riesgos' {
    It 'nivel por probabilidad x impacto en los limites de la escala' -ForEach @(
        @{ P = 1; I = 4; Score = 4; Level = 'bajo' }
        @{ P = 1; I = 5; Score = 5; Level = 'medio' }
        @{ P = 3; I = 3; Score = 9; Level = 'medio' }
        @{ P = 2; I = 5; Score = 10; Level = 'alto' }
        @{ P = 3; I = 5; Score = 15; Level = 'alto' }
        @{ P = 4; I = 4; Score = 16; Level = 'critico' }
        @{ P = 5; I = 5; Score = 25; Level = 'critico' }
    ) {
        InModuleScope IsoPortal -Parameters $_ {
            $r = Get-RiskLevel -Probability $P -Impact $I
            $r.Score | Should -Be $Score
            $r.Level | Should -Be $Level
        }
    }
    It 'arma el mapa de calor, el residual y avisa de valores fuera de rango' {
        $c = New-MiniContent
        try {
            Add-Content -LiteralPath (Join-Path $c 'risks.csv') -Value 'R-3,Fuera de rango,A,B,9,0,,,mitigar,abierto,Luis,A.5.1'
            $m = Get-ComplianceModel -ContentPath $c -AsOf '2026-12-21'
            $m.risks.Count | Should -Be 3
            ($m.risks | Where-Object id -eq 'R-1').level | Should -Be 'critico'
            ($m.risks | Where-Object id -eq 'R-1').residualLevel | Should -Be 'bajo'
            ($m.risks | Where-Object id -eq 'R-3').probability | Should -Be 5   # se ajusta a 1-5
            @($m.warnings | Where-Object { $_.message -match 'R-3.*fuera de 1-5' }).Count | Should -BeGreaterThan 0
            $cell = $m.summary.risks.matrix | Where-Object { $_.p -eq 4 -and $_.i -eq 5 }
            $cell.n | Should -Be 1
            ($m.summary.risks.matrix | ForEach-Object { $_.n } | Measure-Object -Sum).Sum | Should -Be 3
            $m.summary.risks.critico | Should -Be 1
        } finally { Remove-Item -LiteralPath $c -Recurse -Force }
    }
}

Describe 'SoA y cobertura' {
    It 'el catalogo trae los 93 controles del Anexo A 2022 sin repetidos' {
        InModuleScope IsoPortal {
            $cat = Get-AnnexACatalog
            $cat.Count | Should -Be 93
            ($cat | Select-Object -ExpandProperty Id -Unique).Count | Should -Be 93
            @($cat | Where-Object Theme -eq 'org').Count | Should -Be 37
            @($cat | Where-Object Theme -eq 'people').Count | Should -Be 8
            @($cat | Where-Object Theme -eq 'physical').Count | Should -Be 14
            @($cat | Where-Object Theme -eq 'tech').Count | Should -Be 34
        }
    }
    It 'calcula aplicables, implementados, justificaciones y controles sin declarar' {
        $c = New-MiniContent
        try {
            $m = Get-ComplianceModel -ContentPath $c -AsOf '2026-12-21'
            $s = $m.summary.soa
            $s.total | Should -Be 93
            $s.declared | Should -Be 5
            $s.undeclared | Should -Be 88
            $s.applicable | Should -Be 4
            $s.notApplicable | Should -Be 1
            $s.naWithJustification | Should -Be 1
            $s.implemented | Should -Be 2
            $s.partial | Should -Be 1
            $s.planned | Should -Be 1
            $s.implementedPct | Should -Be 50
            $s.progressPct | Should -Be 62.5
            @($m.warnings | Where-Object { $_.message -match '88 control' }).Count | Should -Be 1
        } finally { Remove-Item -LiteralPath $c -Recurse -Force }
    }
    It 'vincula controles con documentos vigentes y marca los implementados sin evidencia' {
        $c = New-MiniContent
        try {
            $m = Get-ComplianceModel -ContentPath $c -AsOf '2026-12-21'
            ($m.controls | Where-Object id -eq '5.1').docs | Should -Be @('POL-001')
            ($m.controls | Where-Object id -eq '5.15').docs | Should -Be @('PRO-001')
            ($m.controls | Where-Object id -eq '5.1').risks | Should -Be @('R-1')
            ($m.controls | Where-Object id -eq '5.2').findings | Should -Be @('F-2')
            # A.8.1 esta implementado, sin documentos pero con evidencia declarada: no es brecha
            ($m.controls | Where-Object id -eq '8.1').noEvidence | Should -BeFalse
            $m.summary.soa.withoutEvidence | Should -Be 0
        } finally { Remove-Item -LiteralPath $c -Recurse -Force }
    }
    It 'un implementado sin documentos ni evidencia cuenta como brecha' {
        $c = New-MiniContent
        try {
            Add-Content -LiteralPath (Join-Path $c 'soa.csv') -Value 'A.8.2,si,implementado,Privilegios,'
            $m = Get-ComplianceModel -ContentPath $c -AsOf '2026-12-21'
            ($m.controls | Where-Object id -eq '8.2').noEvidence | Should -BeTrue
            $m.summary.soa.withoutEvidence | Should -Be 1
        } finally { Remove-Item -LiteralPath $c -Recurse -Force }
    }
    It 'avisa de exclusiones sin justificar y de controles inexistentes' {
        $c = New-MiniContent
        try {
            Add-Content -LiteralPath (Join-Path $c 'soa.csv') -Value 'A.8.3,no,n/a,,'
            Add-Content -LiteralPath (Join-Path $c 'soa.csv') -Value 'A.9.9,si,implementado,Inventado,'
            $m = Get-ComplianceModel -ContentPath $c -AsOf '2026-12-21'
            $m.summary.soa.naWithoutJustification | Should -Be 1
            @($m.warnings | Where-Object { $_.message -match 'A\.8\.3.*sin justificaci' }).Count | Should -Be 1
            @($m.warnings | Where-Object { $_.message -match 'A\.9\.9|9\.9' }).Count | Should -BeGreaterThan 0
        } finally { Remove-Item -LiteralPath $c -Recurse -Force }
    }
}

Describe 'Hallazgos y tareas' {
    It 'clasifica abiertos, vencidos y cerrados con su cuenta de dias' {
        $c = New-MiniContent
        try {
            $m = Get-ComplianceModel -ContentPath $c -AsOf '2026-12-21'
            $f = @{}; foreach ($x in $m.findings) { $f[$x.id] = $x }
            $f['F-1'].state | Should -Be 'abierto'
            $f['F-1'].daysToDue | Should -Be 11
            $f['F-2'].state | Should -Be 'vencido'
            $f['F-2'].daysToDue | Should -Be (-323)
            $f['F-3'].state | Should -Be 'cerrado'
            $f['F-2'].type | Should -Be 'nc-mayor'
            $m.summary.findings.open | Should -Be 2
            $m.summary.findings.overdue | Should -Be 1
            $m.summary.findings.closed | Should -Be 1
        } finally { Remove-Item -LiteralPath $c -Recurse -Force }
    }
    It 'acepta hallazgos en una tabla Markdown (findings.md) si no hay CSV' {
        $c = New-MiniContent
        try {
            Remove-Item -LiteralPath (Join-Path $c 'findings.csv')
            Write-Utf8 (Join-Path $c 'findings.md') "# Hallazgos`n`n| id | title | type | owner | due |`n|---|---|---|---|---|`n| M-1 | Desde tabla | NC menor | Luis | 2026-01-01 |`n"
            $m = Get-ComplianceModel -ContentPath $c -AsOf '2026-12-21'
            $m.findings.Count | Should -Be 1
            $m.findings[0].id | Should -Be 'M-1'
            $m.findings[0].state | Should -Be 'vencido'
        } finally { Remove-Item -LiteralPath $c -Recurse -Force }
    }
    It 'estado de tareas: vencida, proxima (7 dias), en curso y hecha' {
        InModuleScope IsoPortal {
            $t = [datetime]'2026-12-21'
            (Get-TaskState -Due ([datetime]'2026-12-20') -Status pendiente -Today $t).State | Should -Be 'vencida'
            (Get-TaskState -Due ([datetime]'2026-12-28') -Status pendiente -Today $t).State | Should -Be 'proxima'
            (Get-TaskState -Due ([datetime]'2026-12-29') -Status pendiente -Today $t).State | Should -Be 'pendiente'
            (Get-TaskState -Due ([datetime]'2026-12-20') -Status hecha -Today $t).State | Should -Be 'hecha'
            (Get-TaskState -Due ([datetime]'2027-06-01') -Status 'en-curso' -Today $t).State | Should -Be 'en-curso'
        }
    }
    It 'resume tareas del contenido de prueba' {
        $c = New-MiniContent
        try {
            $m = Get-ComplianceModel -ContentPath $c -AsOf '2026-12-21'
            $m.summary.tasks.total | Should -Be 4
            $m.summary.tasks.overdue | Should -Be 1
            $m.summary.tasks.done | Should -Be 1
            $m.summary.tasks.open | Should -Be 3
        } finally { Remove-Item -LiteralPath $c -Recurse -Force }
    }
}

Describe 'Ejemplo Acme' {
    BeforeAll { $script:Acme = Get-ComplianceModel -ContentPath (Join-Path $script:Repo 'examples/acme') -AsOf '2026-12-21' }
    It 'cubre todos los estados documentales y la SoA completa' {
        $states = $script:Acme.documents | ForEach-Object state | Sort-Object -Unique
        $states | Should -Contain 'vigente'
        $states | Should -Contain 'por-revisar'
        $states | Should -Contain 'vencido'
        $states | Should -Contain 'borrador'
        $script:Acme.documents.Count | Should -BeGreaterOrEqual 10
        $script:Acme.controls.Count | Should -Be 93
        $script:Acme.summary.soa.undeclared | Should -Be 0
        ($script:Acme.controls | ForEach-Object status | Sort-Object -Unique).Count | Should -BeGreaterOrEqual 5
    }
    It 'trae riesgos de todos los niveles, hallazgos vencidos y tareas vencidas' {
        $r = $script:Acme.summary.risks
        $r.bajo | Should -BeGreaterThan 0; $r.medio | Should -BeGreaterThan 0; $r.alto | Should -BeGreaterThan 0; $r.critico | Should -BeGreaterThan 0
        $script:Acme.summary.findings.overdue | Should -BeGreaterThan 0
        $script:Acme.summary.findings.closed | Should -BeGreaterThan 0
        $script:Acme.summary.tasks.overdue | Should -BeGreaterThan 0
    }
    It 'no deja referencias rotas: solo el aviso intencional de la exclusion sin justificar' {
        $script:Acme.warnings.Count | Should -Be 1
        $script:Acme.warnings[0].message | Should -Match 'A\.8\.18'
    }
}
