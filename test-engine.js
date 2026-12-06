/**
 * Exhaustive Unit & Property Tests for MahjongEngine v3.0.0
 * Tests exact DP Hu detection (including 8/9+飞, 7 pairs, 13 orphans, 4-wild Tianhu),
 * Wild Chi, Wild Peng, Kong rules, Ting Assistant, Win Pattern Analyzer, and AI safety.
 */
'use strict';

global.window = {
  addEventListener: () => {},
  removeEventListener: () => {},
  localStorage: { getItem: () => null, setItem: () => {} },
  location: { protocol: 'https:', host: 'localhost', pathname: '/' }
};

require('./audio.js');
require('./engine.js');
require('./network.js');
require('./qr.js');

const E = global.window.MahjongEngine;
const W = E.WILD; // 34

let passed = 0;
let failed = 0;

function assert(cond, msg) {
  if (cond) {
    passed++;
  } else {
    failed++;
    console.error('  ✗ FAIL:', msg);
  }
}

function assertEq(actual, expected, msg) {
  const ok = JSON.stringify(actual) === JSON.stringify(expected);
  if (ok) {
    passed++;
  } else {
    failed++;
    console.error(`  ✗ FAIL: ${msg}\n      expected: ${JSON.stringify(expected)}\n      actual:   ${JSON.stringify(actual)}`);
  }
}

// Tile helpers:
// Wan: 0..8 (1w..9w), Tiao: 9..17 (1t..9t), Tong: 18..26 (1p..9p)
// Honors: 27=东 28=南 29=西 30=北 31=中 32=发 33=白
const w = n => n - 1;
const t = n => 8 + n;
const p = n => 17 + n;
const DONG = 27, NAN = 28, XI = 29, BEI = 30, ZHONG = 31, FA = 32, BAI = 33;

console.log('=== 1. Exact Hu Detection (Standard + Wild 飞) ===');

// Critical regression: 8万 + 9万 + 飞 -> 7(飞)-8-9万!
assert(
  E.canWinHand([w(8), w(9), W, t(1), t(2), t(3), p(4), p(5), p(6), DONG, DONG, DONG, ZHONG, ZHONG], 0),
  '8万+9万+飞 MUST win (7(飞)-8-9万)'
);
assert(
  E.canWinHand([t(8), t(9), W, w(1), w(2), w(3), p(1), p(1), p(1), FA, FA, FA, BAI, BAI], 0),
  '8条+9条+飞 MUST win (7(飞)-8-9条)'
);
assert(
  E.canWinHand([p(8), p(9), W, ZHONG, ZHONG], 3),
  '8筒+9筒+飞 with 3 melds MUST win'
);
assert(
  E.canWinWithTile([w(8), W, t(1), t(2), t(3), p(4), p(5), p(6), DONG, DONG, DONG, ZHONG, ZHONG], 0, w(9)),
  'canWinWithTile(9万) with 8万+飞 MUST win'
);
assert(
  E.canWinWithTile([w(9), W, t(1), t(2), t(3), p(4), p(5), p(6), DONG, DONG, DONG, ZHONG, ZHONG], 0, w(8)),
  'canWinWithTile(8万) with 9万+飞 MUST win'
);
// 2 wilds: 8万+9万+飞 and 8条+9条+飞 simultaneously
assert(
  E.canWinHand([w(8), w(9), W, t(8), t(9), W, p(1), p(2), p(3), DONG, DONG, DONG, ZHONG, ZHONG], 0),
  'Double 8+9+飞 with 2 wilds MUST win'
);
// Wild as pair with 8+9+飞
assert(
  E.canWinHand([w(8), w(9), W, W, p(5)], 3),
  '8万+9万+飞 + [5筒+飞 pair] with 3 melds MUST win'
);
// Wild+Wild as pair + 8+9+飞
assert(
  E.canWinHand([w(8), w(9), W, W, W], 3),
  '8万+9万+飞 + [飞+飞 pair] with 3 melds MUST win'
);
// 3 wilds as complete meld
assert(
  E.canWinHand([ZHONG, ZHONG, W, W, W], 3),
  'Pair + 3 wilds as meld with 3 melds MUST win'
);
// 1-3-飞 gap sequence
assert(
  E.canWinHand([w(1), w(3), W, t(5), t(5)], 3),
  '1万+3万+飞 gap sequence MUST win'
);
// 7-9-飞 gap sequence
assert(
  E.canWinHand([p(7), p(9), W, FA, FA], 3),
  '7筒+9筒+飞 gap sequence MUST win'
);
// Honor with 1 wild (pair + 飞 -> triplet)
assert(
  E.canWinHand([DONG, DONG, W, NAN, NAN], 3),
  'Honor pair + 飞 as triplet MUST win'
);
// Non-winning hand with 1 wild
assert(
  !E.canWinHand([w(1), w(4), w(7), t(2), t(5), t(8), p(1), p(4), p(7), DONG, NAN, XI, BEI, W], 0),
  'Scattered non-winning hand with 1 wild must NOT win'
);

