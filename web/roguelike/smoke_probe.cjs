// EMBERDEEP browser smoke test (headed Chromium + WebGPU via Vulkan + WebGL2 fallback).
//
// Usage:
//   (cd web/roguelike/dist && python3 -m http.server 8796)
//   PLAYWRIGHT_PATH=/path/to/playwright xvfb-run -a node web/roguelike/smoke_probe.cjs
//
// Env:
//   EMBER_URL        page URL (default http://127.0.0.1:8796/index.html)
//   PLAYWRIGHT_PATH  module path to playwright (default: require('playwright'))
//   SHOT_DIR         screenshot output (default ./screenshots)
//   EMBER_FULL_RUN   set to 0 to skip the full three-depth autoplay descent
//   EMBER_WEBGL2     set to 0 to skip the WebGL2 fallback session
const fs = require('fs');
const path = require('path');
const pw = require(process.env.PLAYWRIGHT_PATH || 'playwright');
const { chromium } = pw;
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

const URL = process.env.EMBER_URL || 'http://127.0.0.1:8796/index.html';
const SHOT_DIR = process.env.SHOT_DIR || path.join(__dirname, 'screenshots');
const FULL_RUN = process.env.EMBER_FULL_RUN !== '0';
const WEBGL2_CHECK = process.env.EMBER_WEBGL2 !== '0';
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
  }, null, { timeout: 40000 });
  await sleep(1800);
  const titleState = await page.evaluate(() => ({
    backend: window.__emberBackend || 'none',
    titleVisible: document.querySelector('#title').classList.contains('visible'),
    loadingHidden: document.querySelector('#loading').classList.contains('hidden'),
    fatalVisible: document.querySelector('#fatal').classList.contains('visible'),
    status: document.querySelector('#status-text').textContent,
    gameState: JSON.parse(JSON.stringify(window.__emberGameState || {})),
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
    ready: !!(window.EmberAudio && window.EmberAudio.ready),
    state: window.EmberAudio ? window.EmberAudio.state : 'none',
    music: !!window.__emberMusic,
    phase: window.EmberAudio ? window.EmberAudio.phase : 'none',
    gameState: JSON.parse(JSON.stringify(window.__emberGameState || {})),
  }));
  await page.screenshot({ path: SHOT('start-room.png') });

  // Walk out of the start room through the north gate while firing.
  await page.mouse.move(640, 300, { steps: 6 });
  await page.keyboard.down('KeyW');
  await sleep(260);
  await page.mouse.down({ button: 'left' });
  await sleep(900);
  await page.keyboard.up('KeyW');
  await sleep(1500);
  await page.screenshot({ path: SHOT('combat.png') });
  await page.mouse.up({ button: 'left' });

  // Nova + dash through the telegraphs.
  await page.keyboard.down('KeyD');
  await page.mouse.down({ button: 'right' });
  await sleep(180);
  await page.mouse.up({ button: 'right' });
  await page.keyboard.press('Space');
  await sleep(420);
  await page.keyboard.up('KeyD');
  await page.screenshot({ path: SHOT('nova-dash.png') });

  // Pause via utility button, switch language while paused, resume, mute toggle.
  await page.evaluate(() => document.getElementById('btn-pause').click());
  await sleep(400);
  const paused = await page.evaluate(() => ({
    pausedClass: document.querySelector('#stage').classList.contains('paused'),
    audioPaused: window.EmberAudio ? window.EmberAudio.paused : null,
    ui: window.__emberUiState ? window.__emberUiState() : null,
    gameState: JSON.parse(JSON.stringify(window.__emberGameState || {})),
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
  const muted = await page.evaluate(() => window.EmberAudio ? window.EmberAudio.muted : null);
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
  await page.close();

  // ---------- WebGL2 fallback session (hide navigator.gpu) ----------
  let gl2Title = null;
  let gl2Start = null;
  let gl2Play = null;
  let gl2Logs = [];
  const gl2Errors = [];
  if (WEBGL2_CHECK) {
    const gl2Page = await browser.newPage({ viewport: { width: 1280, height: 720 } });
    await gl2Page.addInitScript(() => {
      try {
        Object.defineProperty(Navigator.prototype, 'gpu', { get: () => undefined, configurable: true });
      } catch (e) {}
      try {
        Object.defineProperty(navigator, 'gpu', { value: undefined, configurable: true });
      } catch (e) {}
    });
    gl2Page.on('console', (m) => {
      const t = m.text();
      if (t.indexOf('WebGL2') >= 0) gl2Logs.push(t);
      if (m.type() === 'error') gl2Errors.push(t);
    });
    gl2Page.on('pageerror', (e) => gl2Errors.push('pageerror: ' + e.message));
    gl2Page.on('requestfailed', (r) => gl2Errors.push('requestfailed: ' + r.url()));

    await gl2Page.goto(joinQuery(URL, 'lang=zh-CN'), { waitUntil: 'load', timeout: 60000 });
    await gl2Page.waitForFunction(() => {
      const b = document.querySelector('#btn-start');
      return b && !b.disabled;
    }, null, { timeout: 40000 });
    await sleep(1600);
    gl2Title = await gl2Page.evaluate(() => ({
      backend: window.__emberBackend || 'none',
      hasNavigatorGpu: !!(navigator && navigator.gpu),
      titleVisible: document.querySelector('#title').classList.contains('visible'),
      loadingHidden: document.querySelector('#loading').classList.contains('hidden'),
      fatalVisible: document.querySelector('#fatal').classList.contains('visible'),
      status: document.querySelector('#status-text').textContent,
    }));
    await gl2Page.screenshot({ path: SHOT('webgl2-title.png') });

    await gl2Page.click('#btn-start');
    await sleep(1600);
    gl2Start = await gl2Page.evaluate(() => ({
      backend: window.__emberBackend || 'none',
      audioState: window.EmberAudio ? window.EmberAudio.state : 'none',
      gameState: JSON.parse(JSON.stringify(window.__emberGameState || {})),
    }));
    await gl2Page.mouse.move(640, 320, { steps: 4 });
    await gl2Page.keyboard.down('KeyW');
    await gl2Page.mouse.down({ button: 'left' });
    await sleep(900);
    await gl2Page.keyboard.up('KeyW');
    await gl2Page.keyboard.press('Space');
    await sleep(1200);
    await gl2Page.mouse.up({ button: 'left' });
    await gl2Page.screenshot({ path: SHOT('webgl2-combat.png') });
    gl2Play = await gl2Page.evaluate(() => ({
      backend: window.__emberBackend || 'none',
      fatalVisible: document.querySelector('#fatal').classList.contains('visible'),
      gameState: JSON.parse(JSON.stringify(window.__emberGameState || {})),
    }));
    await gl2Page.close();
  }

  // ---------- Autoplay session (full three-depth descent) ----------
  let autoPass = null;
  let autoState = null;
  const autoErrors = [];
  if (FULL_RUN) {
    const auto = await browser.newPage({ viewport: { width: 1280, height: 720 } });
    auto.on('console', (m) => {
      const t = m.text();
      if (m.type() === 'error') autoErrors.push(t);
      if (t.indexOf('[selftest] PASS roguelike') >= 0) autoPass = t;
    });
    auto.on('pageerror', (e) => autoErrors.push('pageerror: ' + e.message));
    await auto.goto(joinQuery(URL, 'autoplay=1&lang=zh-CN'), { waitUntil: 'load', timeout: 60000 });
    await auto.waitForFunction(() => document.querySelector('#util-bar').classList.contains('visible'), null, { timeout: 40000 });

    const waitRoom = async (pred, timeout, label) => {
      try {
        await auto.waitForFunction(pred, null, { timeout: timeout });
        return true;
      } catch (e) {
        autoErrors.push('timeout waiting for ' + label);
        return false;
      }
    };

    await waitRoom(() => window.__emberGameState && window.__emberGameState.room === 'combat', 40000, 'depth 1 combat');
    await sleep(2600);
    await auto.screenshot({ path: SHOT('auto-combat-1.png') });

    await waitRoom(() => window.__emberGameState && window.__emberGameState.room === 'boss', 90000, 'depth 1 boss');
    await sleep(3000);
    await auto.screenshot({ path: SHOT('auto-boss-1.png') });

    await waitRoom(() => window.__emberGameState && window.__emberGameState.depth === 2 && window.__emberGameState.room === 'combat',
      90000, 'depth 2 combat');
    await sleep(2600);
    await auto.screenshot({ path: SHOT('auto-combat-2.png') });

    await waitRoom(() => window.__emberGameState && window.__emberGameState.depth === 3 && window.__emberGameState.room === 'boss',
      120000, 'depth 3 boss');
    await sleep(3400);
    await auto.screenshot({ path: SHOT('auto-boss-3.png') });

    const t0 = Date.now();
    while (!autoPass && Date.now() - t0 < 150000) await sleep(400);
    await sleep(1500);
    await auto.screenshot({ path: SHOT('auto-result.png') });
    autoState = await auto.evaluate(() => ({
      gameState: JSON.parse(JSON.stringify(window.__emberGameState || {})),
      result: window.__emberResult || null,
      audioPhase: window.EmberAudio ? window.EmberAudio.phase : 'none',
    }));
    await auto.close();
  }

  const report = {
    titleState, titleEn, audio, paused, pausedEn, muted, fps: fpsInfo,
    gl2Title, gl2Start, gl2Play, gl2Logs: gl2Logs.slice(0, 4), gl2Errors,
    autoPass, autoState, errors, autoErrors,
  };
  console.log(JSON.stringify(report, null, 2));
  await browser.close();
  if (errors.length || gl2Errors.length || autoErrors.length ||
      !paused.pausedClass || !paused.audioPaused || !muted ||
      titleState.lang !== 'zh-CN' || titleEn.lang !== 'en-US' || pausedEn.lang !== 'en-US') {
    process.exit(1);
  }
  if (WEBGL2_CHECK && (!gl2Title || gl2Title.backend !== 'webgl2' || gl2Title.hasNavigatorGpu ||
      !gl2Title.titleVisible || gl2Title.fatalVisible || !gl2Start || gl2Start.gameState.mode !== 'playing' ||
      !gl2Play || gl2Play.backend !== 'webgl2' || gl2Play.fatalVisible)) {
    process.exit(1);
  }
  if (FULL_RUN && !autoPass) {
    process.exit(1);
  }
})();
