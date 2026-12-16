/* STARFORGE PROTOCOL — generative synth/industrial soundtrack + WebAudio SFX (zero audio assets). */
(function () {
  'use strict';

  const BPM = 112;
  const STEP = 60 / BPM / 4;
  const A = {
    ctx: null, master: null, music: null, sfx: null, reverb: null, delay: null,
    noiseBuf: null, humSrc: null, humGain: null,
    started: false, muted: false, paused: false,
    nextTime: 0, step: 0, timer: null, intensity: 0.5, phase: 'title', stabIdx: 0,
  };

  // D minor palette (one octave and a half).
  const SCALE = [146.83, 174.61, 196.00, 220.00, 233.08, 261.63, 293.66, 329.63,
                 349.23, 392.00, 440.00, 466.16, 523.25, 587.33, 659.25, 698.46];

  // Dm - Bb - Gm - A (dark, driving progression).
  const CHORDS = [
    { name: 'Dm', sub: 73.42,  notes: [146.83, 174.61, 220.00, 261.63] },
    { name: 'Bb', sub: 58.27,  notes: [116.54, 146.83, 174.61, 233.08] },
    { name: 'Gm', sub: 49.00,  notes: [98.00, 116.54, 146.83, 196.00] },
    { name: 'A',  sub: 55.00,  notes: [110.00, 138.59, 164.81, 220.00] },
  ];

  // 16-step arpeggio patterns (scale indices, -1 = rest).
  const ARP_PATTERNS = [
    [0, -1, 2, -1, 4, -1, 2, 3, -1, 4, -1, 6, 5, -1, 4, -1],
    [2, -1, 3, 4, -1, 3, -1, 2, 0, -1, 2, -1, 4, 3, -1, 5],
    [0, 2, -1, 3, -1, 4, 5, -1, 4, -1, 3, 2, -1, 3, 4, -1],
    [4, -1, 5, -1, 7, 6, -1, 5, 4, -1, 6, -1, 7, -1, 8, -1],
  ];

  function makeImpulse(ctx, seconds, decay) {
    const len = Math.floor(ctx.sampleRate * seconds);
    const buf = ctx.createBuffer(2, len, ctx.sampleRate);
    for (let ch = 0; ch < 2; ch++) {
      const d = buf.getChannelData(ch);
      for (let i = 0; i < len; i++) {
        const t = i / len;
        d[i] = (Math.random() * 2 - 1) * Math.pow(1 - t, decay) * (i < 600 ? i / 600 : 1);
      }
    }
    return buf;
  }

  function makeNoise(ctx) {
    const len = Math.floor(ctx.sampleRate * 1.5);
    const buf = ctx.createBuffer(1, len, ctx.sampleRate);
    const d = buf.getChannelData(0);
    for (let i = 0; i < len; i++) d[i] = Math.random() * 2 - 1;
    return buf;
  }

  function init() {
    if (A.ctx) return true;
    const AC = window.AudioContext || window.webkitAudioContext;
    if (!AC) return false;
    try {
      const ctx = new AC();
      A.ctx = ctx;
      A.master = ctx.createGain();
      A.master.gain.value = A.muted ? 0 : 0.60;
      A.master.connect(ctx.destination);

      const conv = ctx.createConvolver();
      conv.buffer = makeImpulse(ctx, 2.6, 2.8);
      const revOut = ctx.createGain();
      revOut.gain.value = 0.34;
      conv.connect(revOut);
      revOut.connect(A.master);
      A.reverb = conv;

      const delay = ctx.createDelay(0.8);
      delay.delayTime.value = 0.36;
      const fb = ctx.createGain();
      fb.gain.value = 0.24;
      delay.connect(fb);
      fb.connect(delay);
      const dOut = ctx.createGain();
      dOut.gain.value = 0.18;
      delay.connect(dOut);
      dOut.connect(A.master);
      A.delay = delay;

      A.music = ctx.createGain();
      A.music.gain.value = 0.0001;
      A.music.connect(A.master);
      A.music.connect(A.reverb);
      A.music.connect(A.delay);

      A.sfx = ctx.createGain();
      A.sfx.gain.value = 0.9;
      A.sfx.connect(A.master);
      A.sfx.connect(A.reverb);

      A.noiseBuf = makeNoise(ctx);

      // Deep reactor hum bed.
      const osc = ctx.createOscillator();
      osc.type = 'sawtooth';
      osc.frequency.value = 41.2;
      const hf = ctx.createBiquadFilter();
      hf.type = 'lowpass';
      hf.frequency.value = 180;
      hf.Q.value = 2.1;
      const hg = ctx.createGain();
      hg.gain.value = 0.0001;
      osc.connect(hf);
      hf.connect(hg);
      hg.connect(A.master);
      osc.start();
      A.humSrc = osc;
      A.humGain = hg;
      return true;
    } catch (e) {
      return false;
    }
  }

  function env(gainNode, t, attack, peak, decay) {
    const g = gainNode.gain;
    g.cancelScheduledValues(t);
    g.setValueAtTime(0.0001, t);
    g.exponentialRampToValueAtTime(Math.max(0.0002, peak), t + attack);
    g.exponentialRampToValueAtTime(0.0001, t + attack + decay);
  }

  function playTone(opts) {
    const ctx = A.ctx;
    const t = opts.t;
    const osc = ctx.createOscillator();
    const g = ctx.createGain();
    osc.type = opts.type || 'sine';
    osc.frequency.setValueAtTime(opts.freq, t);
    if (opts.freqEnd) osc.frequency.exponentialRampToValueAtTime(Math.max(20, opts.freqEnd), t + opts.dur);
    if (opts.detune) osc.detune.value = opts.detune;
    env(g, t, opts.attack || 0.005, opts.gain || 0.2, opts.dur);
    let node = g;
    if (opts.filterFreq) {
      const f = ctx.createBiquadFilter();
      f.type = opts.filterType || 'lowpass';
      f.frequency.setValueAtTime(opts.filterFreq, t);
      if (opts.filterEnd) f.frequency.exponentialRampToValueAtTime(Math.max(60, opts.filterEnd), t + opts.dur);
      f.Q.value = opts.q || 0.9;
      g.connect(f);
      node = f;
    }
    osc.connect(g);
    node.connect(opts.dest || A.music);
    osc.start(t);
    osc.stop(t + opts.dur + 0.14);
  }

  function playNoise(opts) {
    const ctx = A.ctx;
    const t = opts.t;
    const src = ctx.createBufferSource();
    src.buffer = A.noiseBuf;
    src.loop = true;
    const f = ctx.createBiquadFilter();
    f.type = opts.filterType || 'bandpass';
    f.frequency.setValueAtTime(opts.freq || 1800, t);
    if (opts.freqEnd) f.frequency.exponentialRampToValueAtTime(Math.max(40, opts.freqEnd), t + opts.dur);
    f.Q.value = opts.q || 1.0;
    const g = ctx.createGain();
    env(g, t, opts.attack || 0.004, opts.gain || 0.2, opts.dur);
    src.connect(f);
    f.connect(g);
    g.connect(opts.dest || A.music);
    src.start(t, Math.random() * 1.2);
    src.stop(t + opts.dur + 0.14);
  }

  function kick(t, gain) {
    const ctx = A.ctx;
    const osc = ctx.createOscillator();
    const g = ctx.createGain();
    osc.type = 'sine';
    osc.frequency.setValueAtTime(150, t);
    osc.frequency.exponentialRampToValueAtTime(42, t + 0.14);
    env(g, t, 0.004, gain, 0.22);
    const sat = ctx.createWaveShaper();
    const curve = new Float32Array(64);
    for (let i = 0; i < 64; i++) {
      const x = i / 63 * 2 - 1;
      curve[i] = Math.tanh(x * 1.8);
    }
    sat.curve = curve;
    osc.connect(g);
    g.connect(sat);
    sat.connect(A.music);
    osc.start(t);
    osc.stop(t + 0.36);
  }

  function snare(t, gain) {
    playNoise({ t, dur: 0.14, gain: gain, freq: 1900, freqEnd: 900, q: 0.9, dest: A.music });
    playTone({ t, freq: 190, freqEnd: 120, type: 'triangle', dur: 0.1, gain: gain * 0.7, dest: A.music });
  }

  function hat(t, gain, open) {
    playNoise({ t, dur: open ? 0.11 : 0.04, gain, freq: 7600, q: 1.6, filterType: 'highpass', dest: A.music });
  }

  function bassNote(freq, t, dur, gain) {
    playTone({
      t, freq, type: 'sawtooth', dur, gain,
      attack: 0.008, filterFreq: 780, filterEnd: 170, filterType: 'lowpass', q: 2.2, dest: A.music,
    });
    playTone({ t, freq: freq * 0.5, type: 'square', dur: dur * 0.9, gain: gain * 0.35,
               filterFreq: 240, filterEnd: 90, filterType: 'lowpass', dest: A.music });
  }

  function arpPluck(freq, t, gain, accent) {
    playTone({
      t, freq, type: 'square', dur: accent ? 0.17 : 0.11, gain: accent ? gain * 1.15 : gain,
      attack: 0.003, filterFreq: 3200, filterEnd: 900, filterType: 'lowpass', q: 1.6, dest: A.music,
    });
    playTone({ t: t + 0.004, freq: freq * 2.0, type: 'triangle', dur: 0.09, gain: gain * 0.35, dest: A.music });
  }

  function stab(chord, t, gain) {
    for (let i = 0; i < chord.notes.length; i++) {
      playTone({
        t, freq: chord.notes[i] * 1.0, type: 'sawtooth', dur: 0.22, gain: gain * 0.5,
        attack: 0.004, filterFreq: 2600, filterEnd: 600, filterType: 'lowpass', q: 1.4, dest: A.music,
      });
    }
    playNoise({ t, dur: 0.16, gain: gain * 0.35, freq: 4200, freqEnd: 1400, q: 1.2, dest: A.music });
  }

  function scheduleStep(t, step) {
    const barIdx = Math.floor(step / 16);
    const bar = barIdx % CHORDS.length;
    const s = step % 16;
    const chord = CHORDS[bar];
    const level = A.intensity;
    const phase = A.phase;

    // --- pad + sub foundation ---
    if (s === 0) {
      playTone({ t, freq: chord.sub, type: 'sine', dur: STEP * 16, gain: 0.20, attack: 0.22, dest: A.music });
      for (let i = 0; i < chord.notes.length; i++) {
        playTone({
          t: t + i * 0.04, freq: chord.notes[i], type: 'sawtooth', dur: STEP * 15, gain: 0.036,
          attack: 0.55, filterFreq: 900, filterEnd: 420, filterType: 'lowpass', q: 1.1, dest: A.music,
        });
      }
      playTone({
        t, freq: chord.notes[0] * 1.006, type: 'triangle', dur: STEP * 15, gain: 0.05,
        attack: 0.4, filterFreq: 1400, filterEnd: 600, filterType: 'lowpass', dest: A.music,
      });
    }

    // --- drums (combat / boss) ---
    if (level > 0.42 && phase !== 'title') {
      const boss = (phase === 'boss');
      if (s === 0 || s === 8 || s === 4 || s === 12) kick(t, s % 8 === 0 ? 0.30 : 0.22);
      if (boss && (s === 14 || s === 6)) kick(t, 0.12);
      if (s === 4 || s === 12) snare(t, 0.12 + 0.04 * level);
      if (s % 2 === 0) hat(t, 0.022 + 0.02 * level, false);
      if (boss && s % 4 === 2) hat(t, 0.03, true);
      if (s === 15 && (barIdx % 2 === 1)) {
        playNoise({ t, dur: 0.09, gain: 0.055, freq: 3600, freqEnd: 1200, q: 1.0, dest: A.music });
      }
    } else if (level > 0.3 && s === 0) {
      kick(t, 0.14);
    }

    // --- driving bassline ---
    if (level > 0.35 && phase !== 'title') {
      const bassSteps = [0, 2, 4, 6, 8, 10, 12, 14];
      if (bassSteps.indexOf(s) >= 0) {
        const octave = (s === 6 || s === 14) ? 4 : 2;
        const freq = chord.sub * octave * 0.5; // stays low, octave bump on accents
        const g = 0.115 * (0.8 + 0.2 * level) * ((s === 0 || s === 8) ? 1.0 : 0.8);
        bassNote((s === 6 || s === 14) ? chord.sub * 2 : chord.sub * 1.0, t, STEP * 1.7, g);
      }
    } else if (s === 0 || s === 8) {
      playTone({ t, freq: chord.sub, type: 'triangle', dur: STEP * 7, gain: 0.11, attack: 0.08, dest: A.music });
    }

    // --- arpeggio / lead ---
    const pat = ARP_PATTERNS[bar];
    const idx = pat[s];
    if (idx >= 0 && level > 0.55) {
      const freq = SCALE[(idx + bar * 1) % SCALE.length] * 2;
      const accent = (s % 4 === 0);
      arpPluck(freq, t, 0.075 + 0.035 * level, accent);
    } else if (level <= 0.55 && (s === 0 || s === 6 || s === 10)) {
      const freq = chord.notes[(s / 2) % chord.notes.length];
      playTone({ t, freq: freq * 2, type: 'triangle', dur: 0.4, gain: 0.05, attack: 0.03,
                 filterFreq: 2200, filterEnd: 700, dest: A.music });
    }

    // --- boss stabs ---
    if (phase === 'boss' && (s === 3 || s === 7 || s === 11 || s === 15 || s === 0)) {
      stab(chord, t, 0.07 + 0.03 * level);
    }

    // --- transition / title shimmer ---
    if (phase === 'title' && s === 0 && bar === 0) {
      playTone({ t, freq: 880, type: 'sine', dur: 1.6, gain: 0.035, attack: 0.3, dest: A.music });
      playTone({ t: t + 0.25, freq: 1108.73, type: 'sine', dur: 1.4, gain: 0.026, attack: 0.3, dest: A.music });
    }
    if (phase === 'victory' && s === 0) {
      playTone({ t, freq: 587.33, type: 'triangle', dur: 1.2, gain: 0.07, attack: 0.02, dest: A.music });
    }
  }

  function scheduler() {
    if (!A.ctx || A.paused) return;
    const ctx = A.ctx;
    while (A.nextTime < ctx.currentTime + 0.16) {
      try { scheduleStep(A.nextTime, A.step); } catch (e) {}
      A.nextTime += STEP;
      A.step += 1;
    }
  }

  function start() {
    if (!init()) return false;
    const ctx = A.ctx;
    if (ctx.state === 'suspended') ctx.resume().catch(() => {});
    if (!A.started) {
      A.started = true;
      A.nextTime = ctx.currentTime + 0.14;
      A.step = 0;
      A.music.gain.cancelScheduledValues(ctx.currentTime);
      A.music.gain.setValueAtTime(0.0001, ctx.currentTime);
      A.music.gain.linearRampToValueAtTime(0.46, ctx.currentTime + 2.4);
      if (A.humGain) {
        A.humGain.gain.cancelScheduledValues(ctx.currentTime);
        A.humGain.gain.setValueAtTime(0.0001, ctx.currentTime);
        A.humGain.gain.linearRampToValueAtTime(0.045, ctx.currentTime + 2.8);
      }
      A.timer = setInterval(scheduler, 25);
      setTimeout(function () { if (A.phase === 'title') A.intensity = 0.42; }, 500);
      setTimeout(function () { A.intensity = Math.max(A.intensity, 0.72); }, 2000);
      setTimeout(function () { A.intensity = Math.max(A.intensity, 0.95); }, 5600);
      A.paused = false;
      window.__forgeMusic = true;
    }
    return true;
  }

  function setPhase(mode) {
    A.phase = mode || 'playing';
    if (A.phase === 'title' || A.phase === 'victory') {
      A.intensity = 0.46;
    } else if (A.phase === 'boss') {
      A.intensity = 1.0;
    } else {
      A.intensity = 0.95;
    }
  }

  function setPaused(p) {
    A.paused = !!p;
    if (!A.ctx) return;
    if (A.paused) {
      A.ctx.suspend().catch(() => {});
    } else if (A.started) {
      A.ctx.resume().then(function () {
        A.nextTime = A.ctx.currentTime + 0.06;
      }).catch(() => {});
    }
  }

  function setMuted(m) {
    A.muted = !!m;
    if (A.master && A.ctx) {
      A.master.gain.cancelScheduledValues(A.ctx.currentTime);
      A.master.gain.setTargetAtTime(A.muted ? 0.0001 : 0.60, A.ctx.currentTime, 0.03);
    }
    return A.muted;
  }

  function sfx(name) {
    if (!A.ctx || A.paused) return;
    const t = A.ctx.currentTime + 0.002;
    const D = A.sfx;
    try {
      switch (name) {
        case 'rifle':
          playTone({ t, freq: 1250, freqEnd: 420, type: 'square', dur: 0.055, gain: 0.075,
                     filterFreq: 3800, filterEnd: 900, filterType: 'lowpass', dest: D });
          playNoise({ t, dur: 0.035, gain: 0.06, freq: 3400, freqEnd: 1400, q: 0.9, dest: D });
          break;
        case 'scatter':
          playNoise({ t, dur: 0.24, gain: 0.22, freq: 1300, freqEnd: 180, q: 0.7, dest: D });
          playTone({ t, freq: 160, freqEnd: 46, type: 'sawtooth', dur: 0.22, gain: 0.16,
                     filterFreq: 900, filterEnd: 160, filterType: 'lowpass', dest: D });
          break;
        case 'empty':
          playTone({ t, freq: 920, type: 'square', dur: 0.035, gain: 0.05, dest: D });
          break;
        case 'reload':
          playNoise({ t, dur: 0.07, gain: 0.07, freq: 1800, freqEnd: 700, q: 1.0, dest: D });
          playTone({ t: t + 0.05, freq: 320, freqEnd: 240, type: 'triangle', dur: 0.07, gain: 0.055, dest: D });
          break;
        case 'reload_done':
          playTone({ t, freq: 620, freqEnd: 880, type: 'triangle', dur: 0.09, gain: 0.07, dest: D });
          playNoise({ t, dur: 0.05, gain: 0.05, freq: 2600, freqEnd: 1600, q: 1.2, dest: D });
          break;
        case 'switch':
          playTone({ t, freq: 520, type: 'square', dur: 0.05, gain: 0.045, dest: D });
          playNoise({ t, dur: 0.05, gain: 0.04, freq: 2400, q: 1.0, dest: D });
          break;
        case 'hit':
          playTone({ t, freq: 1750, freqEnd: 980, type: 'triangle', dur: 0.045, gain: 0.07, dest: D });
          playNoise({ t, dur: 0.03, gain: 0.045, freq: 4200, freqEnd: 2400, q: 1.2, dest: D });
          break;
        case 'kill':
          playNoise({ t, dur: 0.26, gain: 0.19, freq: 1600, freqEnd: 220, q: 0.8, dest: D });
          playTone({ t, freq: 560, freqEnd: 130, type: 'triangle', dur: 0.22, gain: 0.13, dest: D });
          break;
        case 'hurt':
          playTone({ t, freq: 180, freqEnd: 62, type: 'sawtooth', dur: 0.16, gain: 0.13,
                     filterFreq: 760, filterEnd: 180, filterType: 'lowpass', dest: D });
          playNoise({ t, dur: 0.12, gain: 0.10, freq: 820, freqEnd: 300, q: 0.9, dest: D });
          break;
        case 'dash':
          playNoise({ t, dur: 0.2, gain: 0.16, freq: 640, freqEnd: 4200, q: 1.5, dest: D });
          playTone({ t, freq: 230, freqEnd: 720, type: 'triangle', dur: 0.16, gain: 0.07, dest: D });
          break;
        case 'focus':
          playTone({ t, freq: 880, freqEnd: 360, type: 'sine', dur: 0.34, gain: 0.08, dest: D });
          playNoise({ t, dur: 0.3, gain: 0.05, freq: 2600, freqEnd: 500, q: 2.0, dest: D });
          break;
        case 'overdrive':
          playTone({ t, freq: 146.83, freqEnd: 293.66, type: 'sawtooth', dur: 0.7, gain: 0.12,
                     filterFreq: 800, filterEnd: 3600, filterType: 'lowpass', dest: D });
          playTone({ t: t + 0.12, freq: 587.33, type: 'square', dur: 0.5, gain: 0.06, dest: D });
          playNoise({ t, dur: 0.55, gain: 0.12, freq: 400, freqEnd: 4800, q: 1.0, dest: D });
          break;
        case 'wave':
          playTone({ t, freq: 622, type: 'square', dur: 0.16, gain: 0.07, dest: D });
          playTone({ t: t + 0.2, freq: 415, type: 'square', dur: 0.26, gain: 0.07, dest: D });
          break;
        case 'clear':
          [293.66, 349.23, 440.0].forEach(function (f, i) {
            playTone({ t: t + i * 0.07, freq: f, type: 'triangle', dur: 0.55, gain: 0.085, dest: D });
          });
          break;
        case 'portal':
          playTone({ t, freq: 220, freqEnd: 760, type: 'sine', dur: 0.22, gain: 0.07, dest: D });
          playNoise({ t, dur: 0.22, gain: 0.06, freq: 600, freqEnd: 2600, q: 1.4, dest: D });
          break;
        case 'stalker':
          playTone({ t, freq: 240, freqEnd: 92, type: 'sawtooth', dur: 0.24, gain: 0.1,
                     filterFreq: 1200, filterEnd: 260, filterType: 'lowpass', dest: D });
          break;
        case 'sentinel_fire':
          playTone({ t, freq: 130, freqEnd: 48, type: 'sawtooth', dur: 0.2, gain: 0.13, dest: D });
          playNoise({ t, dur: 0.14, gain: 0.1, freq: 700, freqEnd: 240, q: 0.8, dest: D });
          break;
        case 'boss_warn':
          playTone({ t, freq: 380, freqEnd: 640, type: 'sawtooth', dur: 0.55, gain: 0.11, dest: D });
          playTone({ t: t + 0.62, freq: 640, freqEnd: 380, type: 'sawtooth', dur: 0.6, gain: 0.11, dest: D });
          break;
        case 'boss_slam':
          playTone({ t, freq: 110, freqEnd: 32, type: 'sine', dur: 0.6, gain: 0.3, dest: D });
          playNoise({ t, dur: 0.5, gain: 0.22, freq: 420, freqEnd: 90, q: 0.7, dest: D });
          break;
        case 'boss_ring':
          playTone({ t, freq: 280, freqEnd: 860, type: 'triangle', dur: 0.24, gain: 0.1, dest: D });
          playNoise({ t, dur: 0.22, gain: 0.08, freq: 1800, freqEnd: 700, q: 1.2, dest: D });
          break;
        case 'boss_shot':
          playTone({ t, freq: 520, freqEnd: 220, type: 'sawtooth', dur: 0.12, gain: 0.09,
                     filterFreq: 1800, filterEnd: 700, filterType: 'lowpass', dest: D });
          break;
        case 'boss_spiral':
          playTone({ t, freq: 200, freqEnd: 820, type: 'sine', dur: 0.5, gain: 0.09, dest: D });
          playTone({ t, freq: 300, freqEnd: 1240, type: 'triangle', dur: 0.5, gain: 0.05, dest: D });
          break;
        case 'boss_laser':
          playTone({ t, freq: 170, freqEnd: 1300, type: 'sawtooth', dur: 1.15, gain: 0.09,
                     filterFreq: 500, filterEnd: 3200, filterType: 'lowpass', dest: D });
          break;
        case 'boss_laser_fire':
          playNoise({ t, dur: 0.55, gain: 0.2, freq: 3200, freqEnd: 900, q: 1.5, dest: D });
          playTone({ t, freq: 92, type: 'sawtooth', dur: 0.6, gain: 0.14, filterFreq: 700, filterEnd: 300, dest: D });
          break;
        case 'boss_phase':
          playTone({ t, freq: 220, freqEnd: 36, type: 'sawtooth', dur: 0.8, gain: 0.2,
                     filterFreq: 1400, filterEnd: 120, filterType: 'lowpass', dest: D });
          playNoise({ t, dur: 0.65, gain: 0.24, freq: 2600, freqEnd: 180, q: 0.7, dest: D });
          break;
        case 'boss_die':
          playNoise({ t, dur: 1.3, gain: 0.26, freq: 1400, freqEnd: 70, q: 0.6, dest: D });
          playTone({ t, freq: 100, freqEnd: 24, type: 'sine', dur: 1.2, gain: 0.28, dest: D });
          playTone({ t: t + 0.25, freq: 600, freqEnd: 120, type: 'triangle', dur: 0.9, gain: 0.1, dest: D });
          break;
        case 'heal':
          playTone({ t, freq: 660, freqEnd: 990, type: 'sine', dur: 0.22, gain: 0.09, dest: D });
          playTone({ t: t + 0.09, freq: 1320, type: 'sine', dur: 0.2, gain: 0.05, dest: D });
          break;
        case 'victory':
          [293.66, 369.99, 440.0, 587.33, 739.99, 880.0, 1174.66].forEach(function (f, i) {
            playTone({ t: t + i * 0.08, freq: f, type: 'triangle', dur: 1.2, gain: 0.1, attack: 0.01, dest: D });
            playTone({ t: t + i * 0.08, freq: f * 2, type: 'sine', dur: 0.7, gain: 0.04, dest: D });
          });
          playTone({ t, freq: 73.42, freqEnd: 146.83, type: 'sine', dur: 1.5, gain: 0.14, attack: 0.15, dest: D });
          break;
        case 'death':
          playTone({ t, freq: 320, freqEnd: 40, type: 'sawtooth', dur: 0.9, gain: 0.18,
                     filterFreq: 1400, filterEnd: 140, filterType: 'lowpass', dest: D });
          playNoise({ t, dur: 0.7, gain: 0.14, freq: 900, freqEnd: 120, q: 0.7, dest: D });
          break;
        case 'click':
          playTone({ t, freq: 540, type: 'triangle', dur: 0.055, gain: 0.045, dest: D });
          break;
        default:
          break;
      }
    } catch (e) {}
  }

  window.ForgeAudio = {
    get muted() { return A.muted; },
    get paused() { return A.paused; },
    get ready() { return !!A.ctx; },
    get state() { return A.ctx ? A.ctx.state : 'none'; },
    get phase() { return A.phase; },
    start,
    sfx,
    setPhase,
    setPaused,
    setMuted,
    toggleMute: function () { return setMuted(!A.muted); },
  };
})();