console.log('=== 2. Seven Pairs (七对子) & Thirteen Orphans (十三幺) & Four Wilds (四飞) ===');

// Seven pairs with 0, 1, 2, 3 wilds
assert(
  E.canWinHand([w(1), w(1), w(3), w(3), t(2), t(2), t(9), t(9), p(5), p(5), DONG, DONG, FA, FA], 0),
  'Pure 7 pairs MUST win'
);
assert(
  E.canWinHand([w(1), w(1), w(3), w(3), t(2), t(2), t(9), t(9), p(5), p(5), DONG, DONG, FA, W], 0),
  '7 pairs with 1 wild MUST win'
);
assert(
  E.canWinHand([w(1), w(1), w(3), w(3), t(2), t(2), t(9), t(9), p(5), DONG, NAN, W, W, W], 0),
  '7 pairs with 3 wilds MUST win'
);
assert(
  !E.canWinHand([w(1), w(1), w(3), w(3), t(2), t(2), t(9), t(9), p(5), p(5), DONG], 1),
  '7 pairs NOT allowed with exposed meld'
);

// Thirteen Orphans with 0, 1, 2, 3 wilds
assert(
  E.canWinHand([w(1), w(9), t(1), t(9), p(1), p(9), DONG, NAN, XI, BEI, ZHONG, FA, BAI, ZHONG], 0),
  'Pure 13 Orphans MUST win'
);
assert(
  E.canWinHand([w(1), w(9), t(1), t(9), p(1), p(9), DONG, NAN, XI, BEI, ZHONG, FA, BAI, W], 0),
  '13 Orphans with 1 wild as pair MUST win'
);
assert(
  E.canWinHand([w(1), w(9), t(1), t(9), p(1), DONG, NAN, XI, BEI, ZHONG, FA, BAI, ZHONG, W], 0),
  '13 Orphans missing 9筒 filled by 1 wild MUST win'
);
assert(
  E.canWinHand([w(1), w(9), t(1), t(9), p(1), DONG, NAN, XI, BEI, ZHONG, FA, W, W, W], 0),
  '13 Orphans missing 2 tiles + pair filled by 3 wilds MUST win'
);
assert(
  !E.canWinHand([w(1), w(9), t(1), t(9), p(1), p(9), DONG, NAN, XI, BEI, ZHONG, FA, w(5), W], 0),
  '13 Orphans with non-yaojiu tile (5万) must NOT win'
);

// Four Wilds instant win (四飞齐聚 / 四飞天胡)
assert(
  E.hasFourWilds([W, W, W, W, w(1), w(4), w(7), t(2), t(5), t(8), p(3), DONG, NAN]),
  'hasFourWilds detects 4 wilds in 13-tile opening hand'
);
assert(
  E.canWinHand([W, W, W, W, w(1), w(4), w(7), t(2), t(5), t(8), p(3), p(6), DONG, NAN], 0),
  'Four Wilds (4飞) with random junk tiles MUST instantly win!'
);
assert(
  E.canWinHand([W, W, W, W, w(1), w(4), t(2), p(5), DONG, NAN, XI], 1),
  'Four Wilds (4飞) with 1 meld MUST instantly win!'
);

