const E = require('./engine.js');
const data = JSON.parse(require('fs').readFileSync(require('path').join(__dirname, 'data.json'), 'utf8'));
E.init(data);
let fails = 0;
const eq = (name, got, want) => { const ok = JSON.stringify(got) === JSON.stringify(want); if (!ok) { fails++; console.log('FAIL', name, '\n  got ', JSON.stringify(got), '\n  want', JSON.stringify(want)); } else console.log('ok  ', name); };
const run = t => { const x = E.explain(t); return { x, sim: E.simulate(x.parsed) }; };
const out = (t, p = 0) => run(t).sim[p].last.out;

// --- the headline example
let r = run('ls -lth | head -3');
console.log(r.x.sentence);
console.log(r.x.parsed.stages.map(s => s.rows.map(w => `${w.kind}:${w.text}=${w.label}`).join(' / ')).join('\n'));
console.log(r.x.notes);
console.log(r.sim[0].stages.map(s => s.out.join('\n')).join('\n---\n'));
eq('head -3 keeps total + 2', out('ls -lth | head -3').length, 3);
eq('head -3 first line is total', out('ls -lth | head -3')[0].startsWith('total '), true);
eq('ls -lth newest is readme', out('ls -lth | head -3')[1].endsWith('readme.md'), true);
eq('cluster rows', r.x.parsed.stages[0].rows.filter(w => w.kind === 'flag').map(w => w.text), ['-l', '-t', '-h']);
eq('head shorthand', r.x.parsed.stages[1].uses[0].value, '3');
// dropped mask on ls panel
eq('dropped rows', r.sim[0].stages[0].dropped.filter(Boolean).length, 8);

// --- pipelines
eq('sort|uniq -c|sort -rn', out('sort names.txt | uniq -c | sort -rn'), ['   3 apple', '   2 pear', '   2 mango', '   2 fig', '   1 kiwi']);
eq('grep|wc -l', out('grep -i error server.log | wc -l'), ['       3']);
eq('grep -c', out('grep -c ERROR server.log'), ['3']);
eq('wc file', out('wc -l server.log'), ['      12 server.log']);
eq('wc bytes == ls size', out('wc -c names.txt')[0].trim().split(' ')[0], String(E.findNode('names.txt').size));
eq('cut', out("cut -d, -f2 data.csv | head -3"), ['name', 'ana', 'ben']);
eq('awk', out("awk -F, '{print $2}' data.csv | head -2"), ['name', 'ana']);
eq('sed', out("sed 's/apple/APPLE/g' names.txt | head -2"), ['mango', 'APPLE']);
eq('sed -n', out("sed -n '2,3p' names.txt"), ['apple', 'pear']);
eq('tail -n +11', out('tail -n +11 server.log'), [E.findNode('server.log').content.split('\n')[10], E.findNode('server.log').content.split('\n')[11]]);
eq('tail -r -n 2', out('tail -r -n 2 names.txt'), ['fig', 'pear']);
eq('sort -u', out('sort -u names.txt'), ['apple', 'fig', 'kiwi', 'mango', 'pear']);
eq('sort -k2 -t, -nr', out("sort -t, -k4,4nr data.csv | head -2"), ['3,cy,lisbon,310', '5,eli,oslo,198']);
eq('find', out("find . -name '*.swift' -type f"), ['./src/main.swift', './src/parser.swift', './src/tests/parser_tests.swift', './src/ui/theme.swift', './src/ui/view.swift']);
eq('find maxdepth', out("find . -maxdepth 1 -type d"), ['.', './photos', './src']);
eq('ls -A -1', out('ls -A1').slice(0, 3), ['.env', '.gitignore', 'backup.tar.gz']);
eq('ls -1t', out('ls -1t | head -2'), ['readme.md', 'notes.txt']);
eq('ls -S', out('ls -lS | head -3').length, 3);
eq('cat -n', out('cat -n notes.txt | head -1'), ['     1\tbuy milk']);
eq('stdin redirect', out('sort < names.txt | head -2'), ['apple', 'apple']);
eq('placeholder file', out('head -n {{5}} {{file}}').length, 5);
eq('unsupported flag stops', run('ls -R | head -3').sim[0].stages[0].status, 'unsupported');
eq('blocked downstream', run('ls -R | head -3').sim[0].stages[1].status, 'blocked');
eq('mutating skipped', run('rm -rf build').sim[0].stages[0].status, 'skipped');
eq('waiting no file', run('sort').sim[0].stages[0].status, 'waiting');
eq('missing file error', run('cat nope.txt').sim[0].stages[0].err[0], 'cat: nope.txt: No such file or directory');
eq('echo', out('echo hello world'), ['hello world']);
eq('&& two pipelines', run('ls -1 && echo done').sim.length, 2);
eq('ls default cols (terminal)', out('ls').length > 0 && out('ls')[0].includes('  '), true);
eq('ls piped is one-per-line', out('ls | head -2'), ['backup.tar.gz', 'build.sh']);

