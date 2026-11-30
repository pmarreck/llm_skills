#!/usr/bin/env node
// Run a WebAssembly script (.wast) under Node's V8, so a module tested in
// wasmtime is also tested in a browser-class engine.
//
// usage: run-wast-node.mjs FILE.wast [--v8-flag ...]
//
// Needs `wasm-tools` on PATH: it converts the script to JSON plus one binary
// per module (`wasm-tools json-from-wast`). Supports module, register, action,
// assert_return, assert_trap, assert_exhaustion, assert_invalid,
// assert_malformed, assert_unlinkable and assert_uninstantiable, plus the
// threads proposal's `thread` and `wait`: each thread runs on its own
// worker_threads worker with the shared memories of its `shared` module, and a
// thread that has not finished after WAST_THREAD_TIMEOUT_MS (default 120000)
// fails. A function
// whose signature has v128 cannot be called from JavaScript; such commands are
// reported as skipped, never as passed. Exit status: 0 when nothing failed,
// 1 on any failure, 2 on usage or conversion errors.

import { execFileSync } from 'node:child_process';
import { mkdtempSync, readFileSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { Worker, isMainThread, parentPort, workerData } from 'node:worker_threads';

// The main thread converts the script; a worker runs the commands of one
// `thread` block against the binaries the main thread already wrote.
let file, dir, script;
if (isMainThread) {
	file = process.argv[2];
	if (!file) {
		console.error('usage: run-wast-node.mjs FILE.wast');
		process.exit(2);
	}
	dir = mkdtempSync(join(tmpdir(), 'wast-node-'));
	try {
		execFileSync('wasm-tools', ['json-from-wast', file, '-o', join(dir, 'script.json'), '--wasm-dir', dir], { stdio: ['ignore', 'ignore', 'inherit'] });
		script = JSON.parse(readFileSync(join(dir, 'script.json'), 'utf8'));
	} catch (err) {
		rmSync(dir, { recursive: true, force: true });
		console.error(`run-wast-node: cannot convert ${file}: ${err.message}`);
		process.exit(2);
	}
} else {
	({ file, dir } = workerData);
	script = { commands: workerData.commands };
}

const registry = new Map(); // import module name -> exports
const named = new Map(); // $name -> instance exports
let current = null;
let passed = 0, failed = 0, skipped = 0;

// The spec test suite's host module, for scripts that import from "spectest".
registry.set('spectest', {
	print: () => {}, print_i32: () => {}, print_i64: () => {}, print_f32: () => {}, print_f64: () => {},
	print_i32_f32: () => {}, print_f64_f64: () => {},
	global_i32: 666, global_i64: 666n, global_f32: 666.6, global_f64: 666.6,
	table: new WebAssembly.Table({ initial: 10, maximum: 20, element: 'anyfunc' }),
	memory: new WebAssembly.Memory({ initial: 1, maximum: 2 }),
});

// In a worker, the thread's `shared` module is visible under its name, with the
// shared memories it exports (the only exports that can cross threads).
if (!isMainThread && workerData.sharedName) named.set(workerData.sharedName, workerData.shared);

const externs = new Map();
const f32 = new Float32Array(1), u32 = new Uint32Array(f32.buffer);
const f64 = new Float64Array(1), u64 = new BigUint64Array(f64.buffer);

function toJs(v) {
	switch (v.type) {
		case 'i32': return Number(BigInt.asIntN(32, BigInt(v.value)));
		case 'i64': return BigInt.asIntN(64, BigInt(v.value));
		case 'f32': u32[0] = Number(BigInt.asUintN(32, BigInt(v.value))); return f32[0];
		case 'f64': u64[0] = BigInt.asUintN(64, BigInt(v.value)); return f64[0];
		case 'externref':
			if (v.value === 'null') return null;
			if (!externs.has(v.value)) externs.set(v.value, { extern: v.value });
			return externs.get(v.value);
		case 'funcref': case 'anyref': case 'eqref': case 'structref': case 'arrayref':
		case 'i31ref': case 'nullref': case 'nullfuncref': case 'nullexternref': case 'exnref':
			if (v.value === 'null' || v.value === undefined) return null;
			throw new Skip(`${v.type} argument`);
		case 'v128': throw new Skip('v128 at the JavaScript boundary');
		default: throw new Skip(`argument type ${v.type}`);
	}
}

function matches(exp, got) {
	switch (exp.type) {
		case 'i32': return typeof got === 'number' && got === Number(BigInt.asIntN(32, BigInt(exp.value)));
		case 'i64': return typeof got === 'bigint' && got === BigInt.asIntN(64, BigInt(exp.value));
		case 'f32': case 'f64': {
			if (exp.value === 'nan:canonical' || exp.value === 'nan:arithmetic') return Number.isNaN(got);
			const want = toJs(exp);
			return Number.isNaN(want) ? Number.isNaN(got) : Object.is(want, got);
		}
		case 'externref': return exp.value === 'null' ? got === null : got === toJs(exp);
		case 'v128': throw new Skip('v128 at the JavaScript boundary');
		default:
			// Reference results: null, or any non-null value for a typed reference.
			if (exp.value === 'null') return got === null;
			return got !== null && got !== undefined;
	}
}

class Skip extends Error {}

function instantiate(cmd) {
	const bytes = readFileSync(join(dir, cmd.filename));
	const module = new WebAssembly.Module(bytes);
	const imports = {};
	for (const imp of WebAssembly.Module.imports(module)) {
		const source = registry.get(imp.module);
		if (!source || !(imp.name in source)) throw new Error(`unknown import ${imp.module}.${imp.name}`);
		(imports[imp.module] ??= {})[imp.name] = source[imp.name];
	}
	return new WebAssembly.Instance(module, imports).exports;
}

function perform(action) {
	const exports = action.module ? named.get(action.module) : current;
	if (!exports) throw new Error('no module instantiated');
	if (action.type === 'get') {
		const g = exports[action.field];
		return [g instanceof WebAssembly.Global ? g.value : g];
	}
	const fn = exports[action.field];
	if (typeof fn !== 'function') throw new Error(`no exported function "${action.field}"`);
	const args = action.args.map(toJs);
	let result;
	try { result = fn(...args); } catch (err) {
		// V8 refuses v128 parameters and results at the JavaScript boundary.
		if (err instanceof TypeError && /type incompatibility/.test(err.message)) throw new Skip('v128 at the JavaScript boundary');
		throw err;
	}
	return result === undefined ? [] : Array.isArray(result) ? result : [result];
}

const isTrap = (err) => err instanceof WebAssembly.RuntimeError;
const isExhaustion = (err) => err instanceof RangeError;

function run(cmd) {
	switch (cmd.type) {
		case 'module': current = instantiate(cmd); if (cmd.name) named.set(cmd.name, current); return true;
		case 'register': registry.set(cmd.as, cmd.name ? named.get(cmd.name) : current); return true;
		case 'action': perform(cmd.action); return true;
		case 'assert_return': {
			if (cmd.expected.some((e) => e.type === 'v128')) throw new Skip('v128 at the JavaScript boundary');
			const got = perform(cmd.action);
			if (got.length !== cmd.expected.length || !cmd.expected.every((e, i) => matches(e, got[i]))) {
				throw new Error(`expected ${JSON.stringify(cmd.expected.map((e) => e.value))}, got ${JSON.stringify(got, (k, v) => typeof v === 'bigint' ? v.toString() : v)}`);
			}
			return true;
		}
		case 'assert_trap': case 'assert_exhaustion': {
			try { perform(cmd.action); } catch (err) {
				if (err instanceof Skip) throw err;
				if (cmd.type === 'assert_trap' ? isTrap(err) : isExhaustion(err) || isTrap(err)) return true;
				throw new Error(`expected a trap, got ${err.constructor.name}: ${err.message}`);
			}
			throw new Error(`expected a trap ("${cmd.text}"), but the call returned`);
		}
		case 'assert_invalid': case 'assert_malformed':
			try { new WebAssembly.Module(readFileSync(join(dir, cmd.filename))); } catch { return true; }
			throw new Error('expected the module to be rejected');
		case 'assert_unlinkable': case 'assert_uninstantiable':
			try { instantiate(cmd); } catch { return true; }
			throw new Error('expected instantiation to fail');
		default: throw new Skip(`command ${cmd.type}`);
	}
}

// Output lines: the main thread prints its own; a worker sends them back so the
// main thread prints them, in order, when it joins the thread.
const lines = [];
const say = (line) => { if (isMainThread) console.log(line); else lines.push(line); };
const absorb = (r) => { passed += r.passed; failed += r.failed; skipped += r.skipped; r.lines.forEach(say); };

// `thread`: run the block's commands on a worker that receives the shared
// memories of the named module. The promise always resolves with counts, so a
// crashed or hung thread is a failure, never a silent pass.
const threads = new Map(); // thread name -> promise of { passed, failed, skipped, lines }
const timeoutMs = Number(process.env.WAST_THREAD_TIMEOUT_MS || 120000);
function startThread(cmd) {
	const shared = {};
	for (const [name, value] of Object.entries(cmd.shared_module ? named.get(cmd.shared_module) ?? {} : {})) {
		if (value instanceof WebAssembly.Memory) shared[name] = value;
	}
	const worker = new Worker(fileURLToPath(import.meta.url), {
		workerData: { file, dir, commands: cmd.commands, sharedName: cmd.shared_module, shared },
	});
	return new Promise((resolve) => {
		let result = null;
		const fail = (why) => resolve({ passed: 0, failed: 1, skipped: 0, lines: [`FAIL ${file}:${cmd.line} thread ${cmd.name}: ${why}`] });
		const timer = setTimeout(() => { worker.terminate(); fail(`did not finish within ${timeoutMs} ms`); }, timeoutMs);
		worker.on('message', (message) => { result = message; });
		worker.on('error', (err) => { clearTimeout(timer); fail(err.message); });
		worker.on('exit', () => { clearTimeout(timer); if (result) resolve(result); else fail('exited without reporting'); });
	});
}

for (const cmd of script.commands) {
	try {
		if (cmd.type === 'thread') { threads.set(cmd.name, startThread(cmd)); continue; }
		if (cmd.type === 'wait') {
			if (!threads.has(cmd.thread)) throw new Error(`no running thread named ${cmd.thread}`);
			absorb(await threads.get(cmd.thread));
			threads.delete(cmd.thread);
			continue;
		}
		run(cmd);
		if (cmd.type.startsWith('assert_')) passed++;
	} catch (err) {
		if (err instanceof Skip) { skipped++; say(`skip ${file}:${cmd.line} ${err.message}`); continue; }
		failed++;
		say(`FAIL ${file}:${cmd.line} ${cmd.type}${cmd.action ? ' ' + cmd.action.field : ''}: ${err.message}`);
		if (cmd.type === 'module' || cmd.type === 'register') break; // later commands depend on it
	}
}
// A thread the script never waited for still has to finish and be counted.
for (const pending of threads.values()) absorb(await pending);

if (isMainThread) {
	rmSync(dir, { recursive: true, force: true });
	console.log(`${file}: ${passed} passed, ${failed} failed, ${skipped} skipped (node ${process.version})`);
	process.exit(failed ? 1 : 0);
} else {
	parentPort.postMessage({ passed, failed, skipped, lines });
}
