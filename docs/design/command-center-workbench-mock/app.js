(() => {
  'use strict';
  const $ = (s, r = document) => r.querySelector(s);
  const esc = s => String(s).replace(/[&<>"]/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' }[c]));
  const store = {
    get(k) { try { return localStorage.getItem(k); } catch (e) { return null; } },
    set(k, v) { try { localStorage.setItem(k, v); } catch (e) { /* private window */ }  },
  };
  const narrow = () => matchMedia('(max-width: 860px)').matches;

  const CATS = {
    Files: 'ls cp mv rm mkdir ln cat find du df chmod chown tar unzip zip rsync open'.split(' '),
    Text: 'cat head tail wc sort diff grep sed awk jq xargs'.split(' '),
    Git: ['git'],
    Network: 'curl ssh scp ssh-keygen ping rsync lsof'.split(' '),
    System: 'ps kill lsof df du caffeinate diskutil tmux'.split(' '),
    Dev: 'make swift cargo npm brew docker git'.split(' '),
    Mac: 'open defaults pbcopy caffeinate mdfind diskutil'.split(' '),
  };
  const TRIES = [
    'ls -lth | head -3', 'sort names.txt | uniq -c | sort -rn', 'grep -i error server.log | wc -l',
    "find . -name '*.swift' -type f", 'chmod +x notes.txt', 'git reset --soft HEAD~1',
  ];
  const SYN = { delete: ['remove', 'rm'], remove: ['delete', 'rm'], undo: ['reset', 'revert', 'restore'], big: ['large'], large: ['big', 'size'], search: ['find', 'grep'], find: ['search', 'locate'], show: ['print', 'list', 'display'], list: ['show', 'ls'], copy: ['duplicate', 'cp'], rename: ['move', 'mv'], folder: ['directory', 'dir'], directory: ['folder'], kill: ['stop', 'quit'], port: ['listen', 'lsof'] };
  const STOP = new Set('a an the to my all how do i in of on last file files from for with and what is it me'.split(' '));

  let DATA, PROGS = [], BY = {};
  const state = { query: '', mode: 'auto', cat: 'All', selected: 'ls', showAll: false, cmd: TRIES[0], theme: 'auto' };
  let exp = null;
  let hot = null;
  let rowRects = {};

  /* ───────── search ───────── */
  function looksLikeSentence(q) {
    const w = q.trim().split(/\s+/).filter(Boolean);
    if (/[-/.$~*{]/.test(q) || w.length < 2) return false;
    if (w.length >= 3) return true;
    return w.some(x => STOP.has(x.toLowerCase()));
  }
  const resolvedMode = () => (state.mode === 'auto' ? (looksLikeSentence(state.query) ? 'words' : 'letters') : state.mode);
  function fuzzy(q, text) {
    const t = text.toLowerCase(); let j = 0; const idx = [];
    for (const ch of q.toLowerCase()) { if (ch === ' ') continue; j = t.indexOf(ch, j); if (j < 0) return null; idx.push(j); j++; }
    return idx;
  }
  function wordHit(tokens, text) {
    const t = text.toLowerCase();
    return tokens.every(tok => t.includes(tok) || (SYN[tok] || []).some(s => t.includes(s)));
  }
  function matchesFor(p) {
    const q = state.query.trim();
    if (!q) return null;
    const hits = [];
    if (resolvedMode() === 'letters') {
      p.examples.forEach((e, i) => { const idx = fuzzy(q, e.c); if (idx) hits.push({ i, idx }); else if (fuzzy(q, e.d)) hits.push({ i, idx: [] }); });
      return { name: fuzzy(q, p.name), hits };
    }
    const tokens = q.toLowerCase().split(/\s+/).filter(t => !STOP.has(t));
    p.examples.forEach((e, i) => { if (wordHit(tokens, `${p.name} ${p.tags.join(' ')} ${e.d} ${e.c} ${e.i}`)) hits.push({ i, idx: [] }); });
    return { name: null, hits };
  }
  function visiblePrograms() {
    const list = PROGS.filter(p => state.cat === 'All' || (CATS[state.cat] || []).includes(p.name));
    if (!state.query.trim()) return list.map(p => ({ p, m: null }));
    const rows = list.map(p => ({ p, m: matchesFor(p) })).filter(r => r.m && (r.m.name || r.m.hits.length));
    rows.sort((a, b) => (b.m.hits.length - a.m.hits.length) || a.p.name.localeCompare(b.p.name));
    return rows;
  }

  /* ───────── helpers ───────── */
  function runsHTML(text, matched) {
    const parsed = Engine.parse(text);
    const set = matched && matched.length ? new Set(matched) : null;
    return parsed.runs.map(r => {
      const seg = text.slice(r.start, r.end);
      if (!set) return `<span class="k-${r.kind}">${esc(seg)}</span>`;
      let html = '', open = false;
      for (let i = 0; i < seg.length; i++) {
        const on = set.has(r.start + i);
        if (on && !open) { html += '<mark class="m">'; open = true; }
        if (!on && open) { html += '</mark>'; open = false; }
        html += esc(seg[i]);
      }
      if (open) html += '</mark>';
      return `<span class="k-${r.kind}">${html}</span>`;
    }).join('');
  }
  function plainMarked(text, idx) {
    if (!idx || !idx.length) return esc(text);
    const set = new Set(idx);
    let out = '', open = false;
    for (let i = 0; i < text.length; i++) {
      const on = set.has(i);
      if (on && !open) { out += '<mark>'; open = true; }
      if (!on && open) { out += '</mark>'; open = false; }
      out += esc(text[i]);
    }
    return out + (open ? '</mark>' : '');
  }
  const plural = (n, w) => `${n} ${w}${n === 1 ? '' : 's'}`;
  let toastTimer;
  function toast(msg) {
    const t = $('#toast'); t.textContent = msg; t.classList.add('on');
    clearTimeout(toastTimer); toastTimer = setTimeout(() => t.classList.remove('on'), 2300);
  }
  const visibleStages = () => exp.parsed.stages.filter(s => s.words.length || s.redirects.length);

  /* ───────── programs rail ───────── */
  function renderCats() {
    $('#cats').innerHTML = ['All', ...Object.keys(CATS)].map(n => `<button type="button" class="cat" data-cat="${n}" aria-pressed="${state.cat === n}">${n}</button>`).join('');
  }
  function renderPrograms() {
    const rows = visiblePrograms();
    const box = $('#plist');
    if (!rows.length) { box.innerHTML = `<p class="noresult">No program matches “${esc(state.query)}”.<br>Try fewer letters.</p>`; return; }
    const searching = !!state.query.trim();
    let html = searching ? '' : `<div class="heading"><span>Essentials</span><span>${rows.length}</span></div>`;
    html += rows.map(({ p, m }) => `<button class="prow" type="button" data-p="${p.name}" aria-current="${state.selected === p.name}" title="${esc(p.summary)}">
        <span class="nm">${m && m.name ? plainMarked(p.name, m.name) : esc(p.name)}</span>
        <span class="ct">${m && m.hits.length ? m.hits.length : ''}</span></button>`).join('');
    box.innerHTML = html;
    const cur = box.querySelector('[aria-current="true"]');
    if (cur && !narrow()) cur.scrollIntoView({ block: 'nearest' });
  }
  function select(name, keepScroll) {
    state.selected = name; state.showAll = false;
    renderPrograms(); renderPage(); if (!keepScroll) $('#page').scrollTop = 0;
  }

  /* ───────── the program page ───────── */
  const DRAFT_TIP = 'The app has no flag table for this tool yet. This is a draft written for the mock, to be checked against Apple’s manual page.';
  function flagButton(e, subName, spec) {
    const tag = e.t || (spec && spec.t);
    return `<button class="flag" type="button" data-names='${esc(JSON.stringify(e.n))}' data-sub="${subName || ''}" aria-pressed="false" title="Click to add or remove ${esc(e.n[0])} in the workbench">
      <code>${esc(e.x)}</code><span class="d">${esc(e.d)}${tag === 'draft' ? ' <span class="badge" title="' + esc(DRAFT_TIP) + '">draft</span>' : ''}</span></button>`;
  }
  function renderPage() {
    const p = BY[state.selected]; if (!p) return;
    const spec = DATA.specs[p.name];
    const match = matchesFor(p);
    let h = `<div class="p-head"><h1>${esc(p.name)}</h1><p>${esc(p.summary)}</p>`;
    if (p.syntax.length) h += `<div class="syntax">${p.syntax.map(esc).join('\n')}</div>`;
    h += '</div>';
    if (spec) {
      const total = spec.options.length + spec.subcommands.length;
      h += `<section class="sec"><div class="sec-head"><h2>${spec.subcommands.length ? 'Flags and subcommands' : 'Flags'}</h2>
        ${spec.t === 'draft' ? `<span class="badge" title="${esc(DRAFT_TIP)}">draft table</span>` : ''}
        <span class="hint">Click one to add or remove it in the workbench</span>
        ${total > 8 ? '<input class="flt" id="flt" type="search" placeholder="Filter flags" aria-label="Filter flags">' : ''}</div>`;
      if (spec.options.length) h += `<div class="flag-grid">${spec.options.map(e => flagButton(e, '', spec)).join('')}</div>`;
      if (spec.subcommands.length) {
        h += `<div class="subs">${spec.subcommands.map(s => {
          const opts = spec.sopt[s.n[0]] || [];
          const head = `<code>${esc(s.x)}</code><span class="d">${esc(s.d)}</span><button class="use-sub" type="button" data-sub="${esc(s.n[0])}">Use</button>`;
          return opts.length
            ? `<details class="sub" data-sub="${esc(s.n[0])}"><summary>${head}</summary><div class="flag-grid">${opts.map(e => flagButton(e, s.n[0], spec)).join('')}</div></details>`
            : `<div class="sub"><div class="subhead">${head}</div></div>`;
        }).join('')}</div>`;
      }
      h += '</section>';
    }
    const card = (e, i, idx) => `<article class="card" data-i="${i}" tabindex="0">
      <div class="card-d">${esc(e.d)}</div>
      <div class="card-c"><code>${runsHTML(e.c, idx)}</code>
      <div class="card-a"><button class="btn primary" type="button" data-act="build">Build</button><button class="btn" type="button" data-act="insert">Insert</button><button class="btn" type="button" data-act="copy">Copy</button></div></div></article>`;
    h += '<section class="sec" id="examples">';
    const hasHits = match && match.hits.length > 0;
    if (hasHits) {
      h += `<div class="sec-head"><h2>Matches</h2><span class="hint">${plural(match.hits.length, 'recipe')} for “${esc(state.query.trim())}”</span></div><div class="cards">${match.hits.map(x => card(p.examples[x.i], x.i, x.idx)).join('')}</div>`;
      if (!state.showAll && p.examples.length > match.hits.length) h += `<button class="btn more" type="button" id="showAll">Show all ${p.examples.length} examples</button>`;
    }
    if (!hasHits || state.showAll) {
      h += `<div class="sec-head"><h2>${hasHits ? 'All examples' : 'Examples'}</h2><span class="hint">${p.examples.length} recipes written for the Mac’s versions of these tools</span></div>`;
      let section = null, cards = '';
      const flush = () => { if (cards) h += `<div class="cards">${cards}</div>`; cards = ''; };
      p.examples.forEach((e, i) => {
        if (e.s !== section) { flush(); section = e.s; if (section) h += `<h3 class="ex-h">${esc(section)}</h3>`; }
        cards += card(e, i, null);
      });
      flush();
    }
    h += '</section>';
    $('#page').innerHTML = h;
    syncActive();
  }

  /* what in the page is already in the workbench */
  function syncActive() {
    const p = BY[state.selected];
    if (!p || !exp) return;
    const stage = exp.parsed.stages.find(s => s.cmd === p.name);
    const used = new Set(); let sub = null;
    if (stage) { stage.uses.forEach(u => u.entry.n.forEach(n => used.add(n))); sub = stage.sub ? stage.sub.n[0] : null; }
    document.querySelectorAll('#page .flag').forEach(b => {
      const names = JSON.parse(b.dataset.names);
      const on = !!stage && names.some(n => used.has(n)) && (!b.dataset.sub || b.dataset.sub === sub);
      b.setAttribute('aria-pressed', on);
    });
    document.querySelectorAll('#page details.sub').forEach(d => { if (stage && sub === d.dataset.sub) d.open = true; });
    const norm = s => s.replace(/\s+/g, ' ').trim();
    const cur = norm($('#cmd').value);
    document.querySelectorAll('#page .card').forEach(c => {
      const e = p.examples[+c.dataset.i];
      c.classList.toggle('active', !!e && norm(e.c) === cur);
    });
  }

  /* ───────── the workbench ───────── */
  const cmd = () => $('#cmd');
  function setCommand(text, opts = {}) {
    cmd().value = text; state.cmd = text;
    $('#fills').innerHTML = '';
    update();
    if (opts.focus) { cmd().focus(); cmd().setSelectionRange(text.length, text.length); }
  }
  function openDock() { if ($('#dock').classList.contains('collapsed')) toggleDock(false); }

  function update() {
    state.cmd = cmd().value;
    exp = Engine.explain(state.cmd);
    renderEditor();
    renderFills();
    renderBlueprint();
    renderPreview();
    drawMarks();
    syncActive();
  }

  function renderEditor() {
    const text = cmd().value;
    const hl = $('#hl');
    hl.innerHTML = exp.parsed.runs.map(r => `<span class="k-${r.kind}" data-s="${r.start}" data-e="${r.end}">${esc(text.slice(r.start, r.end))}</span>`).join('') + '​';
    const ta = cmd();
    ta.style.height = '24px';
    ta.style.height = Math.max(24, hl.scrollHeight) + 'px';
  }

  function rangeRects(start, end) {
    const ed = $('#editor').getBoundingClientRect();
    const rects = [];
    $('#hl').querySelectorAll('span[data-s]').forEach(sp => {
      const s = +sp.dataset.s, e = +sp.dataset.e;
      const a = Math.max(s, start), b = Math.min(e, end);
      if (b <= a || !sp.firstChild) return;
      const r = document.createRange();
      r.setStart(sp.firstChild, a - s); r.setEnd(sp.firstChild, b - s);
      for (const q of r.getClientRects()) if (q.width > 0) rects.push({ left: q.left - ed.left, top: q.top - ed.top, width: q.width, height: q.height });
    });
    rects.sort((a, b) => a.top - b.top || a.left - b.left);
    const merged = [];
    rects.forEach(r => {
      const last = merged[merged.length - 1];
      if (last && Math.abs(last.top - r.top) < 3 && r.left - (last.left + last.width) < 2) last.width = r.left + r.width - last.left;
      else merged.push(Object.assign({}, r));
    });
    return merged;
  }
  function stageRange(st) {
    const all = [...st.words, ...st.redirects.map(r => ({ start: r.start, end: r.end }))];
    return all.length ? [Math.min(...all.map(w => w.start)), Math.max(...all.map(w => w.end))] : null;
  }
  function drawMarks() {
    const box = $('#marks'); box.innerHTML = ''; rowRects = {};
    if (!exp) return;
    const vis = visibleStages();
    vis.forEach((st, k) => {
      const r = stageRange(st);
      if (!r) return;
      const isHot = hot && hot.stage === k;
      rangeRects(r[0], r[1]).forEach((q, n) => {
        const bar = document.createElement('div');
        bar.className = 'bar' + (isHot ? ' hot' : '');
        bar.style.cssText = `left:${q.left}px;top:${q.top + q.height + 1}px;width:${q.width}px`;
        box.appendChild(bar);
        if (n === 0 && vis.length > 1) {
          const num = document.createElement('span');
          num.className = 'bnum' + (isHot ? ' hot' : '');
          num.textContent = k + 1;
          num.style.cssText = `left:${q.left}px;top:${q.top + q.height + 3}px`;
          box.appendChild(num);
        }
      });
      st.rows.forEach(row => { rowRects[row.id] = rangeRects(row.start, row.end); });
    });
    if (hot && hot.row && rowRects[hot.row]) rowRects[hot.row].forEach(q => {
      const m = document.createElement('div'); m.className = 'mk';
      m.style.cssText = `left:${q.left - 2}px;top:${q.top}px;width:${q.width + 4}px;height:${q.height}px`;
      box.appendChild(m);
    });
  }
  function setHot(next) {
    const same = (hot && next && hot.row === next.row && hot.stage === next.stage) || (!hot && !next);
    if (same) return;
    hot = next;
    document.querySelectorAll('#stages .row').forEach(r => r.classList.toggle('hot', !!hot && hot.row === r.dataset.id));
    document.querySelectorAll('#stages .stage').forEach(s => s.classList.toggle('hot', !!hot && hot.stage === +s.dataset.k));
    drawMarks();
  }

  /* fill-in chips for {{placeholders}} */
  const FILES = ['notes.txt', 'names.txt', 'server.log', 'data.csv', 'readme.md', 'src'];
  function suggestionsFor(name) {
    if (/^\d+$/.test(name)) return ['3', '5', '10', '20'];
    if (/file|path|name|\.\w+$/i.test(name)) return FILES;
    if (/folder|dir/i.test(name)) return ['.', 'src', 'photos'];
    if (/text|pattern|query|string/i.test(name)) return ['error', 'warn', 'TODO'];
    if (/branch/i.test(name)) return ['main', 'dev'];
    if (/url/i.test(name)) return ['https://example.com'];
    if (/count|number|^n$/i.test(name)) return ['3', '5', '10'];
    return [];
  }
  function renderFills() {
    const box = $('#fills');
    if (box.querySelector('.fillbox')) return;
    const phs = exp.placeholders;
    box.innerHTML = phs.length
      ? '<span class="lbl">Fill in</span>' + phs.map((p, i) => `<button class="fillchip" type="button" data-i="${i}" title="Click to give ${esc(p.name)} a value">{{${esc(p.name)}}}</button>`).join('')
      : '';
  }
  function openFill(i) {
    const ph = exp.placeholders[i]; if (!ph) return;
    const box = $('#fills');
    box.innerHTML = `<span class="lbl">Fill in</span><span class="fillbox"><code class="k-placeholder">{{${esc(ph.name)}}}</code>
      <input id="fillInput" type="text" aria-label="Value for ${esc(ph.name)}" placeholder="value">
      ${suggestionsFor(ph.name).map(s => `<button class="sg" type="button" data-v="${esc(s)}">${esc(s)}</button>`).join('')}
      <button class="btn" type="button" id="fillCancel">Cancel</button></span>`;
    const inp = $('#fillInput'); inp.focus();
    const close = () => { box.innerHTML = ''; renderFills(); };
    const apply = v => {
      if (v === '') return;
      const t = cmd().value;
      const cur = Engine.explain(t).placeholders[i]; if (!cur) return close();
      const before = t.slice(0, cur.start);
      const inQuote = (before.match(/"/g) || []).length % 2 === 1 || (before.match(/'/g) || []).length % 2 === 1;
      const val = !inQuote && /\s/.test(v) ? `'${v}'` : v;
      box.innerHTML = '';
      setCommand(before + val + t.slice(cur.end));
    };
    inp.addEventListener('keydown', e => { if (e.key === 'Enter') { e.preventDefault(); apply(inp.value.trim()); } if (e.key === 'Escape') { close(); cmd().focus(); } });
    box.querySelectorAll('.sg').forEach(b => b.addEventListener('click', () => apply(b.dataset.v)));
    $('#fillCancel').addEventListener('click', close);
  }

  /* blueprint */
  const TOKCLASS = { command: 'k-command', prefix: 'k-command', sub: 'k-plain', flag: 'k-flag', arg: 'k-plain', redirect: 'k-op', assign: 'k-variable', unknown: 'k-flag k-unknown' };
  const LINKTEXT = (op, k) => ({
    '|': `step ${k} prints, step ${k + 1} reads it`, '&&': `step ${k + 1} runs only if step ${k} worked`,
    '||': `step ${k + 1} runs only if step ${k} failed`, ';': `then step ${k + 1}, whatever happened`, '&': `step ${k} runs in the background`,
  }[op] || '');
  function renderBlueprint() {
    const text = cmd().value;
    $('#sentence').textContent = exp.sentence || (text.trim() ? '' : 'Type a command and it is explained here, one piece at a time.');
    const idiom = $('#idiom'); idiom.hidden = !exp.idiom; idiom.textContent = exp.idiom || '';
    const stages = visibleStages();
    const multi = stages.length > 1;
    $('#stages').innerHTML = stages.map((st, k) => {
      const link = k > 0 ? exp.parsed.links[st.index - 1] : null;
      const pipeHTML = k > 0 ? `<div class="pipe"><span><b>${esc(link ? link.op : '|')}</b> ${LINKTEXT(link ? link.op : '|', k)}</span></div>` : '';
      const r = stageRange(st);
      const src = r ? text.slice(r[0], r[1]) : '';
      const rows = st.rows.map(row => {
        const val = row.kind === 'flag' && row.value != null && !row.shorthand ? `<span class="val">${esc(row.value)}</span>` : '';
        const tag = row.tag === 'draft' ? `<span class="badge" title="${esc(DRAFT_TIP)}">draft</span>` : row.tag === 'extra' ? '<span class="badge" title="Not an Essentials page. Added to the mock because pipelines use it.">added</span>' : '';
        const cls = row.kind === 'arg' && row.placeholder != null ? 'k-placeholder' : (row.kind === 'arg' && /^["']/.test(row.text) ? 'k-string' : TOKCLASS[row.kind]);
        const label = esc(row.label) + (row.kind === 'flag' && row.missingValue ? ' <span class="val">needs a value</span>' : '');
        return `<li class="row ${row.unknownTool || row.kind === 'unknown' ? 'muted' : ''}" tabindex="0" data-id="${row.id}" data-stage="${k}"><span class="tok ${cls}">${esc(row.text)}</span><span class="lab">${label}${val}${tag}</span></li>`;
      }).join('');
      return `${pipeHTML}<article class="stage" data-k="${k}"><header>${multi ? `<span class="num">${k + 1}</span>` : ''}<code class="stage-cmd">${runsHTML(src)}</code></header><ul class="rows">${rows}</ul></article>`;
    }).join('');
    $('#notes').innerHTML = exp.notes.map(n => `<li class="note ${n.level}"><b>${{ danger: 'Careful', warn: 'Heads up', info: 'Note' }[n.level]}</b><span>${esc(n.text)}</span></li>`).join('');
  }

  /* preview */
  function renderPreview() {
    const box = $('#preview');
    $('#src').textContent = exp.lens ? 'Diagram · sample repository' : (exp.parsed.stages.some(s => s.cmd) ? 'Made-up folder · ~/projects/atlas' : '');
    if (exp.lens) { box.dataset.shape = ''; box.innerHTML = lensHTML(exp.lens); return; }
    const sim = Engine.simulate(exp.parsed).filter(pl => pl.stages.some(r => r.stage.cmd));
    if (!sim.length) { box.dataset.shape = ''; box.innerHTML = '<p class="empty">Type a command to see what it would print on a made-up folder. Nothing is run.</p>'; return; }
    const shape = sim.map(pl => pl.stages.map(r => r.stage.index).join(',')).join('|');
    if (box.dataset.shape !== shape) {
      box.dataset.shape = shape;
      box.innerHTML = sim.map((pl, pi) => `<div class="pipeline">${pl.linkBefore ? `<p class="then">${{ '&&': 'then, if that worked', '||': 'then, if that failed', ';': 'then', '&': 'meanwhile' }[pl.linkBefore] || 'then'}</p>` : ''}<div class="flow">${pl.stages.map((r, k) => `<div class="panel${k === pl.stages.length - 1 ? ' final' : ''}"><div class="ph"></div><div class="pb"></div><div class="pf" hidden></div></div>`).join('')}</div></div>`).join('');
    }
    const flows = box.querySelectorAll('.pipeline');
    const text = cmd().value;
    sim.forEach((pl, pi) => {
      const panels = flows[pi].querySelectorAll('.panel');
      pl.stages.forEach((r, k) => {
        const panel = panels[k], st = r.stage;
        const r0 = stageRange(st);
        const src = r0 ? text.slice(r0[0], r0[1]) : '';
        const many = pl.stages.length > 1;
        const count = r.status === 'ok' ? plural(r.out.length + r.err.length, 'line') : '';
        panel.querySelector('.ph').innerHTML = `${many ? `<span class="num">${k + 1}</span>` : ''}<code title="${esc(src)}">${esc(src)}</code><span class="cnt">${count}</span>`;
        const pb = panel.querySelector('.pb');
        const last = k === pl.stages.length - 1;
        if (r.status !== 'ok') {
          pb.innerHTML = `<div class="msg">${esc(r.message || '')}</div>`; pb.dataset.msg = '1';
        } else {
          if (pb.dataset.msg) { pb.innerHTML = ''; delete pb.dataset.msg; }
          const lines = r.out.map((t, i) => ({ t, dropped: !!(r.dropped && r.dropped[i]) })).concat(r.err.map(t => ({ t, err: true })));
          if (!lines.length) lines.push({ t: r.sink || '(no output)', none: true });
          reconcile(pb, lines);
          const old = pb.querySelector('.caret'); if (old) old.remove();
          if (last && !pl.redirect && !lines[0].none) pb.insertAdjacentHTML('beforeend', '<span class="caret" aria-hidden="true"></span>');
        }
        let foot = '';
        const next = pl.stages[k + 1];
        if (r.status === 'ok' && r.note) foot = esc(r.note);
        if (r.status === 'ok' && next && next.status === 'ok') {
          const total = r.out.length, dropped = r.dropped ? r.dropped.filter(Boolean).length : 0, nm = esc(next.stage.cmd);
          if (next.reorders) foot = `<b>${nm}</b> reorders these${dropped ? ` and drops ${dropped}` : ''}`;
          else if (next.consumesAll) foot = `<b>${nm}</b> reads all ${plural(total, 'line')}`;
          else if (r.dropped) foot = `<b>${nm}</b> keeps ${total - dropped} of ${total}`;
          else foot = `<b>${nm}</b> reshapes each line`;
        }
        if (pl.redirect && last && r.status === 'ok') foot = `Written to <b>${esc(pl.redirect.file)}</b>${pl.redirect.op.includes('>>') ? ' (added to the end)' : ' (replacing what is there)'}. Nothing prints.`;
        const pf = panel.querySelector('.pf'); pf.hidden = !foot; pf.innerHTML = foot;
      });
    });
    fitFlows();
  }
  /* side by side while every panel fits at its natural width; otherwise stack top to bottom */
  function fitFlows() {
    document.querySelectorAll('#preview .flow').forEach(f => {
      f.classList.remove('stack');
      if (f.scrollWidth > f.clientWidth + 1) f.classList.add('stack');
    });
  }
  function reconcile(pb, lines) {
    const existing = new Map();
    pb.querySelectorAll('.ln').forEach(n => existing.set(n.dataset.key, n));
    const seen = new Map();
    const next = lines.map(l => {
      const nth = seen.get(l.t) || 0; seen.set(l.t, nth + 1);
      const key = l.t + '\u0001' + nth;
      let node = existing.get(key);
      if (!node) { node = document.createElement('div'); node.dataset.key = key; node.className = 'ln enter'; node.textContent = l.t; }
      else node.classList.remove('enter');
      node.classList.toggle('dropped', !!l.dropped); node.classList.toggle('err', !!l.err); node.classList.toggle('none', !!l.none);
      return node;
    });
    const keep = new Set(next);
    pb.querySelectorAll('.ln').forEach(n => { if (!keep.has(n)) n.remove(); });
    next.forEach((n, i) => { if (pb.children[i] !== n) pb.insertBefore(n, pb.children[i] || null); });
  }

  /* lenses */
  function lensHTML(l) {
    if (l.type === 'chmod') {
      const names = ['r', 'w', 'x'], who = ['owner', 'group', 'everyone else'], can = ['can read', 'can change', 'can run'];
      const grp = (bits, cmp) => [0, 1, 2].map(g => `<div class="bits">${[0, 1, 2].map(k => {
        const i = g * 3 + k, ch = cmp && cmp[i] !== bits[i];
        return `<span class="bit${bits[i] ? ' on' : ''}${ch ? ' ch' : ''}" title="${who[g]} ${can[k]}">${names[k]}</span>`;
      }).join('')}</div>`).join('');
      const where = l.known ? esc(l.file) : (l.file ? `${esc(l.file)} (not in the made-up folder, so this starts from rw-r--r--)` : 'no file named yet');
      return `<div class="lens">
        <div class="bitsrow"><span></span><span class="h">owner</span><span class="h">group</span><span class="h">everyone else</span>
          <span class="rl">Now</span>${grp(l.before)}
          <span class="rl" style="color:var(--accent-ink);font-weight:600">After</span>${grp(l.after, l.before)}</div>
        <div class="oct"><span><code>${l.beforeStr}</code> → <b>${l.afterStr}</b></span><span>octal <b>${l.octal}</b></span><span>${where}</span></div>
        <p class="legend"><span><b>r</b> read</span><span><b>w</b> change</span><span><b>x</b> ${l.isDir ? 'open a folder' : 'run as a program'}</span></p>
        ${l.same ? '<p class="msg" style="padding:0">This file already has those permissions, so nothing changes.</p>' : ''}
      </div>`;
    }
    return l.type === 'git-reset' ? gitLens(l) : '';
  }
  const COMMITS = [{ m: 'start', files: ['readme.md'] }, { m: 'parser', files: ['parser.swift'] }, { m: 'fix tests', files: ['tests.swift'] }, { m: 'tweak ui', files: ['ui.swift'] }];
  function gitLens(l) {
    const staged0 = ['theme.swift'], work0 = ['notes.md'];
    const n = Math.min(l.back, COMMITS.length - 1);
    const undone = COMMITS.slice(COMMITS.length - n).flatMap(c => c.files);
    let st1 = staged0.slice(), wk1 = work0.slice(), lost = [];
    if (l.mode === 'soft') st1 = [...undone, ...staged0];
    else if (l.mode === 'mixed') { st1 = []; wk1 = [...undone, ...staged0, ...work0]; }
    else { st1 = []; wk1 = []; lost = [...staged0, ...work0]; }
    const chain = (headIdx, ghostFrom) => `<div class="chain">${COMMITS.map((c, i) => `<div class="cm${i === headIdx ? ' head' : ''}${ghostFrom != null && i >= ghostFrom ? ' ghost' : ''}${i === COMMITS.length - 1 ? ' last' : ''}">${i === headIdx ? '<span class="headtag">HEAD</span>' : ''}<i></i><span>${c.m}</span></div>`).join('')}</div>`;
    const files = (arr, cls, empty) => `<div class="files">${arr.length ? arr.map(f => `<span class="fl ${cls || ''}">${esc(f)}</span>`).join('') : `<span class="fl none">${empty}</span>`}</div>`;
    const before = `<div class="lanes"><div class="lane"><h4>Commits</h4>${chain(COMMITS.length - 1, null)}</div><div class="lane"><h4>Staged</h4>${files(staged0, '', 'nothing')}</div><div class="lane"><h4>Working copy</h4>${files(work0, '', 'clean')}</div></div>`;
    const headAfter = COMMITS.length - 1 - n;
    const moved = l.mode === 'soft' ? 'new' : (l.mode === 'mixed' ? 'new' : '');
    const after = `<div class="lanes"><div class="lane"><h4>Commits</h4>${chain(headAfter, n ? headAfter + 1 : null)}${n ? `<p class="arrowline">${plural(n, 'commit')} set aside, not deleted. They stay reachable through the reflog for a while.</p>` : ''}</div>
      <div class="lane"><h4>Staged</h4>${files(st1, moved, 'nothing')}</div>
      <div class="lane"><h4>Working copy</h4>${lost.length ? files(lost, 'lost', '') : files(wk1, moved, 'clean')}</div></div>`;
    let note = '';
    if (l.fileReset) note = 'With a file name, git reset only unstages that file. The diagram shows the commit form.';
    else if (n === 0 && l.mode === 'soft') note = 'Resetting to HEAD with --soft changes nothing.';
    else if (n === 0 && l.mode === 'mixed') note = 'Resetting to HEAD with the default mode unstages everything and leaves your files as they are.';
    return `<div class="lens"><div><p class="state-t">Before: a sample repository</p>${before}</div><div><p class="state-t after">After <code>git reset --${l.mode} ${esc(l.target)}</code></p>${after}</div>
      ${note ? `<p class="msg" style="padding:0">${note}</p>` : ''}
      <p class="legend"><span>Green: changes now sitting here</span><span>Red, struck: thrown away</span></p></div>`;
  }

  /* ───────── actions ───────── */
  function toggleDock(collapse) {
    const d = $('#dock'); const c = collapse === undefined ? !d.classList.contains('collapsed') : collapse;
    d.classList.toggle('collapsed', c); $('#dockToggle').setAttribute('aria-expanded', String(!c));
    store.set('wb.collapsed', c ? '1' : '0');
    if (!c) requestAnimationFrame(() => { renderEditor(); drawMarks(); });
  }
  function copyText(text) {
    const done = () => toast('Copied');
    if (navigator.clipboard && navigator.clipboard.writeText) navigator.clipboard.writeText(text).then(done, () => fallbackCopy(text));
    else fallbackCopy(text);
  }
  function fallbackCopy(text) {
    const ta = document.createElement('textarea'); ta.value = text; ta.style.cssText = 'position:fixed;opacity:0'; document.body.appendChild(ta); ta.select();
    try { document.execCommand('copy'); toast('Copied'); } catch (e) { toast('Select the command and copy it'); }
    ta.remove();
  }
  const insertIntoComposer = text => toast(text.trim() ? 'Placed in the composer. Press Return there to run it.' : 'Nothing to insert yet');

  const THEME_ICON = {
    auto: '<svg width="16" height="16" viewBox="0 0 16 16" fill="none" stroke="currentColor" stroke-width="1.5"><circle cx="8" cy="8" r="5.5"/><path d="M8 2.5a5.5 5.5 0 0 1 0 11z" fill="currentColor"/></svg>',
    light: '<svg width="16" height="16" viewBox="0 0 16 16" fill="none" stroke="currentColor" stroke-width="1.5" stroke-linecap="round"><circle cx="8" cy="8" r="3"/><path d="M8 1.5v1.6M8 12.9v1.6M1.5 8h1.6M12.9 8h1.6M3.4 3.4l1.1 1.1M11.5 11.5l1.1 1.1M3.4 12.6l1.1-1.1M11.5 4.5l1.1-1.1"/></svg>',
    dark: '<svg width="16" height="16" viewBox="0 0 16 16" fill="none" stroke="currentColor" stroke-width="1.5" stroke-linejoin="round"><path d="M13 9.6A5.5 5.5 0 0 1 6.4 3a5.5 5.5 0 1 0 6.6 6.6z"/></svg>',
  };
  function setTheme(t) {
    state.theme = t; store.set('wb.theme', t);
    const root = document.documentElement;
    if (t === 'auto') root.removeAttribute('data-theme'); else root.setAttribute('data-theme', t);
    const label = { auto: 'Theme: automatic', light: 'Theme: light', dark: 'Theme: dark' }[t];
    const b = $('#theme'); b.title = label; b.setAttribute('aria-label', label); b.innerHTML = THEME_ICON[t];
  }
  function modeLabel() {
    const q = state.query.trim();
    $('#modeLabel').textContent = state.mode === 'auto' ? (q ? `Auto · ${resolvedMode()}` : 'Auto') : (state.mode === 'words' ? 'Words' : 'Letters');
  }

  /* ───────── wiring ───────── */
  function onSearchInput() {
    const q = $('#q');
    state.query = q.value; state.showAll = false; $('#clear').hidden = !q.value; modeLabel();
    const rows = visiblePrograms();
    if (rows.length && !rows.some(r => r.p.name === state.selected)) state.selected = rows[0].p.name;
    renderPrograms(); renderPage();
  }
  function wire() {
    const q = $('#q');
    q.addEventListener('input', onSearchInput);
    q.addEventListener('keydown', e => {
      const rows = visiblePrograms(); const i = rows.findIndex(r => r.p.name === state.selected);
      if (e.key === 'ArrowDown' && rows.length) { e.preventDefault(); select(rows[Math.min(rows.length - 1, i + 1)].p.name); }
      else if (e.key === 'ArrowUp' && rows.length) { e.preventDefault(); select(rows[Math.max(0, i - 1)].p.name); }
      else if (e.key === 'Escape' && q.value) { q.value = ''; onSearchInput(); }
      else if (e.key === 'Enter') {
        const p = BY[state.selected]; const m = p && matchesFor(p);
        if (m && m.hits.length) { openDock(); setCommand(p.examples[m.hits[0].i].c, { focus: true }); }
      }
    });
    $('#clear').addEventListener('click', () => { q.value = ''; onSearchInput(); q.focus(); });
    $('#mode').addEventListener('click', () => { state.mode = { auto: 'letters', letters: 'words', words: 'auto' }[state.mode]; onSearchInput(); });
    $('#cats').addEventListener('click', e => {
      const b = e.target.closest('.cat'); if (!b) return;
      state.cat = b.dataset.cat; renderCats();
      const rows = visiblePrograms();
      if (rows.length && !rows.some(r => r.p.name === state.selected)) select(rows[0].p.name); else renderPrograms();
    });
    $('#plist').addEventListener('click', e => { const b = e.target.closest('.prow'); if (b) select(b.dataset.p); });
    $('#theme').addEventListener('click', () => { setTheme({ auto: 'light', light: 'dark', dark: 'auto' }[state.theme]); requestAnimationFrame(() => { renderEditor(); drawMarks(); }); });

    const page = $('#page');
    page.addEventListener('click', e => {
      const flag = e.target.closest('.flag');
      if (flag) {
        const p = BY[state.selected], spec = DATA.specs[p.name];
        const names = JSON.parse(flag.dataset.names), sub = flag.dataset.sub || null;
        const entry = (sub ? (spec.sopt[sub] || []) : spec.options).find(x => x.n[0] === names[0]);
        if (entry) { openDock(); setCommand(Engine.toggleFlag(cmd().value, p.name, entry, sub)); }
        return;
      }
      const use = e.target.closest('.use-sub');
      if (use) {
        e.preventDefault(); e.stopPropagation();
        const p = BY[state.selected]; const text = cmd().value;
        const st = Engine.parse(text).stages.find(s => s.cmd === p.name);
        openDock();
        if (!st) setCommand(`${p.name} ${use.dataset.sub}`, { focus: true });
        else if (st.subWord) setCommand(text.slice(0, st.subWord.start) + use.dataset.sub + text.slice(st.subWord.end), { focus: true });
        else setCommand(text.slice(0, st.commandWord.end) + ' ' + use.dataset.sub + text.slice(st.commandWord.end), { focus: true });
        return;
      }
      if (e.target.id === 'showAll') { state.showAll = true; renderPage(); return; }
      const card = e.target.closest('.card');
      if (card) {
        const ex = BY[state.selected].examples[+card.dataset.i]; const act = e.target.closest('[data-act]');
        if (act && act.dataset.act === 'copy') copyText(ex.c);
        else if (act && act.dataset.act === 'insert') insertIntoComposer(ex.c);
        else { openDock(); setCommand(ex.c, { focus: !narrow() }); }
      }
    });
    page.addEventListener('input', e => {
      if (e.target.id !== 'flt') return;
      const v = e.target.value.trim().toLowerCase();
      page.querySelectorAll('.flag').forEach(b => { b.hidden = !!v && !b.textContent.toLowerCase().includes(v); });
      page.querySelectorAll('.sub').forEach(s => {
        const flagShown = [...s.querySelectorAll('.flag')].some(b => !b.hidden);
        const headHit = ((s.querySelector('summary') || s.querySelector('.subhead')) || s).textContent.toLowerCase().includes(v);
        s.hidden = !!v && !flagShown && !headHit;
        if (v && flagShown && s.tagName === 'DETAILS') s.open = true;
      });
    });
    page.addEventListener('keydown', e => {
      if (e.key === 'Enter' && e.target.classList && e.target.classList.contains('card')) { openDock(); setCommand(BY[state.selected].examples[+e.target.dataset.i].c, { focus: true }); }
    });

    cmd().addEventListener('input', update);
    cmd().addEventListener('keydown', e => { if (e.key === 'Enter') { e.preventDefault(); insertIntoComposer(cmd().value); } });
    window.addEventListener('resize', () => { renderEditor(); drawMarks(); fitFlows(); });
    $('#copy').addEventListener('click', () => copyText(cmd().value));
    $('#insert').addEventListener('click', () => insertIntoComposer(cmd().value));
    $('#dockToggle').addEventListener('click', () => toggleDock());
    $('#fills').addEventListener('click', e => { const c = e.target.closest('.fillchip'); if (c) openFill(+c.dataset.i); });
    $('#tries').addEventListener('click', e => {
      const b = e.target.closest('.try'); if (!b) return;
      openDock(); setCommand(b.dataset.c, { focus: !narrow() });
      const first = Engine.parse(b.dataset.c).stages[0].cmd;
      if (BY[first] && !state.query) select(first, true);
    });

    // hover linking: blueprint rows <-> editor
    const stages = $('#stages');
    const rowHot = r => setHot({ row: r.dataset.id, stage: +r.dataset.stage });
    stages.addEventListener('mouseover', e => {
      const r = e.target.closest('.row');
      if (r) rowHot(r); else { const s = e.target.closest('.stage'); if (s) setHot({ row: null, stage: +s.dataset.k }); }
    });
    stages.addEventListener('mouseleave', () => setHot(null));
    stages.addEventListener('focusin', e => { const r = e.target.closest('.row'); if (r) rowHot(r); });
    stages.addEventListener('focusout', () => setHot(null));
    $('#editor').addEventListener('mousemove', e => {
      const ed = $('#editor').getBoundingClientRect(); const x = e.clientX - ed.left, y = e.clientY - ed.top;
      const found = Object.keys(rowRects).find(id => rowRects[id].some(q => x >= q.left - 1 && x <= q.left + q.width + 1 && y >= q.top && y <= q.top + q.height));
      if (!found) return setHot(null);
      const stageIndex = +found.slice(1, found.indexOf('r'));
      setHot({ row: found, stage: visibleStages().findIndex(s => s.index === stageIndex) });
    });
    $('#editor').addEventListener('mouseleave', () => setHot(null));

    // dock resize
    const grip = $('#grip'); let drag = null;
    const setH = h => { const v = Math.max(200, Math.min(Math.round(window.innerHeight * 0.8), Math.round(h))); $('#dock').style.setProperty('--dock-h', v + 'px'); store.set('wb.h', String(v)); requestAnimationFrame(drawMarks); };
    grip.addEventListener('pointerdown', e => { drag = { y: e.clientY, h: $('#dock').getBoundingClientRect().height }; grip.setPointerCapture(e.pointerId); });
    grip.addEventListener('pointermove', e => { if (drag) setH(drag.h + (drag.y - e.clientY)); });
    grip.addEventListener('pointerup', () => { drag = null; });
    grip.addEventListener('keydown', e => {
      const h = $('#dock').getBoundingClientRect().height;
      if (e.key === 'ArrowUp') { e.preventDefault(); setH(h + 24); }
      if (e.key === 'ArrowDown') { e.preventDefault(); setH(h - 24); }
    });
    document.addEventListener('keydown', e => { if (e.key === '/' && !/INPUT|TEXTAREA/.test(document.activeElement.tagName)) { e.preventDefault(); q.focus(); } });
  }

  async function boot() {
    let data;
    try { const res = await fetch('data.json'); if (!res.ok) throw new Error(res.status); data = await res.json(); }
    catch (err) { $('#page').innerHTML = '<p class="loading">The Command Center data could not be loaded. Reload the page to try again.</p>'; return; }
    DATA = data; Engine.init(DATA);
    PROGS = DATA.programs.map(p => ({ name: p.name, summary: p.summary, syntax: p.syntax, tags: p.tags, examples: p.examples }));
    PROGS.sort((a, b) => a.name.localeCompare(b.name)); PROGS.forEach(p => { BY[p.name] = p; });
    $('#tries').insertAdjacentHTML('beforeend', TRIES.map(t => `<button class="try" type="button" data-c="${esc(t)}">${esc(t)}</button>`).join(''));
    setTheme(store.get('wb.theme') || 'auto');
    const h = parseInt(store.get('wb.h'), 10); if (h) $('#dock').style.setProperty('--dock-h', Math.min(h, Math.round(window.innerHeight * 0.8)) + 'px');
    if (store.get('wb.collapsed') === '1') { $('#dock').classList.add('collapsed'); $('#dockToggle').setAttribute('aria-expanded', 'false'); }
    renderCats(); wire();
    cmd().value = state.cmd;
    renderPrograms(); renderPage(); update();
    if (document.fonts && document.fonts.ready) document.fonts.ready.then(() => { renderEditor(); drawMarks(); });
  }
  boot();
})();
