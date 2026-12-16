/* LANTERN SKYWAY — generative twilight-pentatonic soundtrack & WebAudio SFX (zero audio assets). */
(function () {
  'use strict';

  const BPM = 84;
  const STEP = 60 / BPM / 4;
  const A = {
    ctx: null, master: null, music: null, sfx: null, reverb: null, delay: null,
    noiseBuf: null, windSrc: null, windGain: null,
    started: false, muted: false, paused: false,
    nextTime: 0, step: 0, timer: null, intensity: 0.4, chimeIdx: 0, phase: 'title',
  };

  // C major pentatonic / koto-garden palette.
  const SCALE = [261.63, 293.66, 329.63, 392.00, 440.00, 523.25, 587.33, 659.25, 783.99, 880.00, 1046.50, 1174.66];
  const CHORDS = [
    { name: 'Cmaj9', sub: 65.41, notes: [130.81, 196.00, 246.94, 293.66, 392.00] },
    { name: 'Am7',   sub: 55.00, notes: [110.00, 164.81, 196.00, 261.63, 329.63] },
    { name: 'Fmaj7', sub: 87.31, notes: [130.81, 174.61, 220.00, 261.63, 329.63] },
    { name: 'G6',    sub: 98.00, notes: [146.83, 196.00, 246.94, 293.66, 329.63] },
  ];
  const ARP_PATTERNS = [
    [0, -1, 2, 3, -1, 4, -1, 5, 3, -1, 4, -1, 6, -1, 5, -1],
    [0, 2, -1, 4, -1, 3, 5, -1, 4, -1, 3, -1, 6, 5, -1, 2],
    [-1, 0, 3, -1, 5, 4, -1, 3, -1, 4, 2, -1, 6, -1, 5, -1],
    [0, -1, 3, -1, 5, -1, 4, 3, 2, -1, 4, -1, 7, -1, 5, -1],
  ];
  // Sparse bamboo-flute style phrases [step, noteIndex, durationSeconds].
  const FLUTE_PHRASES = [
    [[4, 5, 0.62], [6, 7, 0.34], [8, 8, 0.9]],
    [[6, 7, 0.36], [8, 6, 0.48], [10, 5, 0.7], [12, 3, 0.5]],
    [[2, 5, 0.4], [4, 6, 0.42], [6, 8, 0.82], [10, 7, 0.9]],
    [[4, 8, 0.36], [6, 9, 0.4], [8, 8, 0.5], [10, 6, 0.5], [12, 5, 0.9]],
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
      conv.buffer = makeImpulse(ctx, 2.8, 2.6);
      const revOut = ctx.createGain();
      revOut.gain.value = 0.42;
      conv.connect(revOut);
      revOut.connect(A.master);
      A.reverb = conv;

      const delay = ctx.createDelay(0.8);
      delay.delayTime.value = 0.44;
      const fb = ctx.createGain();
      fb.gain.value = 0.28;
      delay.connect(fb);
      fb.connect(delay);
      const dOut = ctx.createGain();
      dOut.gain.value = 0.22;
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

      // Soft wind bed.
      const src = ctx.createBufferSource();
      src.buffer = A.noiseBuf;
      src.loop = true;
      const wf = ctx.createBiquadFilter();
      wf.type = 'bandpass';
      wf.frequency.value = 430;
      wf.Q.value = 0.7;
      const wg = ctx.createGain();
      wg.gain.value = 0.0001;
      src.connect(wf);
      wf.connect(wg);
      wg.connect(A.master);
      wg.connect(A.reverb);
      src.start();
      A.windSrc = src;
      A.windGain = wg;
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
    osc.stop(t + opts.dur + 0.12);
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
    src.stop(t + opts.dur + 0.12);
  }

  function softKick(t, gain) {
    const ctx = A.ctx;
    const osc = ctx.createOscillator();
    const g = ctx.createGain();
    osc.type = 'sine';
    osc.frequency.setValueAtTime(112, t);
    osc.frequency.exponentialRampToValueAtTime(44, t + 0.16);
    env(g, t, 0.005, gain, 0.22);
    osc.connect(g);
    g.connect(A.music);
    osc.start(t);
    osc.stop(t + 0.34);
  }

  function pluck(freq, t, gain, doubleStop) {
    // Guzheng / music-box plucked string: triangle body + bright sine sparkle.
    playTone({ t, freq, type: 'triangle', dur: 0.52, gain: gain * 0.9, attack: 0.004,
               filterFreq: 4600, filterEnd: 720, filterType: 'lowpass', dest: A.music });
    playTone({ t, freq: freq * 2.01, type: 'sine', dur: 0.25, gain: gain * 0.32, attack: 0.002, dest: A.music });
    if (doubleStop) {
      playTone({ t: t + 0.032, freq: freq * 1.5, type: 'triangle', dur: 0.4, gain: gain * 0.5,
                 filterFreq: 3800, filterEnd: 680, dest: A.music });
    }
  }

  function flute(freq, t, dur, gain) {
    playTone({ t, freq, type: 'sine', dur, gain, attack: 0.07, dest: A.music });
    playTone({ t: t + 0.01, freq: freq * 2.0, type: 'sine', dur: dur * 0.8, gain: gain * 0.18, attack: 0.09, dest: A.music });
    playNoise({ t, dur: dur * 0.7, gain: gain * 0.12, freq: freq * 2.2, q: 3.0, attack: 0.06, dest: A.music });
  }

  function bell(freq, t, gain, dur) {
    playTone({ t, freq, type: 'sine', dur: dur || 0.9, gain, attack: 0.012, dest: A.music });
    playTone({ t: t + 0.012, freq: freq * 2.01, type: 'sine', dur: (dur || 0.9) * 0.6, gain: gain * 0.35, attack: 0.008, dest: A.music });
  }

  function scheduleStep(t, step) {
    const bar = Math.floor(step / 16) % CHORDS.length;
    const s = step % 16;
    const chord = CHORDS[bar];
    const level = A.intensity;
    const swing = (s % 2 === 1) ? STEP * 0.10 : 0;

    if (s === 0) {
      playTone({ t, freq: chord.sub, type: 'sine', dur: STEP * 16, gain: 0.20, attack: 0.28, dest: A.music });
      playTone({ t, freq: chord.sub * 2.002, type: 'sawtooth', dur: STEP * 16, gain: 0.05, attack: 0.8,
                 filterFreq: 420, filterEnd: 220, filterType: 'lowpass', q: 1.6, dest: A.music });
      for (let i = 0; i < chord.notes.length; i++) {
        playTone({ t: t + i * 0.05, freq: chord.notes[i], type: i % 2 ? 'sine' : 'triangle',
                   dur: STEP * 13, gain: 0.044, attack: 0.65, dest: A.music });
      }
      // breeze swell
      playNoise({ t, dur: STEP * 6, gain: 0.03, freq: 700, freqEnd: 240, q: 0.6, attack: 0.8, dest: A.music });
    }

    // Warm low pulse + soft frame drum.
    if (level > 0.3) {
      if (s === 0 || s === 8) softKick(t, s === 0 ? 0.28 : 0.19);
      if (s === 6 || s === 14) softKick(t, 0.11);
      if (s === 4 || s === 12) {
        playNoise({ t, dur: 0.12, gain: 0.09, freq: 1450, freqEnd: 720, q: 0.8, dest: A.music });
        playTone({ t, freq: 190, freqEnd: 140, type: 'triangle', dur: 0.1, gain: 0.06, dest: A.music });
      }
      if (s % 2 === 0) {
        playNoise({ t: t + swing, dur: 0.045, gain: 0.028 + 0.02 * level, freq: 6200, q: 1.8,
                    filterType: 'highpass', dest: A.music });
      }
    }

    // Gentle bass notes.
    if (s === 0 || s === 6 || s === 10) {
      const bf = chord.sub * 2;
      playTone({ t, freq: bf, type: 'triangle', dur: 0.34, gain: 0.12 * (0.75 + 0.25 * level),
                 filterFreq: 460 + 240 * level, filterEnd: 170, filterType: 'lowpass', q: 1.2, dest: A.music });
    }

    // Plucked arpeggio.
    const pat = ARP_PATTERNS[bar];
    const idx = pat[s];
    if (idx >= 0) {
      const freq = SCALE[(idx + bar * 2) % SCALE.length];
      const doubleStop = (s === 11 || (level > 0.7 && s === 5));
      pluck(freq, t + swing, 0.10 + 0.035 * level, doubleStop);
    }
    if (level > 0.62 && (s === 3 || s === 9)) {
      const hi = SCALE[(6 + ((bar * 3 + s) % 5)) % SCALE.length] * 1.5;
      pluck(hi, t + swing, 0.045, false);
    }

    // Bamboo flute answer phrase once the theme settles in.
    if (level > 0.72) {
      const phrase = FLUTE_PHRASES[bar];
      for (let i = 0; i < phrase.length; i++) {
        if (phrase[i][0] === s) {
          flute(SCALE[phrase[i][1]] || 523.25, t, phrase[i][2], 0.055);
        }
      }
    }

    // Lantern chimes.
    if (s === 0 && bar === 3) {
      bell(1046.5, t, 0.045, 1.4);
      bell(1318.5, t + 0.16, 0.03, 1.1);
    }
    if (s === 14 && (Math.floor(step / 16) % 2 === 1)) {
      bell(1567.98, t + swing, 0.028, 0.8);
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
      A.music.gain.linearRampToValueAtTime(0.46, ctx.currentTime + 2.8);
      if (A.windGain) {
        A.windGain.gain.cancelScheduledValues(ctx.currentTime);
        A.windGain.gain.setValueAtTime(0.0001, ctx.currentTime);
        A.windGain.gain.linearRampToValueAtTime(0.035, ctx.currentTime + 3.0);
      }
      A.timer = setInterval(scheduler, 25);
      setTimeout(function () { if (A.phase === 'title') A.intensity = 0.45; }, 600);
      setTimeout(function () { A.intensity = Math.max(A.intensity, 0.72); }, 2200);
      setTimeout(function () { A.intensity = Math.max(A.intensity, 0.95); }, 6800);
      A.paused = false;
      window.__skyMusic = true;
    }
    return true;
  }

  function setPhase(mode) {
    A.phase = mode || 'playing';
    if (A.phase === 'title') {
      A.intensity = 0.42;
    } else if (A.phase === 'clear' || A.phase === 'victory') {
      A.intensity = 0.86;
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
      A.master.gain.setTargetAtTime(A.muted ? 0.0001 : 0.62, A.ctx.currentTime, 0.03);
    }
    return A.muted;
  }

  function sfx(name) {
    if (!A.ctx || A.paused) return;
    const t = A.ctx.currentTime + 0.002;
    const D = A.sfx;
    try {
      switch (name) {
        case 'jump':
          playTone({ t, freq: 380, freqEnd: 640, type: 'triangle', dur: 0.13, gain: 0.09, dest: D });
          playNoise({ t, dur: 0.08, gain: 0.04, freq: 1800, freqEnd: 3200, q: 1.2, dest: D });
          break;
        case 'double':
          playTone({ t, freq: 560, freqEnd: 980, type: 'triangle', dur: 0.15, gain: 0.085, dest: D });
          playTone({ t: t + 0.03, freq: 1568, type: 'sine', dur: 0.2, gain: 0.045, dest: D });
          break;
        case 'dash':
          playNoise({ t, dur: 0.18, gain: 0.15, freq: 700, freqEnd: 4200, q: 1.4, dest: D });
          playTone({ t, freq: 280, freqEnd: 760, type: 'triangle', dur: 0.16, gain: 0.06, dest: D });
          break;
        case 'land':
          playTone({ t, freq: 150, freqEnd: 68, type: 'sine', dur: 0.11, gain: 0.13, dest: D });
          playNoise({ t, dur: 0.07, gain: 0.055, freq: 520, q: 0.8, dest: D });
          break;
        case 'pad':
          playTone({ t, freq: 190, freqEnd: 620, type: 'triangle', dur: 0.2, gain: 0.13, dest: D });
          playTone({ t: t + 0.08, freq: 880, type: 'sine', dur: 0.24, gain: 0.06, dest: D });
          break;
        case 'shard': {
          const notes = [1046.5, 1174.66, 1318.51, 1567.98, 1760.0, 2093.0, 2349.32, 2637.02];
          const f = notes[A.chimeIdx % notes.length];
          A.chimeIdx += 1;
          playTone({ t, freq: f, type: 'sine', dur: 0.32, gain: 0.10, dest: D });
          playTone({ t: t + 0.045, freq: f * 1.5, type: 'sine', dur: 0.24, gain: 0.055, dest: D });
          break;
        }
        case 'shard_all':
          [523.25, 659.25, 783.99, 1046.5, 1318.51, 1567.98].forEach(function (f, i) {
            playTone({ t: t + i * 0.065, freq: f, type: 'triangle', dur: 0.55, gain: 0.09, dest: D });
            playTone({ t: t + i * 0.065, freq: f * 2, type: 'sine', dur: 0.35, gain: 0.04, dest: D });
          });
          break;
        case 'checkpoint':
          [523.25, 659.25, 783.99, 1046.5].forEach(function (f, i) {
            playTone({ t: t + i * 0.07, freq: f, type: 'triangle', dur: 0.85, gain: 0.09, attack: 0.01, dest: D });
          });
          playNoise({ t, dur: 0.4, gain: 0.05, freq: 2800, freqEnd: 1400, q: 1.5, dest: D });
          break;
        case 'hurt':
          playTone({ t, freq: 190, freqEnd: 62, type: 'square', dur: 0.14, gain: 0.10, filterFreq: 700, filterEnd: 180, dest: D });
          playNoise({ t, dur: 0.12, gain: 0.10, freq: 900, freqEnd: 320, q: 0.9, dest: D });
          break;
        case 'respawn':
          playTone({ t, freq: 330, freqEnd: 660, type: 'sine', dur: 0.32, gain: 0.09, dest: D });
          playTone({ t: t + 0.14, freq: 523.25, type: 'triangle', dur: 0.36, gain: 0.06, dest: D });
          playNoise({ t, dur: 0.24, gain: 0.05, freq: 2200, freqEnd: 3600, q: 1.2, dest: D });
          break;
        case 'banish':
          playNoise({ t, dur: 0.28, gain: 0.16, freq: 3600, freqEnd: 480, q: 1.0, dest: D });
          playTone({ t, freq: 880, freqEnd: 1760, type: 'triangle', dur: 0.24, gain: 0.08, dest: D });
          playTone({ t: t + 0.05, freq: 440, freqEnd: 110, type: 'sine', dur: 0.3, gain: 0.10, dest: D });
          break;
        case 'stage':
          [392.0, 523.25, 659.25, 783.99].forEach(function (f, i) {
            playTone({ t: t + i * 0.06, freq: f, type: 'triangle', dur: 0.7, gain: 0.075, attack: 0.01, dest: D });
          });
          break;
        case 'transition':
          playNoise({ t, dur: 0.36, gain: 0.07, freq: 600, freqEnd: 3000, q: 1.0, dest: D });
          [523.25, 659.25, 880.0].forEach(function (f, i) {
            playTone({ t: t + i * 0.07, freq: f, type: 'sine', dur: 0.5, gain: 0.055, dest: D });
          });
          break;
        case 'clear':
          [523.25, 587.33, 659.25, 783.99, 880.0, 1046.5].forEach(function (f, i) {
            playTone({ t: t + i * 0.075, freq: f, type: 'triangle', dur: 0.8, gain: 0.11, dest: D });
            playTone({ t: t + i * 0.075, freq: f * 2, type: 'sine', dur: 0.42, gain: 0.045, dest: D });
          });
          playNoise({ t, dur: 0.5, gain: 0.055, freq: 5200, freqEnd: 1800, q: 1.4, dest: D });
          break;
        case 'victory':
          [261.63, 329.63, 392.0, 523.25, 659.25, 783.99, 1046.5, 1318.51].forEach(function (f, i) {
            playTone({ t: t + i * 0.085, freq: f, type: 'triangle', dur: 1.35, gain: 0.11, attack: 0.01, dest: D });
            playTone({ t: t + i * 0.085, freq: f * 2, type: 'sine', dur: 0.8, gain: 0.045, dest: D });
          });
          playTone({ t, freq: 130.81, freqEnd: 196.0, type: 'sine', dur: 1.6, gain: 0.12, attack: 0.2, dest: D });
          break;
        case 'click':
          playTone({ t, freq: 520, type: 'triangle', dur: 0.06, gain: 0.045, dest: D });
          break;
        default: break;
      }
    } catch (e) {}
  }

  window.SkyAudio = {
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
