// STARFORGE PROTOCOL browser smoke test (headed Chromium + WebGPU via Vulkan).
//
// Usage:
//   (cd web/fps/dist && python3 -m http.server 8795)
//   PLAYWRIGHT_PATH=/path/to/playwright xvfb-run -a node web/fps/smoke_probe.cjs
//
// Env:
//   FORGE_URL        page URL (default http://127.0.0.1:8795/index.html)
//   PLAYWRIGHT_PATH  module path to playwright (default: require('playwright'))
//   SHOT_DIR         screenshot output (default ./screenshots)
const fs = require('fs');
const path = require('path');
const pw = require(process.env.PLAYWRIGHT_PATH || 'playwright');
const { chromium } = pw;
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

const URL = process.env.FORGE_URL || 'http://127.0.0.1:8795/index.html';
const SHOT_DIR = process.env.SHOT_DIR || path.join(__dirname, 'screenshots');
fs.mkdirSync(SHOT_DIR, { recursive: true });
const SHOT = (name) => path.join(SHOT_DIR, name);
const joinQuery = (u, q) => u + (u.indexOf('?') >= 0 ? '&' : '?') + q;

(async () => {
  const browser = await chromium.launch({
    headless: false,
    args: [
      '--enable-unsafe-webgpu', '--ignore-gpu-blocklist', '--enable-features=Vulkan',
      '--use-angle=vulkan', '--disable-vulkan-surface', '--no-sandbox',
      '--autoplay-policy=no-user-gesture-required',
    ],
  });

  function wire(page, bucket) {
    page.on('console', (m) => {
      if (m.type() === 'error') bucket.push(m.text());
    });
    page.on('pageerror', (e) => bucket.push('pageerror: ' + e.message));
    page.on('requestfailed', (r) => bucket.push('requestfailed: ' + r.url()));
  }

  // ---------- Interactive session ----------
  const page = await browser.newPage({ viewport: { width: 1280, height: 720 } });
  const errors = [];
  wire(page, errors);
  await page.goto(joinQuery(URL, 'lang=zh-CN'), { waitUntil: 'load', timeout: 60000 });
  await page.waitForFunction(() => {
    const b = document.querySelector('#btn-start');
    return b && !b.disabled;
  }, null, { timeout: 30000 });
  await sleep(1800);
  const titleState = await page.evaluate(() => ({
    titleVisible: document.querySelector('#title').classList.contains('visible'),
    loadingHidden: document.querySelector('#loading').classList.contains('hidden'),
    fatalVisible: document.querySelector('#fatal').classList.contains('visible'),
    status: document.querySelector('#status-text').textContent,
    gameState: JSON.parse(JSON.stringify(window.__forgeGameState || {})),
    lang: document.documentElement.lang,
    langChip: document.querySelector('#btn-lang-title').textContent,
  }));
  await page.screenshot({ path: SHOT('title.png') });

  // Switch HTML shell + engine locale to English from the title screen.
  await page.click('#btn-lang-title');
  await sleep(450);
  const titleEn = await page.evaluate(() => ({
    lang: document.documentElement.lang,
    main: document.querySelector('#btn-start .btn-main').textContent,
    chip: document.querySelector('#btn-lang-title').textContent,
  }));
  await page.screenshot({ path: SHOT('title-en.png') });
  await page.click('#btn-lang-title');
  await sleep(350);

  await page.click('#btn-start');
  await sleep(1700);
  const audio = await page.evaluate(() => ({
    ready: !!(window.ForgeAudio && window.ForgeAudio.ready),
    state: window.ForgeAudio ? window.ForgeAudio.state : 'none',
    music: !!window.__forgeMusic,
    phase: window.ForgeAudio ? window.ForgeAudio.phase : 'none',
    gameState: JSON.parse(JSON.stringify(window.__forgeGameState || {})),
  }));
  await page.screenshot({ path: SHOT('gameplay.png') });

  // Click the canvas once (captures the cursor when pointer lock is available) and fire.
  await page.mouse.click(640, 400);
  await sleep(250);
  await page.keyboard.down('KeyW');
  await page.mouse.move(680, 390, { steps: 8 });
  await sleep(260);
  await page.mouse.down({ button: 'left' });
  await sleep(520);
  await page.screenshot({ path: SHOT('combat.png') });
  await page.mouse.up({ button: 'left' });
  await page.keyboard.up('KeyW');
  await sleep(200);

  // Weapon switch + reload + dash, then focus bullet-time.
  await page.keyboard.press('Digit2');
  await sleep(320);
  await page.keyboard.down('ShiftLeft');
  await sleep(110);
  await page.keyboard.up('ShiftLeft');
  await sleep(200);
  await page.mouse.down({ button: 'left' });
  await sleep(160);
  await page.mouse.up({ button: 'left' });
  await sleep(220);
  await page.screenshot({ path: SHOT('scatter.png') });
  await page.keyboard.press('Digit1');
  await sleep(260);
  await page.keyboard.press('KeyE');
  await sleep(260);
  await page.mouse.down({ button: 'right' });
  await sleep(520);
  await page.screenshot({ path: SHOT('focus.png') });
  await page.mouse.up({ button: 'right' });
  await sleep(260);

  // Pause via utility button (DOM click keeps working even if the pointer is locked), resume, mute toggle.
  await page.evaluate(() => document.getElementById('btn-pause').click());
  await sleep(400);
  const paused = await page.evaluate(() => ({
    pausedClass: document.querySelector('#stage').classList.contains('paused'),
    audioPaused: window.ForgeAudio ? window.ForgeAudio.paused : null,
    ui: window.__forgeUiState ? window.__forgeUiState() : null,
    gameState: JSON.parse(JSON.stringify(window.__forgeGameState || {})),
  }));
  await page.screenshot({ path: SHOT('pause.png') });
  await page.evaluate(() => document.getElementById('btn-lang').click());
  await sleep(350);
  const pausedEn = await page.evaluate(() => ({
    lang: document.documentElement.lang,
    chip: document.querySelector('#btn-lang').textContent,
  }));
  await page.screenshot({ path: SHOT('pause-en.png') });
  await page.evaluate(() => document.getElementById('btn-lang').click());
  await sleep(260);
  await page.evaluate(() => document.getElementById('btn-pause').click());
  await sleep(320);
  await page.evaluate(() => document.getElementById('btn-mute').click());
  await sleep(140);
  const muted = await page.evaluate(() => window.ForgeAudio ? window.ForgeAudio.muted : null);
  await page.evaluate(() => document.getElementById('btn-mute').click());
  await sleep(160);

  // Frame pacing on the interactive page (measured while it is the only open page).
  const fpsInfo = await page.evaluate(() => new Promise((resolve) => {
    let frames = 0;
    const start = performance.now();
    function tick(now) {
      frames++;
      if (now - start < 2000) {
        requestAnimationFrame(tick);
      } else {
        const elapsed = (now - start) / 1000;
        resolve({ frames: frames, fps: Math.round(frames / Math.max(0.001, elapsed)) });
      }
    }
    requestAnimationFrame(tick);
  }));

  // ---------- Autoplay session (full 4-wave run + boss) ----------
  const auto = await browser.newPage({ viewport: { width: 1280, height: 720 } });
  const autoErrors = [];
  let autoPass = null;
  auto.on('console', (m) => {
    const t = m.text();
    if (m.type() === 'error') autoErrors.push(t);
    if (t.indexOf('[selftest] PASS fps') >= 0) autoPass = t;
  });
  auto.on('pageerror', (e) => autoErrors.push('pageerror: ' + e.message));
  await auto.goto(joinQuery(URL, 'autoplay=1&lang=zh-CN'), { waitUntil: 'load', timeout: 60000 });
  await auto.waitForFunction(() => document.querySelector('#util-bar').classList.contains('visible'), null, { timeout: 30000 });
  await sleep(1600);
  await auto.screenshot({ path: SHOT('wave1.png') });

  await auto.waitForFunction(() => window.__forgeGameState && window.__forgeGameState.wave === 2, null, { timeout: 20000 });
  await sleep(1300);
  await auto.screenshot({ path: SHOT('wave2.png') });

  await auto.waitForFunction(() => window.__forgeGameState && window.__forgeGameState.wave === 3, null, { timeout: 20000 });
  await sleep(1500);
  await auto.screenshot({ path: SHOT('wave3.png') });

  await auto.waitForFunction(() => window.__forgeGameState && window.__forgeGameState.wave >= 4 && window.__forgeGameState.boss >= 1, null, { timeout: 25000 });
  await sleep(2400);
  await auto.screenshot({ path: SHOT('boss.png') });

  const t0 = Date.now();
  while (!autoPass && Date.now() - t0 < 35000) await sleep(300);
  await sleep(1300);
  await auto.screenshot({ path: SHOT('victory.png') });
  const autoState = await auto.evaluate(() => ({
    gameState: JSON.parse(JSON.stringify(window.__forgeGameState || {})),
    final: window.__forgeGameState && window.__forgeGameState.mode,
  }));
  await auto.close();

  const report = { titleState, titleEn, audio, paused, pausedEn, muted, autoPass, autoState, fps: fpsInfo, errors, autoErrors };
  console.log(JSON.stringify(report, null, 2));
  await browser.close();
  if (!autoPass || errors.length || autoErrors.length || !paused.pausedClass || !paused.audioPaused || !muted ||
      titleState.lang !== 'zh-CN' || titleEn.lang !== 'en-US' || pausedEn.lang !== 'en-US') {
    process.exit(1);
  }
})();
