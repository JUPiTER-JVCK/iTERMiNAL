/* Workbench engine: lexer, explainer, simulator.
 *
 * Pure functions over strings and the flag tables, so every part can be ported to Foundation-only
 * Swift next to ShellTokenizer and CommandSpecs and checked in CI the same way. Nothing here runs
 * a command: the simulator works on a made-up folder and stops at any flag it does not model.
 */
(function (root, factory) {
  if (typeof module === 'object' && module.exports) module.exports = factory();
  else root.Engine = factory();
})(typeof self !== 'undefined' ? self : this, function () {
  'use strict';

  let SPECS = {}, PROGS = {};
  function init(data) {
    SPECS = data.specs || {};
    PROGS = {};
    (data.programs || []).forEach(p => { PROGS[p.name] = p; });
  }

  /* ───────────── Lexer ───────────── */

  const OPS = ['2>&1', '&>>', '2>>', '>>', '&&', '||', '&>', '2>', '>', '<', '|', ';', '&'];
  const REDIRECTS = new Set(['2>&1', '&>>', '2>>', '>>', '&>', '2>', '>', '<']);
  const isSpace = c => c === ' ' || c === '\t' || c === '\n';

  function lex(t) {
    const words = [];
    const n = t.length;
    let i = 0, unterminated = null;
    while (i < n) {
      const c = t[i];
      if (isSpace(c)) { i++; continue; }
      if (c === '#') { words.push({ type: 'comment', start: i, end: n, raw: t.slice(i) }); i = n; break; }
      let op = null;
      for (const o of OPS) if (t.startsWith(o, i)) { op = o; break; }
      if (op) { words.push({ type: 'op', op, start: i, end: i + op.length, raw: op }); i += op.length; continue; }
      const start = i;
      let value = '', quoted = false;
      const strs = [];
      while (i < n) {
        const ch = t[i];
        if (isSpace(ch) || ch === '|' || ch === '&' || ch === ';' || ch === '<' || ch === '>') break;
        if (ch === '{' && t[i + 1] === '{') {
          const e = t.indexOf('}}', i + 2);
          if (e >= 0) { value += t.slice(i, e + 2); i = e + 2; continue; }
        }
        if (ch === '$' && t[i + 1] === '(') {
          let depth = 0, j = i + 1;
          for (; j < n; j++) {
            if (t[j] === '(') depth++;
            else if (t[j] === ')') { depth--; if (depth === 0) { j++; break; } }
          }
          value += t.slice(i, j); i = j; continue;
        }
        if (ch === "'") {
          const s = i; i++;
          while (i < n && t[i] !== "'") { value += t[i]; i++; }
          quoted = true;
          if (i >= n) unterminated = 'single'; else i++;
          strs.push([s, i, 'single']); continue;
        }
        if (ch === '"') {
          const s = i; i++;
          while (i < n && t[i] !== '"') {
            if (t[i] === '\\' && i + 1 < n) { value += t[i + 1]; i += 2; continue; }
            value += t[i]; i++;
          }
          quoted = true;
          if (i >= n) unterminated = 'double'; else i++;
          strs.push([s, i, 'double']); continue;
        }
        if (ch === '\\' && i + 1 < n) { value += t[i + 1]; i += 2; continue; }
        value += ch; i++;
      }
      words.push({ type: 'word', start, end: i, raw: t.slice(start, i), value, quoted, strs });
    }
    return { words, unterminated };
  }

  /* ───────────── Parse into stages ───────────── */

  const PREFIX = new Set(['sudo', 'time', 'nohup', 'nice', 'env', 'command', 'exec']);
  const PH_ALL = /^\{\{[^{}]*\}\}$/;

  function phInner(v) { const m = /^\{\{([^{}]*)\}\}$/.exec(v); return m ? m[1] : null; }

  function parse(text) {
    const { words, unterminated } = lex(text);
    const stages = [], links = [];
    let cur = newStage(0);
    let comment = null;
    const closeStage = () => { cur.end = cur.words.length ? cur.words[cur.words.length - 1].end : cur.start; };
    for (let k = 0; k < words.length; k++) {
      const w = words[k];
      if (w.type === 'comment') { comment = w; continue; }
      if (w.type === 'op') {
        if (REDIRECTS.has(w.op)) {
          if (w.op === '2>&1') { cur.redirects.push({ op: w.op, start: w.start, end: w.end }); continue; }
          const target = words[k + 1];
          if (target && target.type === 'word') { cur.redirects.push({ op: w.op, word: target, start: w.start, end: target.end }); k++; }
          else cur.redirects.push({ op: w.op, start: w.start, end: w.end, missing: true });
          continue;
        }
        closeStage();
        stages.push(cur);
        links.push({ op: w.op, start: w.start, end: w.end });
        cur = newStage(w.end);
        continue;
      }
      cur.words.push(w);
    }
    closeStage();
    const dangling = cur.words.length === 0 && cur.redirects.length === 0 && links.length > 0;
    if (!dangling) stages.push(cur);
    const emptyStage = stages.some(s => s.words.length === 0);
    stages.forEach((s, i) => { s.index = i; analyze(s); });
    const parsed = { text, stages, links, unterminated, comment, dangling: dangling ? links[links.length - 1] : null, emptyStage, words };
    parsed.runs = colorRuns(text, parsed);
    return parsed;
  }

  function newStage(start) {
    return { start, end: start, words: [], redirects: [], assigns: [], prefixes: [], uses: [], unknown: [], positional: [], rows: [], cmd: null, spec: null, program: null, sub: null };
  }

  /* ───────────── Stage analysis ───────────── */

  const NUMERIC_SHORTHAND = {
    head: n => `Show the first ${n} line${n === '1' ? '' : 's'} (shorthand for -n ${n})`,
    tail: n => `Show the last ${n} line${n === '1' ? '' : 's'} (shorthand for -n ${n})`,
  };

  function lookupIn(lists, name) {
    for (const list of lists) {
      const e = list.find(x => x.n.includes(name));
      if (e) return e;
    }
    return null;
  }

  function analyze(stage) {
    const ws = stage.words;
    let wi = 0;
    while (wi < ws.length && /^[A-Za-z_][A-Za-z0-9_]*=/.test(ws[wi].raw)) { stage.assigns.push(ws[wi]); wi++; }
    while (wi < ws.length && PREFIX.has(ws[wi].value)) {
      const p = ws[wi]; stage.prefixes.push(p); wi++;
      if (p.value === 'sudo') {
        while (wi < ws.length && ws[wi].value.startsWith('-')) {
          const f = ws[wi]; stage.prefixes.push(f); wi++;
          if (['-u', '-g', '-C'].includes(f.value) && ws[wi]) { stage.prefixes.push(ws[wi]); wi++; }
        }
      }
    }
    const command = ws[wi];
    stage.commandWord = command || null;
    if (!command) return;
    stage.cmd = command.value;
    stage.cmdIsPlaceholder = PH_ALL.test(command.value);
    stage.spec = SPECS[stage.cmd] || null;
    stage.program = PROGS[stage.cmd] || null;
    const args = ws.slice(wi + 1);
    const spec = stage.spec;
    let optLists = spec ? [spec.options] : [];
    let k = 0, afterDashDash = false;

    while (k < args.length) {
      const w = args[k], v = w.value;
      if (afterDashDash || w.quoted && !v.startsWith('-') || PH_ALL.test(v)) { stage.positional.push(w); k++; continue; }
      if (v === '--') { afterDashDash = true; stage.dashDash = w; k++; continue; }
      const bareCluster = stage.cmd === 'ps' && stage.positional.length === 0 && stage.uses.length === 0 && /^[A-Za-z]+$/.test(v);
      const isFlagish = v.length > 1 && v[0] === '-' && !w.quoted;
      if (!isFlagish && !bareCluster) {
        if (spec && spec.subcommands.length && !stage.sub) {
          const sub = spec.subcommands.find(s => s.n.includes(v));
          if (sub) {
            stage.sub = sub; stage.subWord = w;
            optLists = [spec.sopt[sub.n[0]] || [], spec.options];
            k++; continue;
          }
        }
        stage.positional.push(w); k++; continue;
      }
      if (!spec) { stage.unknown.push({ word: w, start: w.start, end: w.end, text: v }); k++; continue; }
      const res = consumeFlag(stage, args, k, optLists, bareCluster);
      if (res.unknown) stage.unknown.push({ word: w, start: w.start, end: w.end, text: v });
      else if (res.positional) stage.positional.push(w);
      else stage.uses.push(...res.uses);
      k += res.used;
    }
    stage.has = (...names) => stage.uses.some(u => names.some(n => u.entry.n.includes(n)));
    stage.val = (...names) => {
      const u = stage.uses.find(x => names.some(n => x.entry.n.includes(n)));
      return u && u.value != null ? u.value : null;
    };
    buildRows(stage);
  }

  function consumeFlag(stage, args, k, optLists, bare) {
    const w = args[k];
    const v = w.value;
    const find = name => lookupIn(optLists, name);
    const next = () => (args[k + 1] ? args[k + 1] : null);
    const mk = (entry, typed, start, end, value, valueWord, extra) => Object.assign({ entry, typed, start, end, value, valueWord }, extra || {});

    if (v.startsWith('--') && v.includes('=')) {
      const eq = v.indexOf('=');
      const e = find(v.slice(0, eq + 1)) || find(v.slice(0, eq));
      if (e) return { uses: [mk(e, v.slice(0, eq), w.start, w.end, v.slice(eq + 1), null)], used: 1 };
      return { unknown: true, used: 1 };
    }
    if (!bare) {
      let e = find(v);
      let viaEquals = false;
      if (!e && v.startsWith('--')) { e = find(v + '='); viaEquals = !!e; }
      if (e) {
        const takes = e.v || viaEquals;
        if (takes) {
          const nw = next();
          if (nw && nw.type === 'word') return { uses: [mk(e, v, w.start, nw.end, nw.value, nw)], used: 2 };
          return { uses: [mk(e, v, w.start, w.end, null, null, { missingValue: true })], used: 1 };
        }
        return { uses: [mk(e, v, w.start, w.end, null, null)], used: 1 };
      }
      if (/^-\d+$/.test(v) && NUMERIC_SHORTHAND[stage.cmd]) {
        const digits = v.slice(1);
        const base = lookupIn(optLists, '-n');
        const entry = { n: ['-n'], d: NUMERIC_SHORTHAND[stage.cmd](digits), v: true, synthetic: true, x: v };
        return { uses: [mk(entry, v, w.start, w.end, digits, null, { shorthand: true, base })], used: 1 };
      }
      if (stage.cmd === 'chmod' && /^-[rwxXst]+$/.test(v)) return { positional: true, used: 1 };
      if (v === '-') return { positional: true, used: 1 };
    }
    // a cluster of one-letter flags: -lth, or BSD ps's aux
    const body = bare ? v : v.slice(1);
    if (!/^[A-Za-z0-9@]/.test(body)) return { unknown: true, used: 1 };
    const uses = [];
    let used = 1;
    for (let j = 0; j < body.length; j++) {
      const e = find('-' + body[j]);
      if (!e) return { unknown: true, used: 1 };
      const pos = w.start + (bare ? j : j + 1);
      if (e.v) {
        const rest = body.slice(j + 1);
        if (rest) { uses.push(mk(e, '-' + body[j], pos, w.end, rest, null, { attached: true })); }
        else {
          const nw = next();
          if (nw && nw.type === 'word') { uses.push(mk(e, '-' + body[j], pos, nw.end, nw.value, nw)); used = 2; }
          else uses.push(mk(e, '-' + body[j], pos, pos + 1, null, null, { missingValue: true }));
        }
        break;
      }
      uses.push(mk(e, '-' + body[j], pos, pos + 1, null, null));
    }
    return { uses, used, clustered: body.length > 1 };
  }

  /* ── what each plain argument is ── */

  function revText(v) {
    if (v === 'HEAD') return 'the latest commit';
    let m = /^HEAD~(\d+)$/.exec(v);
    if (m) return m[1] === '1' ? 'one commit before the latest' : `${m[1]} commits before the latest`;
    if (v === 'HEAD^') return 'one commit before the latest';
    return null;
  }

  function posRole(stage, i, w) {
    const c = stage.cmd, total = stage.positional.length, v = w.value;
    const ph = phInner(v);
    const file = 'A file to read';
    const t = {
      ls: () => v === '.' ? 'The current folder' : 'A folder or file to list',
      cat: () => file, head: () => file, tail: () => file, wc: () => file, uniq: () => i === 0 ? file : 'Where to write the result', cut: () => file,
      sort: () => file,
      grep: () => (i === 0 && !stage.has('-e', '-f', '--regexp=', '--file=')) ? 'The pattern to look for' : 'A file to search',
      sed: () => (i === 0 && !stage.has('-e', '-f')) ? 'The edit to apply' : 'A file to edit',
      awk: () => (i === 0 && !stage.has('-f')) ? 'The awk program, run on every line' : 'A file to read',
      find: () => i === 0 ? 'Where to start looking' : 'A path to search',
      echo: () => 'Text to print',
      cp: () => i === total - 1 && total > 1 ? 'Where to copy to' : 'What to copy',
      mv: () => i === total - 1 && total > 1 ? 'Where to move it to (or the new name)' : 'What to move',
      rm: () => 'What to delete',
      mkdir: () => 'The folder to make',
      ln: () => i === 0 ? 'What to link to' : 'The name of the link',
      chmod: () => i === 0 ? 'The new permissions' : 'A file to change',
      chown: () => i === 0 ? 'The new owner' : 'A file to change',
      kill: () => 'A process ID',
      ping: () => 'The machine to contact',
      curl: () => 'The address (URL)',
      ssh: () => i === 0 ? 'Where to connect (user@host)' : 'A command to run there',
      scp: () => i === total - 1 ? 'Where to copy to' : 'What to copy',
      du: () => 'A folder or file to measure',
      df: () => 'A volume or folder',
      open: () => 'What to open',
      pbcopy: () => 'Unused: pbcopy reads what is piped in',
      diff: () => i === 0 ? 'The first file or folder' : 'The second file or folder',
      zip: () => i === 0 ? 'The archive to make' : 'What to put in it',
      unzip: () => i === 0 ? 'The archive to open' : 'What to extract',
      tar: () => 'A file or folder',
      xargs: () => i === 0 ? 'The command to run on each input' : 'An argument for that command',
      jq: () => i === 0 ? 'The jq filter' : 'A JSON file',
      mdfind: () => 'What to search for',
      lsof: () => 'A file to check',
      git: () => gitPos(stage, i, w),
    };
    if (ph && ph !== '' && !t[c]) return `Yours to fill in: ${ph}`;
    return t[c] ? t[c]() : 'An argument';
  }

  function gitPos(stage, i, w) {
    const sub = stage.sub && stage.sub.n[0];
    const rev = revText(w.value);
    if (sub === 'clone') return i === 0 ? 'The repository address' : 'The folder to clone into';
    if (sub === 'add') return 'A file or folder to stage';
    if (sub === 'checkout' || sub === 'switch') return 'The branch to switch to';
    if (sub === 'branch') return 'The branch name';
    if (sub === 'reset' || sub === 'revert' || sub === 'show') return rev ? `The commit: ${rev}` : 'The commit (or file)';
    if (sub === 'merge' || sub === 'rebase') return 'The branch to bring in';
    if (sub === 'restore') return 'A file to restore';
    if (sub === 'diff' || sub === 'log') return rev ? `The commit: ${rev}` : 'A commit, branch or file';
    if (sub === 'tag') return 'The tag name';
    if (sub === 'push' || sub === 'pull' || sub === 'fetch') return i === 0 ? 'The remote (usually origin)' : 'The branch';
    return 'An argument';
  }

  /* ── rows: every token in the line, with what it means ── */

  function tagOf(stage, entry) { return entry && entry.t ? entry.t : (stage.spec && stage.spec.t) || null; }

  function buildRows(stage) {
    const rows = [];
    const add = r => { r.stage = stage.index; rows.push(r); };
    stage.assigns.forEach(w => add({ kind: 'assign', start: w.start, end: w.end, text: w.raw, label: 'Sets a variable for this command only' }));
    stage.prefixes.forEach(w => {
      const lab = { sudo: 'Runs the command as the administrator', time: 'Times how long the command takes', nohup: 'Keeps the command running after the terminal closes', nice: 'Runs the command at a lower priority', env: 'Runs the command with an altered environment', command: 'Skips shell aliases and functions', exec: 'Replaces the shell with this command' }[w.value];
      add({ kind: 'prefix', start: w.start, end: w.end, text: w.raw, label: lab || 'Modifies how the command runs' });
    });
    const cw = stage.commandWord;
    if (cw) {
      let label;
      if (stage.cmdIsPlaceholder) label = 'Your command goes here';
      else if (stage.program) label = stage.program.summary;
      else if (stage.spec) label = 'A tool with a flag table';
      else label = 'Not on a Command Center page yet';
      add({ kind: 'command', start: cw.start, end: cw.end, text: cw.raw, label, unknownTool: !stage.program && !stage.spec && !stage.cmdIsPlaceholder, tag: stage.spec && stage.spec.t || null });
    }
    if (stage.sub) add({ kind: 'sub', start: stage.subWord.start, end: stage.subWord.end, text: stage.subWord.raw, label: stage.sub.d, tag: tagOf(stage, stage.sub) });
    stage.uses.forEach(u => {
      const text = u.valueWord ? `${u.typed} ${u.valueWord.raw}` : (u.attached ? `${u.typed}${u.value}` : u.value && !u.shorthand && u.typed.startsWith('--') ? `${u.typed}=${u.value}` : u.typed);
      let label = u.entry.d;
      add({ kind: 'flag', start: u.start, end: u.end, text, label, value: u.value, flagName: u.typed, missingValue: u.missingValue, shorthand: u.shorthand, tag: tagOf(stage, u.entry), synthetic: u.entry.synthetic });
    });
    stage.unknown.forEach(u => add({ kind: 'unknown', start: u.start, end: u.end, text: u.text, label: stage.spec ? `Not in ${stage.cmd}'s flag table yet` : `${stage.cmd} has no flag table yet` }));
    stage.positional.forEach((w, i) => {
      add({ kind: 'arg', start: w.start, end: w.end, text: w.raw, label: posRole(stage, i, w), placeholder: phInner(w.value), index: i });
    });
    stage.redirects.forEach(r => {
      const text = r.word ? `${r.op} ${r.word.raw}` : r.op;
      const t = r.word ? r.word.value : '';
      const label = {
        '>': `Writes the output to ${t || 'a file'}, replacing what is there`,
        '>>': `Adds the output to the end of ${t || 'a file'}`,
        '<': `Reads input from ${t || 'a file'} instead of the keyboard`,
        '2>': `Sends error messages to ${t || 'a file'}`,
        '2>>': `Adds error messages to the end of ${t || 'a file'}`,
        '2>&1': 'Sends error messages along with the normal output',
        '&>': `Writes output and errors to ${t || 'a file'}`,
        '&>>': `Adds output and errors to ${t || 'a file'}`,
      }[r.op];
      add({ kind: 'redirect', start: r.start, end: r.end, text, label, missing: r.missing });
    });
    rows.sort((a, b) => a.start - b.start || a.end - b.end);
    rows.forEach((r, i) => { r.id = `s${stage.index}r${i}`; });
    stage.rows = rows;
  }

  /* ───────────── Colour runs (what the editor paints) ───────────── */

  function colorRuns(text, parsed) {
    const kinds = new Array(text.length).fill('plain');
    const paint = (s, e, k) => { for (let i = s; i < e && i < kinds.length; i++) kinds[i] = k; };
    parsed.stages.forEach(st => {
      st.assigns.forEach(w => { const eq = w.raw.indexOf('='); paint(w.start, w.start + eq, 'variable'); });
      st.prefixes.forEach(w => paint(w.start, w.end, w.value.startsWith('-') ? 'flag' : 'command'));
      if (st.commandWord) paint(st.commandWord.start, st.commandWord.end, 'command');
      st.uses.forEach(u => paint(u.start, u.start + (u.valueWord || u.attached ? u.typed.length : u.end - u.start), 'flag'));
      st.unknown.forEach(u => paint(u.start, u.end, 'flag'));
      if (st.dashDash) paint(st.dashDash.start, st.dashDash.end, 'flag');
      st.words.forEach(w => (w.strs || []).forEach(([s, e]) => paint(s, e, 'string')));
      st.redirects.forEach(r => paint(r.start, r.word ? r.word.start : r.end, 'op'));
    });
    parsed.links.forEach(l => paint(l.start, l.end, 'op'));
    parsed.words.forEach(w => { if (w.type === 'op') paint(w.start, w.end, 'op'); });
    const variable = /\$(\{[^}]*\}|[A-Za-z_][A-Za-z0-9_]*|[?$!@*#0-9-])/g;
    let m;
    const single = [];
    parsed.words.forEach(w => (w.strs || []).forEach(([s, e, kind]) => { if (kind === 'single') single.push([s, e]); }));
    while ((m = variable.exec(text))) {
      if (single.some(([s, e]) => m.index >= s && m.index < e)) continue;
      paint(m.index, m.index + m[0].length, 'variable');
    }
    const subst = /\$\([^)]*\)?/g;
    while ((m = subst.exec(text))) paint(m.index, m.index + m[0].length, 'variable');
    const ph = /\{\{[^{}]*\}\}/g;
    while ((m = ph.exec(text))) paint(m.index, m.index + m[0].length, 'placeholder');
    if (parsed.comment) paint(parsed.comment.start, parsed.comment.end, 'comment');
    const runs = [];
    for (let i = 0; i < text.length; i++) {
      const last = runs[runs.length - 1];
      if (last && last.kind === kinds[i]) last.end = i + 1;
      else runs.push({ start: i, end: i + 1, kind: kinds[i] });
    }
    return runs;
  }

  /* ───────────── The sentence ───────────── */

  const lc = s => s ? s[0].toLowerCase() + s.slice(1) : s;
  const uc = s => s ? s[0].toUpperCase() + s.slice(1) : s;
  const plural = (n, w) => `${n} ${w}${String(n) === '1' ? '' : 's'}`;
  const nameOf = w => (w ? w.value : '');
  const quote = v => (/\s/.test(v) ? `"${v}"` : v);

  function phraseFor(st) {
    if (!st.cmd) return '';
    if (st.cmdIsPlaceholder) return 'run your command';
    const files = st.positional.map(nameOf);
    const f0 = files[0];
    const has = st.has, val = st.val;
    const P = {
      ls() {
        const where = f0 ? `in ${quote(f0)}` : 'in this folder';
        let s = `list the files ${where}`;
        if (has('-l')) s += ' in long format' + (has('-h') ? ' with readable sizes' : '');
        else if (has('-1')) s += ', one per line';
        const extras = [];
        if (has('-a')) extras.push('including hidden ones');
        else if (has('-A')) extras.push('including hidden ones (not . and ..)');
        if (has('-t')) extras.push(has('-r') ? 'oldest first' : 'newest first');
        else if (has('-S')) extras.push(has('-r') ? 'smallest first' : 'largest first');
        else if (has('-r')) extras.push('in reverse order');
        if (has('-R')) extras.push('and the folders inside');
        if (has('-F')) extras.push('marking folders with /');
        return [s, ...extras].join(', ');
      },
      cat() { return (files.length ? `print ${files.map(quote).join(' and ')}` : 'print what it is given') + (has('-n') ? ' with line numbers' : ''); },
      head() { const n = val('-n') || '10'; return files.length ? `show the first ${plural(n, 'line')} of ${quote(f0)}` : `keep only the first ${plural(n, 'line')}`; },
      tail() {
        const n = val('-n') || '10';
        const from = /^\+\d+$/.test(n) ? `everything from line ${n.slice(1)} on` : `the last ${plural(n, 'line')}`;
        const body = has('-r') && !val('-n') ? 'all lines, last first' : from;
        return files.length ? `show ${body} of ${quote(f0)}` : `keep only ${body}`;
      },
      wc() {
        const what = [];
        if (has('-l')) what.push('lines'); if (has('-w')) what.push('words'); if (has('-c')) what.push('bytes'); if (has('-m')) what.push('characters');
        const list = what.length ? what.join(' and ') : 'lines, words and bytes';
        return `count the ${list}` + (files.length ? ` in ${quote(f0)}` : '');
      },
      sort() {
        let s = files.length ? `sort the lines of ${quote(f0)}` : 'sort the lines';
        const extras = [];
        if (val('-k')) s += ` by field ${val('-k').replace(/[nrfhb]+$/, '').replace(/,.*/, '')}`;
        if (has('-n')) s += ' as numbers';
        else if (has('-h')) s += ' by human-readable size';
        else if (has('-f')) s += ', ignoring case';
        if (has('-n', '-h')) extras.push(has('-r') ? 'largest first' : 'smallest first');
        else if (has('-r')) extras.push('in reverse order');
        if (has('-u')) extras.push('dropping repeats');
        return [s, ...extras].join(', ');
      },
      uniq() {
        if (has('-c')) return 'count each run of repeated lines';
        if (has('-d')) return 'keep only the lines that are repeated';
        if (has('-u')) return 'keep only the lines that are not repeated';
        return 'collapse neighbouring repeated lines into one';
      },
      cut() {
        const d = val('-d');
        const f = val('-f'), c = val('-c');
        if (f) return `keep field ${f}` + (d ? ` (split on "${d}")` : ' (split on tabs)');
        if (c) return `keep characters ${c}`;
        return 'cut pieces out of each line';
      },
      grep() {
        const pattern = val('-e') || (!has('-e', '-f') ? f0 : null);
        const fileList = (val('-e') ? files : files.slice(1));
        const sh = pattern != null ? (PH_ALL.test(pattern) ? pattern : `“${pattern}”`) : 'the pattern';
        let s;
        if (has('-c')) s = `count the lines that contain ${sh}`;
        else if (has('-l')) s = `list the files that contain ${sh}`;
        else if (has('-o')) s = `show just the part that matches ${sh}`;
        else s = `keep the lines that ${has('-v') ? 'do not contain' : 'contain'} ${sh}`;
        if (has('-w')) s += ' as a whole word';
        if (has('-i')) s += ' (ignoring case)';
        if (has('-n')) s += ', with line numbers';
        if (fileList.length) s += ` in ${quote(fileList[0])}`;
        return s;
      },
      find() {
        const type = val('-type');
        const kind = type === 'f' ? 'files' : type === 'd' ? 'folders' : type === 'l' ? 'links' : 'files and folders';
        const nm = val('-name') || val('-iname');
        const start = !f0 || f0 === '.' ? 'this folder' : quote(f0);
        let s = `find ${kind}` + (nm ? ` named ${nm}` : '') + ` under ${start}`;
        if (val('-maxdepth')) s += `, at most ${plural(val('-maxdepth'), 'level')} deep`;
        if (has('-delete')) s += ', and delete them';
        return s;
      },
      echo() { return files.length ? `print “${files.join(' ')}”` : 'print an empty line'; },
      sed() {
        const script = val('-e') || f0;
        const m = script && /^s(.)(.*?)\1(.*?)\1([gI]*)$/.exec(script);
        if (m) return `replace ${m[4].includes('g') ? 'every' : 'the first'} “${m[2]}” with “${m[3]}” on each line`;
        const p = script && /^(\d+)(?:,(\d+))?p$/.exec(script);
        if (p && has('-n')) return p[2] ? `print lines ${p[1]} to ${p[2]}` : `print line ${p[1]}`;
        return 'edit the text as it streams through';
      },
      awk() {
        const prog = f0 && !has('-f') ? f0 : '';
        const m = /\{\s*print\s+([^}]*)\}/.exec(prog);
        const sep = val('-F');
        if (m && !/\bEND\b|\bBEGIN\b/.test(prog)) {
          const cols = m[1].split(',').map(s => s.trim()).map(s => s === '$0' ? 'the whole line' : /^\$\d+$/.test(s) ? `column ${s.slice(1)}` : s);
          return `print ${cols.join(' and ')}` + (sep ? ` (columns split on “${sep}”)` : ' (columns split on spaces)');
        }
        return 'run a small program on every line';
      },
      chmod() {
        const mode = f0 || '';
        const lens = chmodLens(st);
        const target = files.slice(1).map(quote).join(', ') || 'the file';
        if (lens) return `set ${target}'s permissions so ${lens.words}`;
        return `change the permissions of ${target}`;
      },
      rm() {
        let s = `delete ${files.length ? files.map(quote).join(', ') : 'files'}`;
        if (has('-r', '-R')) s += ' and everything inside folders';
        if (has('-f')) s += ', without asking';
        else if (has('-i')) s += ', asking first';
        return s;
      },
      mkdir() { return `make the folder ${files.map(quote).join(', ') || 'you name'}` + (has('-p') ? ' and any missing parents' : ''); },
      cp() { const dest = files[files.length - 1]; const src = files.slice(0, -1); return files.length > 1 ? `copy ${src.map(quote).join(', ')} to ${quote(dest)}` + (has('-R', '-r') ? ', folders included' : '') : 'copy files'; },
      mv() { const dest = files[files.length - 1]; const src = files.slice(0, -1); return files.length > 1 ? `move or rename ${src.map(quote).join(', ')} to ${quote(dest)}` : 'move or rename files'; },
      pbcopy() { return 'put it on the clipboard'; },
      git() {
        const sub = st.sub && st.sub.n[0];
        if (sub === 'reset') {
          const lens = gitResetLens(st);
          const where = lens.back === 0 ? 'the latest commit' : revText(lens.target) || `“${lens.target}”`;
          if (st.positional.length && !/^HEAD/.test(lens.target) && lens.fileReset) return `unstage ${quote(lens.target)}`;
          if (lens.mode === 'hard') return `move the branch back to ${where}, throwing away every uncommitted change`;
          if (lens.mode === 'soft') return `move the branch back to ${where}, keeping the undone work staged`;
          return `move the branch back to ${where}, keeping the undone work as unstaged changes`;
        }
        if (sub === 'commit') {
          const m = val('-m', '--message=');
          return 'record' + (has('-a') ? ' every tracked change' : ' what is staged') + (m ? ` as “${m}”` : '') + (has('--amend') ? ', replacing the last commit' : '');
        }
        return null;
      },
    };
    let s = P[st.cmd] ? P[st.cmd]() : null;
    if (s) return s;
    if (st.sub) s = lc(st.sub.d);
    else if (st.program) s = lc(st.program.summary);
    else s = `run ${st.cmd}`;
    const mods = st.uses.filter(u => !u.entry.synthetic || true).map(u => lc(u.entry.d.replace(/\s*\(.*\)$/, '')));
    if (mods.length) s += ` (${mods.slice(0, 2).join('; ')}${mods.length > 2 ? '; …' : ''})`;
    return s;
  }

  const LINK_WORDS = { '|': ', then ', '&&': ', and if that worked, ', '||': ', and if that failed, ', ';': '. Next, ', '&': ' in the background, then ' };

  function sentenceFor(parsed) {
    if (!parsed.stages.length) return '';
    const parts = [];
    parsed.stages.forEach((st, i) => {
      let p = phraseFor(st);
      if (!p) return;
      st.redirects.forEach(r => {
        const t = r.word ? quote(r.word.value) : 'a file';
        if (r.op === '>') p += `, and save the result to ${t} (replacing what is there)`;
        else if (r.op === '>>') p += `, and add the result to the end of ${t}`;
        else if (r.op === '<') p += `, reading from ${t}`;
        else if (r.op === '2>&1') p += ', with error messages mixed into the output';
        else if (r.op === '2>') p += `, sending errors to ${t}`;
        else if (r.op === '&>') p += `, writing output and errors to ${t}`;
      });
      if (i > 0) {
        const link = parsed.links[i - 1];
        const lw = LINK_WORDS[link ? link.op : '|'] || ', then ';
        parts.push(lw.startsWith('.') ? lw + p : lw + p);
      } else parts.push(p);
    });
    if (parsed.dangling) parts.push(`, then … (waiting for the next command after ${parsed.dangling.op})`);
    let s = parts.join('');
    if (!s.trim()) return '';
    s = s.replace(/\. Next, ,/g, '. Next,');
    return uc(s).replace(/\. Next, (.)/g, (_, c) => `. Then ${c}`) + '.';
  }

  /* ───────────── Known patterns and notes ───────────── */

  function patternFor(parsed) {
    const sig = parsed.stages.map(s => s.cmd);
    const hasLinks = parsed.links.every(l => l.op === '|');
    if (!hasLinks) return null;
    for (let i = 0; i + 2 < sig.length; i++) {
      const a = parsed.stages[i], b = parsed.stages[i + 1], c = parsed.stages[i + 2];
      if (a.cmd === 'sort' && b.cmd === 'uniq' && b.has('-c') && c.cmd === 'sort' && c.has('-n') && c.has('-r')) {
        return 'Known pattern: count how many times each line appears, most frequent first.';
      }
    }
    for (let i = 0; i + 1 < sig.length; i++) {
      if (parsed.stages[i].cmd === 'sort' && parsed.stages[i + 1].cmd === 'uniq' && !parsed.stages[i + 1].has('-c', '-d', '-u')) {
        return 'Known pattern: list each different line once.';
      }
    }
    return null;
  }

  function notesFor(parsed) {
    const notes = [];
    const push = (level, text, stage) => { if (!notes.some(n => n.text === text)) notes.push({ level, text, stage }); };
    const { stages, links } = parsed;
    if (parsed.unterminated) push('info', `A ${parsed.unterminated === 'single' ? 'single' : 'double'} quote is still open, so the shell would wait for the rest instead of running this.`);
    if (parsed.dangling) push('info', `Ends with ${parsed.dangling.op}, so the shell would wait for the next command.`);
    if (/\\$/.test(parsed.text)) push('info', 'Ends with a backslash, so the shell would wait for the next line.');
    stages.forEach((st, i) => {
      if (!st.cmd) return;
      const c = st.cmd, has = st.has || (() => false);
      const targets = st.positional.map(w => w.value);
      const rec = has('-r', '-R') ;
      if (c === 'rm' && rec && (has('-f'))) push('danger', 'rm -rf deletes without asking and cannot be undone. There is no Trash.', i);
      else if (c === 'rm' && rec) push('warn', 'rm -r deletes folders and everything in them. There is no Trash.', i);
      else if (c === 'rm' && has('-f')) push('warn', 'rm -f deletes without asking, and says nothing if the file is missing.', i);
      else if (c === 'rm') push('info', 'rm deletes for good. There is no Trash.', i);
      if (c === 'rm' && targets.some(t => t === '/' || t === '~' || t === '/*' || t === '$HOME')) push('danger', 'That target is your whole disk or home folder.', i);
      if (st.prefixes.some(p => p.value === 'sudo')) push('warn', 'sudo runs this as the administrator, so a mistake can reach system files.', i);
      if (c === 'chmod' && has('-R') && targets[0] === '777') push('danger', 'chmod -R 777 lets everyone change everything below this folder.', i);
      else if (c === 'chmod' && targets[0] === '777') push('warn', '777 lets every user on the Mac read, change and run the file.', i);
      if (c === 'find' && has('-delete')) push('warn', 'find -delete removes what matches. Run it once without -delete to see the list.', i);
      if (c === 'git' && st.sub && st.sub.n[0] === 'reset' && has('--hard')) push('danger', 'git reset --hard throws away uncommitted work. It cannot be brought back.', i);
      if (c === 'git' && st.sub && st.sub.n[0] === 'push' && has('-f', '--force')) push('warn', 'A forced push overwrites the remote branch. --force-with-lease is safer.', i);
      if (c === 'git' && st.sub && st.sub.n[0] === 'clean') push('warn', 'git clean deletes untracked files for good.', i);
      if (c === 'sed' && has('-i')) {
        const suffix = st.val('-i');
        if (suffix === null) push('warn', 'On macOS, sed -i needs a suffix argument. Use  sed -i \'\' …  to edit in place without a backup.', i);
        else if (suffix === '') push('info', "sed -i '' edits the file in place, with no backup.", i);
        else push('info', 'sed -i edits the file in place and keeps a backup with that suffix.', i);
      }
      if (c === 'ls' && st.words.some(w => w.value === '--color' || w.value.startsWith('--color='))) push('warn', "macOS ls has no --color. Use -G, or set CLICOLOR=1.", i);
      if (c === 'grep' && st.words.some(w => /^-[A-Za-z]*P[A-Za-z]*$/.test(w.value))) push('warn', "macOS grep has no -P (Perl patterns). Use -E, or install GNU grep.", i);
      if (c === 'du' && st.words.some(w => w.value.startsWith('--max-depth'))) push('warn', 'macOS du spells this -d <depth>.', i);
      if (c === 'xargs' && st.words.some(w => w.value === '-r')) push('info', 'macOS xargs already skips running on empty input, so -r is not needed.', i);
      if (c === 'head' && st.val && /^-\d+$/.test(st.val('-n') || '') ) push('warn', 'macOS head cannot take a negative count.', i);
      if (c === 'head' && st.uses.some(u => u.shorthand)) push('info', `-${st.val('-n')} is the older way to write -n ${st.val('-n')}. It still works.`, i);
      if (c === 'uniq' && i > 0 && stages[i - 1].cmd !== 'sort') push('info', 'uniq only joins repeats that are next to each other. Sort first to catch them all.', i);
      if (c === 'uniq' && i === 0) push('info', 'uniq only joins repeats that are next to each other. Sort first to catch them all.', i);
      if (c === 'grep' && i > 0 && stages[i - 1].cmd === 'ps') push('info', 'ps lists the grep process too, so the search can match itself.', i);
      if (c === 'head' && i > 0 && stages[i - 1].cmd === 'ls' && stages[i - 1].has('-l') && links[i - 1] && links[i - 1].op === '|') {
        const hn = parseInt(st.val('-n'), 10);
        push('info', Number.isFinite(hn) && hn > 0
          ? `ls -l prints a “total” line first, so head -${hn} shows that line${hn > 1 ? ` plus only ${plural(hn - 1, 'file')}` : ' and no files'}.`
          : 'ls -l prints a “total” line first, which counts as one of the lines head keeps.', i);
      }
      st.redirects.forEach(r => {
        if (r.op === '>' && r.word) push('warn', `> replaces ${r.word.value} if it already exists. >> would add to it instead.`, i);
      });
      if (c === 'curl' && links[i] && links[i].op === '|' && stages[i + 1] && ['sh', 'bash', 'zsh'].includes(stages[i + 1].cmd)) push('danger', 'This runs whatever the address returns as a script. Read it first.', i);
      if (st.cmdIsPlaceholder) push('info', 'The command in {{command}} is yours to fill in.', i);
    });
    return notes;
  }

  /* ───────────── Lenses ───────────── */

  const WHO = ['owner', 'group', 'everyone else'];
  function bitsOf(str) { return str.split('').map(c => c !== '-'); }

  function applyMode(cur, mode, isDir) {
    let bits = bitsOf(cur); // 9 booleans
    if (/^[0-7]{3,4}$/.test(mode)) {
      const d = mode.slice(-3).split('').map(Number);
      bits = [];
      d.forEach(n => { bits.push(!!(n & 4), !!(n & 2), !!(n & 1)); });
      return bits;
    }
    const clauses = mode.split(',');
    for (const cl of clauses) {
      const m = /^([ugoa]*)((?:[-+=][rwxXst]*)+)$/.exec(cl);
      if (!m) return null;
      const who = m[1] || 'a';
      const targets = [];
      if (who.includes('a') || who.includes('u')) targets.push(0);
      if (who.includes('a') || who.includes('g')) targets.push(1);
      if (who.includes('a') || who.includes('o')) targets.push(2);
      const ops = m[2].match(/[-+=][rwxXst]*/g);
      for (const op of ops) {
        const kind = op[0];
        const perms = op.slice(1).replace(/[st]/g, '');
        targets.forEach(t => {
          const idx = { r: 0, w: 1, x: 2 };
          if (kind === '=') for (let k = 0; k < 3; k++) bits[t * 3 + k] = false;
          perms.split('').forEach(p => {
            if (p === 'X') { if (isDir || bits.some((b, i) => i % 3 === 2 && b)) bits[t * 3 + 2] = kind !== '-'; return; }
            bits[t * 3 + idx[p]] = kind !== '-';
          });
        });
      }
    }
    return bits;
  }

  const bitString = bits => bits.map((b, i) => b ? 'rwx'[i % 3] : '-').join('');
  const octalOf = bits => [0, 1, 2].map(g => (bits[g * 3] ? 4 : 0) + (bits[g * 3 + 1] ? 2 : 0) + (bits[g * 3 + 2] ? 1 : 0)).join('');
  function describeGroup(b) {
    const parts = [];
    if (b[0]) parts.push('read'); if (b[1]) parts.push('change'); if (b[2]) parts.push('run');
    if (!parts.length) return 'nothing';
    return parts.length === 1 ? parts[0] : parts.slice(0, -1).join(', ') + ' and ' + parts[parts.length - 1];
  }

  function chmodLens(st) {
    if (st.cmd !== 'chmod') return null;
    const mode = st.positional[0] && st.positional[0].value;
    if (!mode || PH_ALL.test(mode)) return null;
    const targetWord = st.positional[1];
    const targetName = targetWord ? targetWord.value : null;
    const node = targetName ? findNode(targetName) : null;
    const isDir = node ? node.type === 'd' : false;
    const cur = node ? node.mode : 'rw-r--r--';
    const after = applyMode(cur, mode, isDir);
    if (!after) return null;
    const before = bitsOf(cur);
    const g = i => after.slice(i * 3, i * 3 + 3);
    const same = after.every((b, i) => b === before[i]);
    let words;
    {
      const o = describeGroup(g(0)), gr = describeGroup(g(1)), ot = describeGroup(g(2));
      if (gr === ot) words = `the owner can ${o}, everyone else can ${gr}`;
      else words = `the owner can ${o}, the group can ${gr}, everyone else can ${ot}`;
    }
    return { before, after, beforeStr: cur, afterStr: bitString(after), octal: octalOf(after), file: targetName, known: !!node, isDir, words, same, mode, who: WHO };
  }

  function gitResetLens(st) {
    const mode = st.has('--hard') ? 'hard' : st.has('--soft') ? 'soft' : 'mixed';
    const target = (st.positional[0] && st.positional[0].value) || 'HEAD';
    let back = 0;
    let m = /^HEAD~(\d+)$/.exec(target);
    if (m) back = parseInt(m[1], 10);
    else if (target === 'HEAD^') back = 1;
    const isRev = /^HEAD([~^]\d*)?$/.test(target);
    return { mode, target, back, isRev, fileReset: st.positional.length > 0 && !isRev && mode === 'mixed' };
  }

  function lensFor(parsed) {
    if (parsed.stages.length !== 1) return null;
    const st = parsed.stages[0];
    if (st.cmd === 'chmod') { const l = chmodLens(st); return l ? Object.assign({ type: 'chmod' }, l) : null; }
    if (st.cmd === 'git' && st.sub && st.sub.n[0] === 'reset') {
      const l = gitResetLens(st);
      if (!l.isRev || l.back > 3) return null;
      return Object.assign({ type: 'git-reset' }, l);
    }
    return null;
  }

  /* ───────────── A made-up folder ───────────── */

  const NOW = new Date(2026, 11, 3, 9, 30);
  const D = (m, d, h, mi, y) => new Date(y || 2026, m - 1, d, h || 0, mi || 0);
  const text = (...lines) => lines.join('\n');

  const LOG = text(
    '2026-12-03 07:30:12 INFO  GET /index 200', '2026-12-03 07:30:14 INFO  GET /about 200',
    '2026-12-03 07:31:02 ERROR GET /api/orders 500', '2026-12-03 07:31:09 INFO  POST /login 200',
    '2026-12-03 07:32:45 WARN  GET /api/orders 429', '2026-12-03 07:33:01 INFO  GET /index 200',
    '2026-12-03 07:35:18 ERROR POST /api/pay 502', '2026-12-03 07:36:40 INFO  GET /about 200',
    '2026-12-03 07:38:22 INFO  GET /index 304', '2026-12-03 07:40:05 ERROR GET /api/orders 500',
    '2026-12-03 07:41:17 INFO  GET /pricing 200', '2026-12-03 07:42:56 WARN  POST /login 401');
  const NAMES = text('mango', 'apple', 'pear', 'apple', 'fig', 'mango', 'apple', 'kiwi', 'pear', 'fig');
  const CSV = text('id,name,city,amount', '1,ana,lisbon,120', '2,ben,oslo,75', '3,cy,lisbon,310', '4,dee,paris,42', '5,eli,oslo,198', '6,fay,paris,87', '7,gus,lisbon,15');
  const README = text('# Atlas', '', 'A small mapping tool.', 'Run build.sh to build it.', 'Notes live in notes.txt.');
  const NOTES = text('buy milk', 'call the bank', 'review the parser change', 'book flights for March');
  const bytes = s => new TextEncoder().encode(s.length ? s + '\n' : '').length;
  const file = (name, o) => Object.assign({ name, type: 'f', mode: 'rw-r--r--', links: 1 }, o);
  const dir = (name, o) => Object.assign({ name, type: 'd', mode: 'rwxr-xr-x', links: 3, size: 96 }, o);

  const TREE = {
    name: '.', type: 'd', mode: 'rwxr-xr-x', links: 14, size: 448, mtime: D(12, 3, 9, 12), children: [
      file('.env', { size: 241, mtime: D(10, 30, 16, 4) }),
      file('.gitignore', { size: 118, mtime: D(11, 12, 10, 20) }),
      file('backup.tar.gz', { size: 24 * 1048576, mtime: D(1, 14, 20, 11), content: null }),
      file('build.sh', { size: 412, mtime: D(11, 21, 10, 2), mode: 'rwxr-xr-x', content: '#!/bin/sh\nswift build -c release' }),
      file('data.csv', { content: CSV, mtime: D(11, 28, 11, 7) }),
      file('names.txt', { content: NAMES, mtime: D(11, 9, 14, 45) }),
      file('notes.txt', { content: NOTES, mtime: D(12, 3, 8, 55) }),
      dir('photos', { size: 128, links: 4, mtime: D(11, 14, 18, 30), children: [
        file('beach.jpg', { size: 2411724, mtime: D(11, 14, 18, 30) }), file('city.jpg', { size: 1887436, mtime: D(11, 14, 18, 28) }) ] }),
      file('readme.md', { content: README, mtime: D(12, 3, 9, 12) }),
      file('report.pdf', { size: 48 * 1024, mtime: D(12, 2, 17, 40), content: null }),
      file('server.log', { content: LOG, mtime: D(12, 3, 7, 42) }),
      dir('src', { size: 160, links: 5, mtime: D(12, 2, 15, 21), children: [
        file('main.swift', { size: 1893, mtime: D(12, 2, 15, 21), content: 'import Foundation\nprint("atlas")' }),
        file('parser.swift', { size: 6211, mtime: D(12, 2, 14, 2), content: null }),
        dir('tests', { size: 64, links: 3, mtime: D(11, 30, 9, 15), children: [file('parser_tests.swift', { size: 3402, mtime: D(11, 30, 9, 15), content: null })] }),
        dir('ui', { size: 96, links: 4, mtime: D(12, 1, 12, 40), children: [file('theme.swift', { size: 988, mtime: D(12, 1, 12, 40), content: null }), file('view.swift', { size: 4120, mtime: D(12, 1, 12, 38), content: null })] }),
      ] }),
    ],
  };
  (function sizes(node) {
    (node.children || []).forEach(c => {
      if (c.type === 'f' && typeof c.content === 'string') c.size = bytes(c.content);
      if (c.children) sizes(c);
    });
  })(TREE);

  function findNode(path) {
    if (path === '.' || path === './') return TREE;
    const parts = path.replace(/^\.\//, '').replace(/\/+$/, '').split('/');
    let node = TREE;
    for (const p of parts) {
      node = (node.children || []).find(c => c.name === p);
      if (!node) return null;
    }
    return node;
  }

  /* ───────────── Simulator ───────────── */

  const MON = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  const pad2 = n => String(n).padStart(2, '0');
  function fmtDate(d) {
    const old = NOW - d > 182 * 864e5;
    return `${MON[d.getMonth()]} ${String(d.getDate()).padStart(2, ' ')} ${old ? ' ' + d.getFullYear() : pad2(d.getHours()) + ':' + pad2(d.getMinutes())}`;
  }
  function humanSize(n) {
    if (n < 1024) return `${n}B`;
    const units = ['K', 'M', 'G'];
    let v = n / 1024, i = 0;
    while (v >= 1024 && i < units.length - 1) { v /= 1024; i++; }
    return (v < 10 ? (Math.round(v * 10) / 10).toFixed(1).replace(/\.0$/, '.0') : String(Math.round(v))) + units[i];
  }

  const UNSUPPORTED = (why) => ({ status: 'unsupported', message: why });

  function usedOutside(st, allowed) {
    for (const u of st.uses) if (!u.entry.n.some(n => allowed.includes(n))) return u.typed;
    if (st.unknown.length) return st.unknown[0].text;
    return null;
  }

  function phValue(st, w, role) {
    const inner = phInner(w.value);
    if (inner === null) return w.value;
    if (/^\d+$/.test(inner)) return inner;
    if (/^[*.\w-]*[*.][\w*.-]*$/.test(inner) && /[*.]/.test(inner) && !/^[a-z_]+$/i.test(inner)) return inner;
    const m = { file: { sort: 'names.txt', uniq: 'names.txt', cut: 'data.csv', awk: 'data.csv', grep: 'server.log', wc: 'server.log', cat: 'notes.txt', head: 'server.log', tail: 'server.log', _: 'notes.txt' } };
    if (/^(file|filename|path)$/i.test(inner)) return m.file[st.cmd] || m.file._;
    if (/^(file\.json)$/i.test(inner)) return 'notes.txt';
    if (/^(folder|dir|directory)$/i.test(inner)) return '.';
    if (/^(text|pattern|string|query)$/i.test(inner)) return role === 'pattern' ? 'error' : 'error';
    if (/^(count|number|n|lines)$/i.test(inner)) return '5';
    return inner;
  }

  function argVals(st) { return st.positional.map(w => phValue(st, w)); }

  function readFile(name) {
    const node = findNode(name);
    if (!node) return { error: `${name}: No such file or directory` };
    if (node.type === 'd') return { error: `${name}: Is a directory` };
    if (node.content == null) return { lines: ['(binary file: made-up content not shown)'], binary: true };
    return { lines: node.content === '' ? [] : node.content.split('\n') };
  }

  function inputFor(st, stdin, files, fromRedirect) {
    if (files.length) {
      if (files.length > 1) return { unsupported: 'Several files at once are not simulated yet.' };
      const r = readFile(files[0]);
      if (r.error) return { error: `${st.cmd}: ${r.error}` };
      return { lines: r.lines, source: 'file', name: files[0] };
    }
    if (fromRedirect) {
      const r = readFile(fromRedirect);
      if (r.error) return { error: `${st.cmd}: ${r.error}` };
      return { lines: r.lines, source: 'file', name: fromRedirect };
    }
    if (stdin) return { lines: stdin, source: 'pipe' };
    return { waiting: true };
  }

  const WAIT_MSG = name => `No file was given, so ${name} would wait for you to type input (press ⌃D to finish). Add a file name to preview it.`;

  function regexFor(pattern, ext, fixed, ignore, word) {
    let src;
    if (fixed) src = pattern.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
    else if (ext) src = pattern;
    else src = pattern.replace(/([+?|(){}])/g, '\\$1');
    if (word) src = `\\b(?:${src})\\b`;
    try { return new RegExp(src, ignore ? 'i' : ''); } catch (e) { return null; }
  }

  function numKey(s) { const m = /^\s*([+-]?\d+(?:\.\d+)?)/.exec(s); return m ? parseFloat(m[1]) : 0; }
  function humKey(s) { const m = /^\s*([+-]?\d+(?:\.\d+)?)\s*([KMGT]?)/i.exec(s); if (!m) return 0; return parseFloat(m[1]) * Math.pow(1024, ' KMGT'.indexOf(m[2].toUpperCase() || ' ')); }
  const cmpStr = (a, b) => (a < b ? -1 : a > b ? 1 : 0);

  const SIM = {
    ls(st, stdin, ctx) {
      const bad = usedOutside(st, ['-a', '-A', '-l', '-h', '-t', '-r', '-S', '-1', '-F', '-G']);
      if (bad) return UNSUPPORTED(`${bad} is not simulated yet, so the preview stops here.`);
      const args = argVals(st);
      let entries, heading = null, isDir = true;
      if (!args.length || (args.length === 1 && (args[0] === '.' || args[0] === './'))) entries = TREE.children.slice();
      else if (args.length === 1) {
        const node = findNode(args[0]);
        if (!node) return { status: 'ok', out: [], err: [`ls: ${args[0]}: No such file or directory`], from: [] };
        if (node.type === 'd') entries = node.children.slice(); else { entries = [node]; isDir = false; }
      } else {
        const nodes = args.map(findNode);
        const missing = args.filter((a, i) => !nodes[i]);
        if (missing.length || nodes.some(n => n && n.type === 'd')) return UNSUPPORTED('Several folders at once are not simulated yet.');
        entries = nodes; isDir = false;
      }
      if (isDir) {
        const dots = [{ name: '.', type: 'd', mode: 'rwxr-xr-x', links: 14, size: 448, mtime: TREE.mtime }, { name: '..', type: 'd', mode: 'rwxr-xr-x', links: 8, size: 256, mtime: D(12, 3, 9, 5) }];
        if (st.has('-a')) entries = dots.concat(entries);
        else if (!st.has('-A')) entries = entries.filter(e => !e.name.startsWith('.'));
      }
      entries.sort((a, b) => cmpStr(a.name, b.name));
      if (st.has('-t')) entries.sort((a, b) => b.mtime - a.mtime || cmpStr(a.name, b.name));
      else if (st.has('-S')) entries.sort((a, b) => b.size - a.size || cmpStr(a.name, b.name));
      if (st.has('-r')) entries.reverse();
      const label = e => e.name + (st.has('-F') ? (e.type === 'd' ? '/' : e.mode.includes('x') && e.type === 'f' ? '*' : '') : '');
      let out;
      if (st.has('-l')) {
        const human = st.has('-h');
        const sz = entries.map(e => human ? humanSize(e.size) : String(e.size));
        const lw = Math.max(...entries.map(e => String(e.links).length), 1), sw = Math.max(...sz.map(s => s.length), 1);
        out = entries.map((e, i) => `${e.type === 'd' ? 'd' : '-'}${e.mode}  ${String(e.links).padStart(lw)} you  staff  ${sz[i].padStart(sw)} ${fmtDate(e.mtime)} ${label(e)}`);
        if (isDir) {
          const total = entries.reduce((a, e) => a + (e.type === 'f' ? Math.ceil(e.size / 4096) * 8 : 0), 0);
          out.unshift(`total ${total}`);
        }
      } else if (st.has('-1') || !ctx.toTerminal) out = entries.map(label);
      else {
        const names = entries.map(label);
        const w = Math.max(...names.map(n => n.length), 1) + 2, cols = Math.max(1, Math.floor(72 / w)), rows = Math.ceil(names.length / cols);
        out = [];
        for (let r = 0; r < rows; r++) {
          let line = '';
          for (let c = 0; c < cols; c++) { const n = names[c * rows + r]; if (n !== undefined) line += n.padEnd(w); }
          out.push(line.trimEnd());
        }
      }
      return { status: 'ok', out, from: null, note: isDir ? null : null };
    },

    cat(st, stdin, ctx) {
      const bad = usedOutside(st, ['-n']);
      if (bad) return UNSUPPORTED(`${bad} is not simulated yet, so the preview stops here.`);
      const redir = redirIn(st);
      const files = argVals(st).filter(f => f !== '-');
      const inp = inputFor(st, stdin, files, redir);
      if (inp.unsupported) return UNSUPPORTED(inp.unsupported);
      if (inp.error) return { status: 'ok', out: [], err: [inp.error], from: [] };
      if (inp.waiting) return { status: 'waiting', message: WAIT_MSG('cat') };
      let out = inp.lines.slice();
      const from = out.map((_, i) => i);
      if (st.has('-n')) out = out.map((l, i) => `${String(i + 1).padStart(6)}\t${l}`);
      return { status: 'ok', out, from, source: inp };
    },

    head(st, stdin) { return headTail(st, stdin, 'head'); },
    tail(st, stdin) { return headTail(st, stdin, 'tail'); },

    wc(st, stdin) {
      const bad = usedOutside(st, ['-l', '-w', '-c', '-m']);
      if (bad) return UNSUPPORTED(`${bad} is not simulated yet, so the preview stops here.`);
      const files = argVals(st);
      const inp = inputFor(st, stdin, files, redirIn(st));
      if (inp.unsupported) return UNSUPPORTED(inp.unsupported);
      if (inp.error) return { status: 'ok', out: [], err: [inp.error], from: null };
      if (inp.waiting) return { status: 'waiting', message: WAIT_MSG('wc') };
      const raw = inp.lines;
      const body = raw.length ? raw.join('\n') + '\n' : '';
      const counts = { l: raw.length, w: raw.join(' ').split(/\s+/).filter(Boolean).length, c: bytes(raw.join('\n')), m: Array.from(body).length };
      const sel = [];
      if (st.has('-l')) sel.push('l'); if (st.has('-w')) sel.push('w'); if (st.has('-c')) sel.push('c'); if (st.has('-m')) sel.push('m');
      const use = sel.length ? sel : ['l', 'w', 'c'];
      const line = use.map(k => String(counts[k]).padStart(8)).join('') + (inp.source === 'file' && files.length ? ' ' + files[0] : '');
      return { status: 'ok', out: [line], from: null, consumesAll: true };
    },

    sort(st, stdin) {
      const bad = usedOutside(st, ['-n', '-r', '-u', '-k', '-t', '-f', '-h', '-b']);
      if (bad) return UNSUPPORTED(`${bad} is not simulated yet, so the preview stops here.`);
      const files = argVals(st);
      const inp = inputFor(st, stdin, files, redirIn(st));
      if (inp.unsupported) return UNSUPPORTED(inp.unsupported);
      if (inp.error) return { status: 'ok', out: [], err: [inp.error], from: null };
      if (inp.waiting) return { status: 'waiting', message: WAIT_MSG('sort') };
      let keys = [];
      const kraw = st.uses.filter(u => u.entry.n.includes('-k')).map(u => u.value);
      for (const k of kraw) {
        const m = /^(\d+)(?:,(\d+))?([nrfhb]*)(?:,(\d+))?$/.exec(k || '');
        if (!m) return UNSUPPORTED(`The key “${k}” is not simulated yet, so the preview stops here.`);
        keys.push({ from: +m[1], to: m[2] ? +m[2] : null, n: m[3].includes('n'), r: m[3].includes('r'), f: m[3].includes('f'), h: m[3].includes('h') });
      }
      const sep = st.val('-t');
      const gN = st.has('-n'), gR = st.has('-r'), gF = st.has('-f'), gH = st.has('-h');
      const fields = line => sep ? line.split(sep) : line.trim().split(/\s+/);
      const keyText = (line, k) => {
        if (!k) return line;
        const f = fields(line);
        const to = k.to || (k.to === null ? f.length : k.to);
        return f.slice(k.from - 1, k.to ? k.to : f.length).join(sep || ' ');
      };
      const kdefs = keys.length ? keys : [{ from: 0, to: 0, n: gN, r: false, f: gF, h: gH, whole: true }];
      const cmpKey = (a, b) => {
        for (const k of kdefs) {
          let ka = k.whole ? a : keyText(a, k), kb = k.whole ? b : keyText(b, k);
          let c;
          if (k.n || (keys.length && gN && !k.h)) c = numKey(ka) - numKey(kb);
          else if (k.h || (keys.length && gH)) c = humKey(ka) - humKey(kb);
          else { if (k.f || gF) { ka = ka.toLowerCase(); kb = kb.toLowerCase(); } c = cmpStr(ka, kb); }
          if (k.r) c = -c;
          if (c) return c;
        }
        return 0;
      };
      const idx = inp.lines.map((l, i) => i);
      idx.sort((a, b) => { const c = cmpKey(inp.lines[a], inp.lines[b]); const r = gR ? -c : c; return r || (gR ? -cmpStr(inp.lines[a], inp.lines[b]) : cmpStr(inp.lines[a], inp.lines[b])) || a - b; });
      let order = idx;
      if (st.has('-u')) {
        const keep = [];
        order.forEach((i, p) => { if (p === 0 || cmpKey(inp.lines[order[p - 1]], inp.lines[i]) !== 0) keep.push(i); });
        order = keep;
      }
      return { status: 'ok', out: order.map(i => inp.lines[i]), from: order, reorders: true };
    },

    uniq(st, stdin) {
      const bad = usedOutside(st, ['-c', '-d', '-u']);
      if (bad) return UNSUPPORTED(`${bad} is not simulated yet, so the preview stops here.`);
      const files = argVals(st).slice(0, 1);
      const inp = inputFor(st, stdin, files, redirIn(st));
      if (inp.unsupported) return UNSUPPORTED(inp.unsupported);
      if (inp.error) return { status: 'ok', out: [], err: [inp.error], from: null };
      if (inp.waiting) return { status: 'waiting', message: WAIT_MSG('uniq') };
      const runs = [];
      inp.lines.forEach((l, i) => { const last = runs[runs.length - 1]; if (last && last.line === l) last.n++; else runs.push({ line: l, n: 1, first: i }); });
      let sel = runs;
      if (st.has('-d')) sel = runs.filter(r => r.n > 1); else if (st.has('-u')) sel = runs.filter(r => r.n === 1);
      const out = sel.map(r => st.has('-c') ? `${String(r.n).padStart(4)} ${r.line}` : r.line);
      return { status: 'ok', out, from: sel.map(r => r.first) };
    },

    cut(st, stdin) {
      const bad = usedOutside(st, ['-d', '-f', '-c']);
      if (bad) return UNSUPPORTED(`${bad} is not simulated yet, so the preview stops here.`);
      const f = st.val('-f'), c = st.val('-c');
      if (!f && !c) return UNSUPPORTED('Give -f (fields) or -c (characters) to preview cut.');
      const files = argVals(st);
      const inp = inputFor(st, stdin, files, redirIn(st));
      if (inp.unsupported) return UNSUPPORTED(inp.unsupported);
      if (inp.error) return { status: 'ok', out: [], err: [inp.error], from: null };
      if (inp.waiting) return { status: 'waiting', message: WAIT_MSG('cut') };
      const spec = f || c;
      const parts = spec.split(',').map(p => { const m = /^(\d*)-?(\d*)$/.exec(p); if (!m) return null; const a = m[1] ? +m[1] : 1; const hasDash = p.includes('-'); const b = hasDash ? (m[2] ? +m[2] : Infinity) : a; return [a, b]; });
      if (parts.some(p => !p)) return UNSUPPORTED(`The list “${spec}” is not simulated yet.`);
      const inList = i => parts.some(([a, b]) => i >= a && i <= b);
      const d = st.val('-d') != null ? st.val('-d') : '\t';
      const out = inp.lines.map(line => {
        if (c) return Array.from(line).filter((_, i) => inList(i + 1)).join('');
        if (!line.includes(d)) return line;
        return line.split(d).filter((_, i) => inList(i + 1)).join(d);
      });
      return { status: 'ok', out, from: out.map((_, i) => i) };
    },

    grep(st, stdin, ctx) {
      const bad = usedOutside(st, ['-i', '-v', '-n', '-c', '-w', '-o', '-E', '-F', '-e', '-l', '-h', '-H']);
      if (bad) return UNSUPPORTED(`${bad} is not simulated yet, so the preview stops here.`);
      const args = argVals(st);
      let pattern = st.val('-e'), files = args;
      if (pattern == null) { pattern = args[0]; files = args.slice(1); }
      if (pattern == null) return { status: 'waiting', message: 'grep needs a pattern to look for.' };
      pattern = phInner(pattern) !== null ? phValue(st, { value: pattern }, 'pattern') : pattern;
      const inp = inputFor(st, stdin, files, redirIn(st));
      if (inp.unsupported) return UNSUPPORTED(inp.unsupported);
      if (inp.error) return { status: 'ok', out: [], err: [`grep: ${inp.error.replace(/^grep: /, '')}`], from: [] };
      if (inp.waiting) return { status: 'waiting', message: WAIT_MSG('grep') };
      const re = regexFor(pattern, st.has('-E'), st.has('-F'), st.has('-i'), st.has('-w'));
      if (!re) return UNSUPPORTED(`“${pattern}” is not a pattern this preview can read.`);
      const inv = st.has('-v');
      const hits = [];
      inp.lines.forEach((l, i) => { if (re.test(l) !== inv) hits.push(i); });
      if (st.has('-c')) return { status: 'ok', out: [String(hits.length)], from: null, consumesAll: true };
      if (st.has('-l')) return { status: 'ok', out: hits.length ? [inp.name || '(standard input)'] : [], from: null, consumesAll: true };
      let out;
      if (st.has('-o') && !inv) {
        const g = new RegExp(re.source, re.flags + 'g');
        out = []; const from = [];
        hits.forEach(i => { (inp.lines[i].match(g) || []).forEach(m => { out.push(m); from.push(i); }); });
        return { status: 'ok', out, from };
      }
      out = hits.map(i => (st.has('-n') ? `${i + 1}:` : '') + inp.lines[i]);
      return { status: 'ok', out, from: hits };
    },

    find(st) {
      const bad = usedOutside(st, ['-name', '-iname', '-type', '-maxdepth', '-mindepth']);
      if (bad) return UNSUPPORTED(`${bad} is not simulated yet, so the preview stops here.`);
      const start = argVals(st)[0] || '.';
      const node = findNode(start);
      if (!node) return { status: 'ok', out: [], err: [`find: ${start}: No such file or directory`], from: [] };
      const glob = (st.val('-name') != null ? st.val('-name') : st.val('-iname'));
      const ic = st.val('-iname') != null && st.val('-name') == null;
      let re = null;
      if (glob != null) {
        const src = '^' + glob.replace(/[.+^${}()|\\]/g, '\\$&').replace(/\*/g, '.*').replace(/\?/g, '.') + '$';
        try { re = new RegExp(src, ic ? 'i' : ''); } catch (e) { return UNSUPPORTED('That name pattern is not simulated yet.'); }
      }
      const type = st.val('-type'), maxd = st.val('-maxdepth') != null ? +st.val('-maxdepth') : Infinity, mind = st.val('-mindepth') != null ? +st.val('-mindepth') : 0;
      if (type && !['f', 'd'].includes(type)) return UNSUPPORTED(`-type ${type} is not simulated yet.`);
      const out = [];
      (function walk(n, p, depth) {
        const base = depth === 0 ? start : p;
        const okType = !type || n.type === type;
        const okName = !re || re.test(n.name);
        if (depth >= mind && okType && okName) out.push(base);
        if (n.children && depth < maxd) n.children.slice().sort((a, b) => cmpStr(a.name, b.name)).forEach(c => walk(c, `${base.replace(/\/$/, '')}/${c.name}`, depth + 1));
      })(node, start, 0);
      return { status: 'ok', out, from: null, note: 'Real find lists in the folder’s own order, which can differ from this.' };
    },

    echo(st) {
      const bad = usedOutside(st, ['-n']);
      if (bad) return UNSUPPORTED(`${bad} is not simulated yet.`);
      return { status: 'ok', out: [argVals(st).join(' ')], from: null };
    },

    sed(st, stdin) {
      const bad = usedOutside(st, ['-n', '-E', '-e']);
      if (st.has('-i')) return { status: 'skipped', message: 'sed -i rewrites the file, so it is not simulated. Drop -i to see what it would print.' };
      if (bad) return UNSUPPORTED(`${bad} is not simulated yet, so the preview stops here.`);
      const args = argVals(st);
      const script = st.val('-e') != null ? st.val('-e') : args[0];
      const files = st.val('-e') != null ? args : args.slice(1);
      if (script == null) return { status: 'waiting', message: 'sed needs an edit to apply, such as \'s/old/new/g\'.' };
      const inp = inputFor(st, stdin, files, redirIn(st));
      if (inp.unsupported) return UNSUPPORTED(inp.unsupported);
      if (inp.error) return { status: 'ok', out: [], err: [inp.error], from: null };
      if (inp.waiting) return { status: 'waiting', message: WAIT_MSG('sed') };
      const sub = /^s(.)(.*?)\1(.*?)\1([gi]*)$/.exec(script);
      if (sub) {
        const re = regexFor(sub[2], st.has('-E'), false, sub[4].includes('i'), false);
        if (!re) return UNSUPPORTED('That pattern is not simulated yet.');
        const g = new RegExp(re.source, re.flags + (sub[4].includes('g') ? 'g' : ''));
        const rep = sub[3].replace(/\\(\d)/g, '$$$1').replace(/&/g, '$$&');
        let out = inp.lines.map(l => l.replace(g, rep));
        if (st.has('-n')) return UNSUPPORTED('-n with s///p is not simulated yet.');
        return { status: 'ok', out, from: out.map((_, i) => i) };
      }
      const pr = /^(\d+)(?:,(\d+))?p$/.exec(script);
      if (pr && st.has('-n')) {
        const a = +pr[1], b = pr[2] ? +pr[2] : a;
        const idx = inp.lines.map((_, i) => i).filter(i => i + 1 >= a && i + 1 <= b);
        return { status: 'ok', out: idx.map(i => inp.lines[i]), from: idx };
      }
      return UNSUPPORTED(`The edit “${script}” is not simulated yet. Only s/old/new/ and -n 'N,Mp' are.`);
    },

    awk(st, stdin) {
      const bad = usedOutside(st, ['-F']);
      if (bad) return UNSUPPORTED(`${bad} is not simulated yet, so the preview stops here.`);
      const args = argVals(st);
      const prog = args[0], files = args.slice(1);
      if (prog == null) return { status: 'waiting', message: 'awk needs a program, such as \'{print $1}\'.' };
      const m = /^\s*(?:\/(.*)\/\s*)?\{\s*print\s*([^}]*)\}\s*$/.exec(prog);
      if (!m) return UNSUPPORTED('Only  { print $1, $3 }  (optionally after /pattern/) is simulated.');
      const cols = m[2].trim() === '' ? ['$0'] : m[2].split(',').map(s => s.trim());
      if (cols.some(c => !/^\$\d+$/.test(c))) return UNSUPPORTED('Only plain column references like $1 are simulated.');
      const inp = inputFor(st, stdin, files, redirIn(st));
      if (inp.unsupported) return UNSUPPORTED(inp.unsupported);
      if (inp.error) return { status: 'ok', out: [], err: [inp.error], from: null };
      if (inp.waiting) return { status: 'waiting', message: WAIT_MSG('awk') };
      const sep = st.val('-F');
      let re = null;
      if (m[1]) { try { re = new RegExp(m[1]); } catch (e) { return UNSUPPORTED('That pattern is not simulated yet.'); } }
      const rows = [], from = [];
      inp.lines.forEach((l, i) => {
        if (re && !re.test(l)) return;
        const f = sep ? l.split(sep.length === 1 && sep !== ',' ? new RegExp(sep.replace(/[.*+?^${}()|[\]\\]/g, '\\$&')) : sep) : l.trim().split(/\s+/);
        rows.push(cols.map(c => c === '$0' ? l : (f[+c.slice(1) - 1] || '')).join(' ')); from.push(i);
      });
      return { status: 'ok', out: rows, from };
    },

    pbcopy(st, stdin) {
      if (!stdin) return { status: 'waiting', message: 'pbcopy copies what is piped into it.' };
      return { status: 'ok', out: [], from: null, sink: `Copied ${plural(stdin.length, 'line')} to the clipboard. Nothing is printed.`, consumesAll: true };
    },
  };

  function redirIn(st) {
    const r = st.redirects.find(x => x.op === '<' && x.word);
    return r ? r.word.value : null;
  }

  function headTail(st, stdin, which) {
    const allowed = which === 'head' ? ['-n'] : ['-n', '-r'];
    const bad = usedOutside(st, allowed);
    if (bad) return UNSUPPORTED(`${bad} is not simulated yet, so the preview stops here.`);
    const files = argVals(st);
    const inp = inputFor(st, stdin, files, redirIn(st));
    if (inp.unsupported) return UNSUPPORTED(inp.unsupported);
    if (inp.error) return { status: 'ok', out: [], err: [inp.error], from: [] };
    if (inp.waiting) return { status: 'waiting', message: WAIT_MSG(which) };
    let nraw = st.val('-n');
    if (nraw != null && PH_ALL.test(nraw)) nraw = phInner(nraw);
    const lines = inp.lines;
    let idx = lines.map((_, i) => i);
    if (which === 'head') {
      if (nraw != null && !/^\d+$/.test(nraw)) return UNSUPPORTED(`The count “${nraw}” is not a number.`);
      const n = nraw == null ? 10 : +nraw;
      idx = idx.slice(0, n);
    } else {
      const rev = st.has('-r');
      if (nraw != null && /^\+\d+$/.test(nraw)) idx = idx.slice(Math.max(0, +nraw.slice(1) - 1));
      else if (nraw != null && !/^\d+$/.test(nraw)) return UNSUPPORTED(`The count “${nraw}” is not a number.`);
      else if (rev && nraw == null) idx = idx.slice();
      else { const n = nraw == null ? 10 : +nraw; idx = n === 0 ? [] : idx.slice(-n); }
      if (rev) idx = idx.slice().reverse();
    }
    return { status: 'ok', out: idx.map(i => lines[i]), from: idx };
  }

  const MUTATING = new Set(['cp', 'mv', 'rm', 'mkdir', 'ln', 'chmod', 'chown', 'tar', 'zip', 'unzip', 'rsync', 'scp', 'git', 'defaults', 'make', 'swift', 'cargo', 'npm', 'brew', 'docker', 'kill', 'diskutil', 'caffeinate', 'ssh', 'ssh-keygen', 'curl', 'open', 'tmux', 'xargs', 'sudo']);
  const READS_BUT_NOT_YET = new Set(['du', 'df', 'ps', 'lsof', 'jq', 'diff', 'mdfind', 'ping']);

  function simulate(parsed) {
    const pipelines = [];
    let current = null;
    parsed.stages.forEach((st, i) => {
      const link = i > 0 ? parsed.links[i - 1] : null;
      if (!current || (link && link.op !== '|')) { current = { stages: [], linkBefore: link && link.op !== '|' ? link.op : null }; pipelines.push(current); }
      current.stages.push(st);
    });
    return pipelines.map(pl => runPipeline(pl, parsed));
  }

  function runPipeline(pl, parsed) {
    const results = [];
    let stdin = null, blocked = null;
    pl.stages.forEach((st, k) => {
      const isLast = k === pl.stages.length - 1;
      const toTerminal = isLast && !st.redirects.some(r => ['>', '>>', '&>', '&>>'].includes(r.op));
      let r;
      if (!st.cmd) r = { status: 'waiting', message: 'Nothing to run here yet.' };
      else if (blocked !== null) r = { status: 'blocked', message: `Waiting on step ${blocked + 1}, which cannot be previewed.` };
      else if (st.prefixes.some(p => p.value === 'sudo')) r = { status: 'skipped', message: 'sudo changes how a command runs with the system, so it is not simulated.' };
      else if (st.cmdIsPlaceholder) r = { status: 'ok', out: ['line one', 'line two', 'line three', 'line four', 'line five', 'line six'], from: null, standIn: true };
      else if (SIM[st.cmd]) r = SIM[st.cmd](st, stdin, { toTerminal });
      else if (MUTATING.has(st.cmd)) r = { status: 'skipped', message: st.cmd === 'git' ? 'git works on a repository, so it is not simulated here. The diagram above shows the effect.' : `${st.cmd} changes things or reaches outside this Mac, so a made-up preview would only be a guess. Nothing is run.` };
      else if (READS_BUT_NOT_YET.has(st.cmd)) r = { status: 'skipped', message: `${st.cmd} is not simulated yet.` };
      else r = { status: 'skipped', message: `${st.cmd} is not simulated in this preview.` };
      r.out = r.out || [];
      r.err = r.err || [];
      r.stage = st;
      if (r.status !== 'ok' && blocked === null) blocked = k;
      stdin = r.status === 'ok' ? r.out : null;
      results.push(r);
    });
    // what each stage drops from the stage before it
    results.forEach((r, k) => {
      if (k === 0 || r.status !== 'ok') return;
      const prev = results[k - 1];
      if (prev.status !== 'ok') return;
      if (r.from && !r.reorders) {
        const kept = new Set(r.from.filter(x => x !== null));
        prev.dropped = prev.out.map((_, i) => !kept.has(i));
      } else if (r.from && r.reorders) {
        const kept = new Set(r.from);
        prev.dropped = prev.out.map((_, i) => !kept.has(i));
      }
    });
    const last = results[results.length - 1];
    const redirect = pl.stages[pl.stages.length - 1].redirects.find(x => ['>', '>>', '&>', '&>>'].includes(x.op) && x.word);
    return { stages: results, linkBefore: pl.linkBefore, last, redirect: redirect ? { op: redirect.op, file: redirect.word.value } : null };
  }

  /* ───────────── Public API ───────────── */

  function explain(text) {
    const parsed = parse(text);
    const idiom = patternFor(parsed);
    return {
      parsed,
      sentence: sentenceFor(parsed),
      idiom,
      notes: notesFor(parsed),
      lens: lensFor(parsed),
      placeholders: Array.from(text.matchAll(/\{\{([^{}]*)\}\}/g)).map(m => ({ name: m[1], start: m.index, end: m.index + m[0].length })),
    };
  }

  /* Toggle a flag of a program inside a command line; used when a flag chip is clicked. */
  function toggleFlag(text, program, entry, subName) {
    const parsed = parse(text);
    const st = parsed.stages.find(s => s.cmd === program && (!subName || (s.sub && s.sub.n[0] === subName)));
    const name = entry.n[0];
    if (!st) {
      const base = text.trim() ? text.trim() + ' | ' : '';
      const sub = subName ? ' ' + subName : '';
      return (text.trim() && parsed.stages.length ? base : '') + program + sub + ' ' + name + (entry.v ? ' {{value}}' : '');
    }
    const used = st.uses.filter(u => u.entry.n.includes(name));
    if (used.length) {
      // remove the first use
      const u = used[0];
      const w = words(text);
      return removeUse(text, st, u);
    }
    // add: after the command (or subcommand) word
    const anchor = st.subWord || st.commandWord;
    const letter = /^-[A-Za-z0-9]$/.test(name) && !entry.v;
    if (letter) {
      const cluster = st.words.find(w => /^-[A-Za-z0-9@]+$/.test(w.raw) && w.start > anchor.end && st.uses.some(u => u.start >= w.start && u.end <= w.end && !u.valueWord && !u.attached) && !st.uses.some(u => u.valueWord && u.start >= w.start && u.start < w.end));
      if (cluster) return text.slice(0, cluster.end) + name.slice(1) + text.slice(cluster.end);
    }
    const ins = ' ' + name + (entry.v ? ' {{value}}' : '');
    return text.slice(0, anchor.end) + ins + text.slice(anchor.end);
  }
  function words(t) { return lex(t).words; }
  function removeUse(text, st, u) {
    // a letter inside a cluster: drop just the letter, and the dash too if it was alone
    const w = st.words.find(x => u.start >= x.start && u.end <= x.end);
    if (w && /^-[A-Za-z0-9@]+$/.test(w.raw) && w.raw.length > 2 && u.end - u.start === 1) {
      return text.slice(0, u.start) + text.slice(u.end);
    }
    let s = u.start, e = u.end;
    while (s > 0 && text[s - 1] === ' ') s--;
    return text.slice(0, s) + text.slice(e);
  }

  return { init, lex, parse, explain, simulate, toggleFlag, fmtDate, TREE, findNode, NOW, bytes, applyMode, chmodLens };
});
