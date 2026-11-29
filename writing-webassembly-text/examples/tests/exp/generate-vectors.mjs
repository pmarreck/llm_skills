#!/usr/bin/env node
// Regenerates exp.wast for ../../exp.wat: correctly rounded exp(x) computed
// with exact BigInt arithmetic (a 1200-bit fixed-point series), an oracle
// that shares no method with the module under test (no polynomial, no
// floating point). The probe module asserts each result within 1 ulp.
// usage: node generate-vectors.mjs
import { writeFileSync } from 'node:fs';

const P = 1200n;                       // fixed-point fraction bits
const ONE = 1n << P;
const f64 = new Float64Array(1), u64 = new BigUint64Array(f64.buffer);
const bitsOf = (x) => { f64[0] = x; return u64[0]; };
const fromBits = (b) => { u64[0] = b; return f64[0]; };

// ln 2 = sum over n >= 1 of 1 / (n 2^n), to P bits.
let LN2 = 0n;
for (let n = 1n; n < P + 16n; n++) LN2 += ONE / (n << n);

// x as an exact fixed-point value (x is a double: m * 2^e).
function fixed(x) {
	const b = bitsOf(x), neg = b >> 63n, e = Number((b >> 52n) & 0x7FFn);
	let m = b & ((1n << 52n) - 1n), exp2 = e - 1075;
	if (e === 0) exp2 = -1074; else m |= 1n << 52n;
	const shift = BigInt(exp2) + P;
	const v = shift >= 0n ? m << shift : m >> -shift;   // inputs here never lose bits
	return neg ? -v : v;
}

// Correctly rounded exp(x) as f64 bits, for finite x.
function expBits(x) {
	const X = fixed(x);
	const k = BigInt(Math.round(x / Math.LN2));
	const R = X - k * LN2;                              // |R| < ln2 (in fixed point)
	let term = ONE, sum = ONE;
	for (let n = 1n; term !== 0n; n++) { term = (term * R >> P) / n; sum += term; }
	// value = sum * 2^(k - P). Round to the nearest double, ties to even.
	const top = BigInt(sum.toString(2).length) - 1n;    // sum in [2^top, 2^(top+1))
	let e = top + k - P;                                // binary exponent of the value
	if (e > 1023n) return 0x7FF0000000000000n;           // overflow to infinity
	const ulpExp = e < -1022n ? -1074n : e - 52n;        // exponent of the last mantissa bit
	const drop = ulpExp - (k - P);                       // low bits of sum below the ulp
	let q = sum >> drop;
	const rest = sum - (q << drop), half = 1n << (drop - 1n);
	if (rest > half || (rest === half && (q & 1n))) q += 1n;
	if (ulpExp === -1074n && q < (1n << 52n)) return q;  // subnormal (or zero)
	let exponent = ulpExp + 52n + 1023n;
	if (q >= (1n << 53n)) { q >>= 1n; exponent += 1n; }  // rounding carried into a new bit
	if (exponent >= 2047n) return 0x7FF0000000000000n;
	return (exponent << 52n) | (q & ((1n << 52n) - 1n));
}

// Inputs: edges plus a deterministic spread over the whole domain.
const inputs = [0, -0, 1, -1, 0.5, -0.5, 2, 10, -10, 100, -100, 700, -700,
	709.78, 709.782712893384, -708.39, -708.4, -720, -740, -745, -745.13,
	Math.LN2 / 2, -Math.LN2 / 2, Math.LN2 * 1.5, 1e-9, -1e-9, 2 ** -27, -(2 ** -27),
	2 ** -29, -(2 ** -29), 3.7e-5, 0.1, -0.1, 0.3465, 0.3466, 22.5, 37.25, 88.7, -87.3];
