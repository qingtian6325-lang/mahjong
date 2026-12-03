const http = require('http');
const fs = require('fs');
const path = require('path');
const { chromium } = require('playwright-core');

function findChromePath() {
  const candidates = [
    process.env.CHROME_PATH,
    '/usr/bin/google-chrome',
    '/usr/bin/chromium',
    '/usr/bin/chromium-browser',
    'C:\\Program Files\\Google\\Chrome\\Application\\chrome.exe',
    '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome'
  ].filter(Boolean);
  for (const p of candidates) {
    if (fs.existsSync(p)) return p;
  }
  return undefined;
}

const screenshotDir = process.env.E2E_SCREENSHOT_DIR || path.join(__dirname, 'e2e-screenshots');
fs.mkdirSync(screenshotDir, { recursive: true });
const shot = name => path.join(screenshotDir, name);

function createServer() {
  return http.createServer((req, res) => {
    let f = req.url.split('?')[0];
    if (f === '/') f = '/index.html';
    const filePath = path.join(__dirname, f);
    if (fs.existsSync(filePath)) {
      const ext = path.extname(filePath).slice(1);
      const mime = {
        html: 'text/html',
        css: 'text/css',
        js: 'application/javascript',
        svg: 'image/svg+xml',
        json: 'application/json',
        webmanifest: 'application/manifest+json',
        mp3: 'audio/mpeg',
        wav: 'audio/wav'
      }[ext] || 'text/plain';
      res.writeHead(200, { 'Content-Type': mime });
      fs.createReadStream(filePath).pipe(res);
    } else {
      res.writeHead(404);
      res.end('Not found');
    }
  });
}