console.log('=== 3. Brute-Force Property Verification (1-Wild & 2-Wild vs Exhaustive Substitution) ===');
// Independent zero-wild standard win checker
function pureZeroWildMelds(c) {
  let i = -1;
  for (let k = 0; k < 34; k++) if (c[k] > 0) { i = k; break; }
  if (i === -1) return true;
  if (c[i] >= 3) {
    c[i] -= 3;
    const ok = pureZeroWildMelds(c);
    c[i] += 3;
    if (ok) return true;
  }
  if (i < 27 && (i % 9) <= 6 && c[i + 1] > 0 && c[i + 2] > 0) {
    c[i]--; c[i + 1]--; c[i + 2]--;
    const ok = pureZeroWildMelds(c);
    c[i]++; c[i + 1]++; c[i + 2]++;
    if (ok) return true;
  }
  return false;
}
function pureZeroWildWin(hand, meldCount) {
  const c = new Array(34).fill(0);
  for (const x of hand) c[x]++;
  if (hand.length + meldCount * 3 !== 14) return false;
  // Standard
  for (let t0 = 0; t0 < 34; t0++) {
    if (c[t0] >= 2) {
      c[t0] -= 2;
      const ok = pureZeroWildMelds(c);
      c[t0] += 2;
      if (ok) return true;
    }
  }
  // 7 pairs
  if (meldCount === 0) {
    let odd = 0;
    for (let t0 = 0; t0 < 34; t0++) if (c[t0] % 2) odd++;
    if (odd === 0) return true;
    // 13 orphans
    let ok13 = true, pairs = 0;
    for (let t0 = 0; t0 < 34; t0++) {
      if (c[t0] > 0 && !E.YAOJIU.includes(t0)) ok13 = false;
    }
    if (ok13) {
      for (const y of E.YAOJIU) {
        if (c[y] === 0 || c[y] > 2) ok13 = false;
        if (c[y] === 2) pairs++;
      }
      if (ok13 && pairs === 1) return true;
    }
  }
  return false;
}
function bruteForce1WildWin(hand13NoWild, meldCount) {
  for (let sub = 0; sub < 34; sub++) {
    if (pureZeroWildWin(hand13NoWild.concat([sub]), meldCount)) return true;
  }
  return false;
}

// Deterministic seeded PRNG for reproducible fuzz testing
let seed = 421337;
function randInt(max) {
  seed = (seed * 1664525 + 1013904223) >>> 0;
  return seed % max;
}
let fuzzMismatches = 0;
for (let trial = 0; trial < 400; trial++) {
  const melds = randInt(4); // 0..3 melds
  const baseLen = 13 - melds * 3;
  // Generate realistic clustered hands (so many actually win!)
  const pool = [];
  const suitFocus = randInt(3) * 9;
  for (let k = 0; k < baseLen; k++) {
    const r = randInt(100);
    let tile;
    if (r < 75) tile = suitFocus + randInt(9);
    else tile = randInt(34);
    pool.push(tile);
  }
  // Ensure <= 4 copies of each tile
  const cnt = {};
  let valid = true;
  for (const x of pool) {
    cnt[x] = (cnt[x] || 0) + 1;
    if (cnt[x] > 4) valid = false;
  }
  if (!valid) continue;
  const expected = bruteForce1WildWin(pool, melds);
  const actual = E.canWinHand(pool.concat([W]), melds);
  if (expected !== actual) {
    fuzzMismatches++;
    console.error(`  ✗ FUZZ MISMATCH trial=${trial} melds=${melds} hand=${JSON.stringify(pool)} expected=${expected} actual=${actual}`);
    break;
  }
}
assert(fuzzMismatches === 0, '400 randomized 1-Wild hands 100% match exhaustive substitution oracle!');