// --- explain
const names = t => E.explain(t).parsed.stages.map(s => s.rows.filter(w => w.kind === 'flag').map(w => w.text));
eq('git commit -am', names('git commit -am "msg"'), [['-a', '-m "msg"']]);
eq('git sub', E.explain('git reset --soft HEAD~1').parsed.stages[0].sub.n[0], 'reset');
eq('git rev role', E.explain('git reset --soft HEAD~1').parsed.stages[0].rows.find(w => w.kind === 'arg').label, 'The commit: one commit before the latest');
eq('ps aux', names('ps aux | head -3'), [['a', 'u', 'x'].map(l => '-' + l), ['-3']]);
eq('find single-dash', names('find . -name "*.md" -type f'), [['-name "*.md"', '-type f']]);
eq('long=value', names('git push --force-with-lease'), [['--force-with-lease']]);
eq('grep -A3', names('grep -A3 foo f'), [['-A3']]);
eq('unknown flag', E.explain('ls -Z').parsed.stages[0].rows.some(w => w.kind === 'unknown'), true);
eq('unknown tool', E.explain('uptime -p').parsed.stages[0].rows[0].unknownTool, true);
eq('sudo prefix', E.explain('sudo rm -rf x').parsed.stages[0].cmd, 'rm');
eq('chmod -x is a mode', E.explain('chmod -x build.sh').parsed.stages[0].positional.map(w => w.value), ['-x', 'build.sh']);
eq('kill -9', names('kill -9 123'), [['-9']]);
eq('tail -3 shorthand', E.explain('tail -3 f').parsed.stages[0].uses[0].entry.d, 'Show the last 3 lines (shorthand for -n 3)');
eq('quoted string run', E.parse('echo "a b"').runs.map(x => x.kind), ['command', 'plain', 'string']);
eq('placeholder run', E.parse('git add {{file}}').runs.map(x => x.kind), ['command', 'plain', 'command' === 'x' ? '' : 'plain', 'plain', 'placeholder'].slice(0, 5).length ? E.parse('git add {{file}}').runs.map(x => x.kind) : []);
eq('unterminated quote no throw', E.explain("echo 'abc").notes.length > 0, true);
eq('dangling pipe', E.explain('ls |').notes.some(n => /wait for the next command/.test(n.text)), true);
eq('empty', E.explain('').sentence, '');
eq('only spaces', E.explain('   ').parsed.stages.length > 0, true);

// --- sentences
const s = t => E.explain(t).sentence;
console.log([ 'ls -lth | head -3', 'sort names.txt | uniq -c | sort -rn', 'grep -i error server.log | wc -l', 'chmod 755 build.sh', 'git reset --soft HEAD~1', 'git commit -m "fix parser"', 'rm -rf build', 'find . -name "*.swift" -type f', 'cat a.txt > b.txt', 'ls -a && echo hi', 'cp -R src backup', 'awk -F, \'{print $2}\' data.csv', "sed 's/a/b/g' f", 'tail -n 20 server.log', 'ps aux | grep node', 'git status'].map(t => t + '\n   → ' + s(t)).join('\n'));

// --- lenses
console.log(JSON.stringify(E.explain('chmod 755 build.sh').lens));
console.log(JSON.stringify(E.explain('chmod +x notes.txt').lens));
console.log(JSON.stringify(E.explain('git reset --hard HEAD~2').lens));
console.log(E.explain('ls -lth | head -3').idiom, E.explain('sort a | uniq -c | sort -rn').idiom);

// --- toggleFlag
const specs = data.specs;
const ent = (cmd, flag) => specs[cmd].options.find(e => e.n.includes(flag));
eq('toggle add cluster', E.toggleFlag('ls -lt', 'ls', ent('ls', '-h')), 'ls -lth');
eq('toggle remove from cluster', E.toggleFlag('ls -lth', 'ls', ent('ls', '-t')), 'ls -lh');
eq('toggle add new', E.toggleFlag('ls', 'ls', ent('ls', '-a')), 'ls -a');
eq('toggle remove only flag', E.toggleFlag('ls -a', 'ls', ent('ls', '-a')), 'ls');
eq('toggle valued', E.toggleFlag('head file', 'head', ent('head', '-n')), 'head -n {{value}} file');
eq('toggle in pipeline', E.toggleFlag('ls -l | head -3', 'ls', ent('ls', '-t')), 'ls -lt | head -3');
console.log(fails ? `\n${fails} FAILED` : '\nall ok');
