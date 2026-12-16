/* BLADE ECHO — generative shrine-synth soundtrack & WebAudio SFX (zero audio assets). */
(function () {
  'use strict';

  const BPM = 98;
  const STEP = 60 / BPM / 4;
  const A = {
    ctx: null, master: null, music: null, sfx: null, reverb: null, delay: null,
    noiseBuf: null, started: false, muted: false, paused: false,
    nextTime: 0, step: 0, timer: null, intensity: 0,
  };

  // Hirajoshi-flavoured D minor palette.
  const SCALE = [293.66, 329.63, 392.00, 440.00, 466.16, 587.33, 659.26, 783.99, 880.00, 932.33, 1174.66];
  const CHORDS = [
    { name: 'Dm', sub: 73.42, notes: [146.83, 174.61, 220.00, 293.66, 349.23] },
    { name: 'Bb', sub: 58.27, notes: [116.54, 146.83, 174.61, 233.08, 293.66] },
    { name: 'Gm', sub: 98.00, notes: [98.00, 146.83, 196.00, 233.08, 293.66] },
    { name: 'A', sub: 55.00, notes: [110.00, 138.59, 164.81, 220.00, 329.63] },
  ];
  const ARP_PATTERNS = [
    [0, -1, 2, 4, -1, 3, -1, 5, -1, 4, 2, -1, 3, -1, 5, -1],
    [0, 2, -1, 4, 3, -1, 5, -1, 4, -1, 2, 3, -1, 6, -1, 4],
    [-1, 3, 2, -1, 5, 4, -1, 2, -1, 5, 3, -1, 6, 4, -1, 2],
    [0, -1, 3, 2, -1, 5, -1, 4, 3, -1, 6, -1, 4, 2, -1, 5],
  ];

  function makeImpulse(ctx, seconds, decay) {
    const len = Math.floor(ctx.sampleRate * seconds);
    const buf = ctx.createBuffer(2, len, ctx.sampleRate);
    for (let ch = 0; ch < 2; ch++) {
      const d = buf.getChannelData(ch);
      for (let i = 0; i < len; i++) {
        const t = i / len;
        d[i] = (Math.random() * 2 - 1) * Math.pow(1 - t, decay) * (i < 500 ? i / 500 : 1);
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
      A.master.gain.value = A.muted ? 0 : 0.62;
      A.master.connect(ctx.destination);

      const conv = ctx.createConvolver();
      conv.buffer = makeImpulse(ctx, 2.4, 3.0);
      const revOut = ctx.createGain();
      revOut.gain.value = 0.36;
      conv.connect(revOut);
      revOut.connect(A.master);
      A.reverb = conv;

      const delay = ctx.createDelay(0.7);
      delay.delayTime.value = 0.37;
      const fb = ctx.createGain();
      fb.gain.value = 0.30;
      delay.connect(fb);
      fb.connect(delay);
      const dOut = ctx.createGain();
      dOut.gain.value = 0.24;
      delay.connect(dOut);
      dOut.connect(A.master);
      A.delay = delay;

      A.music = ctx.createGain();
      A.music.gain.value = 0.0;
      A.music.connect(A.master);
      A.music.connect(A.reverb);
      A.music.connect(A.delay);

      A.sfx = ctx.createGain();
      A.sfx.gain.value = 0.9;
      A.sfx.connect(A.master);
      A.sfx.connect(A.reverb);

      A.noiseBuf = makeNoise(ctx);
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
    env(g, t, opts.attack || 0.006, opts.gain || 0.2, opts.dur);
    let node = g;
    if (opts.filterFreq) {
      const f = ctx.createBiquadFilter();
      f.type = opts.filterType || 'lowpass';
      f.frequency.setValueAtTime(opts.filterFreq, t);
      if (opts.filterEnd) f.frequency.exponentialRampToValueAtTime(Math.max(80, opts.filterEnd), t + opts.dur);
      f.Q.value = opts.q || 0.8;
      g.connect(f);
      node = f;
    }
    osc.connect(g);
    node.connect(opts.dest || A.music);
    osc.start(t);
    osc.stop(t + opts.dur + 0.08);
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
    f.Q.value = opts.q || 1.1;
    const g = ctx.createGain();
    env(g, t, opts.attack || 0.004, opts.gain || 0.2, opts.dur);
    src.connect(f);
    f.connect(g);
    g.connect(opts.dest || A.music);
    src.start(t, Math.random() * 1.2);
    src.stop(t + opts.dur + 0.08);
  }

  function kick(t, gain) {
    const ctx = A.ctx;
    const osc = ctx.createOscillator();
    const g = ctx.createGain();
    osc.type = 'sine';
    osc.frequency.setValueAtTime(128, t);
    osc.frequency.exponentialRampToValueAtTime(42, t + 0.16);
    env(g, t, 0.004, gain, 0.20);
    osc.connect(g);
    g.connect(A.music);
    osc.start(t);
    osc.stop(t + 0.32);
  }

  function pluck(freq, t, gain, doubleStop) {
    // Koto-like plucked string (saw + sine with fast lowpass envelope).
    playTone({ t, freq, type: 'triangle', dur: 0.42, gain: gain * 0.9, attack: 0.004,
               filterFreq: 5200, filterEnd: 900, filterType: 'lowpass', dest: A.music });
    playTone({ t, freq: freq * 2.0, type: 'sine', dur: 0.22, gain: gain * 0.35, attack: 0.002, dest: A.music });
    if (doubleStop) {
      playTone({ t: t + 0.035, freq: freq * 1.5, type: 'triangle', dur: 0.36, gain: gain * 0.55,
                 filterFreq: 4200, filterEnd: 800, dest: A.music });
    }
  }

  function scheduleStep(t, step) {
    const ctx = A.ctx;
    const bar = Math.floor(step / 16) % CHORDS.length;
    const s = step % 16;
    const chord = CHORDS[bar];
    const level = A.intensity;
    const barFrac = s / 16;

    // Deep sub drone + ghostly pad at the start of each bar.
    if (s === 0) {
      playTone({ t, freq: chord.sub, type: 'sine', dur: STEP * 16, gain: 0.20, attack: 0.25, dest: A.music });
      playTone({ t, freq: chord.sub * 2.001, type: 'sawtooth', dur: STEP * 16, gain: 0.075, attack: 0.6,
                 filterFreq: 520, filterEnd: 260, filterType: 'lowpass', q: 2.2, dest: A.music });
      for (let i = 0; i < chord.notes.length; i++) {
        playTone({ t: t + i * 0.04, freq: chord.notes[i], type: i % 2 ? 'sine' : 'triangle',
                   dur: STEP * 12, gain: 0.048, attack: 0.5, dest: A.music });
      }
    }

    // Taiko / percussion groove.
    if (level > 0.25) {
      if (s === 0 || s === 6 || s === 8 || s === 11) kick(t, s === 0 ? 0.42 : 0.26);
      if (s === 4 || s === 12) {
        playNoise({ t, dur: 0.16, gain: 0.17, freq: 1650, freqEnd: 700, q: 0.9, dest: A.music });
        playTone({ t, freq: 210, freqEnd: 140, type: 'triangle', dur: 0.12, gain: 0.12, dest: A.music });
      }
      if (s % 2 === 0 || s === 15) playNoise({ t, dur: 0.035, gain: 0.055, freq: 7800, q: 2.0, filterType: 'highpass', dest: A.music });
      if (s === 14 && level > 0.7) kick(t, 0.18);
    }

    // Bass pulse.
    if (s === 0 || s === 3 || s === 6 || s === 8 || s === 10 || s === 14) {
      const bf = chord.sub * 2;
      playTone({ t, freq: bf, type: 'sawtooth', dur: 0.16, gain: 0.13 * (0.8 + 0.2 * level),
                 filterFreq: 520 + 320 * level, filterEnd: 180, filterType: 'lowpass', q: 1.6, dest: A.music });
    }

    // Koto arpeggio (two layers as intensity grows).
    const pat = ARP_PATTERNS[bar];
    const idx = pat[s];
    if (idx >= 0) {
      const freq = SCALE[(idx + bar * 2) % SCALE.length];
      const doubleStop = (s === 11 || (level > 0.7 && s === 5));
      pluck(freq, t, 0.11 + 0.04 * level, doubleStop);
    }
    if (level > 0.65 && s % 4 === 2) {
      const hi = SCALE[(4 + ((bar * 3 + s) % 4)) % SCALE.length] * 2;
      pluck(hi, t, 0.055, false);
    }

    // Sparse bell / vocal shimmer on phrase turns.
    if (s === 0 && bar === 3) {
      playTone({ t, freq: 880, type: 'sine', dur: 1.4, gain: 0.06, attack: 0.02, dest: A.music });
      playTone({ t: t + 0.12, freq: 1318.5, type: 'sine', dur: 1.1, gain: 0.035, attack: 0.02, dest: A.music });
    }
    // Rising tension noise sweep before bar changes.
    if (s === 15 && Math.floor(step / 16) % 2 === 1) {
      playNoise({ t, dur: STEP * 1.5, gain: 0.045 + 0.03 * level, freq: 380, freqEnd: 2600, filterType: 'bandpass', q: 1.6, dest: A.music });
    }
  }

  function scheduler() {
    if (!A.ctx || A.paused) return;
    const ctx = A.ctx;
    while (A.nextTime < ctx.currentTime + 0.14) {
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
      A.nextTime = ctx.currentTime + 0.12;
      A.step = 0;
      A.music.gain.cancelScheduledValues(ctx.currentTime);
      A.music.gain.setValueAtTime(0.0001, ctx.currentTime);
      A.music.gain.linearRampToValueAtTime(0.44, ctx.currentTime + 2.8);
      A.timer = setInterval(scheduler, 25);
      setTimeout(function () { A.intensity = 0.55; }, 900);
      setTimeout(function () { A.intensity = 1.0; }, 6500);
      A.paused = false;
      window.__bladeMusic = true;
    }
    return true;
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
      A.master.gain.setTargetAtTime(A.muted ? 0.0001 : 0.62, A.ctx.currentTime, 0.03);
    }
    return A.muted;
  }

  function sfx(name) {
    if (!A.ctx || A.paused) return;
    const t = A.ctx.currentTime + 0.002;
    try {
      switch (name) {
        case 'slash':
          playNoise({ t, dur: 0.13, gain: 0.16, freq: 3200, freqEnd: 900, q: 1.4, dest: A.sfx });
          playTone({ t: t + 0.01, freq: 1760, freqEnd: 2400, type: 'sine', dur: 0.09, gain: 0.05, dest: A.sfx });
          break;
        case 'slash3':
          playNoise({ t, dur: 0.2, gain: 0.22, freq: 4200, freqEnd: 650, q: 1.2, dest: A.sfx });
          playTone({ t: t + 0.015, freq: 900, freqEnd: 1900, type: 'triangle', dur: 0.18, gain: 0.08, dest: A.sfx });
          break;
        case 'heavy':
          playNoise({ t, dur: 0.36, gain: 0.28, freq: 900, freqEnd: 180, q: 0.8, dest: A.sfx });
          playTone({ t, freq: 130, freqEnd: 48, type: 'sine', dur: 0.34, gain: 0.28, dest: A.sfx });
          playTone({ t: t + 0.02, freq: 720, freqEnd: 320, type: 'triangle', dur: 0.28, gain: 0.08, dest: A.sfx });
          break;
        case 'dash':
          playNoise({ t, dur: 0.16, gain: 0.14, freq: 600, freqEnd: 3600, q: 1.5, dest: A.sfx });
          break;
        case 'ult':
          playTone({ t, freq: 160, freqEnd: 36, type: 'sine', dur: 0.9, gain: 0.36, dest: A.sfx });
          playNoise({ t, dur: 0.8, gain: 0.22, freq: 5200, freqEnd: 220, q: 0.7, dest: A.sfx });
          playTone({ t: t + 0.03, freq: 880, type: 'triangle', dur: 0.55, gain: 0.09, dest: A.sfx });
          playTone({ t: t + 0.09, freq: 1318.5, type: 'sine', dur: 0.6, gain: 0.06, dest: A.sfx });
          break;
        case 'perfect':
          [880, 1174.66, 1567.98, 2093].forEach(function (f, i) {
            playTone({ t: t + i * 0.045, freq: f, type: 'sine', dur: 0.36, gain: 0.07, dest: A.sfx });
          });
          playNoise({ t, dur: 0.24, gain: 0.09, freq: 5200, freqEnd: 2400, q: 1.7, dest: A.sfx });
          break;
        case 'pickup':
          playTone({ t, freq: 880, type: 'sine', dur: 0.16, gain: 0.09, dest: A.sfx });
          playTone({ t: t + 0.06, freq: 1318.5, type: 'sine', dur: 0.2, gain: 0.07, dest: A.sfx });
          break;
        case 'hit':
          playTone({ t, freq: 190, freqEnd: 70, type: 'triangle', dur: 0.11, gain: 0.16, dest: A.sfx });
          playNoise({ t, dur: 0.05, gain: 0.09, freq: 2600, q: 1.0, dest: A.sfx });
          break;
        case 'gong':
          playTone({ t, freq: 110, freqEnd: 82, type: 'sine', dur: 1.8, gain: 0.26, dest: A.sfx });
          playTone({ t: t + 0.02, freq: 329.6, freqEnd: 220, type: 'triangle', dur: 1.4, gain: 0.09, dest: A.sfx });
          playTone({ t: t + 0.05, freq: 587.3, type: 'sine', dur: 1.2, gain: 0.05, dest: A.sfx });
          break;
        case 'boss':
          playTone({ t, freq: 62, freqEnd: 34, type: 'sawtooth', dur: 1.6, gain: 0.24, filterFreq: 380, filterEnd: 120, dest: A.sfx });
          playNoise({ t, dur: 1.0, gain: 0.14, freq: 900, freqEnd: 180, q: 0.8, dest: A.sfx });
          break;
        case 'victory':
          [293.66, 392.0, 466.16, 587.33, 783.99].forEach(function (f, i) {
            playTone({ t: t + i * 0.09, freq: f, type: 'triangle', dur: 0.9, gain: 0.12, dest: A.sfx });
            playTone({ t: t + i * 0.09, freq: f * 2, type: 'sine', dur: 0.5, gain: 0.05, dest: A.sfx });
          });
          break;
        case 'defeat':
          playTone({ t, freq: 196, freqEnd: 65, type: 'sine', dur: 1.5, gain: 0.25, dest: A.sfx });
          playNoise({ t, dur: 0.8, gain: 0.12, freq: 800, freqEnd: 140, q: 0.8, dest: A.sfx });
          break;
        case 'click':
          playTone({ t, freq: 520, type: 'triangle', dur: 0.06, gain: 0.05, dest: A.sfx });
          break;
        default: break;
      }
    } catch (e) {}
  }

  window.BladeAudio = {
    get muted() { return A.muted; },
    get paused() { return A.paused; },
    get ready() { return !!A.ctx; },
    get state() { return A.ctx ? A.ctx.state : 'none'; },
    start,
    sfx,
    setPaused,
    setMuted,
    toggleMute: function () { return setMuted(!A.muted); },
  };
})();