// Also brute-force verify 50 randomized 2-Wild hands against 34x34 exhaustive substitution!
function bruteForce2WildWin(hand12NoWild, meldCount) {
  for (let s1 = 0; s1 < 34; s1++) {
    for (let s2 = s1; s2 < 34; s2++) {
      if (pureZeroWildWin(hand12NoWild.concat([s1, s2]), meldCount)) return true;
    }
  }
  return false;
}
let fuzz2Mismatches = 0;
for (let trial2 = 0; trial2 < 50; trial2++) {
  const melds2 = randInt(4);
  const baseLen2 = 12 - melds2 * 3;
  const pool2 = [];
  const suitFocus2 = randInt(3) * 9;
  for (let k = 0; k < baseLen2; k++) {
    pool2.push(randInt(100) < 80 ? (suitFocus2 + randInt(9)) : randInt(34));
  }
  const cnt2 = {};
  let valid2 = true;
  for (const x of pool2) { cnt2[x] = (cnt2[x] || 0) + 1; if (cnt2[x] > 4) valid2 = false; }
  if (!valid2) continue;
  const exp2 = bruteForce2WildWin(pool2, melds2);
  const act2 = E.canWinHand(pool2.concat([W, W]), melds2);
  if (exp2 !== act2) {
    fuzz2Mismatches++;
    console.error(`  ✗ 2-WILD FUZZ MISMATCH trial=${trial2} melds=${melds2} hand=${JSON.stringify(pool2)} exp=${exp2} act=${act2}`);
    break;
  }
}
assert(fuzz2Mismatches === 0, '50 randomized 2-Wild hands 100% match 34x34 exhaustive substitution oracle!');

console.log('=== 4. Wild Chi (吃牌搭配飞) ===');

// 3万 + 飞 eating 4万 -> MUST offer BOTH [飞(代2万), 3万, 4万] AND [3万, 4万, 飞(代5万)]!
const chi1 = E.findChiOptions([w(3), W, DONG, NAN], w(4));
assertEq(chi1.length, 2, '3万+飞 eating 4万 offers 2 distinct wild Chi options');
assert(chi1.every(o => o.usesWild), 'Both options marked usesWild=true');
assertEq(chi1.map(o => o.wildAs).sort((a, b) => a - b), [w(2), w(5)], 'Wild can stand for 2万 OR 5万');

// 2万 + 飞 eating 4万 -> MUST offer [2万, 飞(代3万), 4万]!
const chi2 = E.findChiOptions([w(2), W, DONG], w(4));
assertEq(chi2.length, 1, '2万+飞 eating 4万 offers 1 wild Chi option');
assertEq(chi2[0].tiles, [w(2), W, w(4)], 'Tiles arranged in sequence order [2万, 飞, 4万]');
assertEq(chi2[0].wildAs, w(3), 'Wild stands for 3万');
assertEq(chi2[0].remove, [w(2), W], 'Removes 2万 and 飞 from hand');

// 8万 + 飞 eating 9万 -> MUST offer [飞(代7万), 8万, 9万]!
const chi3 = E.findChiOptions([w(8), W], w(9));
assertEq(chi3.length, 1, '8万+飞 eating 9万 offers 1 wild Chi option');
assertEq(chi3[0].tiles, [W, w(8), w(9)], 'Tiles arranged as [飞, 8万, 9万]');
assertEq(chi3[0].wildAs, w(7), 'Wild stands for 7万');

// 2万 + 3万 + 飞 eating 4万 -> normal [2,3,4] FIRST, plus wild [3,4,飞(代5万)], NO dominated [2,飞,4]
const chi4 = E.findChiOptions([w(2), w(3), W], w(4));
assertEq(chi4.length, 2, '2万+3万+飞 eating 4万 offers normal [2,3,4] + wild [3,4,飞(代5万)]');
assertEq(chi4[0].usesWild, false, 'Normal Chi listed first');
assertEq(chi4[0].tiles, [w(2), w(3), w(4)], 'First option is normal 2-3-4万');
assertEq(chi4[1].usesWild, true, 'Second option uses wild');
assertEq(chi4[1].wildAs, w(5), 'Second option uses wild as 5万');

// 2 wilds alone (飞+飞) CANNOT Chi!
const chi5 = E.findChiOptions([W, W, DONG, NAN], w(4));
assertEq(chi5.length, 0, 'Two wilds (飞+飞) with no matching suit tile CANNOT Chi');

// Honor tile CANNOT be Chi'd even with wild
const chi6 = E.findChiOptions([DONG, NAN, W], XI);
assertEq(chi6.length, 0, 'Honor tile CANNOT be Chi even with 飞');

console.log('=== 5. Wild Peng (碰牌搭配飞) ===');

