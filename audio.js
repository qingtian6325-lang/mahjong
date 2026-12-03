/**
 * Web Audio API Authentic Mahjong Sound Engine (v3.0.0)
 * Physical bone-porcelain tile acoustics, felt table impact resonance, cascading tile shuffle,
 * traditional Guzheng & Bamboo Flute pentatonic BGM, and expressive Mandarin voice synthesis.
 * Zero external audio file dependencies — instant offline playback on Web, Android APK & iOS IPA.
 */
(function() {
  'use strict';

  var audioCtx = null;
  var noiseBuffer = null;
  var isMuted = false;
  var isVoiceMuted = false;
  var chineseVoice = null;

  /* ================= Voice Selection (Natural Mandarin Priority) ================= */
  function scoreVoiceQuality(v) {
    var name = (v.name || '').toLowerCase();
    var lang = (v.lang || '').toLowerCase();
    var score = 0;
    if (lang === 'zh-cn' || lang === 'zh_cn' || lang.indexOf('zh-hans') !== -1 || lang.indexOf('cmn-hans') !== -1) score += 35;
    else if (lang.indexOf('cn') !== -1) score += 30;
    else if (lang.indexOf('tw') !== -1 || lang.indexOf('hk') !== -1) score += 12;

    if (name.indexOf('natural') !== -1 || name.indexOf('neural') !== -1 || name.indexOf('online') !== -1) score += 100;
    if (name.indexOf('xiaoxiao') !== -1 || name.indexOf('晓晓') !== -1 || name.indexOf('yunxi') !== -1 || name.indexOf('云希') !== -1 || name.indexOf('xiaoyi') !== -1 || name.indexOf('yunjian') !== -1) score += 95;
    if (name.indexOf('premium') !== -1 || name.indexOf('enhanced') !== -1 || name.indexOf('siri') !== -1) score += 82;
    if (name.indexOf('tingting') !== -1 || name.indexOf('ting-ting') !== -1 || name.indexOf('婷婷') !== -1 || name.indexOf('meijia') !== -1 || name.indexOf('美佳') !== -1 || name.indexOf('sinji') !== -1) score += 68;
    if (name.indexOf('google') !== -1) score += 58;
    if (v.localService === false) score += 18;
    return score;
  }

  function updateChineseVoice() {
    if (typeof window === 'undefined' || !('speechSynthesis' in window)) return;
    try {
      var voices = window.speechSynthesis.getVoices();
      if (!voices || voices.length === 0) return;
      var zhVoices = voices.filter(function(v) {
        return v.lang && (v.lang.toLowerCase().indexOf('zh') === 0 || v.lang.toLowerCase().indexOf('cmn') === 0);
      });
      if (zhVoices.length > 0) {
        zhVoices.sort(function(a, b) {
          return scoreVoiceQuality(b) - scoreVoiceQuality(a);
        });
        chineseVoice = zhVoices[0];
      }
    } catch (e) {}
  }

  if (typeof window !== 'undefined' && 'speechSynthesis' in window) {
    try {
      if (window.speechSynthesis.onvoiceschanged !== undefined) {
        window.speechSynthesis.onvoiceschanged = updateChineseVoice;
      }
      updateChineseVoice();
    } catch (e) {}
  }

  /* ================= AudioContext & Shared Noise Buffer ================= */
  function getAudioContext() {
    if (!audioCtx && typeof window !== 'undefined') {
      var AudioContextClass = window.AudioContext || window.webkitAudioContext;
      if (AudioContextClass) {
        audioCtx = new AudioContextClass();
      }
    }
    if (audioCtx && audioCtx.state === 'suspended') {
      try { audioCtx.resume(); } catch (e) {}
    }
    return audioCtx;
  }

  function getNoiseBuffer(ctx) {
    if (noiseBuffer && noiseBuffer.sampleRate === ctx.sampleRate) return noiseBuffer;
    var length = Math.floor(ctx.sampleRate * 0.5);
    var buf = ctx.createBuffer(1, length, ctx.sampleRate);
    var data = buf.getChannelData(0);
    for (var i = 0; i < length; i++) {
      data[i] = Math.random() * 2 - 1;
    }
    noiseBuffer = buf;
    return buf;
  }

  // Synthesize a single crisp porcelain/bone tile click at scheduled time `t`
  function triggerPorcelainClack(ctx, t, pitchScale, gainScale) {
    var ps = pitchScale || 1.0;
    var gs = gainScale || 1.0;

    // Layer A: Bandpass noise transient (hard bone contact click)
    var src = ctx.createBufferSource();
    src.buffer = getNoiseBuffer(ctx);
    var bp = ctx.createBiquadFilter();
    bp.type = 'bandpass';
    bp.frequency.setValueAtTime(3400 * ps, t);
    bp.Q.setValueAtTime(2.6, t);
    var nGain = ctx.createGain();
    nGain.gain.setValueAtTime(0.0001, t);
    nGain.gain.linearRampToValueAtTime(0.55 * gs, t + 0.002);
    nGain.gain.exponentialRampToValueAtTime(0.001, t + 0.022);
    src.connect(bp);
    bp.connect(nGain);
    nGain.connect(ctx.destination);
    src.start(t);
    src.stop(t + 0.028);

    // Layer B: High-Q ceramic resonant modes (2150Hz & 3900Hz)
    [2150, 3880].forEach(function(freq, idx) {
      var osc = ctx.createOscillator();
      var g = ctx.createGain();
      osc.type = 'sine';
      osc.frequency.setValueAtTime(freq * ps, t);
      osc.frequency.exponentialRampToValueAtTime(freq * ps * 0.84, t + 0.026);
      var amp = (idx === 0 ? 0.28 : 0.16) * gs;
      g.gain.setValueAtTime(amp, t);
      g.gain.exponentialRampToValueAtTime(0.001, t + 0.028);
      osc.connect(g);
      g.connect(ctx.destination);
      osc.start(t);
      osc.stop(t + 0.032);
    });
  }

  // Synthesize wooden/felt table impact thump at scheduled time `t`
  function triggerFeltThump(ctx, t, gainScale) {
    var gs = gainScale || 1.0;
    var osc = ctx.createOscillator();
    var filter = ctx.createBiquadFilter();
    var g = ctx.createGain();
    osc.type = 'triangle';
    osc.frequency.setValueAtTime(240, t);
    osc.frequency.exponentialRampToValueAtTime(58, t + 0.085);
    filter.type = 'lowpass';
    filter.frequency.setValueAtTime(480, t);
    g.gain.setValueAtTime(0.65 * gs, t);
    g.gain.exponentialRampToValueAtTime(0.001, t + 0.09);
    osc.connect(filter);
    filter.connect(g);
    g.connect(ctx.destination);
    osc.start(t);
    osc.stop(t + 0.095);
  }

  // Synthesize rich plucked Guzheng string note with harmonics + warm decay
  function playGuzhengPluck(ctx, freq, dest, startTime, vol, decay) {
    if (!freq) return;
    var t = startTime || ctx.currentTime;
    var d = decay || 0.85;
    var v = vol || 0.22;

    // Fundamental + 2nd + 3rd harmonic for authentic silk-string timbre
    var harmonics = [
      { mult: 1, type: 'triangle', weight: 1.0, dec: d },
      { mult: 2, type: 'sine', weight: 0.42, dec: d * 0.65 },
      { mult: 3, type: 'sine', weight: 0.16, dec: d * 0.38 }
    ];

    harmonics.forEach(function(h) {
      var osc = ctx.createOscillator();
      var filter = ctx.createBiquadFilter();
      var g = ctx.createGain();

      osc.type = h.type;
      osc.frequency.setValueAtTime(freq * h.mult, t);

      filter.type = 'lowpass';
      filter.frequency.setValueAtTime(Math.min(8000, freq * h.mult * 4.5), t);
      filter.frequency.exponentialRampToValueAtTime(Math.max(180, freq * h.mult * 1.15), t + h.dec);

      g.gain.setValueAtTime(0.0005, t);
      g.gain.linearRampToValueAtTime(v * h.weight, t + 0.008);
      g.gain.exponentialRampToValueAtTime(0.0005, t + h.dec);

      osc.connect(filter);
      filter.connect(g);
      g.connect(dest);

      osc.start(t);
      osc.stop(t + h.dec + 0.03);
    });
  }

  /* ================= Traditional Chinese Guzheng BGM Sequencer ================= */
  var isBgmMuted = false;
  var bgmVolume = 0.32;
  var bgmMasterGain = null;
  var bgmInterval = null;
  var bgmStep = 0;
  var bgmDroneOsc1 = null;
  var bgmDroneOsc2 = null;

  var PENTA = {
    C3: 130.81, D3: 146.83, E3: 164.81, G3: 196.00, A3: 220.00,
    C4: 261.63, D4: 293.66, E4: 329.63, G4: 392.00, A4: 440.00,
    C5: 523.25, D5: 587.33, E5: 659.25, G5: 783.99, A5: 880.00
  };

  // 64-step graceful Jiangnan silk-and-bamboo pentatonic phrase
  var BGM_PATTERN = [
    ['E4', 'C3'], null, ['G4', null], null, ['A4', 'G3'], null, ['G4', null], ['E4', null],
    ['D4', 'A3'], null, ['E4', null], null, ['C4', 'G3'], null, ['D4', null], null,
    ['E4', 'C3'], null, ['G4', null], ['A4', null], ['C5', 'G3'], null, ['A4', null], null,
    ['G4', 'E3'], null, ['E4', null], null, ['D4', 'G3'], null, null, null,
    ['C5', 'A3'], null, ['D5', null], null, ['E5', 'G3'], null, ['D5', null], ['C5', null],
    ['A4', 'C3'], null, ['G4', null], null, ['A4', 'E3'], null, ['G4', null], null,
    ['E4', 'C3'], null, ['G4', null], null, ['A4', 'G3'], ['G4', null], ['E4', null], ['D4', null],
    ['C4', 'C3'], null, ['E4', 'G3'], null, ['C4', 'C3'], null, null, null
  ];

  function getBgmMasterGain(ctx) {
    if (!bgmMasterGain && ctx) {
      bgmMasterGain = ctx.createGain();
      bgmMasterGain.gain.setValueAtTime(isBgmMuted ? 0 : bgmVolume, ctx.currentTime);
      bgmMasterGain.connect(ctx.destination);
    }
    return bgmMasterGain;
  }

  function tickBgm() {
    if (isBgmMuted) return;
    var ctx = getAudioContext();
    if (!ctx) return;
    var master = getBgmMasterGain(ctx);

    var item = BGM_PATTERN[bgmStep % BGM_PATTERN.length];
    bgmStep++;

    if (item) {
      var now = ctx.currentTime;
      var melodyKey = item[0];
      var bassKey = item[1];
      if (melodyKey && PENTA[melodyKey]) {
        playGuzhengPluck(ctx, PENTA[melodyKey], master, now, 0.22, 0.95);
      }
      if (bassKey && PENTA[bassKey]) {
        playGuzhengPluck(ctx, PENTA[bassKey], master, now, 0.14, 1.35);
      }
    }
  }

  function startBgmDrone(ctx, master) {
    if (bgmDroneOsc1) return;
    try {
      bgmDroneOsc1 = ctx.createOscillator();
      bgmDroneOsc2 = ctx.createOscillator();
      var droneGain = ctx.createGain();
      var filter = ctx.createBiquadFilter();

      bgmDroneOsc1.type = 'sine';
      bgmDroneOsc1.frequency.setValueAtTime(PENTA.C3, ctx.currentTime);
      bgmDroneOsc2.type = 'sine';
      bgmDroneOsc2.frequency.setValueAtTime(PENTA.G3, ctx.currentTime);

      filter.type = 'lowpass';
      filter.frequency.setValueAtTime(230, ctx.currentTime);

      droneGain.gain.setValueAtTime(0.032, ctx.currentTime);

      bgmDroneOsc1.connect(filter);
      bgmDroneOsc2.connect(filter);
      filter.connect(droneGain);
      droneGain.connect(master);

      bgmDroneOsc1.start();
      bgmDroneOsc2.start();
    } catch (e) {}
  }

  function stopBgmDrone() {
    if (bgmDroneOsc1) {
      try {
        bgmDroneOsc1.stop();
        bgmDroneOsc2.stop();
      } catch (e) {}
      bgmDroneOsc1 = null;
      bgmDroneOsc2 = null;
    }
  }

  // Auto-unlock on first user gesture (iOS Safari, Android WebView & Desktop)
  function unlockAudio() {
    var ctx = getAudioContext();
    if (ctx && ctx.state === 'suspended') {
      try { ctx.resume(); } catch (e) {}
    }
    if (!MahjongAudio.bgmMuted) {
      MahjongAudio.startBGM();
    }
    if (typeof window !== 'undefined' && 'speechSynthesis' in window) {
      try {
        var dummy = new SpeechSynthesisUtterance('');
        dummy.volume = 0;
        window.speechSynthesis.speak(dummy);
      } catch (e) {}
    }
    if (typeof window !== 'undefined') {
      window.removeEventListener('touchstart', unlockAudio);
      window.removeEventListener('click', unlockAudio);
    }
  }
  if (typeof window !== 'undefined') {
    window.addEventListener('touchstart', unlockAudio, { passive: true });
    window.addEventListener('click', unlockAudio, { passive: true });
  }

  var MahjongAudio = {
    get muted() { return isMuted; },
    set muted(val) {
      isMuted = !!val;
      try { localStorage.setItem('mj_muted', isMuted ? '1' : '0'); } catch (e) {}
      if (isMuted && typeof window !== 'undefined' && 'speechSynthesis' in window) {
        try { window.speechSynthesis.cancel(); } catch (e) {}
      }
    },

    get voiceMuted() { return isVoiceMuted; },
    set voiceMuted(val) {
      isVoiceMuted = !!val;
      try { localStorage.setItem('mj_voice_muted', isVoiceMuted ? '1' : '0'); } catch (e) {}
      if (isVoiceMuted && typeof window !== 'undefined' && 'speechSynthesis' in window) {
        try { window.speechSynthesis.cancel(); } catch (e) {}
      }
    },

    get bgmMuted() { return isBgmMuted; },
    set bgmMuted(val) {
      isBgmMuted = !!val;
      try { localStorage.setItem('mj_bgm_muted', isBgmMuted ? '1' : '0'); } catch (e) {}
      var ctx = getAudioContext();
      if (ctx && bgmMasterGain) {
        bgmMasterGain.gain.setValueAtTime(isBgmMuted ? 0 : bgmVolume, ctx.currentTime);
      }
      if (isBgmMuted) this.stopBGM();
      else this.startBGM();
    },

    get bgmVolume() { return bgmVolume; },
    set bgmVolume(val) {
      bgmVolume = Math.max(0, Math.min(1, parseFloat(val) || 0.32));
      try { localStorage.setItem('mj_bgm_vol', String(bgmVolume)); } catch (e) {}
      var ctx = getAudioContext();
      if (ctx && bgmMasterGain && !isBgmMuted) {
        bgmMasterGain.gain.setValueAtTime(bgmVolume, ctx.currentTime);
      }
    },

    startBGM: function() {
      if (isBgmMuted) return;
      var ctx = getAudioContext();
      if (!ctx) return;
      var master = getBgmMasterGain(ctx);
      master.gain.setValueAtTime(isBgmMuted ? 0 : bgmVolume, ctx.currentTime);
      startBgmDrone(ctx, master);
      if (!bgmInterval) {
        bgmStep = 0;
        bgmInterval = setInterval(tickBgm, 320);
      }
    },

    stopBGM: function() {
      if (bgmInterval) {
        clearInterval(bgmInterval);
        bgmInterval = null;
      }
      stopBgmDrone();
    },

    toggleBGM: function() {
      this.bgmMuted = !this.bgmMuted;
      return !this.bgmMuted;
    },

    init: function() {
      try {
        isMuted = (localStorage.getItem('mj_muted') === '1');
        isBgmMuted = (localStorage.getItem('mj_bgm_muted') === '1');
        isVoiceMuted = (localStorage.getItem('mj_voice_muted') === '1');
        var v = localStorage.getItem('mj_bgm_vol');
        if (v !== null) bgmVolume = parseFloat(v) || 0.32;
      } catch (e) {}
    },

    // 1. Cascading bone-mahjong shuffle wash (开局洗牌哗啦声)
    playShuffle: function() {
      if (isMuted) return;
      var ctx = getAudioContext();
      if (!ctx) return;
      var now = ctx.currentTime;
      for (var i = 0; i < 14; i++) {
        var offset = i * 0.036 + Math.random() * 0.015;
        var pScale = 0.85 + Math.random() * 0.35;
        var gScale = 0.25 + (1 - Math.abs(i - 6) / 8) * 0.35;
        triggerPorcelainClack(ctx, now + offset, pScale, gScale);
      }
    },

    // 2. Soft tile draw slide + gentle ivory click (摸牌轻滑声)
    playTileDraw: function() {
      if (isMuted) return;
      var ctx = getAudioContext();
      if (!ctx) return;
      var now = ctx.currentTime;

      // Subtle felt friction slide
      var src = ctx.createBufferSource();
      src.buffer = getNoiseBuffer(ctx);
      var hp = ctx.createBiquadFilter();
      hp.type = 'bandpass';
      hp.frequency.setValueAtTime(1600, now);
      hp.Q.setValueAtTime(1.4, now);
      var g = ctx.createGain();
      g.gain.setValueAtTime(0.001, now);
      g.gain.linearRampToValueAtTime(0.14, now + 0.025);
      g.gain.exponentialRampToValueAtTime(0.001, now + 0.075);
      src.connect(hp);
      hp.connect(g);
      g.connect(ctx.destination);
      src.start(now);
      src.stop(now + 0.08);

      // Gentle porcelain settle click
      triggerPorcelainClack(ctx, now + 0.045, 1.08, 0.45);
    },

    // 3. Crisp tile tap / select (选牌清脆轻敲声)
    playTileClick: function() {
      if (isMuted) return;
      var ctx = getAudioContext();
      if (!ctx) return;
      var now = ctx.currentTime;
      triggerPorcelainClack(ctx, now, 1.15 + (Math.random() - 0.5) * 0.08, 0.52);
    },

    // 4. Authentic bone porcelain tile discard slap on felt table (清脆骨瓷扣桌啪！)
    playTileDrop: function() {
      if (isMuted) return;
      var ctx = getAudioContext();
      if (!ctx) return;
      var now = ctx.currentTime;
      var jitter = 0.96 + Math.random() * 0.08;
      triggerPorcelainClack(ctx, now, jitter, 1.0);
      triggerFeltThump(ctx, now + 0.004, 0.95);
    },

    // 5. Gentle wooden knock for forbidden tile tap (禁打/飞牌不可打出提示音)
    playForbidden: function() {
      if (isMuted) return;
      var ctx = getAudioContext();
      if (!ctx) return;
      var now = ctx.currentTime;
      [280, 210].forEach(function(freq, idx) {
        var t = now + idx * 0.07;
        var osc = ctx.createOscillator();
        var g = ctx.createGain();
        osc.type = 'triangle';
        osc.frequency.setValueAtTime(freq, t);
        osc.frequency.exponentialRampToValueAtTime(freq * 0.65, t + 0.06);
        g.gain.setValueAtTime(0.24, t);
        g.gain.exponentialRampToValueAtTime(0.001, t + 0.065);
        osc.connect(g);
        g.connect(ctx.destination);
        osc.start(t);
        osc.stop(t + 0.07);
      });
    },

    // 6. Flower replacement sparkle (补花清灵古筝泛音)
    playFlower: function() {
      if (isMuted) return;
      var ctx = getAudioContext();
      if (!ctx) return;
      var now = ctx.currentTime;
      [523.25, 659.25, 783.99, 1046.50].forEach(function(freq, i) {
        playGuzhengPluck(ctx, freq, ctx.destination, now + i * 0.045, 0.22, 0.48);
      });
    },

    // 7. Chi (吃) - Double tile snap + crisp rising guzheng triad
    playChi: function() {
      if (isMuted) return;
      var ctx = getAudioContext();
      if (!ctx) return;
      var now = ctx.currentTime;
      triggerPorcelainClack(ctx, now, 1.05, 0.85);
      triggerPorcelainClack(ctx, now + 0.055, 1.12, 0.75);
      triggerFeltThump(ctx, now + 0.01, 0.7);
      [523.25, 659.25, 783.99].forEach(function(freq, i) {
        playGuzhengPluck(ctx, freq, ctx.destination, now + 0.03 + i * 0.06, 0.28, 0.42);
      });
    },

    // 8. Peng (碰) - Heavy double-tile slam + resonant temple bell chime
    playPeng: function() {
      if (isMuted) return;
      var ctx = getAudioContext();
      if (!ctx) return;
      var now = ctx.currentTime;
      triggerPorcelainClack(ctx, now, 0.94, 1.05);
      triggerPorcelainClack(ctx, now + 0.045, 1.02, 0.9);
      triggerFeltThump(ctx, now, 1.1);
      [659.25, 987.77, 1318.51].forEach(function(freq, i) {
        playGuzhengPluck(ctx, freq, ctx.destination, now + 0.02 + i * 0.045, 0.32, 0.55);
      });
    },

    // 9. Gang (杠) - Triple tile slam + deep Chinese drum + shimmering bronze gong
    playGang: function() {
      if (isMuted) return;
      var ctx = getAudioContext();
      if (!ctx) return;
      var now = ctx.currentTime;
      triggerPorcelainClack(ctx, now, 0.9, 1.0);
      triggerPorcelainClack(ctx, now + 0.04, 0.98, 0.95);
      triggerPorcelainClack(ctx, now + 0.08, 1.06, 0.85);
      triggerFeltThump(ctx, now, 1.25);

      // Deep ceremonial war drum
      var drum = ctx.createOscillator();
      var dGain = ctx.createGain();
      drum.type = 'sine';
      drum.frequency.setValueAtTime(165, now);
      drum.frequency.exponentialRampToValueAtTime(48, now + 0.45);
      dGain.gain.setValueAtTime(0.75, now);
      dGain.gain.exponentialRampToValueAtTime(0.001, now + 0.5);
      drum.connect(dGain);
      dGain.connect(ctx.destination);
      drum.start(now);
      drum.stop(now + 0.52);

      // Shimmering bronze gong overtones
      [392, 587.33, 880, 1318.5].forEach(function(freq, idx) {
        var osc = ctx.createOscillator();
        var g = ctx.createGain();
        osc.type = idx === 0 ? 'sawtooth' : 'sine';
        var filt = ctx.createBiquadFilter();
        filt.type = 'lowpass';
        filt.frequency.setValueAtTime(1600, now);
        filt.frequency.exponentialRampToValueAtTime(320, now + 0.72);
        osc.frequency.setValueAtTime(freq, now);
        g.gain.setValueAtTime(idx === 0 ? 0.24 : 0.16, now);
        g.gain.exponentialRampToValueAtTime(0.001, now + 0.75);
        osc.connect(filt);
        filt.connect(g);
        g.connect(ctx.destination);
        osc.start(now);
        osc.stop(now + 0.78);
      });
    },

    // 10. Hu (胡) - Grand traditional pentatonic fanfare + warm drum
    playHu: function() {
      if (isMuted) return;
      var ctx = getAudioContext();
      if (!ctx) return;
      var now = ctx.currentTime;

      triggerFeltThump(ctx, now, 1.15);
      var notes = [523.25, 659.25, 783.99, 1046.50, 1318.51];
      notes.forEach(function(freq, idx) {
        playGuzhengPluck(ctx, freq, ctx.destination, now + idx * 0.08, 0.36, 0.78);
      });
      // Celebratory brass chord bloom
      [523.25, 783.99, 1046.50].forEach(function(freq) {
        var osc = ctx.createOscillator();
        var g = ctx.createGain();
        osc.type = 'triangle';
        osc.frequency.setValueAtTime(freq, now + 0.36);
        g.gain.setValueAtTime(0.001, now + 0.36);
        g.gain.linearRampToValueAtTime(0.22, now + 0.42);
        g.gain.exponentialRampToValueAtTime(0.001, now + 1.15);
        osc.connect(g);
        g.connect(ctx.destination);
        osc.start(now + 0.36);
        osc.stop(now + 1.2);
      });
    },

    // 11. Zimo (自摸) - Grand jackpot cascade + celebratory drum + coin shimmer
    playZimo: function() {
      if (isMuted) return;
      this.playHu();
      var ctx = getAudioContext();
      if (!ctx) return;
      var now = ctx.currentTime;

      [659.25, 783.99, 987.77, 1046.50, 1318.51, 1567.98, 2093.00].forEach(function(freq, i) {
        playGuzhengPluck(ctx, freq, ctx.destination, now + 0.25 + i * 0.055, 0.24, 0.65);
      });

      var bOsc = ctx.createOscillator();
      var bGain = ctx.createGain();
      bOsc.type = 'sine';
      bOsc.frequency.setValueAtTime(180, now + 0.22);
      bOsc.frequency.exponentialRampToValueAtTime(52, now + 0.9);
      bGain.gain.setValueAtTime(0.6, now + 0.22);
      bGain.gain.exponentialRampToValueAtTime(0.001, now + 0.92);
      bOsc.connect(bGain);
      bGain.connect(ctx.destination);
      bOsc.start(now + 0.22);
      bOsc.stop(now + 0.95);
    },

    // 12. Tianhu / 四飞天胡 - Royal ceremonial flourish
    playTianhu: function() {
      if (isMuted) return;
      this.playZimo();
      var self = this;
      setTimeout(function() { self.playCoinSound(); }, 480);
      setTimeout(function() { self.playCrownSound(); }, 760);
    },

    // 13. Warm wooden block tick for urgent countdown (温润木鱼倒计时敲击声)
    playTick: function() {
      if (isMuted) return;
      var ctx = getAudioContext();
      if (!ctx) return;
      var now = ctx.currentTime;

      var osc = ctx.createOscillator();
      var g = ctx.createGain();
      osc.type = 'sine';
      osc.frequency.setValueAtTime(920, now);
      osc.frequency.exponentialRampToValueAtTime(540, now + 0.045);
      g.gain.setValueAtTime(0.22, now);
      g.gain.exponentialRampToValueAtTime(0.001, now + 0.055);
      osc.connect(g);
      g.connect(ctx.destination);
      osc.start(now);
      osc.stop(now + 0.06);
    },

    // 14. Tactile lacquered button click
    playButton: function() {
      if (isMuted) return;
      var ctx = getAudioContext();
      if (!ctx) return;
      var now = ctx.currentTime;
      var osc = ctx.createOscillator();
      var gain = ctx.createGain();
      osc.type = 'sine';
      osc.frequency.setValueAtTime(840, now);
      osc.frequency.exponentialRampToValueAtTime(420, now + 0.032);
      gain.gain.setValueAtTime(0.16, now);
      gain.gain.exponentialRampToValueAtTime(0.001, now + 0.035);
      osc.connect(gain);
      gain.connect(ctx.destination);
      osc.start(now);
      osc.stop(now + 0.04);
    },

    /* ================= Expressive Mandarin Voice Synthesis ================= */
    speak: function(text, seat, customOpts) {
      if (isMuted || isVoiceMuted) return;
      if (typeof window === 'undefined' || !('speechSynthesis' in window)) return;
      if (!text) return;

      try {
        if (!chineseVoice) updateChineseVoice();

        if (!customOpts || customOpts.cancelPrevious !== false) {
          window.speechSynthesis.cancel();
        }

        var u = new SpeechSynthesisUtterance(text);
        u.lang = (chineseVoice && chineseVoice.lang) ? chineseVoice.lang : 'zh-CN';
        if (chineseVoice) u.voice = chineseVoice;

        // Distinct natural seat timbres without robotic distortion
        var SEAT_VOICES = [
          { pitch: 1.03, rate: 1.10 }, // Seat 0 (自己: 清亮自然)
          { pitch: 0.94, rate: 1.06 }, // Seat 1 (雀神阿强: 沉稳豪爽)
          { pitch: 1.11, rate: 1.09 }, // Seat 2 (千王小美: 清甜灵动)
          { pitch: 0.90, rate: 1.03 }  // Seat 3 (稳健老王: 醇厚从容)
        ];

        var sIdx = (seat !== undefined && seat !== null ? seat : 0) % 4;
        var seatCfg = SEAT_VOICES[sIdx];

        u.pitch = (customOpts && customOpts.pitch !== undefined) ? customOpts.pitch : seatCfg.pitch;
        u.rate = (customOpts && customOpts.rate !== undefined) ? customOpts.rate : seatCfg.rate;
        u.volume = (customOpts && customOpts.volume !== undefined) ? customOpts.volume : 1.0;

        window.speechSynthesis.speak(u);
      } catch (e) {
        console.warn('SpeechSynthesis error:', e);
      }
    },

    speakTile: function(tile, seat) {
      var TILE_SPOKEN_NAMES = [
        '一万', '二万', '三万', '四万', '五万', '六万', '七万', '八万', '九万',
        '一条', '二条', '三条', '四条', '五条', '六条', '七条', '八条', '九条',
        '一筒', '二筒', '三筒', '四筒', '五筒', '六筒', '七筒', '八筒', '九筒',
        '东风', '南风', '西风', '北风', '红中', '发财', '白板',
        '飞牌',
        '春', '夏', '秋', '冬', '梅', '兰', '竹', '菊'
      ];
      if (tile >= 0 && tile < TILE_SPOKEN_NAMES.length) {
        var sIdx = (seat !== undefined && seat !== null ? seat : 0) % 4;
        this.speak(TILE_SPOKEN_NAMES[tile], sIdx, { rate: 1.14 });
      }
    },

    speakAction: function(action, seat) {
      var sIdx = (seat !== undefined && seat !== null ? seat : 0) % 4;
      var actKey = (action || '').toLowerCase().replace(/[！!]/g, '').trim();
      if (actKey === 'pon' || actKey === '碰') actKey = 'peng';
      if (actKey === 'kong' || actKey === '明杠' || actKey === '暗杠' || actKey === '补杠') actKey = 'gang';
      if (actKey === 'hu' || actKey === '胡' || actKey === '胡牌') actKey = 'hu';
      if (actKey === 'tsumo' || actKey === '自摸') actKey = 'zimo';
      if (actKey === 'tianhu' || actKey === '天胡') actKey = 'tianhu';
      if (actKey === '花杠' || actKey === '天花杠') actKey = 'flower';

      var map = {
        'peng': '碰！',
        'gang': '杠！',
        'chi': '吃！',
        'hu': '胡牌！',
        'zimo': '自摸！',
        'tianhu': '天胡！',
        'flower': '花杠！'
      };
      var text = map[actKey] || (action + '！');
      this.speak(text, sIdx, { volume: 1.0, rate: 1.06 });
    },

    speakPattern: function(patternText, seat) {
      if (!patternText) return;
      var sIdx = (seat !== undefined && seat !== null ? seat : 0) % 4;
      this.speak(patternText, sIdx, { volume: 1.0, rate: 1.02 });
    },

    speakPhrase: function(phrase, seat) {
      if (!phrase) return;
      if (!isMuted) {
        try {
          var ctx = getAudioContext();
          if (ctx) {
            var now = ctx.currentTime;
            playGuzhengPluck(ctx, 523.25, ctx.destination, now, 0.10, 0.25);
            playGuzhengPluck(ctx, 659.25, ctx.destination, now + 0.055, 0.10, 0.28);
          }
        } catch (e) {}
      }
      var cleanText = phrase
        .replace(/[\uD800-\uDBFF][\uDC00-\uDFFF]/g, '')
        .replace(/[\u2600-\u27BF]/g, '')
        .replace(/[～~]/g, '！')
        .trim();
      if (cleanText) {
        var sIdx = (seat !== undefined && seat !== null ? seat : 0) % 4;
        var PHRASE_VOICES = [
          { pitch: 1.01, rate: 1.02 },
          { pitch: 0.96, rate: 1.00 },
          { pitch: 1.06, rate: 1.03 },
          { pitch: 0.93, rate: 0.98 }
        ];
        var pCfg = PHRASE_VOICES[sIdx];
        this.speak(cleanText, sIdx, { pitch: pCfg.pitch, rate: pCfg.rate, volume: 0.96, cancelPrevious: true });
      }
    },

    /* ================= Interactive Emoji SFX ================= */
    playCoinSound: function() {
      if (isMuted) return;
      var ctx = getAudioContext();
      if (!ctx) return;
      var now = ctx.currentTime;
      [1760, 2637, 3520, 2960].forEach(function(freq, i) {
        var t = now + i * 0.048;
        var osc = ctx.createOscillator();
        var gain = ctx.createGain();
        osc.type = 'sine';
        osc.frequency.setValueAtTime(freq, t);
        gain.gain.setValueAtTime(0.24, t);
        gain.gain.exponentialRampToValueAtTime(0.001, t + 0.2);
        osc.connect(gain);
        gain.connect(ctx.destination);
        osc.start(t);
        osc.stop(t + 0.21);
      });
    },

    playBombSound: function() {
      if (isMuted) return;
      var ctx = getAudioContext();
      if (!ctx) return;
      var now = ctx.currentTime;
      var osc = ctx.createOscillator();
      var gain = ctx.createGain();
      osc.type = 'sawtooth';
      osc.frequency.setValueAtTime(140, now);
      osc.frequency.exponentialRampToValueAtTime(28, now + 0.45);
      gain.gain.setValueAtTime(0.55, now);
      gain.gain.exponentialRampToValueAtTime(0.001, now + 0.45);
      osc.connect(gain);
      gain.connect(ctx.destination);
      osc.start(now);
      osc.stop(now + 0.46);
    },

    playFireSound: function() {
      if (isMuted) return;
      var ctx = getAudioContext();
      if (!ctx) return;
      var now = ctx.currentTime;
      var src = ctx.createBufferSource();
      src.buffer = getNoiseBuffer(ctx);
      var bp = ctx.createBiquadFilter();
      bp.type = 'bandpass';
      bp.frequency.setValueAtTime(900, now);
      bp.frequency.exponentialRampToValueAtTime(280, now + 0.35);
      var gain = ctx.createGain();
      gain.gain.setValueAtTime(0.35, now);
      gain.gain.exponentialRampToValueAtTime(0.001, now + 0.36);
      src.connect(bp);
      bp.connect(gain);
      gain.connect(ctx.destination);
      src.start(now);
      src.stop(now + 0.38);
    },

    playTeaSound: function() {
      if (isMuted) return;
      var ctx = getAudioContext();
      if (!ctx) return;
      var now = ctx.currentTime;
      [880, 1320].forEach(function(freq, i) {
        var t = now + i * 0.08;
        playGuzhengPluck(ctx, freq, ctx.destination, t, 0.2, 0.28);
      });
    },

    playLaughSound: function() {
      if (isMuted) return;
      var ctx = getAudioContext();
      if (!ctx) return;
      var now = ctx.currentTime;
      [523.25, 659.25, 783.99, 659.25, 783.99].forEach(function(freq, i) {
        var t = now + i * 0.07;
        var osc = ctx.createOscillator();
        var gain = ctx.createGain();
        osc.type = 'sine';
        osc.frequency.setValueAtTime(freq, t);
        gain.gain.setValueAtTime(0.22, t);
        gain.gain.exponentialRampToValueAtTime(0.001, t + 0.09);
        osc.connect(gain);
        gain.connect(ctx.destination);
        osc.start(t);
        osc.stop(t + 0.095);
      });
    },

    playThumbsSound: function() {
      if (isMuted) return;
      var ctx = getAudioContext();
      if (!ctx) return;
      var now = ctx.currentTime;
      [783.99, 1046.50].forEach(function(freq, i) {
        playGuzhengPluck(ctx, freq, ctx.destination, now + i * 0.09, 0.28, 0.32);
      });
    },

    playCrownSound: function() {
      if (isMuted) return;
      var ctx = getAudioContext();
      if (!ctx) return;
      var now = ctx.currentTime;
      [523.25, 659.25, 783.99, 1046.50].forEach(function(freq, i) {
        playGuzhengPluck(ctx, freq, ctx.destination, now + i * 0.075, 0.32, 0.48);
      });
    },

    playEmojiSound: function(emoji) {
      if (!emoji) return;
      if (emoji.indexOf('🤑') !== -1) this.playCoinSound();
      else if (emoji.indexOf('💣') !== -1) this.playBombSound();
      else if (emoji.indexOf('🔥') !== -1) this.playFireSound();
      else if (emoji.indexOf('☕') !== -1) this.playTeaSound();
      else if (emoji.indexOf('😂') !== -1) this.playLaughSound();
      else if (emoji.indexOf('👍') !== -1) this.playThumbsSound();
      else if (emoji.indexOf('👑') !== -1) this.playCrownSound();
      else this.playTileClick();
    }
  };

  MahjongAudio.init();
  window.MahjongAudio = MahjongAudio;
})();
