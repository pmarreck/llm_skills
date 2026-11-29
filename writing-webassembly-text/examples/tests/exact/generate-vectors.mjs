#!/usr/bin/env node
// Regenerates the expected-value tests for ../../exact.wat from exact BigInt
// arithmetic, an oracle that shares no code with the module under test.
// usage: node generate-vectors.mjs   (rewrites gcd, rat_add, div_round, dec_mul)
import { writeFileSync } from 'node:fs';
const here = (name) => new URL(name, import.meta.url);
const MIN = -(1n << 63n), MAX = (1n << 63n) - 1n;
const fits = (x) => x >= MIN && x <= MAX;
const abs = (x) => (x < 0n ? -x : x);
const gcd = (a, b) => { a = abs(a); b = abs(b); while (b) [a, b] = [b, a % b]; return a; };
const i64 = (x) => `(i64.const ${x})`;
let out = [];
// ---- D: gcd
const gcdCases = [[0n,0n],[12n,18n],[-12n,18n],[12n,-18n],[0n,-5n],[-5n,0n],[MIN,0n],[0n,MIN],[MIN,6n],[MIN,MIN],
  [MAX,MAX-1n],[1n<<62n,1n<<40n],[MAX,7n],[1n<<62n,3n<<61n],[MAX,MAX],[MIN,MAX],[1n,MIN],[-1n,-1n],[6n,MIN+2n]];
for (const [a,b] of gcdCases) {
  const g = gcd(a,b);
  out.push(fits(g) ? `(assert_return (invoke "gcd" ${i64(a)} ${i64(b)}) ${i64(g)})`
                   : `(assert_trap (invoke "gcd" ${i64(a)} ${i64(b)}) "")`);
}
writeFileSync(here('gcd.wast'), out.join('\n') + '\n'); out = [];
// ---- D: rat_add
const ratCases = [[1n,2n,1n,3n],[1n,2n,1n,2n],[1n,2n,-1n,2n],[-1n,2n,-1n,3n],[1n,-2n,1n,3n],[0n,5n,0n,7n],
  [1n,6n,1n,3n],[2n,4n,2n,4n],[1n,1n<<62n,1n,1n<<62n],[MAX,1n,0n,1n],[MAX,1n,1n,1n],[MIN,1n,0n,1n],
  [1n,MIN,0n,1n],[-1n,MIN,0n,1n],[MIN,-1n,0n,1n],[MIN,2n,0n,1n],[3n<<61n,3n,1n<<61n,1n],
  [(1n<<62n)+1n,2n,(1n<<62n)+1n,2n],[MAX,2n,-MAX,2n],[MIN,1n,MIN,1n],[MIN,1n,MAX,1n],[MAX,MAX,MIN,MIN],
  [MIN,MIN,MIN,MIN],[MIN,3n,MIN,3n],[MAX,3n,MAX,6n],[1n,MAX,1n,MAX-1n],[5n,0n,1n,2n],[1n,2n,5n,0n],[0n,0n,0n,1n],
  [-7n,-14n,0n,-3n],[MIN+1n,MAX,1n,1n]];
for (const [an,ad,bn,bd] of ratCases) {
  const call = `(invoke "rat_add" ${i64(an)} ${i64(ad)} ${i64(bn)} ${i64(bd)})`;
  if (ad === 0n || bd === 0n) { out.push(`(assert_trap ${call} "")`); continue; }
  let n = an*bd + bn*ad, d = ad*bd;
  if (d < 0n) { n = -n; d = -d; }
  const g = gcd(n,d); n /= g; d /= g;
  if (n === 0n) d = 1n;
  out.push(fits(n) && fits(d) ? `(assert_return ${call} ${i64(n)} ${i64(d)})` : `(assert_trap ${call} "")`);
}
writeFileSync(here('rat_add.wast'), out.join('\n') + '\n'); out = [];
// ---- E: div_round
function divRound(a, b, mode) {
  let q = a / b, r = a % b;                     // BigInt division truncates toward zero
  if (r === 0n) return q;
  const neg = (a < 0n) !== (b < 0n);            // sign of the exact quotient
  const away = neg ? q - 1n : q + 1n;
  const twice = 2n*abs(r), m = abs(b);
  switch (mode) {
    case 0: return q;
    case 1: return neg ? q - 1n : q;
    case 2: return neg ? q : q + 1n;
    case 3: return twice >= m ? away : q;
    case 4: return twice > m ? away : twice < m ? q : (q % 2n === 0n ? q : away);
    case 5: return twice > m ? away : q;
    case 6: return away;
  }
}
const vals = [0n,1n,-1n,2n,-2n,3n,-3n,5n,-5n,6n,-6n,7n,-7n,8n,-8n,MAX,MIN,MAX-1n,MIN+1n,(1n<<62n)+1n,-(1n<<62n)-1n,(1n<<62n),
  4611686018427387903n,-4611686018427387903n,1000000007n];
const divs = [1n,-1n,2n,-2n,3n,-3n,4n,-4n,7n,MAX,MIN,MAX-1n,(1n<<62n)+1n,-(1n<<62n)-1n,(1n<<62n)+3n,0n];
for (const a of vals) for (const b of divs) for (let mode = 0; mode <= 6; mode++) {
  const call = `(invoke "div_round" ${i64(a)} ${i64(b)} (i32.const ${mode}))`;
  if (b === 0n) { out.push(`(assert_trap ${call} "")`); continue; }
  const q = divRound(a, b, mode);
  out.push(fits(q) ? `(assert_return ${call} ${i64(q)})` : `(assert_trap ${call} "")`);
}
for (const mode of [7, -1, 100]) out.push(`(assert_trap (invoke "div_round" (i64.const 7) (i64.const 2) (i32.const ${mode})) "")`);
writeFileSync(here('div_round.wast'), out.join('\n') + '\n'); out = [];
// ---- E: dec_mul (scale 10^6, half to even)
const S = 1000000n;
const decMul = (a, b) => divRound(a*b, S, 4);
let seed = 12345n;
const rnd = () => { seed = (seed * 6364136223846793005n + 1442695040888963407n) & ((1n<<64n)-1n); return seed; };
const decCases = [[1500000n,2000000n],[1n,500000n],[3n,500000n],[1n,1500000n],[-3n,500000n],[-1n,500000n],[5n,500000n],[-5n,500000n],
  [2000000000000n,3000000000n],[MAX,1000000n],[MIN,1000000n],[MIN,-1000000n],[MAX,2000000n],[MAX,MAX],[MIN,MIN],
  [0n,MAX],[MAX,-1000000n],[3037000499n,3037000499n],[-9223372036854775n,1000000n],[9223372036854775807n,999999n],
  [4611686018427387904n,2000000n],[-4611686018427387904n,2000000n],[123456789012n,-987654321098n]];
for (let i = 0; i < 40; i++) {               // random pairs whose product overflows i64 but whose result usually fits
  const a = (rnd() >> 20n) - (1n << 43n), b = (rnd() >> 30n) - (1n << 33n);
  decCases.push([a, b]);
}
for (const [a,b] of decCases) {
  const call = `(invoke "dec_mul" ${i64(a)} ${i64(b)})`;
  const q = decMul(a,b);
  out.push(fits(q) ? `(assert_return ${call} ${i64(q)})` : `(assert_trap ${call} "")`);
}
writeFileSync(here('dec_mul.wast'), out.join('\n') + '\n');
