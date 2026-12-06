/**
 * Studio Mahjong Sound & 4-Character Voice Engine (v4.1.0)
 * - Plays pre-recorded studio-mastered 4-seat character voice MP3s (`./audio/voice/v0..v3/*.mp3`)
 *   for ALL tiles, Chi/Peng/Gang/Hu/Zimo/Tianhu actions, 13 prestige patterns, and 6 quick chat phrases!
 * - Plays 3-layer physical bone-porcelain table SFX (`./audio/sfx/*.mp3`): Tanggu drum, bronze gong,
 *   bamboo clapper, coin shower & seamless Jiangnan Guzheng BGM loop with automatic ducking!
 * - Automatically falls back to Web Audio API synthesis / speechSynthesis only if an audio file is unavailable.
 */
(function() {
  'use strict';

  var audioCtx = null;
  var noiseBuffer = null;
  var isMuted = false;
  var isVoiceMuted = false;
  var isBgmMuted = false;
  var bgmVolume = 0.30;
  var chineseVoice = null;

  var sfxCache = {};
  var voiceCache = {};
  var decodedBuffers = {};
  var decodingPromises = {};
  var activeVoiceEl = null;
  var activeVoiceSource = null;
  var bgmAudioEl = null;
  var bgmDuckTimer = null;
  var lastPlayedVoiceLog = [];
  var sfxPrewarmed = false;

  var PHRASE_TABLE = [
    '快点出牌啊，花儿都谢了',
    '手气太旺了，谁来挡我',
    '碰得漂亮！多谢各位',
    '这把我要自摸，通通给钱',
    '不要慌，牌局才刚刚开始',
    '这牌也能点炮？太可惜了'
  ];

  var PATTERN_CLIP_MAP = [
    ['四飞天胡', 'pat_sifeitianhu'],
    ['天胡', 'pat_tianhu'],
    ['四飞齐聚', 'pat_sifeiqiju'],
    ['十三幺', 'pat_shisanyao'],
    ['字一色', 'pat_ziyise'],
    ['清一色', 'pat_qingyise'],
    ['大三元', 'pat_dasanyuan'],
    ['豪华七对', 'pat_haohuaqidui'],
    ['七对子', 'pat_qiduizi'],
    ['混一色', 'pat_hunyise'],
    ['碰碰胡', 'pat_pengpenghu'],
    ['杠上开花', 'pat_gangshangkaihua'],
    ['海底捞月', 'pat_haidilaoyue']
  ];

  /* ================= Zero-Stutter Web Audio Buffer + Studio MP3 Engine ================= */
  function loadAudioBuffer(url) {
    if (decodedBuffers[url]) return Promise.resolve(decodedBuffers[url]);
    if (decodingPromises[url]) return decodingPromises[url];
    if (typeof fetch !== 'function') return Promise.resolve(null);
    var ctx = getAudioContext();
    if (!ctx || typeof ctx.decodeAudioData !== 'function') return Promise.resolve(null);

    decodingPromises[url] = fetch(url)
      .then(function(resp) {
        if (!resp.ok) throw new Error('HTTP ' + resp.status);
        return resp.arrayBuffer();
      })
      .then(function(arrBuf) {
        return new Promise(function(resolve, reject) {
          var p = ctx.decodeAudioData(arrBuf, resolve, reject);
          if (p && typeof p.then === 'function') p.then(resolve, reject);
        });
      })
      .then(function(audioBuf) {
        decodedBuffers[url] = audioBuf;
        delete decodingPromises[url];
        return audioBuf;
      })
      .catch(function() {
        delete decodingPromises[url];
        return null;
      });
    return decodingPromises[url];
  }

  function playDecodedBuffer(buf, volume, asVoice) {
    var ctx = getAudioContext();
    if (!ctx || !buf) return false;
    try {
      if (asVoice && activeVoiceSource) {
        try { activeVoiceSource.stop(); } catch (e) {}
        activeVoiceSource = null;
      }
      var src = ctx.createBufferSource();
      src.buffer = buf;
      var gain = ctx.createGain();
      gain.gain.value = Math.max(0, Math.min(1, volume == null ? 1.0 : volume));
      src.connect(gain);
      gain.connect(ctx.destination);
      if (asVoice) {
        activeVoiceSource = src;
        src.onended = function() {
          if (activeVoiceSource === src) activeVoiceSource = null;
        };
      }
      src.start(0);
      return true;
    } catch (e) {
      return false;
    }
  }

  function prewarmCoreSfx() {
    if (sfxPrewarmed || typeof fetch !== 'function') return;
    sfxPrewarmed = true;
    var core = ['tile_click', 'tile_drop', 'tile_draw', 'button', 'chi', 'peng', 'gang'];
    core.forEach(function(name) {
      loadAudioBuffer('./audio/sfx/' + name + '.mp3');
    });
  }

  function playAudioFile(url, volume, poolMap, onFail) {
    // 1. Fast path: already decoded in Web Audio RAM -> <1ms zero-GC playback!
    if (decodedBuffers[url] && playDecodedBuffer(decodedBuffers[url], volume, false)) {
      return true;
    }

    // 2. Kick off async Web Audio decode so all subsequent plays are instant
    if (typeof fetch === 'function' && getAudioContext()) {
      loadAudioBuffer(url).then(function(buf) {
        if (!buf && onFail) onFail();
      });
    }

    // 3. First-time immediate fallback using reused HTMLAudio element (NEVER cloneNode!)
    if (typeof Audio === 'undefined') {
      if (onFail) onFail();
      return false;
    }
    try {
      var el = poolMap[url];
      if (!el) {
        el = new Audio(url);
        el.preload = 'auto';
        poolMap[url] = el;
      }
      try { el.currentTime = 0; } catch (e) {}
      el.volume = Math.max(0, Math.min(1, volume == null ? 1.0 : volume));
      var p = el.play();
      if (p && typeof p.catch === 'function') {
        p.catch(function() {
          if (onFail) onFail();
        });
      }
      return true;
    } catch (e) {
      if (onFail) onFail();
      return false;
    }
  }

  function playVoiceClip(seat, clipName, volume, duckMs, fallbackText) {
    if (isMuted || isVoiceMuted) return;
    var vIdx = Math.abs(seat || 0) % 4;
    var url = './audio/voice/v' + vIdx + '/' + clipName + '.mp3';
    lastPlayedVoiceLog.push(url);
    if (lastPlayedVoiceLog.length > 30) lastPlayedVoiceLog.shift();

    if (duckMs > 0) duckBgmTemporarily(duckMs);

    if (activeVoiceEl) {
      try { activeVoiceEl.pause(); activeVoiceEl.currentTime = 0; } catch (e) {}
      activeVoiceEl = null;
    }

    // Fast path: decoded Web Audio buffer (zero decoder creation or hitching on Safari/Chrome!)
    if (decodedBuffers[url] && playDecodedBuffer(decodedBuffers[url], volume, true)) {
      return;
    }
    if (typeof fetch === 'function' && getAudioContext()) {
      loadAudioBuffer(url);
    }

    if (typeof Audio === 'undefined') {
      if (fallbackText) speakFallbackTTS(fallbackText, vIdx);
      return;
    }
    try {
      if (activeVoiceSource) {
        try { activeVoiceSource.stop(); } catch (e) {}
        activeVoiceSource = null;
      }
      var el = voiceCache[url];
      if (!el) {
        el = new Audio(url);
        el.preload = 'auto';
        voiceCache[url] = el;
      }
      try { el.currentTime = 0; } catch (e) {}
      el.volume = Math.max(0, Math.min(1, volume == null ? 1.0 : volume));
      activeVoiceEl = el;
      var p = el.play();
      if (p && typeof p.catch === 'function') {
        p.catch(function() {
          if (fallbackText) speakFallbackTTS(fallbackText, vIdx);
        });
      }
    } catch (e) {
      if (fallbackText) speakFallbackTTS(fallbackText, vIdx);
    }
  }

  function playSfxClip(name, volume, fallbackFn) {
    if (isMuted) return;
    var url = './audio/sfx/' + name + '.mp3';
    playAudioFile(url, volume, sfxCache, fallbackFn);
  }

  function duckBgmTemporarily(durationMs) {
    if (isBgmMuted || !bgmAudioEl) return;
    if (bgmDuckTimer) clearTimeout(bgmDuckTimer);
    try { bgmAudioEl.volume = Math.max(0, Math.min(1, bgmVolume * 0.42)); } catch (e) {}
    bgmDuckTimer = setTimeout(function() {
      bgmDuckTimer = null;
      if (!isBgmMuted && bgmAudioEl) {
        try { bgmAudioEl.volume = bgmVolume; } catch (e) {}
      }
    }, durationMs || 1500);
  }

  /* ================= Fallback WebAudio & TTS (only if offline/missing clip) ================= */
  function getAudioContext() {
    if (!audioCtx && typeof window !== 'undefined') {
      var AudioContextClass = window.AudioContext || window.webkitAudioContext;
      if (AudioContextClass) audioCtx = new AudioContextClass();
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
    for (var i = 0; i < length; i++) data[i] = Math.random() * 2 - 1;
    noiseBuffer = buf;
    return buf;
  }

  function triggerPorcelainClack(ctx, t, pitchScale, gainScale) {
    var ps = pitchScale || 1.0;
    var gs = gainScale || 1.0;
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
  }

  function synthDropFallback() {
    var ctx = getAudioContext();
    if (!ctx) return;
    triggerPorcelainClack(ctx, ctx.currentTime, 1.0, 0.85);
  }

  function updateChineseVoice() {
    if (typeof window === 'undefined' || !('speechSynthesis' in window)) return;
    try {
      var voices = window.speechSynthesis.getVoices() || [];
      var zh = voices.filter(function(v) {
        return v.lang && (v.lang.toLowerCase().indexOf('zh') === 0 || v.lang.toLowerCase().indexOf('cmn') === 0);
      });
      if (zh.length > 0) chineseVoice = zh[0];
    } catch (e) {}
  }

  function speakFallbackTTS(text, seat) {
    if (isMuted || isVoiceMuted || !text) return;
    if (typeof window === 'undefined' || !('speechSynthesis' in window)) return;
    try {
      if (!chineseVoice) updateChineseVoice();
      window.speechSynthesis.cancel();
      var u = new SpeechSynthesisUtterance(text);
      u.lang = (chineseVoice && chineseVoice.lang) ? chineseVoice.lang : 'zh-CN';
      if (chineseVoice) u.voice = chineseVoice;
      u.rate = 1.08;
      u.pitch = [1.03, 0.94, 1.11, 0.90][Math.abs(seat || 0) % 4];
      window.speechSynthesis.speak(u);
    } catch (e) {}
  }

  function unlockAudio() {
    getAudioContext();
    prewarmCoreSfx();
    if (!isBgmMuted) MahjongAudio.startBGM();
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
      if (isMuted) {
        if (activeVoiceEl) { try { activeVoiceEl.pause(); } catch (e) {} }
        if (activeVoiceSource) { try { activeVoiceSource.stop(); } catch (e) {} activeVoiceSource = null; }
        if (typeof window !== 'undefined' && 'speechSynthesis' in window) {
          try { window.speechSynthesis.cancel(); } catch (e) {}
        }
      }
    },

    get voiceMuted() { return isVoiceMuted; },
    set voiceMuted(val) {
      isVoiceMuted = !!val;
      try { localStorage.setItem('mj_voice_muted', isVoiceMuted ? '1' : '0'); } catch (e) {}
      if (isVoiceMuted) {
        if (activeVoiceEl) { try { activeVoiceEl.pause(); } catch (e) {} }
        if (activeVoiceSource) { try { activeVoiceSource.stop(); } catch (e) {} activeVoiceSource = null; }
      }
    },

    get bgmMuted() { return isBgmMuted; },
    set bgmMuted(val) {
      isBgmMuted = !!val;
      try { localStorage.setItem('mj_bgm_muted', isBgmMuted ? '1' : '0'); } catch (e) {}
      if (isBgmMuted) this.stopBGM();
      else this.startBGM();
    },

    get bgmVolume() { return bgmVolume; },
    set bgmVolume(val) {
      bgmVolume = Math.max(0, Math.min(1, parseFloat(val) || 0.30));
      try { localStorage.setItem('mj_bgm_vol', String(bgmVolume)); } catch (e) {}
      if (bgmAudioEl && !isBgmMuted) {
        try { bgmAudioEl.volume = bgmVolume; } catch (e) {}
      }
    },

    get lastVoiceClips() { return lastPlayedVoiceLog.slice(); },

    init: function() {
      try {
        isMuted = (localStorage.getItem('mj_muted') === '1');
        isBgmMuted = (localStorage.getItem('mj_bgm_muted') === '1');
        isVoiceMuted = (localStorage.getItem('mj_voice_muted') === '1');
        var v = localStorage.getItem('mj_bgm_vol');
        if (v !== null) bgmVolume = parseFloat(v) || 0.30;
      } catch (e) {}
    },

    startBGM: function() {
      if (isBgmMuted || typeof Audio === 'undefined') return;
      try {
        if (!bgmAudioEl) {
          bgmAudioEl = new Audio('./audio/sfx/bgm_guzheng.mp3');
          bgmAudioEl.loop = true;
          bgmAudioEl.preload = 'auto';
        }
        bgmAudioEl.volume = bgmVolume;
        var p = bgmAudioEl.play();
        if (p && typeof p.catch === 'function') p.catch(function() {});
      } catch (e) {}
    },

    stopBGM: function() {
      if (bgmAudioEl) {
        try { bgmAudioEl.pause(); } catch (e) {}
      }
    },

    toggleBGM: function() {
      this.bgmMuted = !this.bgmMuted;
      return !this.bgmMuted;
    },

    /* ==================== 3-Layer Studio SFX ==================== */
    playShuffle: function() { playSfxClip('shuffle', 0.92, synthDropFallback); },
    playTileDraw: function() { playSfxClip('tile_draw', 0.80, synthDropFallback); },
    playTileClick: function() { playSfxClip('tile_click', 0.72, synthDropFallback); },
    playTileDrop: function() { playSfxClip('tile_drop', 1.0, synthDropFallback); },
    playForbidden: function() { playSfxClip('forbidden', 0.88, synthDropFallback); },
    playFlower: function() { playSfxClip('flower', 0.88, synthDropFallback); },
    playChi: function() { playSfxClip('chi', 0.92, synthDropFallback); },
    playPeng: function() { playSfxClip('peng', 0.96, synthDropFallback); },
    playGang: function() { playSfxClip('gang', 0.98, synthDropFallback); },
    playHu: function() { duckBgmTemporarily(2200); playSfxClip('hu', 0.96, synthDropFallback); },
    playZimo: function() { duckBgmTemporarily(2400); playSfxClip('zimo', 0.98, synthDropFallback); },
    playTianhu: function() { duckBgmTemporarily(2800); playSfxClip('tianhu', 1.0, synthDropFallback); },
    playTick: function() { playSfxClip('tick', 0.74, synthDropFallback); },
    playButton: function() { playSfxClip('button', 0.65, synthDropFallback); },
    playCoinSound: function() { playSfxClip('coin', 0.92, synthDropFallback); },
    playBombSound: function() { playSfxClip('gang', 0.85, synthDropFallback); },
    playFireSound: function() { playSfxClip('flower', 0.85, synthDropFallback); },
    playTeaSound: function() { playSfxClip('flower', 0.65, synthDropFallback); },
    playLaughSound: function() { playSfxClip('coin', 0.75, synthDropFallback); },
    playThumbsSound: function() { playSfxClip('flower', 0.80, synthDropFallback); },
    playCrownSound: function() { playSfxClip('coin', 0.95, synthDropFallback); },

    playEmojiSound: function(emoji) {
      if (!emoji) return;
      if (emoji.indexOf('🤑') !== -1 || emoji.indexOf('👑') !== -1) this.playCoinSound();
      else if (emoji.indexOf('💣') !== -1) this.playBombSound();
      else if (emoji.indexOf('🔥') !== -1 || emoji.indexOf('👍') !== -1) this.playFireSound();
      else this.playTileClick();
    },

    /* ==================== 4-Character Studio Voice Pack ==================== */
    speak: function(text, seat) {
      speakFallbackTTS(text, seat);
    },

    speakTile: function(tile, seat) {
      var TILE_SPOKEN_NAMES = [
        '一万', '二万', '三万', '四万', '五万', '六万', '七万', '八万', '九万',
        '一条', '二条', '三条', '四条', '五条', '六条', '七条', '八条', '九条',
        '一筒', '二筒', '三筒', '四筒', '五筒', '六筒', '七筒', '八筒', '九筒',
        '东风', '南风', '西风', '北风', '红中', '发财', '白板'
      ];
      if (tile >= 0 && tile < 34) {
        var sIdx = Math.abs(seat || 0) % 4;
        setTimeout(function() {
          playVoiceClip(sIdx, 'tile_' + tile, 0.96, 0, TILE_SPOKEN_NAMES[tile]);
        }, 45);
      }
    },

    speakAction: function(action, seat) {
      var sIdx = Math.abs(seat || 0) % 4;
      var clean = String(action || '').toLowerCase().replace(/[！!]/g, '').trim();
      var clip = null;
      if (clean === 'chi' || clean === '吃') clip = 'act_chi';
      else if (clean === 'peng' || clean === 'pon' || clean === '碰') clip = 'act_peng';
      else if (clean === '暗杠') clip = 'act_angang';
      else if (clean === '补杠') clip = 'act_bugang';
      else if (clean === 'gang' || clean === 'kong' || clean === '杠' || clean === '明杠') clip = 'act_gang';
      else if (clean === 'hu' || clean === '胡' || clean === '胡牌') clip = 'act_hu';
      else if (clean === 'zimo' || clean === 'tsumo' || clean === '自摸') clip = 'act_zimo';
      else if (clean === 'tianhu' || clean === '天胡' || clean === '四飞天胡') clip = 'act_tianhu';
      else if (clean === '花杠' || clean === '天花杠' || clean === 'flower') clip = 'act_flower';

      if (clip) {
        setTimeout(function() {
          playVoiceClip(sIdx, clip, 1.0, 1200, action + '！');
        }, 35);
      } else {
        speakFallbackTTS(action + '！', sIdx);
      }
    },

    speakPattern: function(patternText, seat) {
      if (!patternText) return;
      var sIdx = Math.abs(seat || 0) % 4;
      var clip = null;
      for (var i = 0; i < PATTERN_CLIP_MAP.length; i++) {
        if (patternText.indexOf(PATTERN_CLIP_MAP[i][0]) !== -1) {
          clip = PATTERN_CLIP_MAP[i][1];
          break;
        }
      }
      if (!clip) clip = (patternText.indexOf('自摸') !== -1) ? 'act_zimo' : 'act_hu';
      setTimeout(function() {
        playVoiceClip(sIdx, clip, 1.0, 2200, patternText);
      }, 65);
    },

    speakPhrase: function(phrase, seat) {
      if (!phrase) return;
      var sIdx = Math.abs(seat || 0) % 4;
      playSfxClip('flower', 0.28);

      var norm = phrase.replace(/[！!。？?～~\s]/g, '');
      var idx = -1;
      for (var i = 0; i < PHRASE_TABLE.length; i++) {
        var t = PHRASE_TABLE[i].replace(/[！!。？?～~\s]/g, '');
        if (norm === t || norm.indexOf(t) !== -1 || t.indexOf(norm) !== -1) {
          idx = i;
          break;
        }
      }

      if (idx >= 0) {
        setTimeout(function() {
          playVoiceClip(sIdx, 'phrase_' + idx, 1.0, 2400, phrase);
        }, 60);
      } else {
        speakFallbackTTS(phrase.replace(/[～~]/g, '！').trim(), sIdx);
      }
    }
  };

  MahjongAudio.init();
  window.MahjongAudio = MahjongAudio;
})();
