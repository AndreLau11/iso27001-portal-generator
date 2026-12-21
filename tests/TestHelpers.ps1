# Ayudas compartidas por las pruebas (se cargan con ". $PSScriptRoot/TestHelpers.ps1" dentro de BeforeAll).

function New-TempDir {
    $p = Join-Path ([System.IO.Path]::GetTempPath()) ('ipg-test-' + [guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Path $p -Force | Out-Null
    return $p
}

function Write-Utf8 {
    param([string]$Path, [string]$Text)
    $dir = Split-Path -Parent $Path
    if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
    if (-not $Text.EndsWith("`n")) { $Text = $Text + "`n" }
    [System.IO.File]::WriteAllText($Path, $Text, (New-Object System.Text.UTF8Encoding($false)))
}

function New-MiniContent {
    <# Contenido minimo y valido para las pruebas. Devuelve la carpeta. #>
    param([string]$Root = (New-TempDir))
    Write-Utf8 (Join-Path $Root 'portal.json') '{ "organization": "Test Org", "title": "Portal de prueba", "warnDays": 30 }'
    Write-Utf8 (Join-Path $Root 'documents/POL-001.md') @'
---
code: POL-001
title: Politica de prueba
type: politica
version: "1.0"
owner: Ana Perez - CISO
approved: 2026-01-10
next_review: 2027-03-10
controls: [A.5.1, A.5.2]
---
# Politica de prueba

Texto con **negrita** y referencia a PRO-001 y a A.5.1.
'@
    Write-Utf8 (Join-Path $Root 'documents/PRO-001.md') @'
---
code: PRO-001
title: Procedimiento de prueba
type: procedimiento
approved: 2025-06-01
next_review: 2026-06-01
controls: A.5.15
---
Cuerpo del procedimiento.
'@
    Write-Utf8 (Join-Path $Root 'soa.csv') @'
control,applicable,status,justification,evidence
A.5.1,si,implementado,Marco general,
A.5.2,si,parcial,Roles,Organigrama
A.5.15,si,planificado,Accesos,
A.5.3,no,n/a,No aplica por alcance,
A.8.1,si,implementado,Equipos,Inventario
'@
    Write-Utf8 (Join-Path $Root 'risks.csv') @'
id,title,asset,threat,probability,impact,residual_probability,residual_impact,treatment,status,owner,controls
R-1,Riesgo uno,Activo,Amenaza,4,5,2,2,mitigar,abierto,Luis,A.5.1
R-2,Riesgo dos,Activo,Amenaza,1,2,,,aceptar,aceptado,Luis,
'@
    Write-Utf8 (Join-Path $Root 'findings.csv') @'
id,title,type,source,control,owner,opened,due,closed,action
F-1,Abierto vigente,NC menor,Interna,A.5.1,Luis,2026-01-01,2027-01-01,,Accion
F-2,Abierto vencido,NC mayor,Interna,A.5.2,Luis,2026-01-01,2026-02-01,,Accion
F-3,Cerrado,Observacion,Interna,,Luis,2026-01-01,2026-02-01,2026-01-20,Accion
'@
    Write-Utf8 (Join-Path $Root 'tasks.csv') @'
id,title,owner,due,status,priority,related
T-1,Tarea vencida,Luis,2026-03-01,pendiente,alta,POL-001
T-2,Tarea proxima,Luis,2026-12-26,pendiente,media,
T-3,Tarea hecha,Luis,2026-03-01,hecha,baja,
T-4,Tarea en curso,Luis,2027-06-01,en curso,media,
'@
    return $Root
}

function Get-EmbeddedData {
    <# Extrae y decodifica el JSON de datos de un portal generado. #>
    param([string]$HtmlPath)
    $html = [System.IO.File]::ReadAllText($HtmlPath, [System.Text.Encoding]::UTF8)
    $m = [regex]::Match($html, '<script type="application/json" id="portal-data">(.*?)</script>', 'Singleline')
    if (-not $m.Success) { throw 'No se encontro el bloque de datos' }
    return ($m.Groups[1].Value | ConvertFrom-Json)
}