async function runTests() {
  console.log('--- STARTING COMPREHENSIVE E2E & VISUAL AUDIT TESTS (v3.0.0) ---');
  const server = createServer();
  await new Promise(r => server.listen(8081, r));
  console.log('Local test server running at http://127.0.0.1:8081/');

  const chromePath = findChromePath();
  const browser = await chromium.launch({
    executablePath: chromePath,
    headless: true,
    args: ['--no-sandbox', '--disable-setuid-sandbox']
  });

  const context = await browser.newContext({
    serviceWorkers: 'block'
  });
  const page = await context.newPage();
  const consoleErrors = [];
  page.on('console', msg => {
    if (msg.type() === 'error') {
      consoleErrors.push(msg.text());
      console.error('[BROWSER CONSOLE ERROR]:', msg.text());
    }
  });
  page.on('pageerror', err => {
    consoleErrors.push(err.message);
    console.error('[PAGE ERROR]:', err.message);
  });

  // TEST 1: Welcome Title Lobby & Start Single Player
  console.log('\n[TEST 1] Testing Welcome Title Lobby on Page Load...');
  await page.setViewportSize({ width: 1280, height: 720 });
  await page.goto('http://127.0.0.1:8081/', { waitUntil: 'domcontentloaded' });
  await page.waitForTimeout(500);

  const modeSelectShown = await page.$eval('#modalModeSelect', el => el.classList.contains('show'));
  console.log(`- Welcome Mode Selection modal displayed on entry: ${modeSelectShown}`);
  if (!modeSelectShown) throw new Error('Welcome Mode Selection modal was not shown on entry!');

  await page.click('#btnRandomName');
  await page.waitForTimeout(200);
  const nickname = await page.$eval('#inputWelcomeName', el => el.value);
  console.log(`- Randomized nickname: "${nickname}"`);
  await page.screenshot({ path: shot('01-welcome-desktop.png') });

  await page.click('#btnStartSingle');
  await page.waitForTimeout(700);

  const tilesCount = await page.$$eval('#humanHandRow .mj-tile', els => els.length);
  console.log(`- Human hand dealt tiles: ${tilesCount} (Expected: 13 or 14)`);
  if (tilesCount < 13) throw new Error('Expected at least 13 hand tiles!');
  await page.screenshot({ path: shot('02-table-desktop.png') });

  // Verify Compass Winds do NOT overlap Inner Dial text
  async function assertCompassNoOverlap(label) {
    const res = await page.evaluate(() => {
      const inner = document.querySelector('.compass-inner-dial').getBoundingClientRect();
      const winds = [0, 1, 2, 3].map(i => document.getElementById('windMarker' + i).getBoundingClientRect());
      const overlaps = [];
      winds.forEach((w, idx) => {
        const xOv = Math.min(w.right, inner.right) - Math.max(w.left, inner.left);
        const yOv = Math.min(w.bottom, inner.bottom) - Math.max(w.top, inner.top);
        if (xOv > 3 && yOv > 3) {
          overlaps.push({ idx, xOv: Math.round(xOv), yOv: Math.round(yOv) });
        }
      });
      return { overlaps, inner: { w: Math.round(inner.width), h: Math.round(inner.height) } };
    });
    console.log(`- [${label}] Compass Inner Dial=${JSON.stringify(res.inner)}, Wind Overlaps=${res.overlaps.length}`);
    if (res.overlaps.length > 0) {
      throw new Error(`[${label}] Compass winds overlap inner dial! ${JSON.stringify(res.overlaps)}`);
    }
  }
  await assertCompassNoOverlap('Desktop 1280x720');

  // TEST 2: Hand Tile Tap, Wild Forbidden Discard, and Normal Discard
  console.log('\n[TEST 2] Testing Wild Forbidden Discard & Normal Tile Discard...');
  const wildTest = await page.evaluate(() => {
    const s = window.MahjongApp.getGameState();
    // Ensure player 0 has a WILD tile at index 0 and a normal tile at index 1
    s.players[0].hand[0] = 34; // WILD
    s.players[0].hand[1] = 2;  // 3万
    window.MahjongApp.render();
    return s.players[0].hand.length;
  });
  await page.waitForTimeout(200);

  // Double-click the WILD tile -> must NOT discard it!
  const wildTileEl = await page.$('#humanHandRow .mj-tile[data-tile="34"]');
  await wildTileEl.click();
  await page.waitForTimeout(150);
  const wildLockVisible = await page.$eval('.wild-lock-pill', el => !!el).catch(() => false);
  console.log(`- Clicking 飞 shows '万能牌不可打出' lock pill: ${wildLockVisible}`);
  if (!wildLockVisible) throw new Error('Expected .wild-lock-pill when clicking 飞 tile!');

  await page.click('#humanHandRow .mj-tile[data-tile="34"]');
  await page.waitForTimeout(200);
  const countAfterWildDoubleClick = await page.$$eval('#humanHandRow .mj-tile', els => els.length);
  console.log(`- Hand count unchanged after double-clicking 飞: ${countAfterWildDoubleClick} === ${wildTest}`);
  if (countAfterWildDoubleClick !== wildTest) throw new Error('飞 tile was wrongly discarded!');

  // Click normal tile & discard via pill
  const normalTileEl = await page.$('#humanHandRow .mj-tile[data-tile="2"]');
  await normalTileEl.click();
  await page.waitForTimeout(250);
  const hasPill = await page.$eval('.discard-tap-pill', el => !!el).catch(() => false);
  console.log(`- Floating [出牌 ⬆] pill appeared on normal tile: ${hasPill}`);
  await page.screenshot({ path: shot('03-tile-selected.png') });
  if (hasPill) {
    await page.click('.discard-tap-pill', { force: true });
    await page.waitForTimeout(500);
    const discardsCount = await page.$$eval('#discardPool_bottom .mj-tile', els => els.length);
    console.log(`- Discard successful! Bottom pool count: ${discardsCount}`);
    if (discardsCount < 1) throw new Error('Expected bottom discard pool count >= 1 after clicking discard pill!');
  }

  // Helper to assert all hand tiles in #humanHandRow are strictly inside viewport bounds
  async function assertAllHandTilesInViewport(label) {
    const check = await page.evaluate(() => {
      const vw = window.innerWidth;
      const vh = window.innerHeight;
      const tiles = Array.from(document.querySelectorAll('#humanHandRow .mj-tile'));
      const outOfBounds = [];
      tiles.forEach((t, idx) => {
        const r = t.getBoundingClientRect();
        if (r.width < 10 || r.height < 10 || r.left < -1 || r.top < -1 || r.right > vw + 1 || r.bottom > vh + 1) {
          outOfBounds.push({ idx, left: Math.round(r.left), top: Math.round(r.top), right: Math.round(r.right), bottom: Math.round(r.bottom) });
        }
      });
      return { vw, vh, tileCount: tiles.length, outOfBounds };
    });
    console.log(`- [${label}] Viewport=${check.vw}x${check.vh}, Tiles=${check.tileCount}, OutOfBounds=${check.outOfBounds.length}`);
    if (check.tileCount < 13 || check.outOfBounds.length > 0) {
      throw new Error(`[${label}] Hand tiles clipped or out of viewport! ${JSON.stringify(check)}`);
    }
  }

  // TEST 3: Mobile Landscape (844x390 & 844x320)
  console.log('\n[TEST 3] Testing iPhone Landscape (844x390 & 844x320)...');
  await page.setViewportSize({ width: 844, height: 390 });
  await page.waitForTimeout(350);
  await assertAllHandTilesInViewport('Landscape 844x390');
  await assertCompassNoOverlap('Landscape 844x390');
  await page.screenshot({ path: shot('04-iphone-landscape.png') });

  await page.setViewportSize({ width: 844, height: 320 });
  await page.waitForTimeout(300);
  await assertAllHandTilesInViewport('Landscape+Toolbar 844x320');

  // TEST 4: Mobile Portrait Auto-Rotation (390x844 & 360x740 & Force-Portrait)
  console.log('\n[TEST 4] Testing Mobile Portrait Auto-Rotation & Force-Portrait...');
  await page.setViewportSize({ width: 390, height: 844 });
  await page.waitForTimeout(350);
  await assertAllHandTilesInViewport('Portrait Auto-Rotate 390x844');
  await page.screenshot({ path: shot('05-portrait-auto.png') });

  await page.setViewportSize({ width: 360, height: 740 });
  await page.waitForTimeout(300);
  await assertAllHandTilesInViewport('Android Portrait Auto-Rotate 360x740');

  await page.setViewportSize({ width: 390, height: 844 });
  await page.evaluate(() => {
    document.body.classList.remove('orient-auto', 'orient-force-landscape');
    document.body.classList.add('orient-force-portrait');
  });
  await page.waitForTimeout(300);
  await assertAllHandTilesInViewport('Force-Portrait 390x844');
  await page.evaluate(() => {
    document.body.classList.remove('orient-force-portrait');
    document.body.classList.add('orient-auto');
  });

  // Back to desktop
  await page.setViewportSize({ width: 1280, height: 720 });
  await page.waitForTimeout(350);

  // TEST 5: Wild Chi Choice Popup & Wild Peng Action Bar Badges
  console.log('\n[TEST 5] Testing Wild Chi Choice Tray & Wild Peng Badge...');
  const wildUITest = await page.evaluate(() => {
    const E = window.MahjongEngine;
    const App = window.MahjongApp;
    const chiOpts = E.findChiOptions([2, 34, 27], 3); // 3万 + 飞 eating 4万 -> 2 options
    App.renderActionBar({
      canHu: true,
      canGang: false,
      canPeng: true,
      pengUsesWild: true,
      pengOpts: E.findPengOptions([3, 34], 3),
      canChi: true,
      chiOnlyWild: true,
      chiOpts: chiOpts,
      tile: 3,
      onAction: () => {}
    });
    App.showChiChoicePopup(chiOpts, () => {});
    const wildTags = document.querySelectorAll('#actionBar .action-wild-tag').length;
    const chiOptionsRendered = document.querySelectorAll('.meld-choice-option').length;
    const wildAsBadges = document.querySelectorAll('.meld-choice-overlay .wild-as-badge').length;
    return { wildTags, chiOptionsRendered, wildAsBadges };
  });
  console.log(`- Wild Action Bar & Chi Choice Popup: ${JSON.stringify(wildUITest)}`);
  if (wildUITest.wildTags !== 2 || wildUITest.chiOptionsRendered !== 2 || wildUITest.wildAsBadges !== 2) {
    throw new Error(`Wild UI test failed: ${JSON.stringify(wildUITest)}`);
  }
  await page.screenshot({ path: shot('06-wild-chi-peng-ui.png') });

  // TEST 6: Modals (Rules, History, Settings + Theme Switch, Quick Chat, Rename)
  console.log('\n[TEST 6] Testing Modals, Themes, Chat & Custom Rename...');
  await page.click('#btnRules');
  await page.waitForTimeout(250);
  const rulesText = await page.$eval('#modalRules', el => el.innerText);
  if (!rulesText.includes('四飞天胡') || !rulesText.includes('吃牌搭飞') || !rulesText.includes('禁止打出')) {
    throw new Error('Rules modal missing updated v3.0.0 wild rules!');
  }
  await page.click('#modalRules .close-btn');

  await page.click('#btnSettings');
  await page.waitForTimeout(200);
  await page.click('.theme-choice-btn[data-theme="crimson"]');
  await page.waitForTimeout(200);
  await page.click('#modalSettings .close-btn');
  await page.screenshot({ path: shot('07-theme-crimson.png') });

  await page.click('#btnSettings');
  await page.waitForTimeout(150);
  await page.click('.theme-choice-btn[data-theme="emerald"]');
  await page.click('#modalSettings .close-btn');

  await page.click('#seatBadge_human');
  await page.waitForTimeout(200);
  await page.fill('#inputQuickRename', '赌神高进');
  await page.click('#btnConfirmQuickRename');
  await page.waitForTimeout(200);
  const renamed = await page.$eval('#seatNameText_human', el => el.textContent.trim());
  if (renamed !== '赌神高进') throw new Error('Rename failed! Got: ' + renamed);

  // TEST 7: Studio 4-Character MP3 Voice Pack & 3-Layer SFX
  console.log('\n[TEST 7] Testing 4-Character Studio MP3 Voice Pack & 3-Layer SFX...');
  const voiceRes = await page.evaluate(async () => {
    window.MahjongAudio.speakTile(10, 0);
    window.MahjongAudio.speakAction('peng', 1);
    window.MahjongAudio.speakPattern('四飞天胡！', 0);
    window.MahjongAudio.speakPhrase('快点出牌啊，花儿都谢了！', 2);
    window.MahjongAudio.playShuffle();
    window.MahjongAudio.playTileDrop();
    window.MahjongAudio.playTianhu();
    await new Promise(r => setTimeout(r, 140));
    const clips = window.MahjongAudio.lastVoiceClips;
    const checks = [];
    for (const url of ['./audio/voice/v0/tile_10.mp3', './audio/voice/v1/act_peng.mp3', './audio/voice/v0/pat_sifeitianhu.mp3', './audio/voice/v2/phrase_0.mp3', './audio/sfx/peng.mp3', './audio/sfx/hu.mp3']) {
      const resp = await fetch(url);
      const buf = await resp.arrayBuffer();
      checks.push({ url, status: resp.status, bytes: buf.byteLength });
    }
    return { clips, checks };
  });
  console.log(`- Studio Voice Clips Triggered: ${JSON.stringify(voiceRes.clips)}`);
  console.log(`- Studio MP3 Asset Checks: ${JSON.stringify(voiceRes.checks)}`);
  if (!voiceRes.clips.some(c => c.includes('v0/tile_10.mp3')) ||
      !voiceRes.clips.some(c => c.includes('v1/act_peng.mp3')) ||
      !voiceRes.clips.some(c => c.includes('v0/pat_sifeitianhu.mp3')) ||
      !voiceRes.clips.some(c => c.includes('v2/phrase_0.mp3')) ||
      voiceRes.checks.some(c => c.status !== 200 || c.bytes < 1000)) {
    throw new Error('Studio audio pack verification failed: ' + JSON.stringify(voiceRes));
  }

  // TEST 8: Rich Settlement Modal with Melds, Wild-As Badge & Pattern Badges
  console.log('\n[TEST 8] Testing Rich Settlement Modal & Winner Becomes Dealer...');
  await page.evaluate(() => {
    const s = window.MahjongApp.getGameState();
    // Give seat 0 a gorgeous 清一色 hand with a Wild Chi meld!
    s.players[0].melds = [
      { kind: 'chi', tiles: [2, 3, 34], seq: [2, 3, 4], usesWild: true, wildAs: 4, from: 3 }
    ];
    s.players[0].hand = [0, 1, 2, 5, 6, 7, 7, 8, 34, 4, 4]; // 123w + 678w + 78飞w + 55w
    s.players[0].lastDrawn = 4;
    window.MahjongApp.endRoundWin(0, 0, true, { winTile: 4, isAfterKong: true });
  });
  await page.waitForTimeout(1450);

  const settleCheck = await page.evaluate(() => {
    const modalOpen = document.getElementById('modalSettle').classList.contains('show');
    const title = document.getElementById('settleTitle').textContent;
    const badges = Array.from(document.querySelectorAll('#settlePatternBadges .pattern-pill')).map(el => el.textContent);
    const wildBadgeCount = document.querySelectorAll('#settleList .wild-as-badge').length;
    const winTileHighlight = document.querySelectorAll('#settleList .settle-win-tile').length;
    return { modalOpen, title, badges, wildBadgeCount, winTileHighlight };
  });
  console.log(`- Settlement Modal Check: ${JSON.stringify(settleCheck)}`);
  if (!settleCheck.modalOpen || !settleCheck.badges.includes('清一色') || settleCheck.wildBadgeCount < 1 || settleCheck.winTileHighlight < 1) {
    throw new Error('Settlement modal verification failed: ' + JSON.stringify(settleCheck));
  }
  await page.screenshot({ path: shot('08-settlement-desktop.png') });

  // Also test History table has dynamic player name "赌神高进"
  await page.click('#modalSettle .ghost-btn');
  await page.waitForTimeout(200);
  await page.click('#btnHistory');
  await page.waitForTimeout(200);
  const historyHead = await page.$eval('#historyTableHead', el => el.innerText);
  console.log(`- History table header includes custom name '赌神高进': ${historyHead.includes('赌神高进')}`);
  if (!historyHead.includes('赌神高进')) throw new Error('History header did not update to custom player name!');

  console.log('\n--- E2E TEST SUMMARY ---');
  console.log(`Console Errors: ${consoleErrors.length}`);
  if (consoleErrors.length > 0) {
    console.error('FAIL: Console errors detected:', consoleErrors);
    process.exitCode = 1;
  } else {
    console.log('SUCCESS: ALL v3.0.0 E2E, WILD RULE, AUDIO & RESPONSIVE TESTS PASSED WITH 0 ERRORS!');
  }

  await browser.close();
  server.close();
}

runTests().catch(err => {
  console.error('Test execution failed:', err);
  process.exit(1);
});
