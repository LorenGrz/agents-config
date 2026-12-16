#!/usr/bin/env node
// retro-digest.mjs: resume las sesiones de agentes de los últimos días para la retro semanal (ADR 0082).
//
//   node scripts/retro-digest.mjs [--days 7] [--out <archivo.md>] [--root <carpeta>]...
//
// Lee los .jsonl de ~/.claude/projects (subagentes incluidos) y de ~/.codex/sessions modificados en el período
// (otras carpetas con --root, que reemplaza a las de por defecto) y escribe en markdown:
//   1. hooks: corridas, tiempo total y máximo, errores no bloqueantes y cancelados (timeouts), con un stderr de muestra
//   2. errores de herramientas agrupados por su primera línea normalizada (números y hex pasan a N)
//   3. sesiones con más fricción (errores, interrupciones, hooks fallados), con la ruta para abrirlas
// Codex se lee por su formato de rollout (function_call_output con salida distinta de 0): sin verificar contra
// sesiones reales todavía. Solo lee: nada sale de la máquina. Sin dependencias; Node 18 o más.
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import readline from 'node:readline';

const args = process.argv.slice(2);
let days = 7, out = null;
const roots = [];
for (let i = 0; i < args.length; i++) {
  if (args[i] === '--days') days = Number(args[++i]);
  else if (args[i] === '--out') out = args[++i];
  else if (args[i] === '--root') roots.push(args[++i]);
  else { console.error(`retro-digest: argumento desconocido ${args[i]}`); process.exit(2); }
}
if (!(days > 0)) { console.error('retro-digest: --days necesita un número mayor que 0'); process.exit(2); }
if (!roots.length) roots.push(path.join(os.homedir(), '.claude', 'projects'), path.join(os.homedir(), '.codex', 'sessions'));
const since = Date.now() - days * 864e5;

function* jsonlFiles(dir) {
  let entries;
  try { entries = fs.readdirSync(dir, { withFileTypes: true }); } catch { return; }
  for (const e of entries) {
    const p = path.join(dir, e.name);
    if (e.isDirectory()) yield* jsonlFiles(p);
    else if (e.name.endsWith('.jsonl') && fs.statSync(p).mtimeMs >= since) yield p;
  }
}

// La misma falla con otro número de línea, PID, puerto o id cuenta una vez.
const norm = (s) => String(s).split(/\r?\n/).map((l) => l.trim()).find((l) => l && !/^exit code \d+$/i.test(l)) ?? '';
const key = (s) => norm(s).replace(/\b[0-9a-f]{7,}\b/gi, 'N').replace(/\d+/g, 'N').slice(0, 160);
const text = (c) => (Array.isArray(c) ? c.map((p) => p.text ?? '').join('\n') : String(c ?? ''));
const short = (s, n = 120) => String(s).replace(/\s+/g, ' ').slice(0, n);

const hooks = new Map();   // comando -> {runs, ms, max, errors, cancelled, sample}
const errors = new Map();  // clave -> {count, tool, sample, sessions:Set}
const sessions = [];

