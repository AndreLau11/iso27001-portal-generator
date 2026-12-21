<div align="center">

# 🛡️ iso27001-portal-generator

**Tu sistema de gestión ISO 27001 en un solo archivo HTML: tablero, buscador, SoA, riesgos, hallazgos y paquete para el auditor, generado desde notas Markdown.**

Escribes políticas, procedimientos y registros como archivos de texto. El generador calcula qué está vigente, qué hay que revisar y qué venció, cruza controles, riesgos y documentos, y te entrega **una sola página web** que se abre con doble clic, sin servidor y sin conexión a internet.

![PowerShell](https://img.shields.io/badge/PowerShell-5.1%20%7C%207%2B-5391FE?logo=powershell&logoColor=white)
![Pester](https://img.shields.io/badge/Pester-5-1f6feb)
[![tests](https://github.com/AndreLau11/iso27001-portal-generator/actions/workflows/tests.yml/badge.svg)](https://github.com/AndreLau11/iso27001-portal-generator/actions/workflows/tests.yml)
![ISO 27001:2022](https://img.shields.io/badge/ISO%2FIEC-27001%3A2022-0b6e4f)
[![demo en vivo](https://img.shields.io/badge/demo-en%20vivo-2ea44f)](https://andrelau11.github.io/iso27001-portal-generator/)

[**▶ Demo en vivo**](https://andrelau11.github.io/iso27001-portal-generator/) · [Qué hace](#-qué-hace-en-30-segundos) · [Qué muestra](#️-qué-muestra-el-portal) · [Inicio rápido](#-inicio-rápido) · [Formato del contenido](#-formato-del-contenido) · [Cómo funciona](#-cómo-funciona) · [Paquete de auditoría](#-paquete-de-auditoría) · [FAQ](#-faq)

</div>

---

> 🇬🇧 **TL;DR (English):** A PowerShell 5.1/7 generator that turns a folder of Markdown documents (policies, procedures, records with YAML frontmatter) plus CSV registers (risks, Statement of Applicability, findings, tasks) into a **single self-contained HTML compliance portal** for an ISO/IEC 27001:2022 management system: dashboard, global search, document status (current / due for review / overdue), SoA coverage over the 93 Annex A controls, risk heat map, findings and tasks, and control ⇄ document traceability. It also exports an **auditor package** (zip or folder) with a SHA-256 manifest plus a verifier that detects tampering, and can regenerate the portal on a schedule or on file changes. No runtime dependencies, no server, no external requests; output is deterministic and tested with Pester 5 on Windows and Linux. The demo uses a fictional company ("Acme Corp").

## 🧭 Qué hace, en 30 segundos

Imagina que preparas una auditoría ISO 27001 y tus documentos están repartidos en carpetas, hojas de cálculo y correos. Esta herramienta ordena todo en tres pasos:

1. **Lee tu carpeta de contenido**: cada política, procedimiento o registro es un archivo `.md` con unos datos arriba (código, versión, dueño, fecha de aprobación, próxima revisión y los controles ISO que cubre). Los riesgos, la declaración de aplicabilidad (SoA), los hallazgos y las tareas viven en tablas `.csv`.
2. **Hace las cuentas por ti**:
   - 📄 ¿Qué documento está **vigente**, cuál **vence pronto** y cuál **ya venció**?
   - ✅ De los 93 controles del Anexo A, ¿cuántos aplican, cuántos están implementados y cuáles no tienen ningún documento que los respalde?
   - 🔥 ¿Qué riesgos son críticos, y cuánto bajan después de aplicar controles?
   - 🔎 ¿Qué hallazgos y tareas están abiertos o atrasados?
3. **Escribe un único `index.html`** con todo eso: tablero, buscador, listas filtrables, mapa de calor y matriz de trazabilidad. Lo abres con doble clic o lo publicas en cualquier hosting estático. Si el auditor pide evidencias, un solo comando genera un **paquete verificable** con huellas SHA-256.

Todo corre en tu equipo: no sube nada a ningún sitio, y la página generada tampoco hace peticiones de red.

## 😩 → 😌 Antes y después

| Sin esta herramienta | Con `iso27001-portal-generator` |
|---|---|
| Nadie sabe qué documentos están vencidos hasta que lo pregunta el auditor. | El tablero lo dice cada vez que se regenera: vigente, por revisar en N días o vencido. |
| La SoA es una hoja de cálculo que se desactualiza respecto a los documentos. | La cobertura se calcula con los documentos reales: cada control muestra quién lo respalda y cuáles no tienen evidencia. |
| Buscar «¿dónde dice esto?» implica abrir diez archivos. | Buscador global (`Ctrl+K`) sobre documentos, controles, riesgos, hallazgos y tareas. |
| Los riesgos viven en un Excel aparte, sin relación con los controles. | Mapa de calor 5×5 inherente y residual, con enlace a los controles y documentos que lo tratan. |
| Armar el expediente del auditor son horas de copiar archivos. | `Export-AuditPackage` crea el paquete; `Test-AuditPackage` demuestra que nadie lo alteró. |
| Se necesita una herramienta de pago o un servidor. | Notas Markdown en Git + PowerShell. Un archivo HTML de salida. |

## 🖥️ Qué muestra el portal

| Sección | Qué encuentras |
|---|---|
| 🏠 **Inicio** | Siete indicadores (documentos vigentes, por revisar, vencidos, SoA implementada, riesgos altos o críticos, hallazgos y tareas abiertas), lista priorizada de lo que **requiere atención**, barras de estado y un panel de calidad de datos con los avisos del generador. |
| 📄 **Documentos** | Lista con filtros por tipo, estado, control y dueño; orden por columna; días que faltan para la revisión. Cada documento se abre renderizado, con sus controles, a quién cita, quién lo cita y los riesgos que ayuda a tratar. |
| ✅ **Controles (SoA)** | Los 93 controles del Anexo A:2022 con aplicabilidad, estado (implementado, parcial, planificado, no implementado, no aplica), justificación y evidencia. Filtro de **brechas**: implementados sin evidencia y exclusiones sin justificar. Vista de detalle por control. |
| 🔥 **Riesgos** | Mapa de calor de probabilidad × impacto con conteos, conmutador inherente/residual, clic en una celda para filtrar, tabla con nivel, tratamiento, dueño y controles. |
| 🧾 **Hallazgos** | No conformidades, observaciones y oportunidades de mejora con vencimiento calculado («vencido hace 36 d») y cierre fuera de plazo. |
| 📋 **Tareas** | Tablero por estado (pendientes, en curso, bloqueadas, hechas) con vencidas y próximas resaltadas. |
| 🔗 **Trazabilidad** | Matriz control ⇄ documentos; las filas en rojo son controles aplicables sin ningún documento vigente. |
| 🔎 **Buscador** | `Ctrl+K` o `/`: resultados agrupados, navegación con teclado y fragmentos del texto. |
| 🎨 **Detalles** | Tema claro/oscuro (sigue al sistema), responsive, accesible (salto al contenido, foco visible, roles ARIA, tablas con cabeceras, sin depender solo del color) e impresión limpia. |

## 🚀 Inicio rápido

**Lo más rápido: mira la [demo en vivo](https://andrelau11.github.io/iso27001-portal-generator/)** (empresa ficticia «Acme Corp»; datos congelados al 2026-12-21). También está en este repositorio: [`docs/index.html`](docs/index.html).

```powershell
git clone https://github.com/AndreLau11/iso27001-portal-generator.git
cd iso27001-portal-generator
Import-Module ./src/IsoPortal.psd1

# 1) Regenerar la demo desde el contenido de ejemplo (fecha fija = salida reproducible)
New-CompliancePortal -ContentPath ./examples/acme -OutputPath ./out/portal.html -AsOf 2026-12-21
Invoke-Item ./out/portal.html

# 2) Con tu propio contenido (usa la fecha de hoy)
New-CompliancePortal -ContentPath ./content -OutputPath ./out/portal.html

# 3) Mientras editas: regenera solo cada vez que cambia un archivo (Ctrl+C para salir)
New-CompliancePortal -ContentPath ./content -OutputPath ./out/portal.html -Watch

# 4) Para el auditor
$r = Export-AuditPackage -ContentPath ./content -OutputPath ./out/auditoria-2026.zip
$r.Seal                                   # guarda este sello FUERA del paquete
Test-AuditPackage -Path ./out/auditoria-2026.zip -ExpectedSeal $r.Seal

# 5) Pruebas (Pester 5)
Invoke-Pester ./tests
```

Funciona con Windows PowerShell 5.1 y con PowerShell 7+ en Windows, Linux y macOS. No hay que instalar nada más.

| Comando | Para qué sirve |
|---|---|
| `New-CompliancePortal` | Genera el portal HTML. `-AsOf` fija la fecha de referencia; `-Watch` vigila la carpeta. Solo reescribe el archivo si cambió. |
| `Get-ComplianceModel` | Devuelve el modelo calculado (documentos, controles, riesgos…) como objeto, por si quieres usarlo en otro script. |
| `Export-AuditPackage` | Crea el paquete del auditor (carpeta o `.zip`) con manifiesto SHA-256. |
| `Test-AuditPackage` | Verifica un paquete: archivos modificados, faltantes o sobrantes y, con `-ExpectedSeal`, un manifiesto alterado. |
| `Register-PortalRegeneration` | Programa la regeneración periódica en el Programador de tareas de Windows (`-WhatIf` para solo ver el plan; `-Unregister` para retirarla). |

## 📁 Formato del contenido

```
content/
├── portal.json          # opcional: organización, título, alcance, avisos
├── documents/           # un .md por documento (también en subcarpetas)
│   ├── POL-001.md
│   └── PRO-004.md
├── soa.csv              # declaración de aplicabilidad (los 93 controles)
├── risks.csv            # registro de riesgos
├── findings.csv         # hallazgos de auditoría (o findings.md con una tabla)
└── tasks.csv            # plan de trabajo (o tasks.md)
```

**Documento** (`documents/POL-002.md`): frontmatter YAML + Markdown.

```markdown
---
code: POL-002
title: Política de control de acceso
type: política                 # política | procedimiento | guía | plan | registro
version: "2.1"
owner: Luis Gómez – TI
approved: 2025-12-15
next_review: 2026-12-15        # si falta, se calcula aprobación + review_months (12 por defecto)
controls: [A.5.15, A.5.16, A.8.2]
status: vigente                # vigente | borrador | obsoleto
---
# Política de control de acceso
Texto en Markdown. Los códigos de otros documentos (PRO-004) y de controles (A.8.5)
se convierten solos en enlaces.
```

Las claves también se aceptan en español (`codigo`, `titulo`, `tipo`, `responsable`, `aprobado`, `proxima_revision`, `controles`, `estado`).

**Registros** (columnas; el orden da igual y hay alias en español):

| Archivo | Columnas |
|---|---|
| `soa.csv` | `control, applicable (si/no), status (implementado / parcial / planificado / no-implementado), justification, evidence` |
| `risks.csv` | `id, title, asset, threat, probability (1-5), impact (1-5), residual_probability, residual_impact, treatment (mitigar / aceptar / transferir / evitar), status, owner, controls` |
| `findings.csv` | `id, title, type (NC mayor / NC menor / Observación / Oportunidad de mejora), source, control, owner, opened, due, closed, action` |
| `tasks.csv` | `id, title, owner, due, status (pendiente / en curso / bloqueada / hecha), priority (alta / media / baja), related` |

Fechas en `yyyy-MM-dd`. Los controles se pueden escribir `A.5.1` o `5.1`; varios, separados por `;` o `,`. Si algo no cuadra (control inexistente, fecha inválida, exclusión sin justificar) el generador no se detiene: lo anota en el panel **Calidad de los datos** del Inicio y en `Warnings` del resultado.

### Reglas de cálculo

| Qué | Regla |
|---|---|
| **Estado documental** | `vencido` si la próxima revisión ya pasó; `por revisar` si faltan N días o menos (`warnDays`, 45 por defecto); `vigente` en otro caso; `sin fecha` si no hay revisión ni aprobación; `borrador` y `obsoleto` por su estado declarado. |
| **Cobertura de la SoA** | Aplicables = controles declarados con `applicable: si`. Implementado % = implementados / aplicables; avance ponderado cuenta los parciales como medio. Un control implementado **sin documento vigente ni evidencia** es una brecha. Solo cuentan los documentos `vigente` para respaldar un control. |
| **Riesgo** | Puntaje = probabilidad × impacto. Bajo 1–4, medio 5–9, alto 10–15, crítico 16–25. El residual usa la misma escala. |
| **Hallazgo** | `cerrado` si tiene fecha de cierre; `vencido` si está abierto y la fecha límite pasó; `abierto` en otro caso. |
| **Tarea** | `vencida` si no está hecha y pasó la fecha; `vence pronto` con 7 días o menos. |

## 🔍 Cómo funciona

```mermaid
flowchart LR
    subgraph IN[Carpeta de contenido]
        MD[documents/*.md<br/>frontmatter + Markdown]
        CSV[soa · risks · findings · tasks<br/>.csv o tabla .md]
        CFG[portal.json]
    end
    CAT[(Catálogo Anexo A<br/>93 controles)]
    MD --> P[Parser<br/>frontmatter + Markdown seguro]
    CSV --> P
    CFG --> P
    CAT --> M
    P --> M[Modelo<br/>estados · cobertura · riesgos<br/>hallazgos · trazabilidad]
    ASOF[AsOf<br/>fecha inyectable] --> M
    M --> J[JSON determinista<br/>escapado para script]
    J --> H[Ensamblado<br/>HTML + CSS + JS + datos]
    H --> OUT[(portal.html<br/>un solo archivo)]
    M --> PK[Export-AuditPackage]
    PK --> ZIP[(paquete .zip<br/>+ manifest SHA-256)]
    ZIP --> V[Test-AuditPackage]
    W[-Watch · tarea programada] -.regenera.-> H
```

1. **Parser:** separa el frontmatter YAML del cuerpo y convierte el Markdown con un conversor propio que **escapa todo el texto** antes de darle formato (el HTML crudo nunca llega a la página) y bloquea esquemas peligrosos como `javascript:`.
2. **Modelo:** cruza el catálogo del Anexo A con la SoA, los documentos, los riesgos y los hallazgos, y calcula los estados con la fecha de referencia recibida.
3. **Ensamblado:** serializa el modelo con un JSON propio, idéntico en cualquier versión de PowerShell y seguro dentro de `<script>`, y lo incrusta junto con CSS y JavaScript en una plantilla.
4. **Escritura:** atómica (archivo temporal + reemplazo), con candado contra ejecuciones simultáneas, y solo si el contenido cambió.

<details>
<summary><b>Estructura del repositorio</b></summary>

```
src/
  IsoPortal.psd1 · IsoPortal.psm1     # módulo
  Public/                             # New-CompliancePortal, Export/Test-AuditPackage, Register-PortalRegeneration
  Private/                            # Frontmatter, Markdown, Calculations, Content (modelo), Utility (JSON, fechas, hashes)
  data/annex-a-2022.csv               # catálogo de los 93 controles
  template/                           # portal.html · portal.css · portal.js (se incrustan al generar)
examples/acme/                        # contenido ficticio de demostración
docs/index.html                       # demo generada (GitHub Pages)
scripts/                              # Build-Demo.ps1 (regenera o verifica la demo) · Add-Bom.ps1
tests/                                # Pester 5
.github/workflows/tests.yml           # CI en Windows y Linux
```
</details>

## 📦 Paquete de auditoría

```powershell
$r = Export-AuditPackage -ContentPath ./content -OutputPath ./out/auditoria.zip
```

```
auditoria.zip
├── index.html            # índice autónomo: documentos, versiones, estados y SHA-256 de cada fuente
├── portal.html           # el portal completo
├── summary.json          # indicadores y avisos
├── manifest.json         # SHA-256 y tamaño de CADA archivo del paquete
├── documents/            # fuente .md original + página HTML individual por documento
└── data/                 # soa.csv, risks.csv, findings.csv, tasks.csv
```

`Test-AuditPackage` recalcula los hashes y reporta **modificados**, **faltantes** y **sobrantes** (archivos que no están en el manifiesto). Rechaza zips con rutas que intentan salir de la carpeta.

**Un límite honesto:** quien puede cambiar un archivo también podría reescribir el manifiesto para que coincida. Por eso `Export-AuditPackage` devuelve un **sello** (el SHA-256 del `manifest.json`): guárdalo por otro canal (el correo de entrega, el acta) y verifica con `-ExpectedSeal`. Si el manifiesto fue tocado, el sello ya no coincide.

## ⏱️ Regeneración automática

```powershell
# Ver qué se programaría, sin tocar nada:
Register-PortalRegeneration -ContentPath ./content -OutputPath C:\portal\index.html -WhatIf

# Programar (cada 30 min desde las 07:00, lunes a viernes; solo regenera el HTML, no envía nada):
Register-PortalRegeneration -ContentPath ./content -OutputPath C:\portal\index.html

# Retirar:
Register-PortalRegeneration -ContentPath ./content -OutputPath C:\portal\index.html -Unregister
```

La tarea corre con tu usuario, sin privilegios elevados. En Linux o macOS usa `-Watch` o un `cron` que llame a `New-CompliancePortal`.

## 🧩 Decisiones de diseño

| Decisión | Por qué |
|---|---|
| **Un solo HTML, sin servidor ni dependencias** | Se abre con doble clic, se adjunta a un correo o se publica en cualquier hosting estático. Un test verifica que no hay `<link>`, `src` externos, `fetch` ni imágenes remotas. |
| **Markdown propio y pequeño** | Un parser embebido de terceros sería una dependencia más que auditar. El propio cubre lo que usan los documentos de un sistema de gestión y escapa antes de formatear; las imágenes no se incrustan. |
| **Fecha de referencia inyectable (`-AsOf`)** | Los vencimientos dependen del día. Con la fecha fija, las pruebas son exactas y la demo es reproducible byte a byte (la CI lo comprueba). |
| **JSON propio** | `ConvertTo-Json` produce salidas distintas en 5.1 y 7. El serializador propio es determinista y escapa `<`, `>`, `&` y comillas: los datos no pueden cerrar la etiqueta `<script>`. |
| **Comparación ordinal al ordenar** | El orden de la cultura cambia entre Windows y Linux; el ordinal no. |
| **Los borradores no cuentan como evidencia** | Un documento sin aprobar no demuestra que un control esté implementado. |
| **Avisos en vez de errores** | Un control mal escrito no debe impedir ver el resto; se muestra en *Calidad de los datos*. |
| **Escritura atómica con candado** | Si el portal se sirve desde una carpeta sincronizada, nadie ve un archivo a medias ni dos regeneraciones pisándose. |
| **Paquete con sello externo** | El manifiesto detecta cambios accidentales; el sello detecta también los intencionales. |
| **El programador nunca se prueba en serio** | La única función que toca el Programador de tareas se sustituye por un *mock* en las pruebas, y se verifica que `-WhatIf` no registra nada. |

## ❓ FAQ

<details>
<summary><b>¿Necesito saber programar?</b></summary>

Para escribir contenido, no: es Markdown y tablas CSV. Para ejecutar el generador basta copiar tres comandos de PowerShell.
</details>

<details>
<summary><b>¿Dónde guardo mis documentos reales?</b></summary>

En `./content` (está en `.gitignore`, para que no los subas por accidente a este repositorio) o en cualquier carpeta: `-ContentPath` acepta la ruta que quieras. Lo recomendable es versionarlos en un repositorio **privado** aparte y apuntar el generador allí.
</details>

<details>
<summary><b>¿Puedo publicar el portal?</b></summary>

El HTML contiene todo el texto de tus documentos. Publícalo solo en un lugar con control de acceso. La demo es pública porque su contenido es ficticio.
</details>

<details>
<summary><b>¿Cubre todos los requisitos de ISO 27001?</b></summary>

No: es una herramienta de gestión documental y de seguimiento, no una certificación. Cubre el Anexo A (93 controles) y apoya evidencias de las cláusulas 4–10; la conformidad la decide tu auditor.
</details>

<details>
<summary><b>¿Por qué mi control aparece «sin evidencia»?</b></summary>

Está implementado pero ningún documento **vigente** lo declara en `controls` y la columna `evidence` de la SoA está vacía. Vincula un documento o describe la evidencia (por ejemplo, «Reporte mensual de parches»).
</details>

<details>
<summary><b>¿Se puede cambiar el idioma o los colores?</b></summary>

La interfaz está en español. Los textos y estilos viven en `src/template/portal.js` y `portal.css`; al ser un único archivo cada uno, son fáciles de adaptar.
</details>

<details>
<summary><b>¿Cómo corro las pruebas?</b></summary>

`Invoke-Pester ./tests` (Pester 5). No necesitan red ni permisos especiales y no registran tareas en el sistema. Incluyen una prueba de higiene que busca en todo el repositorio términos que no deben aparecer.
</details>

<details>
<summary><b>¿Por qué algunos .ps1 tienen BOM?</b></summary>

Windows PowerShell 5.1 lee como ANSI los scripts sin BOM y corrompería las tildes. `scripts/Add-Bom.ps1` lo agrega a los que lo necesitan y una prueba lo verifica.
</details>

## 📈 En uso real

Nació para que un equipo pequeño gestione su sistema ISO 27001 desde notas Markdown, sin herramientas de pago. Esta versión es una reescritura genérica y abierta de ese flujo: el mismo enfoque (documentos como fuente, cálculo de vigencias y cobertura, paquete para el auditor), sin nada específico de ninguna organización. Todo el contenido de ejemplo es ficticio.

---

<div align="center">

Hecho por **Hector Lau** · automatización de procesos de seguridad y cumplimiento con PowerShell

</div>
