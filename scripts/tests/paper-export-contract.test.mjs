import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { dirname, join } from 'node:path';

const root = join(dirname(fileURLToPath(import.meta.url)), '../..');
const app = readFileSync(join(root, 'cueola-app.js'), 'utf8');
const page = readFileSync(join(root, 'index.html'), 'utf8');
const audio = readFileSync(join(root, 'outrangutan/outrangutan.js'), 'utf8');
const sw = readFileSync(join(root, 'sw.js'), 'utf8');
const bump = readFileSync(join(root, 'scripts/bump-cache.mjs'), 'utf8');

function section(source, start, end) {
  const from = source.indexOf(start);
  const to = source.indexOf(end, from + start.length);
  assert.ok(from >= 0 && to > from, `missing section ${start}`);
  return source.slice(from, to);
}

assert.match(page, /class="paper-export-page is-\$\{orientation\}"|\.paper-export-page\{/);
assert.match(page, /@page cueola-portrait\{size:letter portrait;margin:0\}/);
assert.match(page, /@page cueola-landscape\{size:letter landscape;margin:0\}/);
assert.match(page, /\.paper-export-page thead\{display:table-header-group\}/);
assert.match(page, /\.paper-export-page :is\(p,li,td,th,[^)]+\)\{overflow-wrap:anywhere/);

assert.match(app, /_getDocFromServer/);
assert.match(app, /_getDocsFromServer/);
assert.match(app, /_waitForPendingWrites/);
// The 2026-07-15 export change replaced the whole-document before/after fence
// (every export raced live classroom typing) with a targeted cross-document
// consistency check: the assignment register revision must not move while the
// assignments subcollection downloads.
assert.match(app, /Number\(before\.assignmentRevision\)/);
assert.match(app, /revBefore !== revAfter/);
assert.match(app, /error\.code = 'export-revision-race'/);
assert.match(app, /error:serverAuthority \? _pbLastCloudSaveError : null/);
assert.match(app, /pendingCount:serverAuthority \? _pbPendingNoteWrites : 0/);
assert.match(app, /error:serverAuthority \? _pbLastNoteSaveError : null/);
assert.match(app, /function buildPaperExportDocument\(/);
assert.match(app, /Page \$\{index \+ 1\} of \$\{pages\.length\}/);
assert.match(app, /tableParts = paperExportTableShell/);
assert.match(app, /assignmentRegisterHTML\(snapshot/);
assert.match(app, /snapshot\?\.assignmentGroups/);
assert.match(app, /pbPackageIncludeNotes\s*\?\s*lastPackageExportSnapshot/);
assert.match(app, /snapshot \? snapshot\.options\?\.includeNotes === true : pbPackageIncludeNotes/);
// v2.1 D6: section numbers come from the single-source paperworkSectionNumbers
// builder (disabling a paperwork type renumbers the package), so the contract
// pins the shared builder call — never a literal "5.".
assert.match(app, /<section\$\{sectionAttr\('rundown', 'Rundown'\)\}><div class="paper-landscape">\s*\n\s*<h1 class="psec-h psec-rundown">\$\{paperSectionTitle\(numbers\.get\('rundown'\), 'Rundown'\)\}/);
// Every-page section identity rides the same shared builder through sectionAttr.
assert.match(app, /data-paper-section-label="\$\{esc\(paperSectionTitle\(numbers\.get\(id\), title\)\)\}"/);
assert.match(app, /source\.querySelectorAll\('\.sf-symbol'\)/);
assert.match(app, /UNVERIFIED PREVIEW: NOT A SAVED EXPORT/);
assert.match(app, /Image attachment: \$\{esc\(a\.name\)\} \(open the saved original in Cueola\)/);

const formalExports = [
  // The stage plot section starts at its shared fallback helper: both stage
  // plot exporters route through exportStagePlotPaper, which owns the paged
  // renderer + print fallback pair the loop below pins.
  ['async function exportStagePlotPaper(', 'function renderCallSheetSelector'],
  ['async function downloadCallSheetPDF()', 'async function exportPreProPackagePDF()'],
  ['async function exportPreProPackagePDF()', '// ─────────────────────────────────────────────────────────────\n// PDF EXPORT'],
  ['async function exportPDF()', '// ─────────────────────────────────────────────────────────────\n// HELPERS'],
  ['async function exportProductionNoteById(id)', 'let lastProductionNotesExportSnapshot'],
  ['async function exportProductionNotesPDF()', '/* ══════════════════════════════════════════════════════════════════════'],
];
for (const [start, end] of formalExports) {
  const body = section(app, start, end);
  assert.match(body, /preparePaperworkExportSnapshot|last[A-Za-z]+ExportSnapshot/);
  assert.match(body, /exportPaperHTMLAsPDF/);
  assert.match(body, /printPaperHTML/);
  assert.doesNotMatch(body, /window\.print\(/);
}
// Both stage plot exporters must ride the shared fallback helper.
{
  const download = section(app, 'async function downloadStagePlotPDF()', 'const PLOT_LAYER_SET_PAGES');
  assert.match(download, /await exportStagePlotPaper\(/);
  const layerSet = section(app, 'async function exportStagePlotLayerSetPDF()', 'function renderCallSheetSelector');
  assert.match(layerSet, /await exportStagePlotPaper\(/);
  assert.match(layerSet, /paper-page-break/);
}

const draft = section(app, 'async function pbExportDraftPDF()', 'function pbNoteInputKeydown');
assert.match(draft, /authority:'unpublished'/);
assert.match(draft, /Production note draft/);
assert.match(draft, /printPaperHTML/);
assert.doesNotMatch(draft, /window\.print\(/);

const directPrintCalls = [...app.matchAll(/window\.print\(\)/g)];
assert.equal(directPrintCalls.length, 1, 'only the shared fixed-page print function may call window.print');
assert.ok(app.lastIndexOf('window.print()', directPrintCalls[0].index) === directPrintCalls[0].index);

const showPack = section(audio, 'async function printShowPack()', 'async function exportShowFile()');
assert.match(showPack, /cloneForExport/);
assert.match(showPack, /freezeExportValue/);
assert.match(showPack, /sourceLabel: 'Local Outrangutan snapshot'/);
assert.match(showPack, /window\.printPaperHTML\(html, options\)/);
assert.doesNotMatch(showPack, /[📌↩🔁▶⏸⏹]/u);

assert.match(page, /cueola-export-model\.js\?v=/);
assert.match(sw, /cueola-export-model\.js\?v=/);
assert.match(bump, /'cueola-export-model\.js'/);

// v2.2 D4: Stage Plot rides the shared export spine. The section registers in
// the single-source numbering builder, the package gates on numbers.has, the
// sheet prints landscape, and PDF exports embed the pre-rasterized 2x PNG
// (html2canvas renders complex inline SVG unreliably).
assert.match(app, /PAPERWORK_PACKAGE_SECTION_ORDER = \[[^\]]*'stage-plot'/);
assert.match(app, /if \(numbers\.has\('stage-plot'\)\)/);
assert.match(app, /sectionAttr\('stage-plot', `Stage Plot: \$\{stagePlotDisplayName\(plot, i\)\}`\)/);
const plotSheet = section(app, 'function stagePlotPreviewHTML(', 'let _stagePlotRasterCache');
assert.match(plotSheet, /paper-landscape/);
assert.match(plotSheet, /paperSectionTitle\(sectionNumber/);
const plotRaster = section(app, 'async function prepareStagePlotRasters(', 'let lastStagePlotExportSnapshot');
assert.match(plotRaster, /fingerprint === snapshot\.fingerprint/);
assert.match(section(app, 'async function preparePaperworkExportSnapshot(', 'const PAPER_EXPORT_DOCUMENT_TITLES'), /prepareStagePlotRasters\(resolved\)/);
assert.match(app, /'stage-plot':'Stage Plot'/);

// Owner 2026-12-13: a student moved to Lighting Lead still printed as Audio
// Lead, because a call sheet's crew row is a copy of the position. The two
// helpers are run for real here: anyone on the roster prints the roster's
// positions, and a person typed in by hand is left alone.
{
  const helpers = section(app, 'function callSheetRosterPositions(', 'function fillCallSheetCrewFromRoster(');
  const { callSheetPeopleOnRoster, callSheetRosterFromSnapshot } = new Function(
    'getRoleAssignments', 'currentPositionName',
    `${helpers}; return { callSheetPeopleOnRoster, callSheetRosterFromSnapshot };`
  )(
    () => [
      { person:'Jiovani Taylor', position:'Lighting Lead' },
      { person:'Jiovani Taylor', position:'Camera Operator' },
      { person:'Sam Lee', position:'' },
    ],
    name => String(name || '').trim(),
  );
  const sheet = [
    { name:'jiovani taylor', position:'Audio Lead', phone:'555-0100' },
    { name:'Pat Guest', position:'Guest speaker' },
    { name:'Sam Lee', position:'Runner' },
  ];
  const fixed = callSheetPeopleOnRoster(sheet);
  assert.equal(fixed[0].position, 'Camera Operator / Lighting Lead', 'the roster wins over the stale copy');
  assert.equal(fixed[0].phone, '555-0100', 'the rest of the row is kept');
  assert.equal(fixed[1], sheet[1], 'a hand-typed person is untouched');
  assert.equal(fixed[2], sheet[2], 'a roster person with no position keeps what was typed');
  assert.equal(sheet[0].position, 'Audio Lead', 'the saved sheet itself is not changed in place');
  assert.equal(callSheetPeopleOnRoster(fixed), fixed, 'nothing to change returns the same list');
  // The PDF reads the positions the export was made from.
  const fromExport = callSheetRosterFromSnapshot({ assignmentGroups:[{ displayName:'Jiovani Taylor', roles:[{ positionLabel:'Safety Lead' }] }] });
  assert.equal(callSheetPeopleOnRoster(sheet, fromExport)[0].position, 'Safety Lead');
  assert.equal(callSheetRosterFromSnapshot({ assignmentGroups:[] }), null);
  assert.match(section(app, 'function callSheetPreviewHTML(', 'const notes ='), /callSheetPeopleOnRoster\(data\.people \|\| \[\], roster\)/);
  assert.equal((app.match(/, callSheetRosterFromSnapshot\(snapshot\)\)/g) || []).length, 3, 'all three printers pass the export roster');
}

// The grading PDFs (Jon, 2026-12-15): admins only, on the shared export spine,
// and facts only. Jon grades; the PDF never prints a score or a rubric level.
{
  const grading = section(app, '// ── The grading PDFs', "window.addEventListener('pagehide', () => { try { gradeFlushPending");
  const run = section(app, 'async function exportGradingPDF(tool)', "window.addEventListener('pagehide', () => { try { gradeFlushPending");
  assert.match(run, /if \(!adminSession\)/);
  assert.match(run, /preparePaperworkExportSnapshot/);
  assert.match(run, /exportPaperHTMLAsPDF/);
  assert.match(run, /printPaperHTML/);
  assert.ok(run.indexOf('preparePaperworkExportSnapshot') < run.indexOf('gradeCollectClass()'), 'the snapshot loads the positions the class list is read from');
  assert.doesNotMatch(grading, /Exemplary|Effective|Developing|Beginning|Insufficient|Not Attempted/i);
  const buttons = [...page.matchAll(/<button[^>]*data-grading-export[^>]*>/g)].map(x => x[0]);
  assert.equal(buttons.length, 3);
  buttons.forEach(b => assert.match(b, / hidden>$/, 'hidden until an admin logs in'));
}

console.log('PASS paper export static contract');