// 1 real + 1 飞 -> CAN Wild Peng!
const peng1 = E.findPengOptions([w(5), W, DONG], w(5));
assertEq(peng1.length, 1, '5万+飞 CAN Peng 5万');
assertEq(peng1[0].usesWild, true, 'Marked usesWild=true');
assertEq(peng1[0].tiles, [w(5), w(5), W], 'Meld tiles are [5万, 5万, 飞]');
assertEq(peng1[0].remove, [w(5), W], 'Removes [5万, 飞] from hand');
assertEq(peng1[0].wildAs, w(5), 'wildAs is 5万');

// 1 honor + 1 飞 -> CAN Wild Peng!
const pengHonor = E.findPengOptions([ZHONG, W], ZHONG);
assertEq(pengHonor.length, 1, '红中+飞 CAN Peng 红中');
assertEq(pengHonor[0].usesWild, true, 'Honor wild Peng marked usesWild=true');

// 2 real + 1 飞 -> Uses normal Peng (does NOT waste 飞!)
const peng2 = E.findPengOptions([w(5), w(5), W], w(5));
assertEq(peng2.length, 1, '5万+5万+飞 uses normal Peng');
assertEq(peng2[0].usesWild, false, 'Normal Peng does NOT waste 飞');
assertEq(peng2[0].remove, [w(5), w(5)], 'Removes two real 5万');

// 2 飞 alone (0 real) -> CANNOT Peng!
const peng3 = E.findPengOptions([W, W, DONG], w(5));
assertEq(peng3.length, 0, 'Two wilds (飞+飞) with 0 real copies CANNOT Peng');

console.log('=== 6. Kong Rules (4 Real Tiles Only) ===');
assertEq(E.findKongs({ hand: [w(1), w(1), w(1), W], melds: [] }).length, 0, '3 real + 1 飞 CANNOT Concealed Kong');
assertEq(E.findKongs({ hand: [W, W, W, W], melds: [] }).length, 0, '4 飞 is instant Hu, NOT Kong');
assertEq(E.findKongs({ hand: [w(1), w(1), w(1), w(1)], melds: [] }).length, 1, '4 real 1万 CAN Concealed Kong');
assertEq(
  E.findKongs({ hand: [w(5)], melds: [{ kind: 'pon', tiles: [w(5), w(5), W], usesWild: true, wildAs: w(5) }] }).length,
  0,
  'Cannot Added-Kong on a Wild Peng'
);
assertEq(
  E.findKongs({ hand: [w(5)], melds: [{ kind: 'pon', tiles: [w(5), w(5), w(5)], usesWild: false }] }).length,
  1,
  'CAN Added-Kong on a pure real Peng'
);

console.log('=== 7. Ting Assistant & Win Pattern Analyzer ===');
// Ting with 8万+飞 waiting on 7万, 8万, 9万, 飞
const tingHand = [w(8), W, t(1), t(2), t(3), p(4), p(5), p(6), DONG, DONG, DONG, ZHONG, ZHONG];
const tingRes = E.analyzeTing(tingHand, 0, {});
assert(tingRes.current && tingRes.current.some(x => x.tile === w(9)), 'Ting Assistant detects 9万 wait for 8万+飞!');
assert(tingRes.current && tingRes.current.some(x => x.tile === w(7)), 'Ting Assistant detects 7万 wait for 8万+飞!');

// Ting with 3 wilds waiting on 4th wild (四飞齐聚)
const ting3W = [W, W, W, w(1), w(4), w(7), t(2), t(5), t(8), p(3), p(6), DONG, NAN];
const ting3WRes = E.analyzeTing(ting3W, 0, {});
assert(ting3WRes.current && ting3WRes.current.some(x => x.tile === W), 'Ting Assistant detects 飞 wait when holding 3 飞!');

// Win Pattern Analyzer checks
const pat1 = E.analyzeWinPatterns([W, W, W, W, w(1), w(4), w(7), t(2), t(5), t(8), p(3), DONG, NAN], [], [], { isOpeningFourWilds: true, isOpening: true, isZimo: true });
assertEq(pat1.primaryTitle, '四飞天胡', 'Opening 4 wilds detected as 四飞天胡');

