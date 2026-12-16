// LANTERN SKYWAY browser smoke test (headed Chromium + WebGPU via Vulkan).
//
// Usage:
//   (cd web/platformer/dist && python3 -m http.server 8793)
//   PLAYWRIGHT_PATH=/path/to/playwright xvfb-run -a node web/platformer/smoke_probe.cjs
//
// Env:
//   SKY_URL          page URL (default http://127.0.0.1:8793/index.html)
//   PLAYWRIGHT_PATH  module path to playwright (default: require('playwright'))
//   SHOT_DIR         screenshot output (default ./screenshots)
const fs = require('fs');
const path = require('path');
const pw = require(process.env.PLAYWRIGHT_PATH || 'playwright');
const { chromium } = pw;
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

const URL = process.env.SKY_URL || 'http://127.0.0.1:8793/index.html';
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
    gameState: JSON.parse(JSON.stringify(window.__skyGameState || {})),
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
    ready: !!(window.SkyAudio && window.SkyAudio.ready),
    state: window.SkyAudio ? window.SkyAudio.state : 'none',
    music: !!window.__skyMusic,
    phase: window.SkyAudio ? window.SkyAudio.phase : 'none',
    stage: window.__skyStage || 0,
    gameState: JSON.parse(JSON.stringify(window.__skyGameState || {})),
  }));
  await page.screenshot({ path: SHOT('gameplay.png') });

  // Run right, jump/double jump, glide, dash, land.
  await page.keyboard.down('KeyD');
  await sleep(500);
  await page.keyboard.press('Space');
  await sleep(260);
  await page.keyboard.press('Space');
  await sleep(180);
  await page.keyboard.down('Space');
  await sleep(260);
  await page.screenshot({ path: SHOT('glide.png') });
  await page.keyboard.up('Space');
  await sleep(160);
  await page.keyboard.down('ShiftLeft');
  await sleep(90);
  await page.screenshot({ path: SHOT('dash.png') });
  await page.keyboard.up('ShiftLeft');
  await sleep(220);
  await page.keyboard.up('KeyD');
  await sleep(400);

  // Pause via utility button, resume, mute toggle.
  await page.click('#btn-pause');
  await sleep(350);
  const paused = await page.evaluate(() => ({
    pausedClass: document.querySelector('#stage').classList.contains('paused'),
    audioPaused: window.SkyAudio ? window.SkyAudio.paused : null,
    ui: window.__skyUiState ? window.__skyUiState() : null,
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
  await sleep(300);
  await page.click('#btn-pause');
  await sleep(300);
  await page.click('#btn-mute');
  await sleep(120);
  const muted = await page.evaluate(() => window.SkyAudio ? window.SkyAudio.muted : null);
  await page.click('#btn-mute');
  await sleep(180);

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

  // ---------- Autoplay session (full 3-stage run) ----------
  const auto = await browser.newPage({ viewport: { width: 1280, height: 720 } });
  const autoErrors = [];
  let autoPass = null;
  auto.on('console', (m) => {
    const t = m.text();
    if (m.type() === 'error') autoErrors.push(t);
    if (t.indexOf('[selftest] PASS platformer') >= 0) autoPass = t;
  });
  auto.on('pageerror', (e) => autoErrors.push('pageerror: ' + e.message));
  await auto.goto(joinQuery(URL, 'autoplay=1&lang=zh-CN'), { waitUntil: 'load', timeout: 60000 });
  await auto.waitForFunction(() => document.querySelector('#util-bar').classList.contains('visible'), null, { timeout: 30000 });
  await sleep(2600);
  await auto.screenshot({ path: SHOT('stage1.png') });

  // Stage 1 goal + clear card.
  await auto.waitForFunction(() => window.__skyGameState && window.__skyGameState.mode === 'clear', null, { timeout: 25000 });
  await auto.screenshot({ path: SHOT('goal.png') });
  await sleep(360);
  await auto.screenshot({ path: SHOT('clear.png') });

  // Stage 2.
  await auto.waitForFunction(() => window.__skyStage === 2 && window.__skyGameState.mode === 'playing', null, { timeout: 15000 });
  await sleep(3300);
  await auto.screenshot({ path: SHOT('stage2.png') });

  // Stage 3.
  await auto.waitForFunction(() => window.__skyStage === 3 && window.__skyGameState.mode === 'playing', null, { timeout: 22000 });
  await sleep(3900);
  await auto.screenshot({ path: SHOT('stage3.png') });

  const t0 = Date.now();
  while (!autoPass && Date.now() - t0 < 30000) await sleep(300);
  await sleep(1300);
  await auto.screenshot({ path: SHOT('victory.png') });
  const autoState = await auto.evaluate(() => ({
    gameState: JSON.parse(JSON.stringify(window.__skyGameState || {})),
    stage: window.__skyStage || 0,
    final: window.__skyGameState && window.__skyGameState.mode,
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
