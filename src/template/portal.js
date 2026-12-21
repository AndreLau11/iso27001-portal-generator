(function () {
'use strict';

/* ================= datos y utilidades ================= */
const D = JSON.parse(document.getElementById('portal-data').textContent);
const $ = (s, r) => (r || document).querySelector(s);
const $$ = (s, r) => Array.from((r || document).querySelectorAll(s));
const ESC = { '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' };
const esc = s => String(s == null ? '' : s).replace(/[&<>"']/g, c => ESC[c]);
const DIA = new RegExp('[' + String.fromCharCode(0x300) + '-' + String.fromCharCode(0x36f) + ']', 'g');
const norm = s => String(s == null ? '' : s).normalize('NFD').replace(DIA, '').toLowerCase();
const uniq = a => Array.from(new Set(a));
const plural = (n, one, many) => n + ' ' + (n === 1 ? one : many);

const docBy = {}; D.documents.forEach(d => { docBy[d.code] = d; });
const ctlBy = {}; D.controls.forEach(c => { ctlBy[c.id] = c; });
const S = D.summary;

const DOC_ST = { vigente: ['ok', 'Vigente'], 'por-revisar': ['warn', 'Por revisar'], vencido: ['bad', 'Vencido'], borrador: ['neutral', 'Borrador'], obsoleto: ['neutral', 'Obsoleto'], 'sin-fecha': ['neutral', 'Sin fecha'] };
const DOC_RANK = { vencido: 0, 'por-revisar': 1, 'sin-fecha': 2, vigente: 3, borrador: 4, obsoleto: 5 };
const SOA_ST = { implementado: ['ok', 'Implementado'], parcial: ['warn', 'Parcial'], planificado: ['info', 'Planificado'], 'no-implementado': ['bad', 'No implementado'], 'n/a': ['neutral', 'No aplica'], 'sin-declarar': ['neutral', 'Sin declarar'] };
const LV = { bajo: ['ok', 'Bajo'], medio: ['info', 'Medio'], alto: ['warn', 'Alto'], critico: ['bad', 'Crítico'] };
const FIND_ST = { abierto: ['info', 'Abierto'], vencido: ['bad', 'Vencido'], cerrado: ['ok', 'Cerrado'] };
const FIND_TY = { 'nc-mayor': 'NC mayor', 'nc-menor': 'NC menor', observacion: 'Observación', oportunidad: 'Oportunidad de mejora' };
const TASK_ST = { hecha: ['ok', 'Hecha'], vencida: ['bad', 'Vencida'], proxima: ['warn', 'Vence pronto'], 'en-curso': ['info', 'En curso'], pendiente: ['neutral', 'Pendiente'], bloqueada: ['bad', 'Bloqueada'] };
const TREAT = { mitigar: 'Mitigar', aceptar: 'Aceptar', transferir: 'Transferir', evitar: 'Evitar' };
const PRIO = { alta: 0, media: 1, baja: 2 };

const badge = (map, k) => { const m = map[k] || ['neutral', k]; return '<span class="badge b-' + m[0] + '">' + esc(m[1]) + '</span>'; };
const lvOf = score => score <= D.scale.low ? 'bajo' : score <= D.scale.medium ? 'medio' : score <= D.scale.high ? 'alto' : 'critico';
const rel = n => n == null ? '' : n < 0 ? 'hace ' + (-n) + ' d' : n === 0 ? 'hoy' : 'en ' + n + ' d';
const ctlChip = id => ctlBy[id] ? '<a class="chip" href="#/control/' + esc(id) + '" title="' + esc(ctlBy[id].name) + '">A.' + esc(id) + '</a>' : '<span class="chip">A.' + esc(id) + '</span>';
const docChip = code => docBy[code] ? '<a class="chip" href="#/doc/' + esc(code) + '" title="' + esc(docBy[code].title) + '">' + esc(code) + '</a>' : '<span class="chip">' + esc(code) + '</span>';
const opts = (pairs, cur, all) => '<option value="">' + esc(all) + '</option>' + pairs.map(p => '<option value="' + esc(p[0]) + '"' + (p[0] === cur ? ' selected' : '') + '>' + esc(p[1]) + '</option>').join('');
const empty = msg => '<p class="empty">' + esc(msg) + '</p>';
const stackBar = (parts, label) => {
  const tot = parts.reduce((a, p) => a + p.n, 0);
  if (!tot) return empty('Sin datos.');
  const segs = parts.filter(p => p.n > 0).map(p => '<i class="seg-' + p.k + '" style="width:' + (100 * p.n / tot).toFixed(2) + '%"></i>').join('');
  const leg = parts.map(p => '<li style="--c:' + p.c + '">' + esc(p.l) + ': <strong>' + p.n + '</strong></li>').join('');
  return '<div class="bar" role="img" aria-label="' + esc(label + ': ' + parts.map(p => p.l + ' ' + p.n).join(', ')) + '">' + segs + '</div><ul class="legend">' + leg + '</ul>';
};
const C = { ok: 'var(--ok)', warn: '#e0a030', bad: 'var(--bad)', info: 'var(--info)', neutral: '#8b95a9' };
const part = (k, l, n) => ({ k: k, l: l, n: n, c: C[k] });
const sortBy = (rows, key, dir, get) => rows.slice().sort((a, b) => {
  const x = get(a, key), y = get(b, key);
  if (x == null && y == null) return 0; if (x == null) return 1; if (y == null) return -1;
  return (typeof x === 'number' && typeof y === 'number' ? x - y : String(x).localeCompare(String(y), 'es', { numeric: true })) * dir;
});
const th = (label, key, st, cls) => '<th scope="col"' + (cls ? ' class="' + cls + '"' : '') + ' aria-sort="' + (st.sort === key ? (st.dir > 0 ? 'ascending' : 'descending') : 'none') + '"><button type="button" data-sort="' + key + '">' + esc(label) + '</button></th>';
function bindSort(root, st, paint) {
  $$('th button[data-sort]', root).forEach(b => b.addEventListener('click', () => {
    const k = b.dataset.sort; if (st.sort === k) st.dir = -st.dir; else { st.sort = k; st.dir = 1; }
    $$('th[aria-sort]', root).forEach(t => { const kk = t.querySelector('button').dataset.sort; t.setAttribute('aria-sort', kk === st.sort ? (st.dir > 0 ? 'ascending' : 'descending') : 'none'); });
    paint();
  }));
}
function bindFilters(root, st, paint) {
  $$('[data-f]', root).forEach(el => {
    const ev = el.type === 'checkbox' ? 'change' : (el.tagName === 'SELECT' ? 'change' : 'input');
    el.addEventListener(ev, () => { st[el.dataset.f] = el.type === 'checkbox' ? el.checked : el.value; paint(); });
  });
}
const fld = (label, id, inner) => '<label for="' + id + '">' + esc(label) + inner + '</label>';
const fText = (st, key, label, ph) => fld(label, 'f-' + key, '<input id="f-' + key + '" type="search" data-f="' + key + '" placeholder="' + esc(ph || '') + '" value="' + esc(st[key]) + '">');
const fSel = (st, key, label, pairs, all) => fld(label, 'f-' + key, '<select id="f-' + key + '" data-f="' + key + '">' + opts(pairs, st[key], all) + '</select>');

/* ================= filtros (se conservan al navegar) ================= */
const F = {
  docs: { q: '', type: '', state: '', ctl: '', owner: '', sort: 'code', dir: 1 },
  soa: { q: '', theme: '', app: '', status: '', gaps: false, sort: 'id', dir: 1 },
  risks: { q: '', level: '', treat: '', mode: 'inherente', cell: null, sort: 'score', dir: -1 },
  finds: { q: '', state: '', type: '', sort: 'due', dir: 1 },
  tasks: { q: '', owner: '', prio: '', hide: false },
  trace: { q: '', theme: '', gaps: false }
};

/* ================= vistas ================= */
function kpi(href, label, value, sub, hint, tone) {
  return '<a class="card kpi ' + (tone || '') + '" href="' + href + '"><div class="label">' + esc(label) + '</div><div class="value">' + value + (sub ? ' <small>' + esc(sub) + '</small>' : '') + '</div><div class="hint">' + esc(hint) + '</div></a>';
}

function viewHome() {
  const d = S.documents, so = S.soa, r = S.risks, f = S.findings, t = S.tasks;
  const att = [];
  D.documents.filter(x => x.state === 'vencido').sort((a, b) => a.daysToReview - b.daysToReview).forEach(x => att.push({ k: 'bad', tag: 'Documento vencido', href: '#/doc/' + x.code, title: x.code + ' · ' + x.title, sub: 'Revisión vencida ' + rel(x.daysToReview) + ' (' + x.nextReview + ') · ' + x.owner }));
  D.findings.filter(x => x.state === 'vencido').sort((a, b) => a.daysToDue - b.daysToDue).forEach(x => att.push({ k: 'bad', tag: 'Hallazgo vencido', href: '#/findings', title: x.id + ' · ' + x.title, sub: 'Venció ' + rel(x.daysToDue) + ' (' + x.due + ') · ' + x.owner }));
  D.tasks.filter(x => x.state === 'vencida').sort((a, b) => a.daysToDue - b.daysToDue).forEach(x => att.push({ k: 'bad', tag: 'Tarea vencida', href: '#/tasks', title: x.id + ' · ' + x.title, sub: 'Venció ' + rel(x.daysToDue) + ' (' + x.due + ') · ' + x.owner }));
  D.documents.filter(x => x.state === 'por-revisar').sort((a, b) => a.daysToReview - b.daysToReview).forEach(x => att.push({ k: 'warn', tag: 'Por revisar', href: '#/doc/' + x.code, title: x.code + ' · ' + x.title, sub: 'Revisión ' + rel(x.daysToReview) + ' (' + x.nextReview + ') · ' + x.owner }));
  D.risks.filter(x => x.level === 'critico' && x.status !== 'cerrado').forEach(x => att.push({ k: 'bad', tag: 'Riesgo crítico', href: '#/risks', title: x.id + ' · ' + x.title, sub: 'Probabilidad ' + x.probability + ' × impacto ' + x.impact + ' = ' + x.score + ' · ' + (TREAT[x.treatment] || x.treatment) }));
  D.tasks.filter(x => x.state === 'proxima').forEach(x => att.push({ k: 'warn', tag: 'Tarea próxima', href: '#/tasks', title: x.id + ' · ' + x.title, sub: 'Vence ' + rel(x.daysToDue) + ' (' + x.due + ') · ' + x.owner }));
  const shown = att.slice(0, 14);
  const attHtml = att.length ? '<ul class="list">' + shown.map(a => '<li><span class="what"><a href="' + a.href + '">' + esc(a.title) + '</a><br><span class="muted small">' + esc(a.sub) + '</span></span>' + '<span class="badge b-' + a.k + '">' + esc(a.tag) + '</span></li>').join('') + '</ul>' + (att.length > shown.length ? '<p class="muted small">… y ' + (att.length - shown.length) + ' más. Ver cada sección para el detalle.</p>' : '') : empty('Nada vencido ni por vencer. Buen trabajo.');
  const warns = D.warnings.length ? '<details class="card" style="margin-top:14px"><summary>Calidad de los datos: ' + plural(D.warnings.length, 'aviso', 'avisos') + '</summary><ul class="list">' + D.warnings.map(w => '<li><span class="what small">' + esc(w.message) + '</span><span class="badge b-neutral">' + esc(w.kind) + '</span></li>').join('') + '</ul></details>' : '';
  const html = '<h1>' + esc(D.meta.organization) + '</h1><p class="lead">' + esc(D.meta.title) + ' · datos al <strong>' + esc(D.meta.asOf) + '</strong>' + (D.meta.scope ? ' · ' + esc(D.meta.scope) : '') + '</p>'
    + '<section class="grid kpis" aria-label="Indicadores principales">'
    + kpi('#/docs', 'Documentos vigentes', d.vigente, 'de ' + (d.vigente + d.porRevisar + d.vencido + d.sinFecha), d.currentPct + ' % al día', d.currentPct >= 80 ? 'ok' : 'warn')
    + kpi('#/docs', 'Por revisar', d.porRevisar, '', 'En los próximos ' + D.meta.warnDays + ' días', d.porRevisar ? 'warn' : 'ok')
    + kpi('#/docs', 'Vencidos', d.vencido, '', 'Revisión periódica atrasada', d.vencido ? 'bad' : 'ok')
    + kpi('#/soa', 'SoA implementada', so.implementedPct + ' %', '', so.implemented + ' de ' + so.applicable + ' controles aplicables', so.implementedPct >= 70 ? 'ok' : 'warn')
    + kpi('#/risks', 'Riesgos altos o críticos', r.alto + r.critico, 'de ' + r.total, r.critico + ' críticos · residual: ' + (r.residualAlto + r.residualCritico), (r.alto + r.critico) ? 'warn' : 'ok')
    + kpi('#/findings', 'Hallazgos abiertos', f.open, '', f.overdue + ' vencidos · ' + f.closed + ' cerrados', f.overdue ? 'bad' : 'ok')
    + kpi('#/tasks', 'Tareas abiertas', t.open, '', t.overdue + ' vencidas · ' + t.done + ' hechas', t.overdue ? 'bad' : 'ok')
    + '</section>'
    + '<section class="grid two" style="margin-top:14px"><div class="card"><h2 style="margin-top:0">Requiere atención</h2>' + attHtml + '</div>'
    + '<div class="grid">'
    + '<div class="card"><h3 style="margin-top:0">Estado documental</h3>' + stackBar([part('ok', 'Vigentes', d.vigente), part('warn', 'Por revisar', d.porRevisar), part('bad', 'Vencidos', d.vencido), part('neutral', 'Borrador/obsoleto', d.borrador + d.obsoleto + d.sinFecha)], 'Estado documental') + '</div>'
    + '<div class="card"><h3 style="margin-top:0">Declaración de aplicabilidad (' + so.total + ' controles)</h3>' + stackBar([part('ok', 'Implementados', so.implemented), part('warn', 'Parciales', so.partial), part('info', 'Planificados', so.planned), part('bad', 'Sin implementar', so.notImplemented), part('neutral', 'No aplican', so.notApplicable)], 'Cobertura de la SoA')
    + '<p class="muted small">' + so.withDocs + ' de ' + so.applicable + ' controles aplicables tienen documentos vinculados · ' + so.withoutEvidence + ' implementados sin documento ni evidencia · ' + so.naWithJustification + ' de ' + so.notApplicable + ' exclusiones justificadas' + (so.undeclared ? ' · ' + so.undeclared + ' sin declarar' : '') + '.</p></div>'
    + '<div class="card"><h3 style="margin-top:0">Riesgos: inherente y residual</h3>' + stackBar([part('ok', 'Bajo', r.bajo), part('info', 'Medio', r.medio), part('warn', 'Alto', r.alto), part('bad', 'Crítico', r.critico)], 'Riesgo inherente') + stackBar([part('ok', 'Bajo', r.residualBajo), part('info', 'Medio', r.residualMedio), part('warn', 'Alto', r.residualAlto), part('bad', 'Crítico', r.residualCritico)], 'Riesgo residual') + '</div>'
    + '</div></section>' + warns;
  return { title: 'Inicio', html: html };
}

/* ---- documentos ---- */
function viewDocs() {
  const st = F.docs;
  const types = uniq(D.documents.map(d => d.type + '|' + d.typeLabel)).map(x => x.split('|'));
  const owners = uniq(D.documents.map(d => d.owner).filter(Boolean)).sort().map(o => [o, o]);
  const ctls = uniq([].concat.apply([], D.documents.map(d => d.controls))).sort((a, b) => parseFloat(a) - parseFloat(b) || a.localeCompare(b, undefined, { numeric: true })).map(c => [c, 'A.' + c + ' · ' + (ctlBy[c] ? ctlBy[c].name : '')]);
  const html = '<h1>Documentos</h1><p class="lead">Políticas, procedimientos, guías, planes y registros del sistema de gestión.</p>'
    + '<div class="tools">' + fText(st, 'q', 'Buscar', 'Código, título, texto…') + fSel(st, 'type', 'Tipo', types, 'Todos') + fSel(st, 'state', 'Estado', Object.keys(DOC_ST).map(k => [k, DOC_ST[k][1]]), 'Todos') + fSel(st, 'ctl', 'Control', ctls, 'Todos') + fSel(st, 'owner', 'Dueño', owners, 'Todos') + '<span class="count" id="cnt" aria-live="polite"></span></div>'
    + '<div class="table-wrap"><table><caption class="sr-only">Lista de documentos</caption><thead><tr>' + th('Código', 'code', st) + th('Título', 'title', st) + th('Tipo', 'type', st) + th('Versión', 'version', st) + th('Dueño', 'owner', st) + th('Próxima revisión', 'next', st) + th('Estado', 'state', st) + '</tr></thead><tbody id="rows"></tbody></table></div>';
  return {
    title: 'Documentos', html: html, bind: root => {
      const get = (d, k) => k === 'next' ? d.nextReview || null : k === 'state' ? DOC_RANK[d.state] : k === 'type' ? d.typeLabel : d[k];
      const paint = () => {
        const q = norm(st.q).split(/\s+/).filter(Boolean);
        let rows = D.documents.filter(d => (!st.type || d.type === st.type) && (!st.state || d.state === st.state) && (!st.ctl || d.controls.indexOf(st.ctl) >= 0) && (!st.owner || d.owner === st.owner)
          && q.every(w => norm(d.code + ' ' + d.title + ' ' + d.owner + ' ' + d.text).indexOf(w) >= 0));
        rows = sortBy(rows, st.sort, st.dir, get);
        $('#rows', root).innerHTML = rows.map(d => '<tr><td class="mono"><a href="#/doc/' + esc(d.code) + '">' + esc(d.code) + '</a></td><td>' + esc(d.title) + '</td><td>' + esc(d.typeLabel) + '</td><td>' + esc(d.version) + '</td><td>' + esc(d.owner) + '</td><td>' + esc(d.nextReview || '—') + (d.daysToReview != null && d.state !== 'borrador' && d.state !== 'obsoleto' ? '<br><span class="muted small">' + rel(d.daysToReview) + '</span>' : '') + '</td><td>' + badge(DOC_ST, d.state) + '</td></tr>').join('') || '<tr><td colspan="7">' + empty('Ningún documento coincide con los filtros.') + '</td></tr>';
        $('#cnt', root).textContent = rows.length + ' de ' + D.documents.length;
      };
      bindFilters(root, st, paint); bindSort(root, st, paint); paint();
    }
  };
}

function viewDoc(code) {
  const d = docBy[code];
  if (!d) return viewMissing('No existe el documento ' + code);
  const citedBy = D.documents.filter(x => x.refs.indexOf(code) >= 0).map(x => x.code);
  const risks = D.risks.filter(r => r.controls.some(c => d.controls.indexOf(c) >= 0));
  const html = '<p class="crumbs"><a href="#/docs">Documentos</a> / ' + esc(d.code) + '</p>'
    + '<div class="head"><div><h1>' + esc(d.title) + '</h1><p class="lead mono" style="margin:0">' + esc(d.code) + ' · ' + esc(d.typeLabel) + '</p></div><div>' + badge(DOC_ST, d.state) + ' <button class="btn no-print" type="button" onclick="window.print()">Imprimir</button></div></div>'
    + '<div class="card" style="margin-top:14px"><dl class="meta"><div><dt>Versión</dt><dd>' + esc(d.version || '—') + '</dd></div><div><dt>Dueño</dt><dd>' + esc(d.owner || '—') + '</dd></div><div><dt>Aprobado</dt><dd>' + esc(d.approved || '—') + '</dd></div><div><dt>Próxima revisión</dt><dd>' + esc(d.nextReview || '—') + (d.daysToReview != null && d.state !== 'borrador' && d.state !== 'obsoleto' ? ' <span class="muted">(' + rel(d.daysToReview) + ')</span>' : '') + '</dd></div>'
    + (d.classification ? '<div><dt>Clasificación</dt><dd>' + esc(d.classification) + '</dd></div>' : '') + '<div><dt>Archivo fuente</dt><dd class="mono small">' + esc(d.source) + '</dd></div></dl>'
    + '<h3>Controles ISO 27001 relacionados</h3><div>' + (d.controls.length ? d.controls.map(ctlChip).join('') : '<span class="muted">Ninguno declarado.</span>') + '</div>'
    + (d.refs.length ? '<h3>Cita a</h3><div>' + d.refs.map(docChip).join('') + '</div>' : '') + (citedBy.length ? '<h3>Citado por</h3><div>' + citedBy.map(docChip).join('') + '</div>' : '')
    + (risks.length ? '<h3>Riesgos que ayuda a tratar</h3><div>' + risks.map(r => '<a class="chip" href="#/risks" title="' + esc(r.title) + '">' + esc(r.id) + '</a>').join('') + '</div>' : '') + '</div>'
    + '<article class="card md" style="margin-top:14px;max-width:none"><div class="md">' + d.html + '</div></article>';
  return { title: d.code + ' · ' + d.title, html: html };
}

/* ---- SoA y controles ---- */
function viewSoa() {
  const st = F.soa, so = S.soa;
  const themes = so.byTheme.map(t => [t.key, t.label]);
  const html = '<h1>Declaración de aplicabilidad</h1><p class="lead">Los ' + so.total + ' controles del Anexo A de ISO/IEC 27001:2022 y su estado de implementación.</p>'
    + '<section class="grid kpis" style="margin-bottom:14px">'
    + '<div class="card kpi"><div class="label">Aplicables</div><div class="value">' + so.applicable + '<small> de ' + so.total + '</small></div><div class="hint">' + so.notApplicable + ' excluidos (' + so.naWithJustification + ' con justificación)</div></div>'
    + '<div class="card kpi ok"><div class="label">Implementados</div><div class="value">' + so.implementedPct + ' %</div><div class="hint">' + so.implemented + ' controles · avance ponderado ' + so.progressPct + ' %</div></div>'
    + '<div class="card kpi"><div class="label">En camino</div><div class="value">' + (so.partial + so.planned) + '</div><div class="hint">' + so.partial + ' parciales · ' + so.planned + ' planificados</div></div>'
    + '<div class="card kpi ' + (so.withoutEvidence ? 'warn' : 'ok') + '"><div class="label">Sin evidencia</div><div class="value">' + so.withoutEvidence + '</div><div class="hint">Implementados sin documento ni evidencia</div></div></section>'
    + '<div class="tools">' + fText(st, 'q', 'Buscar', 'Control, nombre, justificación…') + fSel(st, 'theme', 'Tema', themes, 'Todos') + fSel(st, 'app', 'Aplicabilidad', [['si', 'Aplica'], ['no', 'No aplica'], ['sin', 'Sin declarar']], 'Todas') + fSel(st, 'status', 'Estado', Object.keys(SOA_ST).map(k => [k, SOA_ST[k][1]]), 'Todos')
    + '<label class="chk-l" for="f-gaps"><span>Brechas</span><span><input id="f-gaps" type="checkbox" data-f="gaps"' + (st.gaps ? ' checked' : '') + '> Solo sin evidencia o sin justificar</span></label><span class="count" id="cnt" aria-live="polite"></span></div>'
    + '<div class="table-wrap"><table><caption class="sr-only">Controles del Anexo A</caption><thead><tr>' + th('Control', 'id', st) + th('Nombre', 'name', st) + th('Tema', 'theme', st) + th('Estado', 'status', st) + '<th scope="col">Justificación / evidencia</th><th scope="col">Documentos</th></tr></thead><tbody id="rows"></tbody></table></div>';
  return {
    title: 'SoA', html: html, bind: root => {
      const paint = () => {
        const q = norm(st.q).split(/\s+/).filter(Boolean);
        let rows = D.controls.filter(c => (!st.theme || c.theme === st.theme) && (!st.status || c.status === st.status)
          && (!st.app || (st.app === 'si' ? c.declared && c.applicable : st.app === 'no' ? c.declared && !c.applicable : !c.declared))
          && (!st.gaps || c.noEvidence || (c.declared && !c.applicable && !c.justification) || !c.declared)
          && q.every(w => norm(c.ref + ' ' + c.name + ' ' + c.justification + ' ' + c.evidence).indexOf(w) >= 0));
        rows = st.sort === 'id' ? rows.slice().sort((a, b) => (parseInt(a.id.split('.')[0], 10) - parseInt(b.id.split('.')[0], 10) || parseInt(a.id.split('.')[1], 10) - parseInt(b.id.split('.')[1], 10)) * st.dir) : sortBy(rows, st.sort, st.dir, (c, k) => c[k]);
        $('#rows', root).innerHTML = rows.map(c => '<tr><td class="mono"><a href="#/control/' + esc(c.id) + '">' + esc(c.ref) + '</a></td><td>' + esc(c.name) + '</td><td>' + esc(c.themeLabel) + '</td><td>' + badge(SOA_ST, c.status) + (c.noEvidence ? '<br><span class="badge b-warn">Sin evidencia</span>' : '') + '</td><td class="small">' + esc(c.justification) + (c.evidence ? '<br><span class="muted">Evidencia: ' + esc(c.evidence) + '</span>' : '') + '</td><td>' + c.docs.map(docChip).join('') + '</td></tr>').join('') || '<tr><td colspan="6">' + empty('Ningún control coincide con los filtros.') + '</td></tr>';
        $('#cnt', root).textContent = rows.length + ' de ' + D.controls.length;
      };
      bindFilters(root, st, paint); bindSort(root, st, paint); paint();
    }
  };
}

function viewControl(id) {
  const c = ctlBy[id];
  if (!c) return viewMissing('No existe el control ' + id);
  const risks = D.risks.filter(r => r.controls.indexOf(id) >= 0), fds = D.findings.filter(f => f.control === id);
  const html = '<p class="crumbs"><a href="#/soa">SoA</a> / ' + esc(c.ref) + '</p><div class="head"><div><h1>' + esc(c.ref) + ' · ' + esc(c.name) + '</h1><p class="lead" style="margin:0">' + esc(c.themeLabel) + '</p></div><div>' + badge(SOA_ST, c.status) + '</div></div>'
    + '<div class="card" style="margin-top:14px"><h3 style="margin-top:0">Declaración</h3><p>' + (c.declared ? (c.applicable ? 'Aplica. ' : 'No aplica. ') + esc(c.justification || 'Sin justificación registrada.') : 'Este control no está declarado en la SoA.') + '</p>'
    + (c.evidence ? '<p><strong>Evidencia:</strong> ' + esc(c.evidence) + '</p>' : '') + (c.noEvidence ? '<p><span class="badge b-warn">Sin evidencia</span> <span class="muted">Implementado sin documentos vinculados ni evidencia registrada.</span></p>' : '') + '</div>'
    + '<div class="grid two" style="margin-top:14px"><div class="card"><h3 style="margin-top:0">Documentos (' + c.docs.length + ')</h3>' + (c.docs.length ? '<ul class="list">' + c.docs.map(x => '<li><span class="what"><a href="#/doc/' + esc(x) + '">' + esc(x) + ' · ' + esc(docBy[x].title) + '</a></span>' + badge(DOC_ST, docBy[x].state) + '</li>').join('') + '</ul>' : empty('Ningún documento declara este control.')) + '</div>'
    + '<div class="card"><h3 style="margin-top:0">Riesgos (' + risks.length + ') y hallazgos (' + fds.length + ')</h3>' + (risks.length || fds.length ? '<ul class="list">' + risks.map(r => '<li><span class="what"><a href="#/risks">' + esc(r.id) + '</a> · ' + esc(r.title) + '</span>' + badge(LV, r.level) + '</li>').join('') + fds.map(f => '<li><span class="what"><a href="#/findings">' + esc(f.id) + '</a> · ' + esc(f.title) + '</span>' + badge(FIND_ST, f.state) + '</li>').join('') + '</ul>' : empty('Sin riesgos ni hallazgos asociados.')) + '</div></div>';
  return { title: c.ref, html: html };
}

/* ---- riesgos ---- */
function viewRisks() {
  const st = F.risks, r = S.risks;
  const html = '<h1>Riesgos</h1><p class="lead">Matriz de probabilidad × impacto (escala 1 a 5). Haga clic en una celda para filtrar la lista.</p>'
    + '<div class="grid two"><div class="card"><div class="head"><h2 style="margin:0">Mapa de calor</h2><div class="seg" role="group" aria-label="Tipo de riesgo"><button class="btn" type="button" data-mode="inherente" aria-pressed="' + (st.mode === 'inherente') + '">Inherente</button><button class="btn" type="button" data-mode="residual" aria-pressed="' + (st.mode === 'residual') + '">Residual</button></div></div><div id="heat" style="margin-top:14px"></div>'
    + '<ul class="legend" style="margin-top:12px"><li style="--c:var(--lv-bajo)">Bajo (1–' + D.scale.low + ')</li><li style="--c:var(--lv-medio)">Medio (' + (D.scale.low + 1) + '–' + D.scale.medium + ')</li><li style="--c:var(--lv-alto)">Alto (' + (D.scale.medium + 1) + '–' + D.scale.high + ')</li><li style="--c:var(--lv-critico)">Crítico (' + (D.scale.high + 1) + '–25)</li></ul></div>'
    + '<div class="card"><h2 style="margin-top:0">Resumen</h2>' + stackBar([part('ok', 'Bajo', r.bajo), part('info', 'Medio', r.medio), part('warn', 'Alto', r.alto), part('bad', 'Crítico', r.critico)], 'Riesgo inherente') + '<p class="small muted" style="margin:0 0 6px">Inherente</p>'
    + stackBar([part('ok', 'Bajo', r.residualBajo), part('info', 'Medio', r.residualMedio), part('warn', 'Alto', r.residualAlto), part('bad', 'Crítico', r.residualCritico)], 'Riesgo residual') + '<p class="small muted" style="margin:0">Residual, tras los controles</p></div></div>'
    + '<div class="tools" style="margin-top:18px">' + fText(st, 'q', 'Buscar', 'Riesgo, activo, amenaza…') + fSel(st, 'level', 'Nivel', Object.keys(LV).map(k => [k, LV[k][1]]), 'Todos') + fSel(st, 'treat', 'Tratamiento', Object.keys(TREAT).map(k => [k, TREAT[k]]), 'Todos') + '<button class="btn" type="button" id="clr">Quitar filtro de celda</button><span class="count" id="cnt" aria-live="polite"></span></div>'
    + '<div class="table-wrap"><table><caption class="sr-only">Registro de riesgos</caption><thead><tr>' + th('ID', 'id', st) + th('Riesgo', 'title', st) + th('Activo', 'asset', st) + th('P', 'prob', st, 'num') + th('I', 'imp', st, 'num') + th('Nivel', 'score', st) + th('Residual', 'res', st) + th('Tratamiento', 'treatment', st) + th('Dueño', 'owner', st) + '<th scope="col">Controles</th></tr></thead><tbody id="rows"></tbody></table></div>';
  return {
    title: 'Riesgos', html: html, bind: root => {
      const res = st.mode === 'residual';
      const pOf = x => res ? x.residualProbability : x.probability, iOf = x => res ? x.residualImpact : x.impact;
      const heat = () => {
        const cells = res ? r.residualMatrix : r.matrix;
        let h = '<div class="heat-wrap"><div class="heat-y">Impacto →</div><div class="heat" role="group" aria-label="Mapa de calor ' + (res ? 'residual' : 'inherente') + '">';
        for (let i = 5; i >= 1; i--) {
          h += '<div class="ax" aria-hidden="true">' + i + '</div>';
          for (let p = 1; p <= 5; p++) {
            const c = cells.find(x => x.p === p && x.i === i), sel = st.cell && st.cell.p === p && st.cell.i === i;
            h += '<button type="button" class="lv-' + lvOf(p * i) + '" data-p="' + p + '" data-i="' + i + '" data-n="' + c.n + '" aria-pressed="' + !!sel + '" aria-label="Probabilidad ' + p + ', impacto ' + i + ' (' + LV[lvOf(p * i)][1] + '): ' + plural(c.n, 'riesgo', 'riesgos') + '">' + c.n + '</button>';
          }
        }
        h += '<div></div>'; for (let p = 1; p <= 5; p++) h += '<div class="ax" aria-hidden="true">' + p + '</div>';
        return h + '</div><div class="heat-x">Probabilidad →</div></div>';
      };
      const paintHeat = () => {
        $('#heat', root).innerHTML = heat();
        $$('#heat button', root).forEach(b => b.addEventListener('click', () => { const p = +b.dataset.p, i = +b.dataset.i; st.cell = (st.cell && st.cell.p === p && st.cell.i === i) ? null : { p: p, i: i }; paintHeat(); paint(); }));
      };
      const get = (x, k) => k === 'prob' ? pOf(x) : k === 'imp' ? iOf(x) : k === 'score' ? (res ? x.residualScore : x.score) : k === 'res' ? x.residualScore : x[k];
      const paint = () => {
        const q = norm(st.q).split(/\s+/).filter(Boolean);
        let rows = D.risks.filter(x => (!st.level || (res ? x.residualLevel : x.level) === st.level) && (!st.treat || x.treatment === st.treat)
          && (!st.cell || (pOf(x) === st.cell.p && iOf(x) === st.cell.i)) && q.every(w => norm(x.id + ' ' + x.title + ' ' + x.asset + ' ' + x.threat + ' ' + x.owner).indexOf(w) >= 0));
        rows = sortBy(rows, st.sort, st.dir, get);
        $('#rows', root).innerHTML = rows.map(x => '<tr><td class="mono">' + esc(x.id) + '</td><td><strong>' + esc(x.title) + '</strong><br><span class="muted small">' + esc(x.threat) + '</span></td><td>' + esc(x.asset) + '</td><td class="num">' + x.probability + '</td><td class="num">' + x.impact + '</td><td>' + badge(LV, x.level) + ' <span class="muted small">' + x.score + '</span></td><td>' + (x.residualLevel ? badge(LV, x.residualLevel) + ' <span class="muted small">' + x.residualScore + '</span>' : '<span class="muted">—</span>') + '</td><td>' + esc(TREAT[x.treatment] || x.treatment) + '<br><span class="muted small">' + esc(x.status) + '</span></td><td>' + esc(x.owner) + '</td><td>' + x.controls.map(ctlChip).join('') + '</td></tr>').join('') || '<tr><td colspan="10">' + empty('Ningún riesgo coincide con los filtros.') + '</td></tr>';
        $('#cnt', root).textContent = rows.length + ' de ' + D.risks.length;
        $('#clr', root).hidden = !st.cell;
      };
      $$('[data-mode]', root).forEach(b => b.addEventListener('click', () => { st.mode = b.dataset.mode; st.cell = null; render(); }));
      $('#clr', root).addEventListener('click', () => { st.cell = null; paintHeat(); paint(); });
      bindFilters(root, st, paint); bindSort(root, st, paint); paintHeat(); paint();
    }
  };
}

/* ---- hallazgos ---- */
function viewFindings() {
  const st = F.finds, f = S.findings;
  const html = '<h1>Hallazgos</h1><p class="lead">No conformidades, observaciones y oportunidades de mejora, con su fecha de vencimiento.</p>'
    + '<section class="grid kpis" style="margin-bottom:14px"><div class="card kpi"><div class="label">Abiertos</div><div class="value">' + f.open + '</div></div><div class="card kpi ' + (f.overdue ? 'bad' : 'ok') + '"><div class="label">Vencidos</div><div class="value">' + f.overdue + '</div></div><div class="card kpi ok"><div class="label">Cerrados</div><div class="value">' + f.closed + '</div></div></section>'
    + '<div class="tools">' + fText(st, 'q', 'Buscar', 'Hallazgo, origen, responsable…') + fSel(st, 'state', 'Estado', Object.keys(FIND_ST).map(k => [k, FIND_ST[k][1]]), 'Todos') + fSel(st, 'type', 'Tipo', Object.keys(FIND_TY).map(k => [k, FIND_TY[k]]), 'Todos') + '<span class="count" id="cnt" aria-live="polite"></span></div>'
    + '<div class="table-wrap"><table><caption class="sr-only">Hallazgos</caption><thead><tr>' + th('ID', 'id', st) + th('Hallazgo', 'title', st) + th('Tipo', 'type', st) + th('Origen', 'source', st) + th('Responsable', 'owner', st) + th('Vencimiento', 'due', st) + th('Estado', 'state', st) + '</tr></thead><tbody id="rows"></tbody></table></div>';
  return {
    title: 'Hallazgos', html: html, bind: root => {
      const paint = () => {
        const q = norm(st.q).split(/\s+/).filter(Boolean);
        let rows = D.findings.filter(x => (!st.state || x.state === st.state) && (!st.type || x.type === st.type) && q.every(w => norm(x.id + ' ' + x.title + ' ' + x.source + ' ' + x.owner + ' ' + x.action).indexOf(w) >= 0));
        rows = sortBy(rows, st.sort, st.dir, (x, k) => k === 'due' ? (x.due || null) : k === 'state' ? ({ vencido: 0, abierto: 1, cerrado: 2 })[x.state] : x[k]);
        $('#rows', root).innerHTML = rows.map(x => '<tr><td class="mono">' + esc(x.id) + '</td><td><strong>' + esc(x.title) + '</strong>' + (x.control ? '<br>' + ctlChip(x.control) : '') + (x.action ? '<br><span class="muted small">Acción: ' + esc(x.action) + '</span>' : '') + '</td><td>' + esc(FIND_TY[x.type] || x.type) + '</td><td>' + esc(x.source) + '</td><td>' + esc(x.owner) + '</td><td>' + (x.state === 'cerrado' ? 'Cerrado ' + esc(x.closed || '') + (x.closedLate ? '<br><span class="muted small">fuera de plazo</span>' : '') : esc(x.due || '—') + (x.daysToDue != null ? '<br><span class="muted small">' + (x.daysToDue < 0 ? 'vencido ' : 'vence ') + rel(x.daysToDue) + '</span>' : '')) + '</td><td>' + badge(FIND_ST, x.state) + '</td></tr>').join('') || '<tr><td colspan="7">' + empty('Ningún hallazgo coincide con los filtros.') + '</td></tr>';
        $('#cnt', root).textContent = rows.length + ' de ' + D.findings.length;
      };
      bindFilters(root, st, paint); bindSort(root, st, paint); paint();
    }
  };
}

/* ---- tareas ---- */
function viewTasks() {
  const st = F.tasks, t = S.tasks;
  const owners = uniq(D.tasks.map(x => x.owner).filter(Boolean)).sort().map(o => [o, o]);
  const html = '<h1>Tareas</h1><p class="lead">Plan de trabajo del sistema de gestión: ' + t.open + ' abiertas, ' + t.overdue + ' vencidas, ' + t.done + ' hechas.</p>'
    + '<div class="tools">' + fText(st, 'q', 'Buscar', 'Tarea, responsable…') + fSel(st, 'owner', 'Responsable', owners, 'Todos') + fSel(st, 'prio', 'Prioridad', [['alta', 'Alta'], ['media', 'Media'], ['baja', 'Baja']], 'Todas') + '<label class="chk-l" for="f-hide"><span>Hechas</span><span><input id="f-hide" type="checkbox" data-f="hide"' + (st.hide ? ' checked' : '') + '> Ocultar</span></label><span class="count" id="cnt" aria-live="polite"></span></div><div class="board" id="board"></div>';
  return {
    title: 'Tareas', html: html, bind: root => {
      const cols = [['pendiente', 'Pendientes'], ['en-curso', 'En curso'], ['bloqueada', 'Bloqueadas'], ['hecha', 'Hechas']];
      const paint = () => {
        const q = norm(st.q).split(/\s+/).filter(Boolean);
        const rows = D.tasks.filter(x => (!st.owner || x.owner === st.owner) && (!st.prio || x.priority === st.prio) && (!st.hide || x.status !== 'hecha') && q.every(w => norm(x.id + ' ' + x.title + ' ' + x.owner + ' ' + x.related).indexOf(w) >= 0));
        $('#board', root).innerHTML = cols.filter(c => !(st.hide && c[0] === 'hecha')).map(c => {
          const items = rows.filter(x => x.status === c[0]).sort((a, b) => (a.due || '9').localeCompare(b.due || '9') || PRIO[a.priority] - PRIO[b.priority]);
          return '<section class="col" aria-label="' + esc(c[1]) + '"><h3>' + esc(c[1]) + ' <span class="badge b-neutral">' + items.length + '</span></h3>' + (items.map(x => '<article class="tcard' + (x.overdue ? ' late' : '') + '"><p>' + esc(x.title) + '</p><div class="small muted"><span class="mono">' + esc(x.id) + '</span> · ' + esc(x.owner) + '<br>' + (x.due ? 'Vence ' + esc(x.due) + ' (' + rel(x.daysToDue) + ')' : 'Sin fecha') + '</div><div class="row" style="margin-top:6px">' + (x.status !== 'hecha' && (x.state === 'vencida' || x.state === 'proxima') ? badge(TASK_ST, x.state) : '') + '<span class="badge b-' + (x.priority === 'alta' ? 'bad' : x.priority === 'media' ? 'info' : 'neutral') + '">Prioridad ' + esc(x.priority) + '</span>' + (x.related ? (docBy[x.related] ? docChip(x.related) : '<span class="chip">' + esc(x.related) + '</span>') : '') + '</div></article>').join('') || empty('Sin tareas.')) + '</section>';
        }).join('');
        $('#cnt', root).textContent = rows.length + ' de ' + D.tasks.length;
      };
      bindFilters(root, st, paint); paint();
    }
  };
}

/* ---- trazabilidad control <-> documentos ---- */
function viewTrace() {
  const st = F.trace;
  const docs = D.documents.filter(d => d.state !== 'obsoleto' && d.state !== 'borrador');
  const html = '<h1>Trazabilidad</h1><p class="lead">Qué documentos respaldan cada control del Anexo A. Una fila marcada en rojo es un control aplicable sin ningún documento.</p>'
    + '<div class="tools">' + fText(st, 'q', 'Buscar control', 'A.5.1, acceso…') + fSel(st, 'theme', 'Tema', S.soa.byTheme.map(t => [t.key, t.label]), 'Todos') + '<label class="chk-l" for="f-gaps"><span>Brechas</span><span><input id="f-gaps" type="checkbox" data-f="gaps"' + (st.gaps ? ' checked' : '') + '> Solo aplicables sin documento</span></label><span class="count" id="cnt" aria-live="polite"></span></div>'
    + '<div class="table-wrap"><table class="matrix"><caption class="sr-only">Matriz de controles y documentos</caption><thead><tr><th scope="col" style="text-align:left;vertical-align:bottom">Control</th>' + docs.map(d => '<th scope="col"><a href="#/doc/' + esc(d.code) + '" title="' + esc(d.title) + '">' + esc(d.code) + '</a></th>').join('') + '</tr></thead><tbody id="rows"></tbody></table></div>';
  return {
    title: 'Trazabilidad', html: html, bind: root => {
      const paint = () => {
        const q = norm(st.q).split(/\s+/).filter(Boolean);
        const rows = D.controls.filter(c => (!st.theme || c.theme === st.theme) && (!st.gaps || (c.declared && c.applicable && !c.docs.length)) && q.every(w => norm(c.ref + ' ' + c.name).indexOf(w) >= 0));
        $('#rows', root).innerHTML = rows.map(c => '<tr' + (c.declared && c.applicable && !c.docs.length ? ' class="gap"' : '') + '><th scope="row"><a href="#/control/' + esc(c.id) + '">' + esc(c.ref) + '</a> ' + esc(c.name) + '</th>' + docs.map(d => c.docs.indexOf(d.code) >= 0 ? '<td><a href="#/doc/' + esc(d.code) + '" aria-label="' + esc(c.ref + ' está cubierto por ' + d.code) + '"><span class="dot"></span></a></td>' : '<td></td>').join('') + '</tr>').join('') || '<tr><td colspan="' + (docs.length + 1) + '">' + empty('Ningún control coincide.') + '</td></tr>';
        $('#cnt', root).textContent = rows.length + ' de ' + D.controls.length;
      };
      bindFilters(root, st, paint); paint();
    }
  };
}

/* ---- busqueda global ---- */
const IDX = [];
D.documents.forEach(d => IDX.push({ g: 'Documentos', id: d.code, title: d.title, sub: d.typeLabel + ' · ' + (d.owner || ''), href: '#/doc/' + d.code, hay: norm(d.code + ' ' + d.title + ' ' + d.owner + ' ' + d.controls.join(' ') + ' ' + d.text), text: d.text }));
D.controls.forEach(c => IDX.push({ g: 'Controles', id: c.ref, title: c.name, sub: c.themeLabel + ' · ' + SOA_ST[c.status][1], href: '#/control/' + c.id, hay: norm(c.ref + ' ' + c.id + ' ' + c.name + ' ' + c.justification + ' ' + c.evidence) }));
D.risks.forEach(r => IDX.push({ g: 'Riesgos', id: r.id, title: r.title, sub: 'Nivel ' + LV[r.level][1] + ' · ' + r.asset, href: '#/risks', hay: norm(r.id + ' ' + r.title + ' ' + r.asset + ' ' + r.threat + ' ' + r.owner) }));
D.findings.forEach(f => IDX.push({ g: 'Hallazgos', id: f.id, title: f.title, sub: FIND_ST[f.state][1] + ' · ' + f.owner, href: '#/findings', hay: norm(f.id + ' ' + f.title + ' ' + f.source + ' ' + f.action + ' ' + f.owner) }));
D.tasks.forEach(t => IDX.push({ g: 'Tareas', id: t.id, title: t.title, sub: TASK_ST[t.state][1] + ' · ' + t.owner, href: '#/tasks', hay: norm(t.id + ' ' + t.title + ' ' + t.owner + ' ' + t.related) }));
function search(q) {
  const toks = norm(q).split(/\s+/).filter(Boolean);
  if (!toks.length) return [];
  const out = [];
  IDX.forEach(it => {
    if (!toks.every(t => it.hay.indexOf(t) >= 0)) return;
    const id = norm(it.id), title = norm(it.title);
    let s = 0;
    toks.forEach(t => { s += id === t ? 100 : id.indexOf(t) === 0 ? 60 : id.indexOf(t) >= 0 ? 40 : title.indexOf(t) >= 0 ? 25 : 8; });
    out.push({ it: it, s: s });
  });
  return out.sort((a, b) => b.s - a.s || a.it.id.localeCompare(b.it.id, 'es', { numeric: true })).map(x => x.it);
}
function snippet(it, q) {
  if (!it.text) return '';
  const t = norm(it.text), tok = norm(q).split(/\s+/).filter(Boolean).find(w => t.indexOf(w) >= 0);
  if (!tok) return '';
  const i = t.indexOf(tok), a = Math.max(0, i - 50);
  return (a > 0 ? '…' : '') + it.text.slice(a, a + 130) + '…';
}
function viewSearch(q) {
  q = decodeURIComponent(q || '');
  const res = search(q), groups = {};
  res.forEach(r => { (groups[r.g] = groups[r.g] || []).push(r); });
  const html = '<h1>Búsqueda</h1><p class="lead">' + plural(res.length, 'resultado', 'resultados') + ' para «' + esc(q) + '»</p>' + (Object.keys(groups).map(g => '<h2>' + esc(g) + ' (' + groups[g].length + ')</h2><div class="card"><ul class="list">' + groups[g].map(r => '<li><span class="what"><a href="' + esc(r.href) + '">' + esc(r.id) + ' · ' + esc(r.title) + '</a><br><span class="muted small">' + esc(r.sub) + '</span>' + (snippet(r, q) ? '<br><span class="small">' + esc(snippet(r, q)) + '</span>' : '') + '</span></li>').join('') + '</ul></div>').join('') || empty('Sin resultados.'));
  return { title: 'Búsqueda: ' + q, html: html };
}
function viewMissing(msg) { return { title: 'No encontrado', html: '<h1>No encontrado</h1><p class="lead">' + esc(msg || 'Esa página no existe.') + '</p><p><a class="btn" href="#/">Volver al inicio</a></p>' }; }

/* ================= router y arranque ================= */
const NAV = [
  ['#/', 'Inicio', null], ['#/docs', 'Documentos', function () { return D.documents.length; }], ['#/soa', 'Controles (SoA)', function () { return S.soa.applicable; }],
  ['#/risks', 'Riesgos', function () { return S.risks.total; }], ['#/findings', 'Hallazgos', function () { return S.findings.open; }, function () { return S.findings.overdue > 0; }],
  ['#/tasks', 'Tareas', function () { return S.tasks.open; }, function () { return S.tasks.overdue > 0; }], ['#/trace', 'Trazabilidad', null]
];
function paintNav(route) {
  const active = { doc: '#/docs', control: '#/soa', search: '' }[route] || '#/' + route;
  $('#sidenav').innerHTML = NAV.map(n => {
    const cnt = n[2] ? '<span class="cnt' + (n[3] && n[3]() ? ' bad' : '') + '">' + n[2]() + '</span>' : '';
    return '<a href="' + n[0] + '"' + ((n[0] === active || (n[0] === '#/' && route === '')) ? ' aria-current="page"' : '') + '><span>' + esc(n[1]) + '</span>' + cnt + '</a>';
  }).join('');
}
let first = true;
function render() {
  const h = location.hash.replace(/^#\/?/, ''), parts = h.split('/'), route = parts[0] || '', arg = parts.slice(1).join('/');
  let v;
  switch (route) {
    case '': v = viewHome(); break; case 'docs': v = viewDocs(); break; case 'doc': v = viewDoc(decodeURIComponent(arg)); break;
    case 'soa': v = viewSoa(); break; case 'control': v = viewControl(decodeURIComponent(arg)); break; case 'risks': v = viewRisks(); break;
    case 'findings': v = viewFindings(); break; case 'tasks': v = viewTasks(); break; case 'trace': v = viewTrace(); break;
    case 'search': v = viewSearch(arg); break; default: v = viewMissing();
  }
  const view = $('#view'); view.innerHTML = v.html; paintNav(route);
  if (v.bind) v.bind(view);
  document.title = v.title + ' · ' + D.meta.organization;
  $('#sidenav').classList.remove('open'); $('#navToggle').setAttribute('aria-expanded', 'false');
  if (!first) { window.scrollTo(0, 0); const h1 = $('h1', view); if (h1) { h1.setAttribute('tabindex', '-1'); h1.focus({ preventScroll: true }); } $('#live').textContent = v.title; }
  first = false;
}

function initSearchBox() {
  const q = $('#q'), box = $('#results'); let items = [], cur = -1;
  const close = () => { box.hidden = true; q.setAttribute('aria-expanded', 'false'); q.removeAttribute('aria-activedescendant'); cur = -1; };
  const mark = () => { $$('a', box).forEach((a, i) => { a.setAttribute('aria-selected', i === cur ? 'true' : 'false'); a.parentNode.setAttribute('aria-selected', i === cur ? 'true' : 'false'); }); if (cur >= 0) { q.setAttribute('aria-activedescendant', 'opt' + cur); const a = $$('a', box)[cur]; if (a && a.scrollIntoView) a.scrollIntoView({ block: 'nearest' }); } };
  const paint = () => {
    const val = q.value.trim();
    if (!val) { close(); return; }
    items = search(val).slice(0, 14);
    let g = '', i = 0, h = '';
    items.forEach(it => { if (it.g !== g) { g = it.g; h += '<li class="grp" role="presentation">' + esc(g) + '</li>'; } h += '<li role="option" id="opt' + i + '" aria-selected="false"><a href="' + esc(it.href) + '" tabindex="-1"><span>' + esc(it.id) + ' · ' + esc(it.title) + '</span><small>' + esc(it.sub) + '</small></a></li>'; i++; });
    box.innerHTML = h || '<li class="none">Sin resultados para «' + esc(val) + '».</li>';
    box.hidden = false; q.setAttribute('aria-expanded', 'true'); cur = -1;
  };
  q.addEventListener('input', paint);
  q.addEventListener('focus', () => { if (q.value.trim()) paint(); });
  q.addEventListener('keydown', e => {
    const n = items.length;
    if (e.key === 'ArrowDown' && n) { e.preventDefault(); cur = (cur + 1) % n; mark(); }
    else if (e.key === 'ArrowUp' && n) { e.preventDefault(); cur = (cur - 1 + n) % n; mark(); }
    else if (e.key === 'Enter') { e.preventDefault(); const val = q.value.trim(); if (!val) return; location.hash = cur >= 0 ? items[cur].href : '#/search/' + encodeURIComponent(val); close(); if (cur < 0) q.blur(); }
    else if (e.key === 'Escape') { close(); q.blur(); }
  });
  box.addEventListener('mousedown', e => e.preventDefault());
  box.addEventListener('click', () => { close(); q.value = ''; });
  document.addEventListener('click', e => { if (!e.target.closest('.search')) close(); });
  document.addEventListener('keydown', e => {
    const typing = /^(INPUT|SELECT|TEXTAREA)$/.test((document.activeElement || {}).tagName || '');
    if (((e.ctrlKey || e.metaKey) && e.key.toLowerCase() === 'k') || (e.key === '/' && !typing)) { e.preventDefault(); q.focus(); q.select(); }
  });
}

function initTheme() {
  const root = document.documentElement;
  try { const s = localStorage.getItem('ipg-theme'); if (s === 'light' || s === 'dark') root.dataset.theme = s; } catch (e) { /* sin almacenamiento */ }
  $('#themeBtn').addEventListener('click', () => {
    const dark = root.dataset.theme === 'dark' || (root.dataset.theme === 'auto' && window.matchMedia && window.matchMedia('(prefers-color-scheme: dark)').matches);
    root.dataset.theme = dark ? 'light' : 'dark';
    try { localStorage.setItem('ipg-theme', root.dataset.theme); } catch (e) { /* ignorar */ }
  });
}

$('#brandOrg').textContent = D.meta.organization;
$('#brandSub').textContent = D.meta.standard + ' · ' + D.meta.asOf;
$('#navToggle').addEventListener('click', () => { const n = $('#sidenav'); const open = n.classList.toggle('open'); $('#navToggle').setAttribute('aria-expanded', String(open)); });
initTheme(); initSearchBox();
window.addEventListener('hashchange', render);
render();
})();
