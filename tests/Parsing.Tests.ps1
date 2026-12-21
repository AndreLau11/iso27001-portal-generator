#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0.0' }

BeforeAll {
    $script:Repo = Split-Path -Parent $PSScriptRoot
    Import-Module (Join-Path $script:Repo 'src/IsoPortal.psd1') -Force
}

Describe 'Frontmatter' {
    It 'separa metadatos y cuerpo, con claves normalizadas' {
        InModuleScope IsoPortal {
            $r = ConvertFrom-Frontmatter -Text "---`ncode: POL-9`nNext-Review: 2027-01-01`ntitle: Uno: dos`n---`n# Hola`nTexto"
            $r.HasFrontmatter | Should -BeTrue
            $r.Meta['code'] | Should -Be 'POL-9'
            $r.Meta['next_review'] | Should -Be '2027-01-01'
            $r.Meta['title'] | Should -Be 'Uno: dos'
            $r.Body | Should -Be "# Hola`nTexto"
        }
    }
    It 'lee listas en linea y con guiones, comillas y comentarios' {
        InModuleScope IsoPortal {
            $t = "---`ncontrols: [A.5.1, `"A.5.2`", 'A.8.1']`nextra:`n  - uno`n  - dos`nowner: `"Ana, CISO`" # comentario`nversion: 1.2 # nota`n---`ncuerpo"
            $r = ConvertFrom-Frontmatter -Text $t
            @($r.Meta['controls']).Count | Should -Be 3
            $r.Meta['controls'][1] | Should -Be 'A.5.2'
            @($r.Meta['extra']) | Should -Be @('uno', 'dos')
            $r.Meta['owner'] | Should -Be 'Ana, CISO'
            $r.Meta['version'] | Should -Be '1.2'
        }
    }
    It 'tolera CRLF, BOM y archivos sin frontmatter o con frontmatter sin cerrar' {
        InModuleScope IsoPortal {
            $bom = [string][char]0xFEFF
            (ConvertFrom-Frontmatter -Text ($bom + "---`r`ncode: X-1`r`n---`r`nhola")).Meta['code'] | Should -Be 'X-1'
            $none = ConvertFrom-Frontmatter -Text "solo texto"
            $none.HasFrontmatter | Should -BeFalse
            $none.Body | Should -Be 'solo texto'
            (ConvertFrom-Frontmatter -Text "---`ncode: X`nsin cierre").HasFrontmatter | Should -BeFalse
        }
    }
    It 'lee la primera tabla Markdown como objetos' {
        InModuleScope IsoPortal {
            $rows = ConvertFrom-MarkdownTable -Text "texto`n| id | titulo |`n|---|---|`n| F-1 | Uno \| dos |`n| F-2 | Tres |`n`notro"
            $rows.Count | Should -Be 2
            $rows[0].titulo | Should -Be 'Uno | dos'
            $rows[1].id | Should -Be 'F-2'
        }
    }
}

