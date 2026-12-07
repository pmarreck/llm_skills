// Instantiates the library, binds its exports as the Roc module's `math`
// imports, and checks the call path and results.
import assert from 'node:assert/strict';
import {readFile} from 'node:fs/promises';

const [rocPath, libraryPath] = process.argv.slice(2);
const rocModule = new WebAssembly.Module(await readFile(rocPath));
const library = new WebAssembly.Instance(new WebAssembly.Module(await readFile(libraryPath)), {}).exports;

// The report callback appears only when the program can crash, dbg or fail an
// expect at runtime; the linker drops it otherwise.
const imports = WebAssembly.Module.imports(rocModule).map(i => `${i.module}.${i.name}`);
assert.ok(imports.includes('math.hypot'), imports.join(', '));
assert.ok(imports.every(i => i === 'math.hypot' || i === 'env.ex_report'), imports.join(', '));

let memory;
const report = (kind, ptr, len) => {
  throw new Error(`Roc report ${kind}: ` + new TextDecoder().decode(new Uint8Array(memory.buffer, ptr, len)));
};
const {exports} = new WebAssembly.Instance(rocModule, {math: {hypot: library.hypot}, env: {ex_report: report}});
memory = exports.memory;

let slots = null;
const io = () => {
  if (!slots || slots.buffer !== memory.buffer) {
    slots = new Float64Array(memory.buffer, exports.ex_io_ptr(), exports.ex_io_len());
  }
  return slots;
};

io()[0] = 3; io()[1] = 4;
exports.roc_step();
assert.equal(io()[2], 5);
assert.equal(io()[3], 1);
io()[0] = 0.3; io()[1] = 0.4;
exports.roc_step();
assert.equal(io()[2], Math.sqrt(0.3 * 0.3 + 0.4 * 0.4));
assert.equal(library.calls.value, 2);
console.log('wasm platform example: imports, library calls and results verified');