let s = 0x9E3779B97F4A7C15n;
const next = () => { s ^= s << 13n; s &= (1n << 64n) - 1n; s ^= s >> 7n; s ^= s << 17n; s &= (1n << 64n) - 1n; return s; };
for (let i = 0; i < 400; i++) inputs.push(-745 + 1455 * Number(next() >> 11n) / 2 ** 53);   // uniform in [-745, 710)
for (let i = 0; i < 100; i++) inputs.push((Number(next() >> 11n) / 2 ** 53 - 0.5) * 2);     // |x| < 1, dense near 0

const lines = [
	'(module',
	'  (import "m" "exp" (func $exp (param f64) (result f64)))',
	'  ;; 1 when exp(x) is within 1 ulp of the expected bits (nonnegative doubles',
	'  ;; order like their bit patterns), or both are NaN.',
	'  (func (export "check") (param $x i64) (param $want i64) (result i32)',
	'    (local $got i64) (local $d i64)',
	'    (local.set $got (i64.reinterpret_f64 (call $exp (f64.reinterpret_i64 (local.get $x)))))',
	'    (local.set $d (i64.sub (local.get $got) (local.get $want)))',
	'    (i32.and (i64.ge_s (local.get $got) (i64.const 0))',
	'             (i32.and (i64.ge_s (local.get $d) (i64.const -1)) (i64.le_s (local.get $d) (i64.const 1)))))',
	'  ;; 1 when exp(x) has exactly the expected bits (the transcription check).',
	'  (func (export "exact") (param $x i64) (param $want i64) (result i32)',
	'    (i64.eq (i64.reinterpret_f64 (call $exp (f64.reinterpret_i64 (local.get $x)))) (local.get $want)))',
	'  (func (export "is_nan") (param $x i64) (result i32)',
	'    (local $r f64) (local.set $r (call $exp (f64.reinterpret_i64 (local.get $x))))',
	'    (f64.ne (local.get $r) (local.get $r))))',
];
const i64 = (b) => `(i64.const ${BigInt.asIntN(64, b)})`;
for (const x of inputs) lines.push(`(assert_return (invoke "check" ${i64(bitsOf(x))} ${i64(expBits(x))}) (i32.const 1))`);
lines.push(`(assert_return (invoke "check" ${i64(bitsOf(Infinity))} ${i64(0x7FF0000000000000n)}) (i32.const 1))`);
lines.push(`(assert_return (invoke "check" ${i64(bitsOf(-Infinity))} (i64.const 0)) (i32.const 1))`);
lines.push(`(assert_return (invoke "check" ${i64(bitsOf(1000))} ${i64(0x7FF0000000000000n)}) (i32.const 1))`);
lines.push(`(assert_return (invoke "check" ${i64(bitsOf(-1000))} (i64.const 0)) (i32.const 1))`);
lines.push(`(assert_return (invoke "is_nan" ${i64(bitsOf(NaN))}) (i32.const 1))`);
// Transcription check. A 1-ulp bound cannot tell a correct coefficient from one
// whose low digits were misremembered: such an error moved 6% of results by one
// ulp and still passed. V8's Math.exp is a port of the same fdlibm routine, so
// its exact bits (first checked against the BigInt oracle) pin the expected
// output and catch any constant error that changes a result.
for (const x of inputs.slice(0, 300)) {
	const want = bitsOf(Math.exp(x)), cr = expBits(x);
	if (want - cr > 1n || cr - want > 1n) throw new Error(`Math.exp(${x}) is more than 1 ulp from the oracle`);
	lines.push(`(assert_return (invoke "exact" ${i64(bitsOf(x))} ${i64(want)}) (i32.const 1))`);
}
// exp(0) is exactly 1, and exp(1) is the correctly rounded e.
lines.push(`(assert_return (invoke "check" (i64.const 0) ${i64(bitsOf(1))}) (i32.const 1))`);
if (expBits(1) !== bitsOf(Math.E)) throw new Error('oracle disagrees with Math.E for exp(1)');
writeFileSync(new URL('exp.wast', import.meta.url), lines.join('\n') + '\n');
console.log(`wrote ${inputs.length + 7} assertions`);
