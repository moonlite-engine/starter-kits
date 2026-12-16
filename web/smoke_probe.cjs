// BLADE ECHO browser smoke test (headed Chromium + WebGPU via Vulkan).
//
// Usage:
//   (cd web/dist && python3 -m http.server 8792)
//   PLAYWRIGHT_PATH=/path/to/playwright xvfb-run -a node web/smoke_probe.cjs
//
// Env:
//   BLADE_URL        page URL (default http://127.0.0.1:8792/index.html)
//   PLAYWRIGHT_PATH  module path to playwright (default: require('playwright'))
//   SHOT_DIR         screenshot output (default ./screenshots)
const fs = require('fs');
const path = require('path');
const pw = require(process.env.PLAYWRIGHT_PATH || 'playwright');
const { chromium } = pw;
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

const URL = process.env.BLADE_URL || 'http://127.0.0.1:8792/index.html';
const SHOT_DIR = process.env.SHOT_DIR || path.join(__dirname, 'screenshots');
fs.mkdirSync(SHOT_DIR, { recursive: true });
const SHOT = (name) => path.join(SHOT_DIR, name);

(async () => {
  const browser = await chromium.launch({
    headless: false,
    args: [
      '--enable-unsafe-webgpu', '--ignore-gpu-blocklist', '--enable-features=Vulkan',
      '--use-angle=vulkan', '--disable-vulkan-surface', '--no-sandbox',
      '--autoplay-policy=no-user-gesture-required',
    ],
  });

  const bad = [];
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
  await page.goto(URL, { waitUntil: 'load', timeout: 60000 });
  await page.waitForFunction(() => {
    const b = document.querySelector('#btn-start');
    return b && !b.disabled;
  }, null, { timeout: 30000 });
  await sleep(1600);
  const titleState = await page.evaluate(() => ({
    titleVisible: document.querySelector('#title').classList.contains('visible'),
    loadingHidden: document.querySelector('#loading').classList.contains('hidden'),
    fatalVisible: document.querySelector('#fatal').classList.contains('visible'),
    status: document.querySelector('#status-text').textContent,
  }));
  await page.screenshot({ path: SHOT('title.png') });

  await page.click('#btn-start');
  await sleep(2100);
  const audio = await page.evaluate(() => ({
    ready: !!(window.BladeAudio && window.BladeAudio.ready),
    state: window.BladeAudio ? window.BladeAudio.state : 'none',
    music: !!window.__bladeMusic,
  }));
  await page.screenshot({ path: SHOT('gameplay.png') });

  // Slash / move / dash / cyclone.
  await page.mouse.move(900, 330);
  await page.mouse.down({ button: 'left' });
  await page.keyboard.down('KeyD');
  await sleep(420);
  await page.keyboard.press('Space');
  await sleep(220);
  await page.keyboard.up('KeyD');
  await page.mouse.click(790, 380, { button: 'right' });
  await sleep(320);
  await page.screenshot({ path: SHOT('combat.png') });
  await page.mouse.up({ button: 'left' });
  await sleep(300);

  // Pause via utility button, resume, mute toggle.
  await page.click('#btn-pause');
  await sleep(300);
  const paused = await page.evaluate(() => ({
    pausedClass: document.querySelector('#stage').classList.contains('paused'),
    audioPaused: window.BladeAudio ? window.BladeAudio.paused : null,
  }));
  await page.screenshot({ path: SHOT('pause.png') });
  await page.click('#btn-pause');
  await sleep(250);
  await page.click('#btn-mute');
  const muted = await page.evaluate(() => window.BladeAudio ? window.BladeAudio.muted : null);
  await page.click('#btn-mute');
  await sleep(200);

  // ---------- Autoplay session (full run to victory) ----------
  const auto = await browser.newPage({ viewport: { width: 1280, height: 720 } });
  const autoErrors = [];
  let autoPass = null;
  auto.on('console', (m) => {
    const t = m.text();
    if (m.type() === 'error') autoErrors.push(t);
    if (t.indexOf('[selftest] PASS action') >= 0) autoPass = t;
  });
  auto.on('pageerror', (e) => autoErrors.push('pageerror: ' + e.message));
  await auto.goto(URL + '?autoplay=1', { waitUntil: 'load', timeout: 60000 });
  await auto.waitForFunction(() => document.querySelector('#util-bar').classList.contains('visible'), null, { timeout: 30000 });
  await sleep(2700);
  await auto.screenshot({ path: SHOT('wave1.png') });
  await sleep(16500);
  await auto.screenshot({ path: SHOT('boss.png') });
  const t0 = Date.now();
  while (!autoPass && Date.now() - t0 < 26000) await sleep(400);
  await sleep(1300);
  await auto.screenshot({ path: SHOT('victory.png') });
  await auto.close();
  await sleep(400);

  // Simple rAF frame pacing sample on the interactive page while still running.
  await page.evaluate(() => {
    window.__fpsFrames = 0;
    const start = performance.now();
    window.__fpsStart = start;
    function tick(now) {
      window.__fpsFrames++;
      if (now - start < 1500) requestAnimationFrame(tick);
    }
    requestAnimationFrame(tick);
  });
  await sleep(1900);
  const fpsInfo = await page.evaluate(() => {
    const elapsed = (performance.now() - window.__fpsStart) / 1000;
    return { frames: window.__fpsFrames, fps: Math.round(window.__fpsFrames / Math.max(0.001, elapsed)) };
  });

  const report = { titleState, audio, paused, muted, autoPass, fps: fpsInfo, errors, autoErrors };
  console.log(JSON.stringify(report, null, 2));
  await browser.close();
  if (!autoPass || errors.length || autoErrors.length || !paused.pausedClass || !muted) {
    process.exit(1);
  }
})();