Describe 'Markdown' {
    It 'convierte encabezados (nivel +1), enfasis, codigo y citas' {
        InModuleScope IsoPortal {
            $h = (ConvertFrom-SimpleMarkdown -Markdown "# T`n`n## S`n`nUn **fuerte**, *cursiva*, ~~fuera~~ y ``code <b>``.`n`n> cita").Html
            $h | Should -Match '<h2>T</h2>'
            $h | Should -Match '<h3>S</h3>'
            $h | Should -Match '<strong>fuerte</strong>'
            $h | Should -Match '<em>cursiva</em>'
            $h | Should -Match '<del>fuera</del>'
            $h | Should -Match '<code>code &lt;b&gt;</code>'
            $h | Should -Match '<blockquote><p>cita</p></blockquote>'
        }
    }
    It 'sube los encabezados un nivel salvo que se quite el titulo del documento (HeadingOffset 0)' {
        InModuleScope IsoPortal {
            (ConvertFrom-SimpleMarkdown -Markdown "## Seccion`n### Sub" -HeadingOffset 0).Html | Should -Be '<h2>Seccion</h2><h3>Sub</h3>'
            (ConvertFrom-SimpleMarkdown -Markdown "## Seccion").Html | Should -Be '<h3>Seccion</h3>'
        }
    }
    It 'renderiza listas anidadas, ordenadas y con casillas' {
        InModuleScope IsoPortal {
            $h = (ConvertFrom-SimpleMarkdown -Markdown "- a`n  - a1`n  - a2`n- b`n`n1. uno`n2. dos`n`n- [x] hecho`n- [ ] falta").Html
            $h | Should -Match '<ul><li>a<ul><li>a1</li><li>a2</li></ul></li><li>b</li></ul>'
            $h | Should -Match '<ol><li>uno</li><li>dos</li></ol>'
            $h | Should -Match 'class="chk done"'
            $h | Should -Match 'class="task"'
        }
    }
    It 'renderiza tablas con alineacion y bloques de codigo sin interpretar su contenido' {
        InModuleScope IsoPortal {
            $h = (ConvertFrom-SimpleMarkdown -Markdown "| A | B |`n|:--|--:|`n| 1 | 2 |`n`n```````n<b>**no**</b>`n``````").Html
            $h | Should -Match '<th scope="col" style="text-align:left">A</th>'
            $h | Should -Match '<td style="text-align:right">2</td>'
            $h | Should -Match '<pre><code>&lt;b&gt;\*\*no\*\*&lt;/b&gt;</code></pre>'
        }
    }
    It 'escapa HTML crudo y bloquea esquemas peligrosos (XSS)' {
        InModuleScope IsoPortal {
            $md = "<script>alert(1)</script> <img src=x onerror=alert(2)>`n`n[a](javascript:alert(3)) [b](data:text/html;base64,AAAA) [c](https://example.org/x?a=1&b=2) ![i](http://example.org/p.png)"
            $h = (ConvertFrom-SimpleMarkdown -Markdown $md).Html
            $h | Should -Not -Match '<script'
            $h | Should -Not -Match '<img'
            $h | Should -Not -Match 'javascript:'
            $h | Should -Not -Match 'data:text'
            $h | Should -Match '&lt;script&gt;'
            $h | Should -Match 'href="https://example.org/x\?a=1&amp;b=2" target="_blank" rel="noopener noreferrer"'
            $h | Should -Match '<span class="md-img">i</span>'
        }
    }
    It 'enlaza solo codigos de documento y controles conocidos, y no dentro de codigo' {
        InModuleScope IsoPortal {
            $h = (ConvertFrom-SimpleMarkdown -Markdown "Ver POL-001, PRO-999 y A.5.1, A.9.9 o ``POL-001``." -KnownDocs @('POL-001') -KnownControls @('5.1')).Html
            $h | Should -Match '<a href="#/doc/POL-001" class="xref">POL-001</a>'
            $h | Should -Match '<a href="#/control/5.1" class="xref">A.5.1</a>'
            $h | Should -Not -Match 'PRO-999</a>'
            $h | Should -Not -Match 'A.9.9</a>'
            $h | Should -Match '<code>POL-001</code>'
        }
    }
    It 'devuelve texto plano para el buscador' {
        InModuleScope IsoPortal {
            $t = (ConvertFrom-SimpleMarkdown -Markdown "# Titulo`n`nUn [enlace](http://x.org) **fuerte**`n- item").Text
            $t | Should -Be 'Titulo Un enlace fuerte item'
        }
    }
}

Describe 'Utilidades' {
    It 'JSON propio: escapa lo peligroso en <script>, mantiene el orden y es determinista' {
        InModuleScope IsoPortal {
            $o = [ordered]@{ b = 1; a = '</script><b>&''"\'; n = $null; t = $true; l = @(); d = [datetime]'2026-12-21'; f = 1.5 }
            $j = ConvertTo-PortalJson $o
            $j | Should -Not -Match '<'
            $j | Should -Not -Match '>'
            $j.StartsWith('{"b":1,"a":') | Should -BeTrue
            $j | Should -Match '"n":null,"t":true,"l":\[\],"d":"2026-12-21","f":1.5'
            ($j | ConvertFrom-Json).a | Should -Be '</script><b>&''"\'
            $h = ConvertTo-PortalJson @{ z = 1; a = 2 }
            $h | Should -Be '{"a":2,"z":1}'
        }
    }
    It 'normaliza ids de control y fechas' {
        InModuleScope IsoPortal {
            ConvertTo-ControlId 'A.5.1' | Should -Be '5.1'
            ConvertTo-ControlId 'a.8.34' | Should -Be '8.34'
            ConvertTo-ControlId '05.01' | Should -Be '5.1'
            ConvertTo-ControlId 'xyz' | Should -Be ''
            (ConvertTo-PortalDate '2026-02-03').ToString('yyyy-MM-dd') | Should -Be '2026-02-03'
            ConvertTo-PortalDate '03/02/2026' | Should -BeNullOrEmpty
            ConvertTo-PortalDate '' | Should -BeNullOrEmpty
        }
    }
    It 'ordena con comparacion ordinal' {
        InModuleScope IsoPortal {
            $r = Sort-Ordinal -Items @('b', 'B', 'a', 'A') -Key { param($x) $x }
            $r -join '' | Should -Be 'ABab'
        }
    }
}
