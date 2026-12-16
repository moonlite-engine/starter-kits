(function () {
  'use strict';

  // EMBERDEEP soundtrack + SFX, fully synthesized with WebAudio.
  // Music: D phrygian-flavoured descent (Dm - Bb - Eb - A), "crystal bell" arpeggios and a
  // heartbeat kick. Phases: title / calm / combat / boss / victory. Deeper floors transpose down.

  const BPM = 100;
  const STEP = 60 / BPM / 4;
  const A = {
    ctx: null, master: null, music: null, sfx: null, reverb: null, delay: null,
    noiseBuf: null, humSrc: null, humGain: null,
    started: false, muted: false, paused: false,
    nextTime: 0, step: 0, timer: null, intensity: 0.5, phase: 'title', shift: 1.0, depth: 1,
    last: {},
  };

  const MIN_GAP = {
    shoot: 0.07, hit: 0.05, coin: 0.045, kill: 0.05, spit: 0.08, fuse: 0.09,
    vent: 0.2, beam: 0.25, charge: 0.12, slam: 0.12, heal: 0.12, ward: 0.12, blink: 0.1,
  };

  // D minor + b2 + leading tone, one octave and a half.
  const SCALE = [146.83, 155.56, 174.61, 196.00, 220.00, 233.08, 261.63, 293.66,
                 311.13, 349.23, 392.00, 440.00, 466.16, 523.25, 587.33, 659.25];

  // i - VI - bII - V : dark vault progression with a phrygian second.
  const CHORDS = [
    { name: 'Dm', sub: 73.42, notes: [146.83, 174.61, 220.00, 293.66] },
    { name: 'Bb', sub: 58.27, notes: [116.54, 146.83, 174.61, 233.08] },
    { name: 'Eb', sub: 77.78, notes: [155.56, 196.00, 233.08, 311.13] },
    { name: 'A',  sub: 55.00, notes: [110.00, 138.59, 164.81, 220.00] },
  ];

  const ARP_PATTERNS = [
    [0, -1, 3, -1, 4, -1, 7, -1, 4, -1, 3, -1, 2, -1, 0, -1],
    [4, -1, 7, 6, -1, 4, -1, 3, 0, -1, 3, -1, 4, 7, -1, 6],
    [0, 2, 4, -1, 7, -1, 4, 2, -1, 4, -1, 7, 9, -1, 7, -1],
    [7, -1, 6, -1, 4, -1, 3, -1, 0, -1, 3, -1, 4, -1, 6, -1],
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
      A.master.gain.value = A.muted ? 0 : 0.58;
      A.master.connect(ctx.destination);

      const conv = ctx.createConvolver();
      conv.buffer = makeImpulse(ctx, 3.2, 2.6);
      const revOut = ctx.createGain();
      revOut.gain.value = 0.42;
      conv.connect(revOut);
      revOut.connect(A.master);
      A.reverb = conv;

      const delay = ctx.createDelay(1.0);
      delay.delayTime.value = STEP * 3;
      const fb = ctx.createGain();
      fb.gain.value = 0.28;
      delay.connect(fb);
      fb.connect(delay);
      const dOut = ctx.createGain();
      dOut.gain.value = 0.2;
      delay.connect(dOut);
      dOut.connect(A.master);
      A.delay = delay;

      A.music = ctx.createGain();
      A.music.gain.value = 0.0001;
      A.music.connect(A.master);
      A.music.connect(A.reverb);
      A.music.connect(A.delay);

      A.sfx = ctx.createGain();
      A.sfx.gain.value = 0.85;
      A.sfx.connect(A.master);
      A.sfx.connect(A.reverb);

      A.noiseBuf = makeNoise(ctx);

      // Ember bed: a slow-breathing sub drone under everything.
      const osc = ctx.createOscillator();
      osc.type = 'sawtooth';
      osc.frequency.value = 36.71;
      const hf = ctx.createBiquadFilter();
      hf.type = 'lowpass';
      hf.frequency.value = 150;
      hf.Q.value = 2.4;
      const hg = ctx.createGain();
      hg.gain.value = 0.0001;
      const lfo = ctx.createOscillator();
      lfo.type = 'sine';
      lfo.frequency.value = 0.13;
      const lfoGain = ctx.createGain();
      lfoGain.gain.value = 40;
      lfo.connect(lfoGain);
      lfoGain.connect(hf.frequency);
      osc.connect(hf);
      hf.connect(hg);
      hg.connect(A.master);
      osc.start();
      lfo.start();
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

  // ---- music voices (all frequencies pass through the depth transposition) ----
  function mf(freq) { return freq * A.shift; }

  function kick(t, gain) {
    const ctx = A.ctx;
    const osc = ctx.createOscillator();
    const g = ctx.createGain();
    osc.type = 'sine';
    osc.frequency.setValueAtTime(140, t);
    osc.frequency.exponentialRampToValueAtTime(38, t + 0.16);
    env(g, t, 0.004, gain, 0.24);
    const sat = ctx.createWaveShaper();
    const curve = new Float32Array(64);
    for (let i = 0; i < 64; i++) {
      const x = i / 63 * 2 - 1;
      curve[i] = Math.tanh(x * 1.7);
    }
    sat.curve = curve;
    osc.connect(g);
    g.connect(sat);
    sat.connect(A.music);
    osc.start(t);
    osc.stop(t + 0.4);
  }

  function snare(t, gain) {
    playNoise({ t, dur: 0.15, gain: gain, freq: 1700, freqEnd: 800, q: 0.9, dest: A.music });
    playTone({ t, freq: 180, freqEnd: 110, type: 'triangle', dur: 0.11, gain: gain * 0.7, dest: A.music });
  }

  function hat(t, gain, open) {
    playNoise({ t, dur: open ? 0.12 : 0.04, gain, freq: 7200, q: 1.6, filterType: 'highpass', dest: A.music });
  }

  function bassNote(freq, t, dur, gain) {
    playTone({
      t, freq: mf(freq), type: 'sawtooth', dur, gain,
      attack: 0.008, filterFreq: 700, filterEnd: 150, filterType: 'lowpass', q: 2.4, dest: A.music,
    });
    playTone({ t, freq: mf(freq) * 0.5, type: 'square', dur: dur * 0.9, gain: gain * 0.32,
               filterFreq: 220, filterEnd: 80, filterType: 'lowpass', dest: A.music });
  }

  // Crystal bell pluck: triangle body + glassy octave partial.
  function bell(freq, t, gain, accent) {
    playTone({
      t, freq: mf(freq), type: 'triangle', dur: accent ? 0.30 : 0.20, gain: accent ? gain * 1.15 : gain,
      attack: 0.003, filterFreq: 3600, filterEnd: 1200, filterType: 'lowpass', q: 1.2, dest: A.music,
    });
    playTone({ t: t + 0.003, freq: mf(freq) * 2.0, type: 'sine', dur: accent ? 0.22 : 0.14,
               gain: gain * 0.42, dest: A.music });
    playTone({ t: t + 0.002, freq: mf(freq) * 3.01, type: 'sine', dur: 0.07, gain: gain * 0.14, dest: A.music });
  }

  function stab(chord, t, gain) {
    for (let i = 0; i < chord.notes.length; i++) {
      playTone({
        t, freq: mf(chord.notes[i]), type: 'sawtooth', dur: 0.24, gain: gain * 0.5,
        attack: 0.004, filterFreq: 2400, filterEnd: 520, filterType: 'lowpass', q: 1.4, dest: A.music,
      });
    }
    playNoise({ t, dur: 0.18, gain: gain * 0.35, freq: 3800, freqEnd: 1200, q: 1.2, dest: A.music });
  }

  function scheduleStep(t, step) {
    const barIdx = Math.floor(step / 16);
    const bar = barIdx % CHORDS.length;
    const s = step % 16;
    const chord = CHORDS[bar];
    const level = A.intensity;
    const phase = A.phase;
    const boss = (phase === 'boss');
    const drums = (phase === 'combat' || boss);

    // --- pad + sub foundation ---
    if (s === 0) {
      playTone({ t, freq: mf(chord.sub), type: 'sine', dur: STEP * 16, gain: 0.21, attack: 0.25, dest: A.music });
      for (let i = 0; i < chord.notes.length; i++) {
        playTone({
          t: t + i * 0.05, freq: mf(chord.notes[i]), type: 'sawtooth', dur: STEP * 15, gain: 0.034,
          attack: 0.6, filterFreq: 820, filterEnd: 380, filterType: 'lowpass', q: 1.1, dest: A.music,
        });
      }
      playTone({
        t, freq: mf(chord.notes[0] * 1.005), type: 'triangle', dur: STEP * 15, gain: 0.05,
        attack: 0.45, filterFreq: 1300, filterEnd: 560, filterType: 'lowpass', dest: A.music,
      });
    }

    // --- drums ---
    if (drums && level > 0.42) {
      if (boss) {
        if (s % 4 === 0) kick(t, s % 8 === 0 ? 0.30 : 0.22);
        if (s === 14 || s === 6) kick(t, 0.12);
        if (s === 4 || s === 12) snare(t, 0.13 + 0.04 * level);
        if (s % 2 === 0) hat(t, 0.022 + 0.02 * level, false);
        if (s % 4 === 2) hat(t, 0.03, true);
      } else {
        // heartbeat: lub-dub on 0/3 and 8/11 keeps the descent tense without a four-on-the-floor.
        if (s === 0 || s === 8) kick(t, 0.27);
        if (s === 3 || s === 11) kick(t, 0.15);
        if (s === 4 || s === 12) snare(t, 0.10 + 0.03 * level);
        if (s % 4 === 2) hat(t, 0.020 + 0.014 * level, false);
      }
      if (s === 15 && (barIdx % 2 === 1)) {
        playNoise({ t, dur: 0.09, gain: 0.05, freq: 3400, freqEnd: 1100, q: 1.0, dest: A.music });
      }
    } else if (level > 0.3 && s === 0) {
      kick(t, 0.13);
    }

    // --- bassline ---
    if (drums && level > 0.35) {
      const bassSteps = boss ? [0, 2, 4, 6, 8, 10, 12, 14] : [0, 3, 6, 8, 11, 14];
      if (bassSteps.indexOf(s) >= 0) {
        const octaveUp = (s === 6 || s === 14);
        const g = 0.115 * (0.8 + 0.2 * level) * ((s === 0 || s === 8) ? 1.0 : 0.8);
        bassNote(octaveUp ? chord.sub * 2 : chord.sub, t, STEP * 1.7, g);
      }
    } else if (s === 0 || s === 8) {
      playTone({ t, freq: mf(chord.sub), type: 'triangle', dur: STEP * 7, gain: 0.11, attack: 0.08, dest: A.music });
    }

    // --- crystal arpeggio / lead ---
    const pat = ARP_PATTERNS[bar];
    const idx = pat[s];
    if (idx >= 0 && level > 0.55) {
      const freq = SCALE[(idx + bar) % SCALE.length] * 2;
      bell(freq, t, 0.068 + 0.034 * level, (s % 4 === 0));
    } else if (level <= 0.55 && (s === 0 || s === 6 || s === 10)) {
      const freq = chord.notes[(s / 2) % chord.notes.length];
      bell(freq * 2, t, 0.05, s === 0);
    }

    // --- boss stabs ---
    if (boss && (s === 3 || s === 7 || s === 11 || s === 15 || s === 0)) {
      stab(chord, t, 0.07 + 0.03 * level);
    }

    // --- title / calm shimmer ---
    if ((phase === 'title' || phase === 'calm') && s === 0 && bar === 0) {
      playTone({ t, freq: mf(880), type: 'sine', dur: 1.8, gain: 0.032, attack: 0.35, dest: A.music });
      playTone({ t: t + 0.3, freq: mf(1108.73), type: 'sine', dur: 1.6, gain: 0.024, attack: 0.35, dest: A.music });
    }
    if (phase === 'victory' && s === 0) {
      playTone({ t, freq: mf(587.33), type: 'triangle', dur: 1.3, gain: 0.07, attack: 0.02, dest: A.music });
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
        A.humGain.gain.linearRampToValueAtTime(0.05, ctx.currentTime + 2.8);
      }
      A.timer = setInterval(scheduler, 25);
      setTimeout(function () { if (A.phase === 'title') A.intensity = 0.42; }, 500);
      setTimeout(function () { A.intensity = Math.max(A.intensity, 0.70); }, 2000);
      setTimeout(function () { A.intensity = Math.max(A.intensity, 0.94); }, 5600);
      A.paused = false;
      window.__emberMusic = true;
    }
    return true;
  }

  function setPhase(mode) {
    A.phase = mode || 'combat';
    if (A.phase === 'title' || A.phase === 'calm') {
      A.intensity = 0.46;
    } else if (A.phase === 'boss') {
      A.intensity = 1.0;
    } else if (A.phase === 'victory') {
      A.intensity = 0.5;
    } else {
      A.intensity = 0.94;
    }
  }

  // Deeper floors sit lower: depth 1 = D, 2 = C, 3 = B.
  function setDepth(depth) {
    const d = Math.max(1, Math.min(3, depth | 0));
    if (d === A.depth) return;
    A.depth = d;
    const semis = [0, -2, -4][d - 1] || 0;
    A.shift = Math.pow(2, semis / 12);
    if (A.humSrc && A.ctx) {
      A.humSrc.frequency.setTargetAtTime(36.71 * A.shift, A.ctx.currentTime, 0.4);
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
      A.master.gain.setTargetAtTime(A.muted ? 0.0001 : 0.58, A.ctx.currentTime, 0.03);
    }
    return A.muted;
  }

  function bellNotes(t, freqs, step, gain, dur) {
    for (let i = 0; i < freqs.length; i++) {
      playTone({ t: t + i * step, freq: freqs[i], type: 'triangle', dur: dur || 0.5, gain: gain,
                 attack: 0.004, dest: A.sfx });
      playTone({ t: t + i * step, freq: freqs[i] * 2, type: 'sine', dur: (dur || 0.5) * 0.6,
                 gain: gain * 0.4, dest: A.sfx });
    }
  }

  function sfx(name) {
    if (!A.ctx || A.paused) return;
    const now = A.ctx.currentTime;
    const gap = MIN_GAP[name];
    if (gap) {
      if (A.last[name] && now - A.last[name] < gap) return;
      A.last[name] = now;
    }
    const t = now + 0.002;
    const D = A.sfx;
    try {
      switch (name) {
        case 'shoot':
          playTone({ t, freq: 880, freqEnd: 520, type: 'triangle', dur: 0.05, gain: 0.05,
                     filterFreq: 3200, filterEnd: 1200, filterType: 'lowpass', dest: D });
          playNoise({ t, dur: 0.03, gain: 0.028, freq: 3000, freqEnd: 1500, q: 1.0, dest: D });
          break;
        case 'crit':
          playTone({ t, freq: 1320, freqEnd: 660, type: 'square', dur: 0.07, gain: 0.06,
                     filterFreq: 4200, filterEnd: 1400, filterType: 'lowpass', dest: D });
          playTone({ t: t + 0.02, freq: 1980, type: 'sine', dur: 0.09, gain: 0.04, dest: D });
          playNoise({ t, dur: 0.05, gain: 0.05, freq: 4600, freqEnd: 2200, q: 1.2, dest: D });
          break;
        case 'hit':
          playTone({ t, freq: 1500, freqEnd: 900, type: 'triangle', dur: 0.04, gain: 0.045, dest: D });
          break;
        case 'kill':
          playNoise({ t, dur: 0.22, gain: 0.15, freq: 1500, freqEnd: 220, q: 0.8, dest: D });
          playTone({ t, freq: 520, freqEnd: 120, type: 'triangle', dur: 0.2, gain: 0.1, dest: D });
          break;
        case 'dash':
          playNoise({ t, dur: 0.2, gain: 0.14, freq: 600, freqEnd: 4200, q: 1.5, dest: D });
          playTone({ t, freq: 240, freqEnd: 700, type: 'triangle', dur: 0.15, gain: 0.06, dest: D });
          break;
        case 'nova':
          playTone({ t, freq: 190, freqEnd: 42, type: 'sine', dur: 0.5, gain: 0.26, dest: D });
          playNoise({ t, dur: 0.4, gain: 0.16, freq: 900, freqEnd: 240, q: 0.7, dest: D });
          playTone({ t: t + 0.03, freq: 880, freqEnd: 1320, type: 'sine', dur: 0.3, gain: 0.05, dest: D });
          break;
        case 'cataclysm':
          playTone({ t, freq: 110, freqEnd: 440, type: 'sawtooth', dur: 0.7, gain: 0.14,
                     filterFreq: 700, filterEnd: 3800, filterType: 'lowpass', dest: D });
          playNoise({ t, dur: 0.7, gain: 0.14, freq: 380, freqEnd: 5000, q: 1.0, dest: D });
          playTone({ t: t + 0.55, freq: 140, freqEnd: 30, type: 'sine', dur: 0.9, gain: 0.3, dest: D });
          playNoise({ t: t + 0.55, dur: 0.8, gain: 0.22, freq: 1200, freqEnd: 120, q: 0.6, dest: D });
          bellNotes(t + 0.6, [587.33, 880.0, 1174.66], 0.06, 0.06, 0.8);
          break;
        case 'hurt':
          playTone({ t, freq: 170, freqEnd: 58, type: 'sawtooth', dur: 0.18, gain: 0.14,
                     filterFreq: 720, filterEnd: 170, filterType: 'lowpass', dest: D });
          playNoise({ t, dur: 0.13, gain: 0.10, freq: 800, freqEnd: 280, q: 0.9, dest: D });
          break;
        case 'ward':
          playTone({ t, freq: 1244.5, type: 'sine', dur: 0.26, gain: 0.07, dest: D });
          playTone({ t: t + 0.04, freq: 1864.7, type: 'sine', dur: 0.22, gain: 0.05, dest: D });
          playNoise({ t, dur: 0.12, gain: 0.05, freq: 5200, q: 1.4, dest: D });
          break;
        case 'boon':
          bellNotes(t, [293.66, 440.0, 587.33, 880.0], 0.07, 0.085, 0.7);
          break;
        case 'choice':
          bellNotes(t, [587.33, 880.0], 0.06, 0.05, 0.4);
          break;
        case 'shop':
          bellNotes(t, [392.0, 523.25, 659.25], 0.05, 0.05, 0.35);
          break;
        case 'buy':
          bellNotes(t, [659.25, 987.77], 0.06, 0.07, 0.4);
          playNoise({ t, dur: 0.06, gain: 0.05, freq: 5200, q: 1.5, dest: D });
          break;
        case 'coin':
          playTone({ t, freq: 1568, freqEnd: 2093, type: 'sine', dur: 0.09, gain: 0.045, dest: D });
          break;
        case 'heal':
          playTone({ t, freq: 523.25, freqEnd: 783.99, type: 'sine', dur: 0.24, gain: 0.08, dest: D });
          playTone({ t: t + 0.09, freq: 1046.5, type: 'sine', dur: 0.2, gain: 0.045, dest: D });
          break;
        case 'door':
          playNoise({ t, dur: 0.5, gain: 0.14, freq: 300, freqEnd: 120, q: 0.8, dest: D });
          playTone({ t, freq: 92, freqEnd: 60, type: 'triangle', dur: 0.5, gain: 0.16, dest: D });
          playTone({ t: t + 0.3, freq: 440, type: 'sine', dur: 0.3, gain: 0.04, dest: D });
          break;
        case 'descend':
          playTone({ t, freq: 660, freqEnd: 110, type: 'sine', dur: 0.9, gain: 0.1, dest: D });
          playNoise({ t, dur: 0.9, gain: 0.1, freq: 2400, freqEnd: 240, q: 1.2, dest: D });
          playTone({ t: t + 0.1, freq: 73.42, type: 'sine', dur: 1.1, gain: 0.2, attack: 0.2, dest: D });
          break;
        case 'clear':
          bellNotes(t, [293.66, 349.23, 440.0, 587.33], 0.07, 0.075, 0.6);
          break;
        case 'depth':
          playTone({ t, freq: 73.42, freqEnd: 36.71, type: 'sine', dur: 1.6, gain: 0.28, attack: 0.02, dest: D });
          playNoise({ t, dur: 1.1, gain: 0.12, freq: 500, freqEnd: 110, q: 0.6, dest: D });
          bellNotes(t + 0.1, [293.66, 440.0], 0.16, 0.06, 1.2);
          break;
        case 'boss':
          playTone({ t, freq: 110, freqEnd: 98, type: 'sawtooth', dur: 0.7, gain: 0.14,
                     filterFreq: 900, filterEnd: 320, filterType: 'lowpass', dest: D });
          playTone({ t: t + 0.5, freq: 87.31, type: 'sawtooth', dur: 0.9, gain: 0.15,
                     filterFreq: 800, filterEnd: 260, filterType: 'lowpass', dest: D });
          playNoise({ t, dur: 0.9, gain: 0.07, freq: 300, q: 0.8, dest: D });
          break;
        case 'bossdown':
          playNoise({ t, dur: 1.4, gain: 0.26, freq: 1300, freqEnd: 70, q: 0.6, dest: D });
          playTone({ t, freq: 110, freqEnd: 24, type: 'sine', dur: 1.3, gain: 0.28, dest: D });
          bellNotes(t + 0.35, [293.66, 440.0, 587.33, 880.0], 0.09, 0.07, 1.1);
          break;
        case 'phase':
          playTone({ t, freq: 220, freqEnd: 880, type: 'sawtooth', dur: 0.5, gain: 0.1,
                     filterFreq: 900, filterEnd: 3200, filterType: 'lowpass', dest: D });
          playTone({ t: t + 0.5, freq: 196, freqEnd: 36, type: 'sawtooth', dur: 0.8, gain: 0.2,
                     filterFreq: 1400, filterEnd: 120, filterType: 'lowpass', dest: D });
          playNoise({ t: t + 0.5, dur: 0.7, gain: 0.2, freq: 2600, freqEnd: 180, q: 0.7, dest: D });
          break;
        case 'spit':
          playTone({ t, freq: 520, freqEnd: 210, type: 'square', dur: 0.09, gain: 0.06,
                     filterFreq: 1800, filterEnd: 700, filterType: 'lowpass', dest: D });
          playNoise({ t, dur: 0.06, gain: 0.05, freq: 2200, freqEnd: 900, q: 1.2, dest: D });
          break;
        case 'charge':
          playTone({ t, freq: 90, freqEnd: 280, type: 'sawtooth', dur: 0.34, gain: 0.1,
                     filterFreq: 600, filterEnd: 2200, filterType: 'lowpass', dest: D });
          break;
        case 'slam':
          playTone({ t, freq: 120, freqEnd: 30, type: 'sine', dur: 0.55, gain: 0.28, dest: D });
          playNoise({ t, dur: 0.45, gain: 0.2, freq: 420, freqEnd: 90, q: 0.7, dest: D });
          break;
        case 'beam':
          playTone({ t, freq: 180, freqEnd: 1300, type: 'sawtooth', dur: 1.1, gain: 0.085,
                     filterFreq: 520, filterEnd: 3200, filterType: 'lowpass', dest: D });
          playTone({ t, freq: 360, freqEnd: 2600, type: 'sine', dur: 1.1, gain: 0.035, dest: D });
          break;
        case 'blink':
          playTone({ t, freq: 300, freqEnd: 1400, type: 'sine', dur: 0.14, gain: 0.07, dest: D });
          playTone({ t: t + 0.1, freq: 1400, freqEnd: 320, type: 'sine', dur: 0.14, gain: 0.06, dest: D });
          playNoise({ t, dur: 0.2, gain: 0.05, freq: 2600, freqEnd: 900, q: 1.6, dest: D });
          break;
        case 'fuse':
          playTone({ t, freq: 1480, type: 'square', dur: 0.045, gain: 0.05, dest: D });
          break;
        case 'vent':
          playNoise({ t, dur: 0.55, gain: 0.14, freq: 900, freqEnd: 3600, q: 0.9, filterType: 'highpass', dest: D });
          playTone({ t, freq: 70, freqEnd: 130, type: 'sawtooth', dur: 0.5, gain: 0.1,
                     filterFreq: 400, filterEnd: 900, filterType: 'lowpass', dest: D });
          break;
        case 'summon':
          playTone({ t, freq: 146.83, type: 'sawtooth', dur: 0.7, gain: 0.09,
                     attack: 0.2, filterFreq: 500, filterEnd: 1600, filterType: 'lowpass', dest: D });
          playTone({ t, freq: 155.56, type: 'sawtooth', dur: 0.7, gain: 0.08,
                     attack: 0.2, filterFreq: 500, filterEnd: 1600, filterType: 'lowpass', dest: D });
          playNoise({ t, dur: 0.6, gain: 0.05, freq: 700, freqEnd: 2400, q: 1.4, dest: D });
          break;
        case 'start':
          bellNotes(t, [293.66, 440.0, 587.33], 0.09, 0.08, 0.9);
          playTone({ t, freq: 73.42, type: 'sine', dur: 1.2, gain: 0.2, attack: 0.15, dest: D });
          break;
        case 'death':
          playTone({ t, freq: 300, freqEnd: 38, type: 'sawtooth', dur: 1.0, gain: 0.18,
                     filterFreq: 1300, filterEnd: 130, filterType: 'lowpass', dest: D });
          playNoise({ t, dur: 0.8, gain: 0.14, freq: 900, freqEnd: 110, q: 0.7, dest: D });
          break;
        case 'victory':
          [293.66, 369.99, 440.0, 587.33, 739.99, 880.0, 1174.66].forEach(function (f, i) {
            playTone({ t: t + i * 0.08, freq: f, type: 'triangle', dur: 1.2, gain: 0.1, attack: 0.01, dest: D });
            playTone({ t: t + i * 0.08, freq: f * 2, type: 'sine', dur: 0.7, gain: 0.04, dest: D });
          });
          playTone({ t, freq: 73.42, freqEnd: 146.83, type: 'sine', dur: 1.5, gain: 0.14, attack: 0.15, dest: D });
          break;
        case 'click':
          playTone({ t, freq: 540, type: 'triangle', dur: 0.055, gain: 0.045, dest: D });
          break;
        default:
          break;
      }
    } catch (e) {}
  }

  window.EmberAudio = {
    get muted() { return A.muted; },
    get paused() { return A.paused; },
    get ready() { return !!A.ctx; },
    get state() { return A.ctx ? A.ctx.state : 'none'; },
    get phase() { return A.phase; },
    get depth() { return A.depth; },
    start,
    sfx,
    setPhase,
    setDepth,
    setPaused,
    setMuted,
    toggleMute: function () { return setMuted(!A.muted); },
  };
})();