async function readSession(file) {
  const s = { file, title: '', cwd: '', errors: 0, interrupts: 0, hookErrors: 0, tools: 0 };
  const toolOf = new Map();  // tool_use_id -> "Bash: git push ..."
  const hookOf = new Map();  // toolUseID del hook -> comando (los cancelados no traen comando)
  const rl = readline.createInterface({ input: fs.createReadStream(file), crlfDelay: Infinity });
  for await (const line of rl) {
    if (!line) continue;
    let o;
    try { o = JSON.parse(line); } catch { continue; }
    if (o.aiTitle) s.title = o.aiTitle;
    if (o.cwd && !s.cwd) s.cwd = o.cwd;
    const a = o.attachment;
    // solo corridas: hook_additional_context y hook_system_message no traen comando ni duración
    if (a && (a.type === 'hook_success' || a.type === 'hook_cancelled' || String(a.type).endsWith('_error'))) {
      const cmd = a.command ?? hookOf.get(a.toolUseID) ?? a.hookName ?? '?';
      if (a.command && a.toolUseID) hookOf.set(a.toolUseID, a.command);
      const h = hooks.get(cmd) ?? { runs: 0, ms: 0, max: 0, errors: 0, cancelled: 0, sample: '', events: new Set() };
      hooks.set(cmd, h);
      if (a.hookEvent) h.events.add(a.hookEvent);
      if (a.type === 'hook_success' || a.type.endsWith('_error')) {
        h.runs++; h.ms += a.durationMs ?? 0; h.max = Math.max(h.max, a.durationMs ?? 0);
      }
      if (a.type.endsWith('_error')) { h.errors++; s.hookErrors++; h.sample ||= short(a.stderr || a.stdout || '', 200); }
      if (a.type === 'hook_cancelled') { h.cancelled++; s.hookErrors++; }
      continue;
    }
    // Claude Code: tool_use en assistant, tool_result en user
    const content = o.message?.content;
    if (Array.isArray(content)) {
      for (const p of content) {
        if (p.type === 'tool_use') {
          s.tools++;
          toolOf.set(p.id, `${p.name}: ${short(p.input?.command ?? p.input?.file_path ?? p.input?.description ?? '', 80)}`);
        } else if (p.type === 'tool_result' && p.is_error) {
          addError(s, text(p.content), toolOf.get(p.tool_use_id) ?? '?');
        } else if (p.type === 'text' && /^\[Request interrupted by user/.test(p.text ?? '')) {
          s.interrupts++;
        }
      }
    } else if (typeof content === 'string' && content.startsWith('[Request interrupted by user')) {
      s.interrupts++;
    }
    // Codex: rollout con payload
    const pl = o.payload;
    if (pl?.type === 'function_call') { s.tools++; toolOf.set(pl.call_id, `${pl.name}: ${short(pl.arguments ?? '', 80)}`); }
    if (pl?.type === 'function_call_output') {
      const outp = typeof pl.output === 'string' ? pl.output : JSON.stringify(pl.output ?? '');
      if (/"exit_code"\s*:\s*[1-9]|exit code:?\s*[1-9]/i.test(outp)) addError(s, outp, toolOf.get(pl.call_id) ?? '?');
    }
  }
  sessions.push(s);
}

function addError(s, msg, tool) {
  s.errors++;
  const k = `${tool.split(':')[0]} | ${key(msg)}`;
  const e = errors.get(k) ?? { count: 0, tool, sample: short(norm(msg), 200), sessions: new Set() };
  e.count++; e.sessions.add(s.file);
  errors.set(k, e);
}

const files = roots.flatMap((r) => [...jsonlFiles(r)]);
for (const f of files) await readSession(f);

const md = [];
const cell = (s) => String(s).replace(/\|/g, '\\|');
md.push(`# Digest de sesiones: últimos ${days} días`, '',
  `${files.length} archivos (${sessions.filter((s) => !s.file.includes(`${path.sep}subagents${path.sep}`)).length} sesiones principales), ` +
  `${sessions.reduce((n, s) => n + s.tools, 0)} llamadas a herramientas, ${sessions.reduce((n, s) => n + s.errors, 0)} con error. ` +
  `Sistema: ${process.platform}. Raíces: ${roots.join(', ')}.`, '');

md.push('## Hooks', '', '| Hook | Eventos | Corridas | Total s | Máx ms | Errores | Cancelados | Muestra |', '|---|---|---|---|---|---|---|---|');
[...hooks].sort((x, y) => (y[1].errors + y[1].cancelled) * 1e9 + y[1].ms - ((x[1].errors + x[1].cancelled) * 1e9 + x[1].ms))
  .slice(0, 30)
  .forEach(([cmd, h]) => md.push(`| ${cell(short(cmd, 90))} | ${[...h.events].join(' ')} | ${h.runs} | ${(h.ms / 1000).toFixed(1)} | ${h.max} | ${h.errors} | ${h.cancelled} | ${cell(h.sample)} |`));

md.push('', '## Errores de herramientas repetidos', '', '| Veces | Sesiones | Herramienta y comando | Error |', '|---|---|---|---|');
[...errors.values()].filter((e) => e.count > 1).sort((x, y) => y.sessions.size - x.sessions.size || y.count - x.count)
  .slice(0, 40)
  .forEach((e) => md.push(`| ${e.count} | ${e.sessions.size} | ${cell(e.tool)} | ${cell(e.sample)} |`));

md.push('', '## Sesiones con más fricción', '', '| Errores | Interrupciones | Hooks fallados | Título | Archivo |', '|---|---|---|---|---|');
sessions.map((s) => ({ ...s, score: s.errors + 3 * s.interrupts + s.hookErrors })).filter((s) => s.score > 0)
  .sort((x, y) => y.score - x.score).slice(0, 20)
  .forEach((s) => md.push(`| ${s.errors} | ${s.interrupts} | ${s.hookErrors} | ${cell(short(s.title || s.cwd, 60))} | ${cell(s.file)} |`));

const result = md.join('\n') + '\n';
if (out) { fs.mkdirSync(path.dirname(out), { recursive: true }); fs.writeFileSync(out, result); console.log(out); }
else process.stdout.write(result);
