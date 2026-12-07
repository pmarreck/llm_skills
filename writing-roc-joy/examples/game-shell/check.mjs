// Serves the built example, loads it in headless Chromium, and checks what
// the app rendered and what its custom draw effect received.
import assert from 'node:assert/strict';
import {spawn} from 'node:child_process';
import {createServer} from 'node:http';
import {readFile} from 'node:fs/promises';
import {join, extname} from 'node:path';

const [site, chromium, profile] = process.argv.slice(2);
const types = {'.html': 'text/html', '.js': 'text/javascript', '.wasm': 'application/wasm'};
const server = createServer(async (req, res) => {
  const path = new URL(req.url, 'http://local').pathname;
  try {
    const body = await readFile(join(site, path === '/' ? 'index.html' : path));
    res.writeHead(200, {'Content-Type': types[extname(path)] ?? 'text/html'});
    res.end(body);
  } catch {
    res.writeHead(404);
    res.end();
  }
});
await new Promise(resolve => server.listen(0, '127.0.0.1', resolve));
const url = `http://127.0.0.1:${server.address().port}/`;
const browser = spawn(chromium, ['--headless=new', '--no-sandbox', '--disable-gpu', `--user-data-dir=${profile}`,
  '--virtual-time-budget=3000', '--dump-dom', url], {stdio: ['ignore', 'pipe', 'ignore']});
let dom = '';
browser.stdout.on('data', chunk => { dom += chunk; });
await new Promise(resolve => browser.on('close', resolve));
server.close();
const log = dom.match(/<pre id="log">([^<]*)<\/pre>/);
assert.ok(log, 'the page reported nothing:\n' + dom.slice(0, 500));
const result = JSON.parse(log[1].replaceAll('&quot;', '"'));
// Five frames of two fixed steps each, and one draw per frame.
assert.equal(result.text, 'tick 10');
assert.deepEqual(result.draws.map(([tick]) => tick), [2, 4, 6, 8, 10]);
assert.ok(result.draws.every(([, x]) => x > 0.5 && x < 0.53), JSON.stringify(result.draws));
console.log('Joy game shell: rendered tick 10 with five draws in Chromium');