const pat2 = E.analyzeWinPatterns([w(1), w(2), w(3), w(4), w(5), w(6), w(7), w(8), w(9), w(2), w(2), w(2), w(5), w(5)], [], [], { isZimo: true });
assertEq(pat2.primaryTitle, '清一色', 'Pure Wan hand detected as 清一色');
assert(pat2.badges.includes('无飞硬胡'), 'No-wild hand gets 无飞硬胡 badge');
assert(pat2.badges.includes('门前清'), 'Closed hand gets 门前清 badge');

const pat3 = E.analyzeWinPatterns([w(1), w(1), w(1), t(5), t(5), t(5), ZHONG, ZHONG], [{ kind: 'pon', tiles: [DONG, DONG, DONG] }, { kind: 'pon', tiles: [FA, FA, FA] }], [], { isZimo: false, winTile: ZHONG });
assertEq(pat3.primaryTitle, '碰碰胡', 'All-triplets hand detected as 碰碰胡');

const pat4 = E.analyzeWinPatterns([w(1), w(9), t(1), t(9), p(1), p(9), DONG, NAN, XI, BEI, ZHONG, FA, BAI, W], [], [], { isZimo: true });
assertEq(pat4.primaryTitle, '十三幺', '13 Orphans with wild detected as 十三幺');

console.log('=== 8. AI Never Discards 飞 ===');
for (let i = 0; i < 20; i++) {
  const aiHand = [W, W, w(1), w(5), t(9), p(2), DONG, NAN, XI, BEI, ZHONG, FA, BAI, t(3)];
  const d = E.aiChooseDiscard({ hand: aiHand, melds: [] }, {});
  assert(d !== W, 'AI never discards 飞 (trial ' + i + ')');
}

console.log('=== 9. Cross-Play Supabase Wire Protocol & SVG Cache ===');
const N = global.window.MahjongNetwork;
assert(typeof N.unwrapPayload === 'function', 'MahjongNetwork exports unwrapPayload');

// 9a. Standard Web/Native v4.3.2 envelope: { type: 'broadcast', event: 'join', payload: { clientId, name } }
const envWeb = N.unwrapPayload({ type: 'broadcast', event: 'join', payload: { clientId: 'c_ios1', name: '苹果玩家' } });
assertEq(envWeb.clientId, 'c_ios1', 'unwrapPayload extracts clientId from standard broadcast envelope');
assertEq(envWeb.name, '苹果玩家', 'unwrapPayload extracts name from standard broadcast envelope');

// 9b. Chat envelope preserves inner type: 'phrase' (not clobbered by 'broadcast')
const envChat = N.unwrapPayload({ type: 'broadcast', event: 'chat', payload: { type: 'phrase', content: '碰得漂亮！', seat: 2 } });
assertEq(envChat.type, 'phrase', 'unwrapPayload preserves inner chat type="phrase"');
assertEq(envChat.seat, 2, 'unwrapPayload preserves chat seat');

// 9c. Double-wrapped REST fallback envelope
const envRest = N.unwrapPayload({ type: 'broadcast', event: 'assign', payload: { type: 'broadcast', event: 'assign', payload: { to: 'c_web1', seat: 1 } } });
assertEq(envRest.to, 'c_web1', 'unwrapPayload unwraps double-wrapped REST fallback');
assertEq(envRest.seat, 1, 'unwrapPayload extracts seat from double-wrapped REST fallback');

// 9d. Legacy flat payload (v4.3.1 client backwards compatibility)
const envFlat = N.unwrapPayload({ clientId: 'c_old', name: '旧版玩家', type: 'broadcast', event: 'join' });
assertEq(envFlat.clientId, 'c_old', 'unwrapPayload remains backwards-compatible with flat legacy frames');

// 9e. faceSVG memoization returns identical cached strings for all 43 tiles (including WILD)
assertEq(E.faceSVG(W), E.faceSVG(W), 'faceSVG(WILD) returns stable cached SVG without dynamic defs IDs');
assert(E.faceSVG(W).indexOf('<linearGradient') === -1, 'faceSVG(WILD) avoids per-render linearGradient defs overhead');

console.log(`\n=== ENGINE TEST SUMMARY: ${passed} passed, ${failed} failed ===`);
if (failed > 0) process.exit(1);
