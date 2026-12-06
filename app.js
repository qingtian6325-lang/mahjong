/**
 * Mahjong Master v4.3.2 - Main Controller, Game State Machine, VFX Particle System & Multiplayer Sync
 * Supports 4-Player Mahjong with Wild "飞" Chi/Peng/Hu, Opening 四飞天胡, 13 Orphans, 7 Pairs,
 * Strict Forbidden Wild Discard, Winning Pattern Announcements, and Full Host-Guest Event Sync.
 */
(function() {
  'use strict';

  var Engine = window.MahjongEngine;
  var Audio = window.MahjongAudio;
  var Network = window.MahjongNetwork;

  var APP_VERSION = '4.3.2';
  var MODE = 'single'; // 'single' | 'host' | 'guest'
  var ME = 0;          // absolute seat (0..3)
  var VIEW = 0;        // view rotation (ME is at screen bottom)

  function screenPos(absSeat) {
    return (absSeat - VIEW + 4) % 4; // 0: bottom, 1: right, 2: top, 3: left
  }

  function absSeatAt(pos) {
    return (pos + VIEW) % 4;
  }

  var S = null;
  var timerInterval = null;
  var TURN_TIME_LIMIT = 60;
  var timerRemaining = TURN_TIME_LIMIT;

  // Host-side pending waits for remote guests
  var hostPending = {};
  var hostWaitSeq = 0;
  var hostSyncTimer = null;

  // Guest-side cache
  var guestMyHand = [];
  var guestMyDrawn = null;
  var guestLastEventSeq = 0;
  var guestLastTurnWid = -1;
  var guestLastClaimWid = -1;

  // Incremental DOM render memoization & async Ting timer (eliminates full-table SVG rebuild stutter)
  var renderCache = {};
  var tingCalcTimer = null;
  function resetRenderCache() {
    renderCache = {};
  }

  /* ================= Canvas Particle Celebration Engine ================= */
  var VFXParticles = (function() {
    var particles = [];
    var rafId = null;

    function getCanvas() {
      var c = document.getElementById('vfxCanvas');
      if (!c) return null;
      var rect = c.getBoundingClientRect();
      var w = Math.max(1, Math.round(rect.width));
      var h = Math.max(1, Math.round(rect.height));
      if (c.width !== w || c.height !== h) {
        c.width = w;
        c.height = h;
      }
      return c;
    }

    function tick() {
      var c = getCanvas();
      if (!c) { rafId = null; return; }
      var ctx = c.getContext('2d');
      ctx.clearRect(0, 0, c.width, c.height);

      for (var i = particles.length - 1; i >= 0; i--) {
        var p = particles[i];
        p.x += p.vx;
        p.y += p.vy;
        p.vy += p.g;
        p.vx *= 0.988;
        p.rot += p.vrot;
        p.life -= p.decay;
        if (p.life <= 0) {
          particles.splice(i, 1);
          continue;
        }
        ctx.save();
        ctx.globalAlpha = Math.max(0, Math.min(1, p.life));
        ctx.translate(p.x, p.y);
        ctx.rotate(p.rot);
        if (p.shape === 'coin') {
          ctx.beginPath();
          ctx.ellipse(0, 0, p.size, p.size * (0.45 + 0.55 * Math.abs(Math.cos(p.rot * 2))), 0, 0, Math.PI * 2);
          ctx.fillStyle = p.color;
          ctx.fill();
          ctx.strokeStyle = '#8c5a00';
          ctx.lineWidth = 1.2;
          ctx.stroke();
        } else if (p.shape === 'ribbon') {
          ctx.fillStyle = p.color;
          ctx.fillRect(-p.size * 0.7, -p.size * 0.3, p.size * 1.4, p.size * 0.6);
        } else {
          ctx.beginPath();
          ctx.arc(0, 0, p.size, 0, Math.PI * 2);
          ctx.fillStyle = p.color;
          ctx.fill();
        }
        ctx.restore();
      }

      if (particles.length > 0) {
        rafId = requestAnimationFrame(tick);
      } else {
        rafId = null;
      }
    }

    function ensureLoop() {
      if (!rafId && typeof requestAnimationFrame !== 'undefined') {
        rafId = requestAnimationFrame(tick);
      }
    }

    return {
      burstAction: function(palette) {
        var c = getCanvas();
        if (!c) return;
        var cx = c.width / 2, cy = c.height / 2;
        var cols = palette || ['#ffe066', '#f39c12', '#fff8d6'];
        for (var i = 0; i < 28; i++) {
          var ang = (Math.PI * 2 * i) / 28 + (Math.random() - 0.5) * 0.25;
          var spd = 2.8 + Math.random() * 5.2;
          particles.push({
            x: cx, y: cy,
            vx: Math.cos(ang) * spd,
            vy: Math.sin(ang) * spd - 0.8,
            g: 0.08,
            size: 2.5 + Math.random() * 3.5,
            color: cols[i % cols.length],
            shape: 'spark',
            rot: Math.random() * Math.PI,
            vrot: (Math.random() - 0.5) * 0.2,
            life: 1,
            decay: 0.022 + Math.random() * 0.015
          });
        }
        ensureLoop();
      },
      burstVictory: function(isGrand) {
        var c = getCanvas();
        if (!c) return;
        var count = isGrand ? 95 : 65;
        var cols = ['#ffd700', '#ffeb99', '#e74c3c', '#2ecc71', '#f39c12', '#ffffff'];
        for (var i = 0; i < count; i++) {
          var fromTop = i % 3 === 0;
          var cx = fromTop ? Math.random() * c.width : c.width * (0.35 + Math.random() * 0.3);
          var cy = fromTop ? -10 : c.height * (0.35 + Math.random() * 0.2);
          var ang = fromTop ? (Math.PI * 0.5 + (Math.random() - 0.5) * 0.8) : (Math.random() * Math.PI * 2);
          var spd = fromTop ? (2 + Math.random() * 3.5) : (3 + Math.random() * 7);
          var isCoin = i % 3 === 1;
          particles.push({
            x: cx, y: cy,
            vx: Math.cos(ang) * spd,
            vy: Math.sin(ang) * spd - (fromTop ? 0 : 2.5),
            g: isCoin ? 0.14 : 0.09,
            size: isCoin ? (5 + Math.random() * 4) : (4 + Math.random() * 4.5),
            color: isCoin ? '#ffd700' : cols[i % cols.length],
            shape: isCoin ? 'coin' : 'ribbon',
            rot: Math.random() * Math.PI * 2,
            vrot: (Math.random() - 0.5) * 0.22,
            life: 1.15,
            decay: 0.009 + Math.random() * 0.008
          });
        }
        ensureLoop();
      }
    };
  })();

  /* ================= Initialization ================= */
  window.addEventListener('DOMContentLoaded', function() {
    initUI();
    var hasRecovered = checkMatchRecovery();
    if (!hasRecovered) {
      var hasRoom = checkURLRoom();
      if (!hasRoom) {
        showModal('modalModeSelect');
      }
    }
  });

  function checkMatchRecovery() {
    var savedHost = null;
    var activeMatch = null;
    try { savedHost = JSON.parse(localStorage.getItem('mj_host_saved_match')); } catch (e) {}
    try { activeMatch = JSON.parse(localStorage.getItem('mj_active_match')); } catch (e) {}

    var match = savedHost || activeMatch;
    if (!match || !match.code) return false;

    if (Date.now() - match.time > 7200000) {
      clearActiveMatch();
      return false;
    }

    var isHost = savedHost ? true : !!match.isHost;
    var code = match.code;
    var name = match.name || '玩家';

    var codeEl = document.getElementById('reconnectRoomCode');
    var roleEl = document.getElementById('reconnectRoleBadge');
    var progEl = document.getElementById('reconnectProgressInfo');

    if (codeEl) codeEl.textContent = code;
    if (roleEl) {
      roleEl.textContent = isHost ? '👑 房主' : '👤 玩家';
      roleEl.style.color = isHost ? 'var(--gold-light)' : '#2ecc71';
    }

    var progressText = '第 1 局进行中';
    if (savedHost && savedHost.S) {
      progressText = '第 ' + savedHost.S.round + ' 局进行中 (对局数据已完整恢复)';
    }
    if (progEl) progEl.textContent = progressText;

    showModal('modalReconnect');

    var btnConfirm = document.getElementById('btnConfirmReconnect');
    if (btnConfirm) {
      btnConfirm.onclick = function() {
        Audio.playButton();
        hideModal('modalReconnect');
        hideModal('modalModeSelect');
        Audio.startBGM();
        if (isHost && savedHost && savedHost.S) {
          restoreHostMatch(savedHost);
        } else {
          connectOnlineRoom(code, false, name);
        }
      };
    }

    var btnCancel = document.getElementById('btnCancelReconnect');
    if (btnCancel) {
      btnCancel.onclick = function() {
        Audio.playButton();
        clearActiveMatch();
        hideModal('modalReconnect');
        showModal('modalModeSelect');
      };
    }

    return true;
  }

  function showReconnectPill(msg) {
    var pill = document.getElementById('reconnectPill');
    var text = document.getElementById('reconnectPillText');
    if (pill) {
      if (text && msg) text.textContent = msg;
      pill.style.display = 'flex';
    }
  }

  function hideReconnectPill() {
    var pill = document.getElementById('reconnectPill');
    if (pill) pill.style.display = 'none';
  }

  function restoreHostMatch(savedHost) {
    showToast('正在重连恢复房间 ' + savedHost.code + ' ...');
    connectOnlineRoom(savedHost.code, true, savedHost.name);

    S = savedHost.S;
    S.eventSeq = S.eventSeq || 0;
    S.lastEvent = S.lastEvent || null;
    MODE = 'host';
    ME = 0;
    VIEW = 0;

    if (Network.currentSession) {
      Network.currentSession.started = true;
      for (var i = 1; i < 4; i++) {
        var pl = S.players[i];
        if (pl && pl.clientId) {
          Network.currentSession.seats[i] = {
            clientId: pl.clientId,
            name: pl.name,
            online: false,
            ready: true
          };
        }
      }
    }

    render();
    scheduleSync();
    showToast('对局已恢复！正在等待玩家归队...');

    if (!S.over) {
      runTurnLoop(S.gen);
    }
  }

  function saveActiveMatch(code, asHost, name) {
    try {
      localStorage.setItem('mj_active_match', JSON.stringify({
        code: code, isHost: asHost, name: name, time: Date.now()
      }));
    } catch (e) {}
  }

  function clearActiveMatch() {
    try {
      localStorage.removeItem('mj_active_match');
      localStorage.removeItem('mj_host_saved_match');
    } catch (e) {}
  }

  function saveHostGameState() {
    if (MODE !== 'host' || !S || !Network.currentSession) return;
    try {
      var saved = {
        code: Network.currentSession.code,
        name: Network.currentSession.myName,
        time: Date.now(),
        S: {
          gen: S.gen,
          round: S.round,
          dealer: S.dealer,
          turnCount: S.turnCount || 0,
          scores: S.scores,
          lastDeltas: S.lastDeltas,
          history: S.history,
          wall: S.wall,
          current: S.current,
          lastDiscard: S.lastDiscard,
          over: S.over,
          spec: S.spec,
          players: S.players.map(function(p) {
            return {
              name: p.name,
              isBot: p.isBot,
              ctrl: p.ctrl,
              clientId: p.clientId,
              online: p.online,
              av: p.av,
              hand: p.hand,
              melds: p.melds,
              flowers: p.flowers,
              flowerKong: p.flowerKong,
              discards: p.discards,
              lastDrawn: p.lastDrawn,
              guoshui: p.guoshui,
              forbiddenDiscard: p.forbiddenDiscard
            };
          })
        }
      };
      localStorage.setItem('mj_host_saved_match', JSON.stringify(saved));
    } catch (e) {}
  }

  function checkURLRoom() {
    var params = new URLSearchParams(window.location.search);
    var room = params.get('room');
    if (room) {
      var code = room.toUpperCase().replace(/[^A-Z0-9]/g, '').slice(0, 4);
      if (code.length === 4) {
        document.getElementById('inputJoinCode').value = code;
        showModal('modalLobby');
        showToast('已加载邀请房间：' + code + '，请点击加入');
        return true;
      }
    }
    return false;
  }

  /* ================= Player Nickname Management ================= */
  var DEFAULT_MAHJONG_NAMES = [
    '雀仙发哥', '十三幺', '逢赌必赢', '天胡一色', '九莲宝灯',
    '自摸手软', '海底捞月', '杠上开花', '大四喜', '一把自摸',
    '清一色雀王', '胡牌狂魔', '雀神小李', '东风不败', '雀圣'
  ];

  function pickRandomMahjongName() {
    return DEFAULT_MAHJONG_NAMES[Math.floor(Math.random() * DEFAULT_MAHJONG_NAMES.length)];
  }

  function getSavedPlayerName() {
    try {
      var s = localStorage.getItem('mj_player_name');
      if (s && s.trim()) return s.trim();
    } catch (e) {}
    return '';
  }

  function getOrAssignPlayerName() {
    var saved = getSavedPlayerName();
    if (saved) return saved;
    var inputs = ['inputWelcomeName', 'inputMyName', 'inputSettingsName', 'inputQuickRename'];
    for (var i = 0; i < inputs.length; i++) {
      var el = document.getElementById(inputs[i]);
      if (el && el.value && el.value.trim()) {
        var val = el.value.trim();
        setPlayerName(val, false);
        return val;
      }
    }
    var randomName = pickRandomMahjongName();
    setPlayerName(randomName, false);
    return randomName;
  }

  function setPlayerName(name, updateCurrentGame) {
    var trimmed = (name || '').trim();
    try {
      if (trimmed) localStorage.setItem('mj_player_name', trimmed);
      else localStorage.removeItem('mj_player_name');
    } catch (e) {}

    ['inputWelcomeName', 'inputMyName', 'inputSettingsName', 'inputQuickRename'].forEach(function(id) {
      var el = document.getElementById(id);
      if (el && el.value !== trimmed) el.value = trimmed;
    });

    if (updateCurrentGame && S && S.players && S.players[ME]) {
      var finalName = trimmed || getOrAssignPlayerName();
      S.players[ME].name = finalName;
      S.players[ME].av = finalName.charAt(0);
      render();
      if (MODE !== 'single') scheduleSync();
    }
  }

  function singleSpec() {
    var myName = getOrAssignPlayerName();
    return [
      { name: myName, ctrl: 'local', av: myName.charAt(0) },
      { name: Engine.BOT_NAMES[0], ctrl: 'bot', av: '强' },
      { name: Engine.BOT_NAMES[1], ctrl: 'bot', av: '美' },
      { name: Engine.BOT_NAMES[2], ctrl: 'bot', av: '王' }
    ];
  }

  function emitGameEvent(type, seat, extra) {
    if (!S) return;
    S.eventSeq = (S.eventSeq || 0) + 1;
    var ev = { seq: S.eventSeq, type: type, seat: seat };
    if (extra) {
      for (var k in extra) ev[k] = extra[k];
    }
    S.lastEvent = ev;
  }

  function startNewGame(spec) {
    clearHostPending();
    spec = spec || (MODE === 'single' ? singleSpec() : buildMultiplayerSpec());

    S = {
      gen: (S ? S.gen + 1 : 1),
      round: (S && S.round ? S.round : 1),
      dealer: (S && typeof S.dealer === 'number' ? S.dealer : 0),
      turnCount: 0,
      scores: (S && S.scores ? S.scores : [0, 0, 0, 0]),
      lastDeltas: null,
      history: (S && S.history ? S.history : []),
      wall: [],
      players: [],
      current: -1,
      lastDiscard: null,
      over: false,
      winnerSeat: -1,
      isZimo: false,
      winTile: null,
      winPatterns: null,
      selectedTile: null,
      selectedHandIndex: -1,
      tingMap: {},
      pendingDiscardResolve: null,
      dealAnimActive: false,
      eventSeq: 0,
      lastEvent: null,
      spec: spec
    };

    startRound();
  }

  function buildMultiplayerSpec() {
    var sess = Network.currentSession;
    if (!sess) return singleSpec();

    var bi = 0;
    return sess.seats.map(function(s, idx) {
      if (idx === 0) {
        return { name: sess.myName, ctrl: 'local', av: sess.myName.charAt(0), clientId: sess.myId, online: true };
      }
      if (s && s.online !== false) {
        return { name: s.name, ctrl: 'remote', av: s.name.charAt(0), clientId: s.clientId, online: true };
      }
      var bName = Engine.BOT_NAMES[bi++ % 3];
      return { name: bName, ctrl: 'bot', av: bName.charAt(2) };
    });
  }

  function startRound() {
    var wall = [];
    for (var t = 0; t < 34; t++) for (var n = 0; n < 4; n++) wall.push(t);
    for (var wI = 0; wI < 4; wI++) wall.push(Engine.WILD);
    for (var f = 35; f <= 42; f++) wall.push(f);

    // Fisher-Yates shuffle
    for (var i = wall.length - 1; i > 0; i--) {
      var j = Math.floor(Math.random() * (i + 1));
      var tmp = wall[i]; wall[i] = wall[j]; wall[j] = tmp;
    }

    S.wall = wall;
    S.over = false;
    S.turnCount = 0;
    S.lastDiscard = null;
    S.lastDeltas = null;
    S.winnerSeat = -1;
    S.isZimo = false;
    S.winTile = null;
    S.winPatterns = null;
    S.selectedTile = null;
    S.selectedHandIndex = -1;
    S.dealAnimActive = true;

    S.players = S.spec.map(function(sp) {
      return {
        name: sp.name,
        isBot: sp.ctrl === 'bot',
        ctrl: sp.ctrl,
        clientId: sp.clientId || null,
        online: sp.online !== false,
        av: sp.av || sp.name.charAt(0),
        hand: [],
        melds: [],
        flowers: [],
        flowerKong: [false, false],
        discards: [],
        lastDrawn: null,
        guoshui: false,
        forbiddenDiscard: null,
        justPeng: false
      };
    });

    // Deal 13 tiles each
    for (var p = 0; p < 4; p++) {
      for (var d = 0; d < 13; d++) S.players[p].hand.push(S.wall.shift());
    }

    // Opening flower replacement
    for (var p2 = 0; p2 < 4; p2++) {
      var pl = S.players[p2];
      var guard = 0;
      while (pl.hand.some(Engine.isFlower) && S.wall.length && guard++ < 24) {
        var fi = pl.hand.findIndex(Engine.isFlower);
        pl.flowers.push(pl.hand.splice(fi, 1)[0]);
        pl.hand.push(S.wall.pop());
      }
      sortHand(pl);
      checkFlowerSettle(p2, true);
    }

    Audio.playShuffle();
    resetRenderCache();
    showToast('第 ' + S.round + ' 局开始 · ' + S.players[S.dealer].name + ' 坐庄');
    render();
    setTimeout(function() { if (S) S.dealAnimActive = false; }, 650);
    scheduleSync();
    saveHostGameState();

    if (MODE !== 'guest') {
      runTurnLoop(S.gen);
    }
  }

  function sortHand(p) {
    p.hand.sort(function(a, b) { return a - b; });
  }

  /* ================= Opening 四飞天胡 Check ================= */
  async function checkOpeningFourWilds(gen) {
    for (var k = 0; k < 4; k++) {
      var seat = (S.dealer + k) % 4;
      var pl = S.players[seat];
      if (!pl || !Engine.hasFourWilds(pl.hand)) continue;

      if (pl.isBot) {
        await sleep(900);
        if (gen !== S.gen || S.over) return true;
        endRoundWin(seat, seat, true, { isOpening: true, isOpeningFourWilds: true });
        return true;
      }

      if (pl.ctrl === 'local') {
        var choseTianhu = await new Promise(function(resolve) {
          showTurnPromptBanner('✨ 奇迹起手！您手握 4 张「飛」万能牌，可直接【四飞天胡】！');
          var bar = document.getElementById('actionBar');
          if (bar) {
            bar.innerHTML = '';
            bar.appendChild(createActionBtn('四飞天胡！', 'hu', function() {
              clearActionBar();
              hideTurnPromptBanner();
              resolve(true);
            }));
            bar.appendChild(createActionBtn('继续打', 'pass', function() {
              clearActionBar();
              hideTurnPromptBanner();
              resolve(false);
            }));
          } else {
            resolve(true);
          }
        });
        if (gen !== S.gen || S.over) return true;
        if (choseTianhu) {
          endRoundWin(seat, seat, true, { isOpening: true, isOpeningFourWilds: true });
          return true;
        }
      } else if (pl.ctrl === 'remote' && MODE === 'host') {
        var res = await remoteOpeningTianhuWait(seat, gen);
        if (gen !== S.gen || S.over) return true;
        if (res && res.type === 'tsumo') {
          endRoundWin(seat, seat, true, { isOpening: true, isOpeningFourWilds: true });
          return true;
        }
      }
    }
    return false;
  }

  function remoteOpeningTianhuWait(seat, gen) {
    return new Promise(function(resolve) {
      var p = S.players[seat];
      if (!p.clientId) { resolve({ type: 'tsumo' }); return; }
      var wid = ++hostWaitSeq;
      var payload = { to: p.clientId, wid: wid, canTsumo: true, isOpeningFourWilds: true, kongs: [] };
      var pending = {
        type: 'discard', seat: seat, wid: wid, payload: payload, resolve: resolve,
        timer: setTimeout(function() {
          if (hostPending[seat] === pending) {
            clearHostPending(seat);
            resolve({ type: 'tsumo' });
          }
        }, 25000),
        resend: null
      };
      hostPending[seat] = pending;
      Network.send('turn', payload);
      Network.send('hand', { to: p.clientId, hand: p.hand.slice(), lastDrawn: null });
    });
  }

  /* ================= Turn Cycle Engine ================= */
  async function runTurnLoop(gen) {
    // First check Opening 四飞天胡 (any player dealt 4 飞 after opening flower replacement!)
    var endedOnOpen = await checkOpeningFourWilds(gen);
    if (endedOnOpen || gen !== S.gen || S.over) return;

    var cur = S.dealer;
    var skip = false;

    while (gen === S.gen && !S.over) {
      if (S.wall.length === 0) {
        endRoundDraw();
        return;
      }
      var r = await doTurn(cur, skip, gen);
      if (gen !== S.gen || S.over) return;
      if (r.end) return;
      cur = r.next;
      skip = r.skip;
    }
  }

  async function doTurn(pIdx, skip, gen) {
    var p = S.players[pIdx];
    S.current = pIdx;
    var isAfterKong = (skip === 'kong');
    scheduleSync();
    startTurnTimer(pIdx);

    // 1. Draw Phase
    if (skip === 'kong') {
      await sleep(p.isBot ? 900 : 80);
      if (drawTile(pIdx, true) === null) { endRoundDraw(); return { end: true }; }
    } else if (!skip) {
      await sleep(p.isBot ? 900 : 80);
      if (drawTile(pIdx, false) === null) { endRoundDraw(); return { end: true }; }
    }
    var isOpeningDraw = (S.turnCount === 0 && pIdx === S.dealer && !skip);
    var isLastTile = (S.wall.length === 0);
    render();
    scheduleSync();

    // 2. Action / Discard Phase
    var discardResult;
    while (true) {
      if (gen !== S.gen) return { end: true };

      if (!p.isBot && p.ctrl === 'local') {
        discardResult = await humanTurnAction(pIdx, gen, { isOpening: isOpeningDraw, isAfterKong: isAfterKong });
      } else if (p.ctrl === 'remote' && MODE === 'host') {
        discardResult = await remoteDiscardWait(pIdx, gen, { isOpening: isOpeningDraw });
      } else {
        await sleep(1100);
        discardResult = botTurnDecision(p);
      }

      if (gen !== S.gen) return { end: true };

      if (discardResult.type === 'tsumo') {
        endRoundWin(pIdx, pIdx, true, {
          isOpening: isOpeningDraw,
          isOpeningFourWilds: isOpeningDraw && Engine.hasFourWilds(p.hand),
          isAfterKong: isAfterKong,
          isLastTile: isLastTile,
          winTile: p.lastDrawn
        });
        return { end: true };
      } else if (discardResult.type === 'kong') {
        executeOwnKong(pIdx, discardResult.kong);
        render();
        scheduleSync();
        return { next: pIdx, skip: 'kong' };
      } else if (discardResult.type === 'discard') {
        break;
      }
    }

    stopTurnTimer();

    // 3. Discard execution (Safety guard: WILD is strictly forbidden to discard)
    var dTile = discardResult.tile;
    if (dTile === Engine.WILD) {
      var safeNonWild = p.hand.filter(function(x) { return x !== Engine.WILD; });
      if (safeNonWild.length > 0) dTile = safeNonWild[safeNonWild.length - 1];
    }

    removeFromHand(p, dTile, 1);
    p.lastDrawn = null;
    sortHand(p);
    p.discards.push(dTile);
    S.lastDiscard = { seat: pIdx, tile: dTile };
    S.turnCount = (S.turnCount || 0) + 1;
    p.guoshui = false;
    p.forbiddenDiscard = null;
    p.justPeng = false;

    Audio.playTileDrop();
    setTimeout(function() { Audio.speakTile(dTile, pIdx); }, 55);
    emitGameEvent('discard', pIdx, { tile: dTile });
    render();
    scheduleSync();

    showSpeechBubble(pIdx, Engine.tileName(dTile));

    if (p.isBot) {
      showToast(p.name + ' 打出【' + Engine.tileName(dTile) + '】');
      await sleep(1450);
    }

    // 4. Claims from other players (胡 > 杠 > 碰 > 吃)
    var claimRes = await processClaims(pIdx, dTile, gen);
    if (gen !== S.gen || S.over) return { end: true };
    if (claimRes) return claimRes;

    if (p.isBot) {
      await sleep(260);
    }

    return { next: (pIdx + 1) % 4, skip: false };
  }

  function drawTile(pIdx, fromTail) {
    var p = S.players[pIdx];
    if (!S.wall.length) return null;
    var t = fromTail ? S.wall.pop() : S.wall.shift();

    var guard = 0;
    while (Engine.isFlower(t) && guard++ < 24) {
      p.flowers.push(t);
      Audio.playFlower();
      checkFlowerSettle(pIdx, false);
      showToast(p.name + ' 补花【' + Engine.tileName(t) + '】');
      if (!S.wall.length) return null;
      t = S.wall.pop();
    }

    p.hand.push(t);
    p.lastDrawn = t;
    p.guoshui = false;

    if (pIdx === ME) {
      Audio.playTileDraw();
    }
    return t;
  }

  function removeFromHand(p, tile, count) {
    var n = count || 1;
    for (var i = 0; i < n; i++) {
      var idx = p.hand.indexOf(tile);
      if (idx >= 0) p.hand.splice(idx, 1);
    }
    if (p.lastDrawn === tile && p.hand.indexOf(tile) < 0) {
      p.lastDrawn = null;
    }
  }

  /* ================= Kong & Flower Settlements ================= */
  function settleInstant(pIdx, perPlayer, label) {
    var deltas = [0, 0, 0, 0];
    for (var i = 0; i < 4; i++) {
      if (i !== pIdx) {
        deltas[i] = -perPlayer;
        deltas[pIdx] += perPlayer;
      }
    }
    for (var s = 0; s < 4; s++) S.scores[s] += deltas[s];
    S.lastDeltas = deltas;
    S.history.push({ round: S.round, label: S.players[pIdx].name + ' ' + label, deltas: deltas.slice() });

    var actWord = label.indexOf('花') >= 0 ? '花杠' : '杠';
    showVFX(actWord, label + ' · 每家 ' + perPlayer + ' 分');
    VFXParticles.burstAction(['#ffd700', '#f39c12', '#fff8d6']);
    Audio.playGang();
    Audio.speakAction(actWord, pIdx);
    showSpeechBubble(pIdx, label + '！');
    showToast(S.players[pIdx].name + ' ' + label + '，每家给 ' + perPlayer + ' 分');
    emitGameEvent(actWord === '花杠' ? 'flower' : 'gang', pIdx, { title: actWord, sub: label });
    render();
    scheduleSync();
  }

  function checkFlowerSettle(pIdx, atDeal) {
    var p = S.players[pIdx];
    if (!p) return;
    for (var g = 0; g < 2; g++) {
      if (p.flowerKong[g]) continue;
      var base = 35 + g * 4;
      var ok = true;
      for (var k = 0; k < 4; k++) {
        if (p.flowers.indexOf(base + k) < 0) { ok = false; break; }
      }
      if (ok) {
        p.flowerKong[g] = true;
        settleInstant(pIdx, atDeal ? 4 : 2, atDeal ? '天花杠' : '花杠');
      }
    }
  }

  function executeOwnKong(pIdx, kong) {
    var p = S.players[pIdx];
    if (kong.kind === 'concealed') {
      removeFromHand(p, kong.tile, 4);
      p.melds.push({ kind: 'concealed', tiles: [kong.tile, kong.tile, kong.tile, kong.tile], isNew: true });
      settleInstant(pIdx, 4, '暗杠');
    } else if (kong.kind === 'added') {
      removeFromHand(p, kong.tile, 1);
      for (var i = 0; i < p.melds.length; i++) {
        if (p.melds[i].kind === 'pon' && !p.melds[i].usesWild && p.melds[i].tiles[0] === kong.tile) {
          p.melds[i].kind = 'kong';
          p.melds[i].tiles.push(kong.tile);
          p.melds[i].isNew = true;
          break;
        }
      }
      settleInstant(pIdx, 2, '补杠');
    }
  }

  /* ================= Discard Claims (胡 > 杠 > 碰 > 吃, with Wild 飞 support!) ================= */
  async function processClaims(discarder, tile, gen) {
    var promises = [];
    var responders = [];

    for (var i = 1; i <= 3; i++) {
      var seat = (discarder + i) % 4;
      var pl = S.players[seat];

      var canHu = !pl.guoshui && Engine.canWinWithTile(pl.hand, pl.melds.length, tile);
      var pengOpts = Engine.findPengOptions(pl.hand, tile);
      var canPeng = pengOpts.length > 0;
      var pengUsesWild = canPeng && !!pengOpts[0].usesWild;
      var canGang = pl.hand.filter(function(x) { return x === tile; }).length >= 3 && S.wall.length > 0;
      var chiOpts = (i === 1) ? Engine.findChiOptions(pl.hand, tile) : [];
      var canChi = chiOpts.length > 0;
      var chiOnlyWild = canChi && chiOpts.every(function(o) { return o.usesWild; });

      if (canHu || canPeng || canGang || canChi) {
        responders.push(seat);
        promises.push(askClaim(seat, {
          canHu: canHu,
          canPeng: canPeng,
          pengUsesWild: pengUsesWild,
          pengOpts: pengOpts,
          canGang: canGang,
          canChi: canChi,
          chiOnlyWild: chiOnlyWild,
          chiOpts: chiOpts,
          tile: tile,
          from: discarder
        }, gen));
      }
    }

    if (promises.length === 0) return null;

    var answers = await Promise.all(promises);
    if (gen !== S.gen || S.over) return null;

    // 优先级 1: 胡 (Hu)
    for (var h = 0; h < answers.length; h++) {
      if (answers[h].act === 'hu') {
        endRoundWin(responders[h], discarder, false, {
          winTile: tile,
          isLastTile: S.wall.length === 0
        });
        return { end: true };
      }
    }

    // 优先级 2: 杠 (Ming Gang — 4 real tiles only; settleInstant handles VFX & Audio once!)
    for (var g = 0; g < answers.length; g++) {
      if (answers[g].act === 'gang') {
        var gs = responders[g];
        var gp = S.players[gs];
        removeFromHand(gp, tile, 3);
        gp.melds.push({ kind: 'kong', tiles: [tile, tile, tile, tile], from: discarder, isNew: true });
        markDiscardClaimed(discarder, tile, 'gang', gs);
        settleInstant(gs, 2, '明杠');
        return { next: gs, skip: 'kong' };
      }
    }

    // 优先级 3: 碰 (Peng — Normal OR Wild "飞" Peng!)
    for (var p = 0; p < answers.length; p++) {
      if (answers[p].act === 'peng') {
        var ps = responders[p];
        var pp = S.players[ps];
        var pOpts = Engine.findPengOptions(pp.hand, tile);
        var pOpt = (answers[p].meld && answers[p].meld.remove) ? answers[p].meld : pOpts[0];
        if (!pOpt) continue;
        pOpt.remove.forEach(function(rt) { removeFromHand(pp, rt, 1); });
        pp.melds.push({
          kind: 'pon',
          tiles: pOpt.tiles.slice(),
          usesWild: !!pOpt.usesWild,
          wildAs: pOpt.wildAs !== undefined ? pOpt.wildAs : null,
          from: discarder,
          isNew: true
        });
        markDiscardClaimed(discarder, tile, 'peng', ps);
        pp.justPeng = true;
        var pSub = pOpt.usesWild ? ('飞牌搭碰 · ' + Engine.tileName(tile)) : Engine.tileName(tile);
        showVFX('碰', pSub);
        VFXParticles.burstAction(['#5dade2', '#85c1e9', '#ffd700']);
        Audio.playPeng();
        Audio.speakAction('碰', ps);
        showSpeechBubble(ps, pOpt.usesWild ? '飞碰！' : '碰！');
        emitGameEvent('peng', ps, { tile: tile, title: '碰', sub: pSub });
        scheduleSync();
        return { next: ps, skip: true };
      }
    }

    // 优先级 4: 吃 (Chi — Normal OR Wild "飞" Chi!)
    for (var c = 0; c < answers.length; c++) {
      if (answers[c].act === 'chi' && answers[c].meld) {
        var cs = responders[c];
        var cp = S.players[cs];
        var rawMeld = answers[c].meld;
        var mTiles, toRemove, usesWild, wildAs, seq;

        if (Array.isArray(rawMeld)) {
          mTiles = rawMeld.slice();
          toRemove = mTiles.slice();
          var tIdx = toRemove.indexOf(tile);
          if (tIdx >= 0) toRemove.splice(tIdx, 1);
          usesWild = mTiles.indexOf(Engine.WILD) >= 0;
          wildAs = null;
          seq = mTiles.slice();
        } else {
          mTiles = (rawMeld.tiles || []).slice();
          toRemove = (rawMeld.remove || []).slice();
          usesWild = !!rawMeld.usesWild;
          wildAs = rawMeld.wildAs !== undefined ? rawMeld.wildAs : null;
          seq = (rawMeld.seq || mTiles).slice();
        }

        toRemove.forEach(function(rt) { removeFromHand(cp, rt, 1); });
        cp.melds.push({
          kind: 'chi',
          tiles: mTiles,
          seq: seq,
          usesWild: usesWild,
          wildAs: wildAs,
          from: discarder,
          isNew: true
        });
        markDiscardClaimed(discarder, tile, 'chi', cs);

        // Forbidden discard rule with mathematical deadlock protection
        var otherLegal = cp.hand.some(function(x) { return x !== Engine.WILD && x !== tile; });
        cp.forbiddenDiscard = otherLegal ? tile : null;

        var cSub = (usesWild && wildAs !== null) ? ('飞代' + Engine.tileName(wildAs)) : Engine.tileName(tile);
        showVFX('吃', cSub);
        VFXParticles.burstAction(['#2ecc71', '#82e0aa', '#ffd700']);
        Audio.playChi();
        Audio.speakAction('吃', cs);
        showSpeechBubble(cs, usesWild ? '飞吃！' : '吃！');
        emitGameEvent('chi', cs, { tile: tile, title: '吃', sub: cSub });
        scheduleSync();
        return { next: cs, skip: true };
      }
    }

    // 优先级 5: 过水记录
    for (var qs = 0; qs < answers.length; qs++) {
      if (answers[qs].couldHu && answers[qs].act === 'pass') {
        S.players[responders[qs]].guoshui = true;
      }
    }

    return null;
  }

  function markDiscardClaimed(discarderSeat, tile, claimType, claimerSeat) {
    if (!S || !S.players) return;
    var dp = S.players[discarderSeat];
    if (!dp || !dp.discards || dp.discards.length === 0) return;
    for (var i = dp.discards.length - 1; i >= 0; i--) {
      var d = dp.discards[i];
      var t = (typeof d === 'object' && d !== null) ? d.tile : d;
      var alreadyClaimed = (typeof d === 'object' && d !== null) && d.claimed;
      if (t === tile && !alreadyClaimed) {
        dp.discards[i] = { tile: tile, claimed: true, claimType: claimType, by: claimerSeat };
        break;
      }
    }
  }

  function askClaim(seat, options, gen) {
    var p = S.players[seat];
    if (p.isBot) {
      return new Promise(function(resolve) {
        setTimeout(function() {
          var ctx = buildAIContext(seat);
          var decision = Engine.aiDecideClaim ? Engine.aiDecideClaim(p, options, ctx) : { act: 'pass', couldHu: options.canHu };
          resolve(decision);
        }, 480);
      });
    }

    if (p.ctrl === 'local') {
      return new Promise(function(resolve) {
        renderActionBar({
          canHu: options.canHu,
          canGang: options.canGang,
          canPeng: options.canPeng,
          pengUsesWild: options.pengUsesWild,
          pengOpts: options.pengOpts,
          canChi: options.canChi,
          chiOnlyWild: options.chiOnlyWild,
          chiOpts: options.chiOpts,
          tile: options.tile,
          onAction: function(act, data) {
            clearActionBar();
            resolve({ act: act, meld: data, couldHu: options.canHu });
          }
        });
      });
    }

    if (p.ctrl === 'remote' && MODE === 'host') {
      return remoteClaimWait(seat, options, gen);
    }

    return Promise.resolve({ act: 'pass' });
  }

  /* ================= Host-Authoritative Remote Waits ================= */
  function remoteDiscardWait(seat, gen, turnCtx) {
    return new Promise(function(resolve) {
      var p = S.players[seat];
      if (!p.clientId) { resolve(botTurnDecision(p)); return; }

      var wid = ++hostWaitSeq;
      var payload = {
        to: p.clientId,
        wid: wid,
        canTsumo: Engine.canWinHand(p.hand, p.melds.length),
        isOpeningFourWilds: !!(turnCtx && turnCtx.isOpening && Engine.hasFourWilds(p.hand)),
        kongs: S.wall.length ? Engine.findKongs(p) : []
      };

      var pending = {
        type: 'discard', seat: seat, wid: wid, payload: payload, resolve: resolve,
        timer: null, resend: null
      };

      pending.timer = setTimeout(function() {
        if (hostPending[seat] === pending) {
          clearHostPending(seat);
          showToast(p.name + ' 超时，由机器人代打出牌');
          resolve(botTurnDecision(p));
        }
      }, p.online ? 65000 : 8000);

      pending.resend = setInterval(function() {
        if (!hostPending[seat] || hostPending[seat] !== pending) {
          clearInterval(pending.resend);
          return;
        }
        Network.send('turn', payload);
        var pl = S.players[seat];
        if (pl && pl.clientId) {
          Network.send('hand', { to: pl.clientId, hand: pl.hand.slice(), lastDrawn: pl.lastDrawn });
        }
      }, 3500);

      hostPending[seat] = pending;
      Network.send('turn', payload);
      Network.send('hand', { to: p.clientId, hand: p.hand.slice(), lastDrawn: p.lastDrawn });
    });
  }

  function remoteClaimWait(seat, options, gen) {
    return new Promise(function(resolve) {
      var p = S.players[seat];
      if (!p.clientId) { resolve({ act: 'pass' }); return; }

      var wid = ++hostWaitSeq;
      var payload = {
        to: p.clientId,
        wid: wid,
        canHu: options.canHu,
        canGang: options.canGang,
        canPeng: options.canPeng,
        pengUsesWild: options.pengUsesWild,
        pengOpts: options.pengOpts,
        canChi: options.canChi,
        chiOnlyWild: options.chiOnlyWild,
        chiOpts: options.chiOpts,
        tile: options.tile
      };

      var pending = {
        type: 'claim', seat: seat, wid: wid, payload: payload, resolve: resolve,
        timer: null, resend: null
      };

      pending.timer = setTimeout(function() {
        if (hostPending[seat] === pending) {
          clearHostPending(seat);
          resolve({ act: 'pass', couldHu: options.canHu });
        }
      }, p.online ? 25000 : 6000);

      pending.resend = setInterval(function() {
        if (!hostPending[seat] || hostPending[seat] !== pending) {
          clearInterval(pending.resend);
          return;
        }
        Network.send('claim', payload);
      }, 3500);

      hostPending[seat] = pending;
      Network.send('claim', payload);
    });
  }

  function clearHostPending(seat) {
    if (seat !== undefined) {
      var pd = hostPending[seat];
      if (pd) {
        if (pd.timer) clearTimeout(pd.timer);
        if (pd.resend) clearInterval(pd.resend);
        delete hostPending[seat];
      }
    } else {
      Object.keys(hostPending).forEach(function(k) {
        var p = hostPending[k];
        if (p) {
          if (p.timer) clearTimeout(p.timer);
          if (p.resend) clearInterval(p.resend);
        }
      });
      hostPending = {};
    }
  }

  function onHostGuestAction(p) {
    if (!S || MODE !== 'host') return;
    var seat = seatOfClient(p.from);
    if (seat < 0) return;
    var pd = hostPending[seat];
    if (!pd || pd.type !== 'discard') return;

    var pl = S.players[seat];
    var act = p.act || {};
    var out = null;

    if ((act.type === 'tsumo' || act.type === 'hu') &&
        (Engine.canWinHand(pl.hand, pl.melds.length) || Engine.hasFourWilds(pl.hand))) {
      out = { type: 'tsumo' };
    } else if (act.type === 'pass' && pd.payload && pd.payload.isOpeningFourWilds) {
      out = { type: 'pass' };
    } else if (act.type === 'kong' && act.kong) {
      out = { type: 'kong', kong: act.kong };
    } else if (act.type === 'discard' && act.tile !== Engine.WILD && pl.hand.indexOf(act.tile) >= 0) {
      var isForb = (pl.forbiddenDiscard !== null && pl.forbiddenDiscard !== undefined && act.tile === pl.forbiddenDiscard);
      var hasAlt = pl.hand.some(function(x) { return x !== Engine.WILD && x !== pl.forbiddenDiscard; });
      if (!isForb || !hasAlt) {
        out = { type: 'discard', tile: act.tile };
      }
    }

    if (out) {
      clearHostPending(seat);
      pd.resolve(out);
    }
  }

  function onHostGuestClaimAnswer(p) {
    if (!S || MODE !== 'host') return;
    var seat = seatOfClient(p.from);
    if (seat < 0) return;
    var pd = hostPending[seat];
    if (!pd || pd.type !== 'claim') return;

    clearHostPending(seat);
    pd.resolve({ act: p.act || 'pass', meld: p.meld, couldHu: !!p.couldHu });
  }

  function seatOfClient(clientId) {
    if (!S) return -1;
    for (var i = 0; i < 4; i++) {
      if (S.players[i].clientId === clientId) return i;
    }
    return -1;
  }

  /* ================= State Sync (Host -> Guests) ================= */
  function scheduleSync() {
    if (MODE !== 'host' || hostSyncTimer) return;
    hostSyncTimer = setTimeout(function() {
      hostSyncTimer = null;
      doSync();
    }, 60);
  }

  function doSync() {
    if (MODE !== 'host' || !S) return;
    saveHostGameState();
    var snap = {
      round: S.round,
      dealer: S.dealer,
      current: S.current,
      wallCount: S.wall.length,
      over: S.over,
      isZimo: !!S.isZimo,
      winnerSeat: (typeof S.winnerSeat === 'number' ? S.winnerSeat : -1),
      winTile: S.winTile !== undefined ? S.winTile : null,
      winPatterns: S.winPatterns || null,
      lastEvent: S.lastEvent || null,
      scores: S.scores,
      lastDeltas: S.lastDeltas,
      history: S.history,
      lastDiscard: S.lastDiscard,
      players: S.players.map(function(p) {
        return {
          name: p.name,
          ctrl: p.ctrl,
          online: p.online,
          av: p.av,
          handCount: p.hand.length,
          melds: p.melds,
          flowers: p.flowers,
          flowerKong: p.flowerKong,
          discards: p.discards,
          guoshui: !!p.guoshui,
          forbiddenDiscard: p.forbiddenDiscard !== undefined ? p.forbiddenDiscard : null
        };
      }),
      reveal: S.over ? S.players.map(function(p) { return p.hand.slice(); }) : null
    };

    Network.send('state', snap);

    for (var i = 0; i < 4; i++) {
      var pl = S.players[i];
      if (pl.ctrl === 'remote' && pl.clientId) {
        Network.send('hand', { to: pl.clientId, hand: pl.hand.slice(), lastDrawn: pl.lastDrawn });
      }
    }
  }

  /* ================= Guest Handling ================= */
  function onGuestStateReceived(snap) {
    if (!snap || MODE !== 'guest') return;

    if (!S) {
      S = {
        gen: 1,
        scores: [0, 0, 0, 0],
        lastDeltas: null,
        history: [],
        round: 1,
        dealer: 0,
        wall: [],
        players: [],
        current: -1,
        lastDiscard: null,
        over: false,
        winnerSeat: -1,
        isZimo: false,
        winTile: null,
        winPatterns: null,
        selectedTile: null,
        selectedHandIndex: -1,
        tingMap: {},
        spec: singleSpec()
      };
    }

    S.round = snap.round;
    S.dealer = snap.dealer;
    S.current = snap.current;
    S.over = snap.over;
    S.winnerSeat = (typeof snap.winnerSeat === 'number') ? snap.winnerSeat : -1;
    S.isZimo = !!snap.isZimo;
    S.winTile = snap.winTile !== undefined ? snap.winTile : null;
    S.winPatterns = snap.winPatterns || null;
    S.scores = snap.scores;
    S.lastDeltas = snap.lastDeltas;
    S.history = snap.history;
    S.lastDiscard = snap.lastDiscard;
    S.wall = new Array(snap.wallCount || 0);

    S.players = snap.players.map(function(sp, idx) {
      var hand;
      if (snap.reveal) {
        hand = snap.reveal[idx].slice();
      } else if (idx === ME) {
        hand = guestMyHand ? guestMyHand.slice() : [];
      } else {
        hand = [];
        for (var k = 0; k < sp.handCount; k++) hand.push(0);
      }

      return {
        name: sp.name,
        isBot: sp.ctrl === 'bot',
        ctrl: (idx === ME ? 'local' : (sp.ctrl === 'bot' ? 'bot' : 'remote')),
        clientId: null,
        online: sp.online,
        av: sp.av,
        hand: hand,
        melds: sp.melds,
        flowers: sp.flowers,
        flowerKong: sp.flowerKong,
        discards: sp.discards,
        guoshui: !!sp.guoshui,
        forbiddenDiscard: (idx === ME && sp.forbiddenDiscard !== undefined) ? sp.forbiddenDiscard : null,
        lastDrawn: (idx === ME ? guestMyDrawn : null)
      };
    });

    // Replay synchronized audiovisual events on Guest so multiplayer feels 100% alive!
    if (snap.lastEvent && snap.lastEvent.seq > guestLastEventSeq) {
      guestLastEventSeq = snap.lastEvent.seq;
      var ev = snap.lastEvent;
      if (ev.type === 'discard' && ev.tile !== undefined) {
        Audio.playTileDrop();
        setTimeout(function() { Audio.speakTile(ev.tile, ev.seat); }, 55);
        showSpeechBubble(ev.seat, Engine.tileName(ev.tile));
      } else if (ev.type === 'peng') {
        showVFX(ev.title || '碰', ev.sub || '');
        VFXParticles.burstAction(['#5dade2', '#85c1e9', '#ffd700']);
        Audio.playPeng();
        Audio.speakAction('碰', ev.seat);
        showSpeechBubble(ev.seat, '碰！');
      } else if (ev.type === 'chi') {
        showVFX(ev.title || '吃', ev.sub || '');
        VFXParticles.burstAction(['#2ecc71', '#82e0aa', '#ffd700']);
        Audio.playChi();
        Audio.speakAction('吃', ev.seat);
        showSpeechBubble(ev.seat, '吃！');
      } else if (ev.type === 'gang' || ev.type === 'flower') {
        showVFX(ev.title || '杠', ev.sub || '');
        VFXParticles.burstAction(['#ffd700', '#f39c12', '#fff8d6']);
        Audio.playGang();
        Audio.speakAction(ev.type === 'flower' ? '花杠' : '杠', ev.seat);
        showSpeechBubble(ev.seat, (ev.sub || '杠') + '！');
      }
    }

    startTurnTimer(S.current);
    if (S.players && S.players.length === 4 && !snap.over) {
      hideModal('modalLobby');
      hideModal('modalModeSelect');
    }
    render();

    if (snap.over && !document.getElementById('modalSettle').classList.contains('show')) {
      var winnerSeat = (typeof snap.winnerSeat === 'number' && snap.winnerSeat >= 0) ? snap.winnerSeat : -1;
      if (winnerSeat < 0 && snap.lastDeltas) {
        for (var d = 0; d < 4; d++) {
          if (snap.lastDeltas[d] > 0) winnerSeat = d;
        }
      }
      var isZimo = !!snap.isZimo;
      var pat = snap.winPatterns || { primaryTitle: isZimo ? '自摸！' : '胡牌！', badges: [] };
      if (winnerSeat >= 0) {
        var isTianhu = pat.primaryTitle && pat.primaryTitle.indexOf('天胡') >= 0;
        showVFX(pat.primaryTitle + '！', isZimo ? '三家各付 4 分' : '点炮胡牌');
        VFXParticles.burstVictory(isZimo || isTianhu);
        if (isTianhu) Audio.playTianhu();
        else if (isZimo) Audio.playZimo();
        else Audio.playHu();
        Audio.speakPattern(pat.voiceLabel || (isZimo ? '自摸！' : '胡牌！'), winnerSeat);
        showSpeechBubble(winnerSeat, pat.primaryTitle + '！');
      }
      showSettlementModal(winnerSeat, isZimo, snap.lastDeltas || [0, 0, 0, 0], snap.winTile, pat);
    }
  }

  function onGuestHandReceived(hand, lastDrawn) {
    guestMyHand = hand || [];
    guestMyDrawn = lastDrawn;
    if (S && S.players[ME]) {
      S.players[ME].hand = guestMyHand.slice();
      S.players[ME].lastDrawn = guestMyDrawn;
      render();
    }
  }

  function onGuestTurnReceived(payload) {
    if (!S || MODE !== 'guest') return;
    if (payload && typeof payload.wid === 'number') {
      if (payload.wid === guestLastTurnWid) return;
      guestLastTurnWid = payload.wid;
    }

    var mePlayer = S.players[ME];
    if (payload.isOpeningFourWilds) {
      showTurnPromptBanner('✨ 奇迹起手！您手握 4 张「飛」万能牌，可直接【四飞天胡】！');
      var bar = document.getElementById('actionBar');
      if (bar) {
        bar.innerHTML = '';
        bar.appendChild(createActionBtn('四飞天胡！', 'hu', function() {
          clearActionBar();
          hideTurnPromptBanner();
          Network.send('action', { from: Network.currentSession.myId, act: { type: 'tsumo' } });
        }));
        bar.appendChild(createActionBtn('继续打', 'pass', function() {
          clearActionBar();
          hideTurnPromptBanner();
          Network.send('action', { from: Network.currentSession.myId, act: { type: 'pass' } });
        }));
      }
      return;
    }

    updateTingAssistant(mePlayer);

    var hasKongs = payload.kongs && payload.kongs.length > 0;
    if (payload.canTsumo || hasKongs) {
      renderOwnTurnActionBar({
        canHu: !!payload.canTsumo,
        kongs: payload.kongs || [],
        onAction: function(type, kongObj) {
          clearActionBar();
          hideTingTooltip();
          hideTurnPromptBanner();
          var actType = (type === 'hu' || type === 'tsumo') ? 'tsumo' : type;
          Network.send('action', {
            from: Network.currentSession.myId,
            act: { type: actType, kong: kongObj }
          });
        }
      });
    } else if (mePlayer.forbiddenDiscard !== null && mePlayer.forbiddenDiscard !== undefined) {
      showTurnPromptBanner('🔔 吃牌成功！请打出一张牌（禁打刚吃进的【' + Engine.tileName(mePlayer.forbiddenDiscard) + '】）');
    } else {
      showTurnPromptBanner('🔔 轮到您出牌，点击或向上滑动手牌即可出牌');
    }

    S.pendingDiscardResolve = function(tile) {
      clearActionBar();
      hideTingTooltip();
      hideTurnPromptBanner();
      S.pendingDiscardResolve = null;
      Network.send('action', {
        from: Network.currentSession.myId,
        act: { type: 'discard', tile: tile }
      });
    };
  }

  function onGuestClaimReceived(payload) {
    if (!S || MODE !== 'guest') return;
    if (payload && typeof payload.wid === 'number') {
      if (payload.wid === guestLastClaimWid) return;
      guestLastClaimWid = payload.wid;
    }

    renderActionBar({
      canHu: payload.canHu,
      canGang: payload.canGang,
      canPeng: payload.canPeng,
      pengUsesWild: payload.pengUsesWild,
      pengOpts: payload.pengOpts,
      canChi: payload.canChi,
      chiOnlyWild: payload.chiOnlyWild,
      chiOpts: payload.chiOpts,
      tile: payload.tile,
      onAction: function(act, data) {
        clearActionBar();
        Network.send('claim-answer', {
          from: Network.currentSession.myId,
          act: act,
          meld: data,
          couldHu: payload.canHu
        });
      }
    });
  }

  /* ================= Turn Action Prompts ================= */
  function humanTurnAction(pIdx, gen, turnCtx) {
    return new Promise(function(resolve) {
      var p = S.players[pIdx];
      var canHu = Engine.canWinHand(p.hand, p.melds.length);
      var kongs = S.wall.length > 0 ? Engine.findKongs(p) : [];
      var isFourWildWin = Engine.hasFourWilds(p.hand);

      updateTingAssistant(p);

      var actions = {
        canHu: canHu,
        huLabel: (turnCtx && turnCtx.isOpening && isFourWildWin) ? '四飞天胡' : (isFourWildWin ? '四飞胡牌' : '自摸'),
        kongs: kongs,
        onAction: function(type, kongObj) {
          clearActionBar();
          hideTingTooltip();
          hideTurnPromptBanner();
          if (type === 'hu' || type === 'tsumo') resolve({ type: 'tsumo' });
          else if (type === 'kong') resolve({ type: 'kong', kong: kongObj });
        }
      };

      if (canHu || kongs.length > 0) {
        renderOwnTurnActionBar(actions);
      } else {
        if (p.forbiddenDiscard !== null && p.forbiddenDiscard !== undefined) {
          showTurnPromptBanner('🔔 吃牌成功！请打出一张手牌（禁打刚吃的【' + Engine.tileName(p.forbiddenDiscard) + '】）');
        } else if (p.justPeng) {
          p.justPeng = false;
          showTurnPromptBanner('🔔 碰牌成功！请点击手牌打出一张牌');
        } else {
          showTurnPromptBanner('🔔 轮到您出牌，点击或上滑手牌即可出牌');
        }
      }

      S.pendingDiscardResolve = function(tile) {
        clearActionBar();
        hideTingTooltip();
        hideTurnPromptBanner();
        S.pendingDiscardResolve = null;
        resolve({ type: 'discard', tile: tile });
      };
    });
  }

  function botTurnDecision(p) {
    if (Engine.canWinHand(p.hand, p.melds.length)) {
      return { type: 'tsumo' };
    }
    var seatIdx = S ? S.players.indexOf(p) : -1;
    var ctx = buildAIContext(seatIdx >= 0 ? seatIdx : 0);
    ctx.forbiddenDiscard = p.forbiddenDiscard;

    var kongs = Engine.findKongs(p);
    if (kongs.length && S.wall.length > 0) {
      var tingBefore = Engine.analyzeTing(p.hand, p.melds.length, ctx.visibleCounts);
      var hasGoodTing = Object.keys(tingBefore).length > 0;
      var k0 = kongs[0];
      if (!hasGoodTing || k0.kind === 'added' || k0.tile >= 27) {
        return { type: 'kong', kong: k0 };
      }
    }
    var chosen = Engine.aiChooseDiscard(p, ctx);
    if (chosen === Engine.WILD) {
      var nonWild = p.hand.filter(function(x) { return x !== Engine.WILD && x !== p.forbiddenDiscard; });
      if (nonWild.length > 0) chosen = nonWild[0];
      else {
        var anyNonWild = p.hand.filter(function(x) { return x !== Engine.WILD; });
        if (anyNonWild.length > 0) chosen = anyNonWild[0];
      }
    }
    return { type: 'discard', tile: chosen };
  }

  /* ================= Round End & Scoring ================= */
  function endRoundWin(winnerSeat, loserSeat, isZimo, winCtx) {
    winCtx = winCtx || {};
    S.over = true;
    S.dealer = winnerSeat; // 谁胡谁当庄家！
    S.winnerSeat = winnerSeat;
    S.isZimo = !!isZimo;
    S.winTile = (winCtx.winTile !== undefined && winCtx.winTile !== null)
      ? winCtx.winTile
      : (isZimo ? S.players[winnerSeat].lastDrawn : (S.lastDiscard ? S.lastDiscard.tile : null));
    stopTurnTimer();
    clearActionBar();
    hideTurnPromptBanner();
    hideTingTooltip();

    var wp = S.players[winnerSeat];
    var patternInfo = Engine.analyzeWinPatterns(wp.hand, wp.melds, wp.flowers, {
      isZimo: !!isZimo,
      isOpening: !!winCtx.isOpening,
      isOpeningFourWilds: !!winCtx.isOpeningFourWilds,
      isAfterKong: !!winCtx.isAfterKong,
      isLastTile: !!winCtx.isLastTile,
      winTile: S.winTile
    });
    S.winPatterns = patternInfo;

    var deltas = [0, 0, 0, 0];
    var winName = wp.name;
    var isTianhu = patternInfo.primaryTitle.indexOf('天胡') >= 0;

    if (isZimo) {
      for (var i = 0; i < 4; i++) {
        if (i !== winnerSeat) { deltas[i] = -4; deltas[winnerSeat] += 4; }
      }
      var subText = isTianhu ? '开局四飞天胡 · 三家各付 4 分' : '自摸胡 · 三家各付 4 分';
      showVFX(patternInfo.primaryTitle + '！', subText);
      VFXParticles.burstVictory(true);
      if (isTianhu) Audio.playTianhu();
      else Audio.playZimo();
      Audio.speakPattern(patternInfo.voiceLabel, winnerSeat);
      showSpeechBubble(winnerSeat, patternInfo.primaryTitle + '！');
      showToast('🎉 ' + winName + ' ' + patternInfo.primaryTitle + '！下局坐庄');
    } else {
      deltas[loserSeat] -= 4;
      deltas[winnerSeat] += 4;
      for (var j = 0; j < 4; j++) {
        if (j !== winnerSeat && j !== loserSeat) {
          deltas[j] -= 2;
          deltas[winnerSeat] += 2;
        }
      }
      var loserName = S.players[loserSeat] ? S.players[loserSeat].name : '对手';
      showVFX(patternInfo.primaryTitle + '！', loserName + ' 点炮');
      VFXParticles.burstVictory(false);
      Audio.playHu();
      Audio.speakPattern(patternInfo.voiceLabel, winnerSeat);
      showSpeechBubble(winnerSeat, patternInfo.primaryTitle + '！');
      showToast('🎉 ' + winName + ' ' + patternInfo.primaryTitle + '！由 ' + loserName + ' 点炮，下局坐庄');
    }

    for (var s = 0; s < 4; s++) S.scores[s] += deltas[s];
    S.lastDeltas = deltas;
    S.history.push({
      round: S.round,
      label: winName + ' ' + patternInfo.primaryTitle,
      deltas: deltas.slice()
    });

    emitGameEvent(isTianhu ? 'tianhu' : (isZimo ? 'zimo' : 'hu'), winnerSeat, {
      title: patternInfo.primaryTitle,
      patterns: patternInfo
    });

    render();
    scheduleSync();

    setTimeout(function() {
      showSettlementModal(winnerSeat, isZimo, deltas, S.winTile, patternInfo);
    }, 1250);
  }

  function endRoundDraw() {
    S.over = true;
    S.winnerSeat = -1;
    S.isZimo = false;
    S.winTile = null;
    S.winPatterns = null;
    stopTurnTimer();
    clearActionBar();
    hideTurnPromptBanner();
    showVFX('流 局', '庄家连庄');
    showToast('牌墙已摸完，本局流局（庄家连庄）');
    render();
    scheduleSync();

    setTimeout(function() {
      showSettlementModal(-1, false, [0, 0, 0, 0], null, null);
    }, 1200);
  }

  /* ================= 60s Turn Timer ================= */
  function startTurnTimer(seat) {
    stopTurnTimer();
    timerRemaining = TURN_TIME_LIMIT;
    updateTimerUI(timerRemaining);

    timerInterval = setInterval(function() {
      timerRemaining--;
      if (timerRemaining <= 0) {
        stopTurnTimer();
        onTimerExpire(seat);
      } else {
        updateTimerUI(timerRemaining);
        if (timerRemaining <= 8 && seat === ME) {
          Audio.playTick();
        }
      }
    }, 1000);
  }

  function stopTurnTimer() {
    if (timerInterval) {
      clearInterval(timerInterval);
      timerInterval = null;
    }
  }

  function updateTimerUI(sec) {
    var numEl = document.getElementById('timerNumber');
    var ringEl = document.getElementById('timerProgressRing');
    if (!numEl || !ringEl) return;

    numEl.textContent = sec;
    var totalCircumference = 308;
    var offset = totalCircumference * (1 - sec / TURN_TIME_LIMIT);
    ringEl.style.strokeDashoffset = offset;

    if (sec <= 8) {
      numEl.className = 'timer-number urgent';
      ringEl.setAttribute('class', 'timer-ring-progress urgent');
    } else if (sec <= 15) {
      numEl.className = 'timer-number';
      ringEl.setAttribute('class', 'timer-ring-progress warning');
    } else {
      numEl.className = 'timer-number';
      ringEl.setAttribute('class', 'timer-ring-progress');
    }
  }

  function onTimerExpire(seat) {
    if (S && S.pendingDiscardResolve) {
      var pl = S.players[seat];
      var nonWild = pl.hand.filter(function(x) { return x !== Engine.WILD; });
      if (nonWild.length === 0 && Engine.canWinHand(pl.hand, pl.melds.length)) {
        // Rare edge case: only 飞 left -> cannot discard, auto-tsumo!
        clearActionBar();
        S.pendingDiscardResolve = null;
        endRoundWin(seat, seat, true, { winTile: pl.lastDrawn });
        return;
      }
      var ctx = buildAIContext(seat);
      ctx.forbiddenDiscard = pl.forbiddenDiscard;
      var discardTile = Engine.aiChooseDiscard(pl, ctx);
      S.pendingDiscardResolve(discardTile);
    }
  }

  /* ================= Ting Assistant & Public Table Context ================= */
  function updateTingAssistant(player) {
    if (tingCalcTimer) {
      clearTimeout(tingCalcTimer);
      tingCalcTimer = null;
    }
    if (!S || !player) return;
    var snapGen = S.gen;
    var handCopy = player.hand.slice();
    var meldLen = player.melds.length;
    tingCalcTimer = setTimeout(function() {
      tingCalcTimer = null;
      if (!S || S.gen !== snapGen || !S.players[ME]) return;
      var visibleCounts = getVisibleTileCounts(ME);
      S.tingMap = Engine.analyzeTing(handCopy, meldLen, visibleCounts);
      renderHandTingBadges();
    }, 16);
  }

  function getVisibleTileCounts(observerSeat) {
    var counts = {};
    if (!S) return counts;
    var targetSeat = (observerSeat !== undefined && observerSeat !== null) ? observerSeat : ME;
    for (var i = 0; i < 4; i++) {
      var pl = S.players[i];
      if (!pl) continue;
      pl.discards.forEach(function(d) {
        if (typeof d === 'object' && d !== null && d.claimed) return;
        var t = (typeof d === 'object' && d !== null) ? d.tile : d;
        counts[t] = (counts[t] || 0) + 1;
      });
      pl.melds.forEach(function(m) {
        // Only reveal opponent concealed kong tiles to owner
        if (m.kind === 'concealed' && i !== targetSeat) return;
        m.tiles.forEach(function(t) { counts[t] = (counts[t] || 0) + 1; });
      });
      if (i === targetSeat) {
        pl.hand.forEach(function(t) { counts[t] = (counts[t] || 0) + 1; });
      }
    }
    return counts;
  }

  function buildAIContext(seat) {
    if (!S) return {};
    var discardedSet = {};
    var maxOppMelds = 0;
    for (var i = 0; i < 4; i++) {
      var pl = S.players[i];
      if (!pl) continue;
      pl.discards.forEach(function(d) {
        var t = (typeof d === 'object' && d !== null) ? d.tile : d;
        discardedSet[t] = (discardedSet[t] || 0) + 1;
      });
      if (i !== seat && pl.melds && pl.melds.length > maxOppMelds) {
        maxOppMelds = pl.melds.length;
      }
    }
    return {
      visibleCounts: getVisibleTileCounts(seat),
      discardedSet: discardedSet,
      wallRemaining: S.wall ? S.wall.length : 70,
      maxOpponentMelds: maxOppMelds,
      forbiddenDiscard: S.players[seat] ? S.players[seat].forbiddenDiscard : null
    };
  }

  function renderHandTingBadges() {
    var handContainer = document.getElementById('humanHandRow');
    if (!handContainer) return;
    var tileEls = handContainer.querySelectorAll('.mj-tile');

    tileEls.forEach(function(el) {
      var t = parseInt(el.getAttribute('data-tile'), 10);
      var oldBadge = el.querySelector('.ting-badge');
      if (oldBadge) oldBadge.remove();

      if (t !== Engine.WILD && S.tingMap && S.tingMap[t]) {
        var badge = document.createElement('span');
        badge.className = 'ting-badge';
        badge.textContent = '听';
        el.appendChild(badge);
      }
    });
  }

  function showTingTooltip(tile) {
    var hintCard = document.getElementById('tingHintCard');
    if (!hintCard) return;

    if (!S.tingMap || !S.tingMap[tile]) {
      hintCard.style.display = 'none';
      return;
    }

    var winList = S.tingMap[tile];
    var totalRemaining = 0;
    var html = '<div class="ting-hint-title">打出此牌听：</div><div class="ting-hint-items">';

    winList.forEach(function(item) {
      totalRemaining += item.remaining;
      var suffix = item.tile === Engine.WILD ? '(自摸)' : '';
      html += '<span class="ting-hint-pill">' + item.name + suffix + ' <b>' + item.remaining + '张</b></span>';
    });
    html += '<span style="color:var(--gold-light);font-size:12px;margin-left:4px;">(共 ' + totalRemaining + ' 张)</span></div>';

    hintCard.innerHTML = html;
    hintCard.style.display = 'flex';
  }

  function hideTingTooltip() {
    var hintCard = document.getElementById('tingHintCard');
    if (hintCard) hintCard.style.display = 'none';
  }

  function showTurnPromptBanner(text) {
    var el = document.getElementById('turnPromptBanner');
    if (!el) return;
    el.textContent = text;
    el.style.display = 'flex';
  }

  function hideTurnPromptBanner() {
    var el = document.getElementById('turnPromptBanner');
    if (el) el.style.display = 'none';
  }

  /* ================= Action Bar Rendering (Hu > Gang > Peng > Chi > Pass) ================= */
  function renderActionBar(opts) {
    var bar = document.getElementById('actionBar');
    if (!bar) return;
    bar.innerHTML = '';

    if (opts.canHu) {
      bar.appendChild(createActionBtn('胡', 'hu', function() { opts.onAction('hu'); }));
    }
    if (opts.canGang) {
      bar.appendChild(createActionBtn('杠', 'gang', function() {
        if (opts.canHu) showHuOrPengChoicePopup(opts, 'gang', function() { opts.onAction('gang'); });
        else opts.onAction('gang');
      }));
    }
    if (opts.canPeng) {
      var pOpts = opts.pengOpts || Engine.findPengOptions(S.players[ME].hand, opts.tile);
      var pTag = opts.pengUsesWild ? '含飞' : '';
      bar.appendChild(createActionBtn('碰', 'peng', function() {
        var doPeng = function() { opts.onAction('peng', pOpts[0]); };
        if (opts.canHu) showHuOrPengChoicePopup(opts, 'peng', doPeng);
        else doPeng();
      }, pTag));
    }
    if (opts.canChi) {
      var options = opts.chiOpts || Engine.findChiOptions(S.players[ME].hand, opts.tile);
      var cTag = opts.chiOnlyWild ? '含飞' : '';
      bar.appendChild(createActionBtn('吃', 'chi', function() {
        var doChi = function() {
          if (options.length === 1) opts.onAction('chi', options[0]);
          else showChiChoicePopup(options, opts.onAction);
        };
        if (opts.canHu) showHuOrPengChoicePopup(opts, 'chi', doChi);
        else doChi();
      }, cTag));
    }

    bar.appendChild(createActionBtn('过', 'pass', function() {
      if (opts.canHu) showHuOrPengChoicePopup(opts, 'pass', function() { opts.onAction('pass'); });
      else opts.onAction('pass');
    }));
  }

  function showHuOrPengChoicePopup(opts, actType, onConfirm) {
    var modal = document.getElementById('choiceConfirmModal');
    var titleEl = document.getElementById('choiceConfirmTitle');
    var subEl = document.getElementById('choiceConfirmSub');
    var btnHu = document.getElementById('choiceBtnHu');
    var btnAlt = document.getElementById('choiceBtnAlt');
    var btnCancel = document.getElementById('choiceBtnCancel');
    if (!modal) { onConfirm(); return; }

    var actName = (actType === 'peng' ? '碰牌' : (actType === 'gang' ? '杠牌' : (actType === 'chi' ? '吃牌' : '过牌')));
    titleEl.textContent = '⚡ 雀仙提示：您当前可以直接【胡牌】胜出！';
    if (actType === 'pass') {
      subEl.textContent = '您当前手牌已可胡牌，刚才点击了【过牌】。确定要放弃本次胡牌机会吗？（过水后需等自己摸牌出牌后方可再次胡其他家）';
      btnAlt.textContent = '⚠️ 确定过牌（放弃胡牌）';
    } else {
      subEl.textContent = '您当前手牌已可胡牌，刚才点击了【' + actName + '】。您希望立即胡牌胜出，还是确定放弃胡牌改选' + actName + '？';
      btnAlt.textContent = (actType === 'peng' ? '✋ 确定碰牌并出牌' : (actType === 'gang' ? '🀄 确定杠牌' : '🥢 确定吃牌并出牌'));
    }

    modal.style.display = 'flex';
    btnHu.onclick = function() { modal.style.display = 'none'; opts.onAction('hu'); };
    btnAlt.onclick = function() { modal.style.display = 'none'; onConfirm(); };
    btnCancel.onclick = function() { modal.style.display = 'none'; };
  }

  function renderOwnTurnActionBar(opts) {
    var bar = document.getElementById('actionBar');
    if (!bar) return;
    bar.innerHTML = '';

    if (opts.canHu) {
      bar.appendChild(createActionBtn(opts.huLabel || '自摸', 'hu', function() { opts.onAction('tsumo'); }));
    }
    if (opts.kongs && opts.kongs.length > 0) {
      bar.appendChild(createActionBtn('杠', 'gang', function() {
        if (opts.kongs.length === 1) {
          opts.onAction('kong', opts.kongs[0]);
        } else {
          showKongChoicePopup(opts.kongs, opts.onAction);
        }
      }));
    }
  }

  function createActionBtn(text, cls, onClick, wildTagText) {
    var btn = document.createElement('button');
    btn.className = 'action-btn ' + cls;
    btn.textContent = text;
    if (wildTagText) {
      var tag = document.createElement('span');
      tag.className = 'action-wild-tag';
      tag.textContent = wildTagText;
      btn.appendChild(tag);
    }
    btn.addEventListener('click', function(e) {
      e.stopPropagation();
      Audio.playButton();
      onClick();
    });
    return btn;
  }

  function clearActionBar() {
    var bar = document.getElementById('actionBar');
    if (bar) bar.innerHTML = '';
  }

  function showChiChoicePopup(options, onAction) {
    var bar = document.getElementById('actionBar');
    var existing = bar.querySelector('.meld-choice-overlay');
    if (existing) existing.remove();

    var overlay = document.createElement('div');
    overlay.className = 'meld-choice-overlay';

    var title = document.createElement('div');
    title.className = 'meld-choice-title';
    title.textContent = '请选择吃牌组合';
    overlay.appendChild(title);

    var row = document.createElement('div');
    row.className = 'meld-choice-options-row';

    options.forEach(function(opt) {
      var tiles = Array.isArray(opt) ? opt : opt.tiles;
      var usesWild = !Array.isArray(opt) && opt.usesWild;
      var wildAs = !Array.isArray(opt) ? opt.wildAs : null;

      var optEl = document.createElement('div');
      optEl.className = 'meld-choice-option' + (usesWild ? ' uses-wild' : '');

      var tilesWrap = document.createElement('div');
      tilesWrap.className = 'meld-choice-tiles';
      tiles.forEach(function(t) {
        tilesWrap.innerHTML += Engine.tileHTML(t, '', (t === Engine.WILD && wildAs !== null) ? { wildAs: wildAs } : null);
      });
      optEl.appendChild(tilesWrap);

      var lbl = document.createElement('div');
      lbl.className = 'meld-choice-label';
      lbl.textContent = (usesWild && wildAs !== null) ? ('飞代' + Engine.tileShortName(wildAs)) : '顺子吃';
      optEl.appendChild(lbl);

      optEl.addEventListener('click', function(e) {
        e.stopPropagation();
        Audio.playButton();
        overlay.remove();
        onAction('chi', opt);
      });
      row.appendChild(optEl);
    });

    overlay.appendChild(row);
    bar.appendChild(overlay);
  }

  function showKongChoicePopup(kongs, onAction) {
    var bar = document.getElementById('actionBar');
    var existing = bar.querySelector('.meld-choice-overlay');
    if (existing) existing.remove();

    var overlay = document.createElement('div');
    overlay.className = 'meld-choice-overlay';

    var title = document.createElement('div');
    title.className = 'meld-choice-title';
    title.textContent = '请选择要杠的牌';
    overlay.appendChild(title);

    var row = document.createElement('div');
    row.className = 'meld-choice-options-row';

    kongs.forEach(function(k) {
      var optEl = document.createElement('div');
      optEl.className = 'meld-choice-option';

      var tilesWrap = document.createElement('div');
      tilesWrap.className = 'meld-choice-tiles';
      for (var i = 0; i < 4; i++) {
        tilesWrap.innerHTML += Engine.tileHTML(k.tile);
      }
      optEl.appendChild(tilesWrap);

      var lbl = document.createElement('div');
      lbl.className = 'meld-choice-label';
      lbl.textContent = (k.kind === 'concealed' ? '暗杠 ' : '补杠 ') + Engine.tileName(k.tile);
      optEl.appendChild(lbl);

      optEl.addEventListener('click', function(e) {
        e.stopPropagation();
        Audio.playButton();
        overlay.remove();
        onAction('kong', k);
      });
      row.appendChild(optEl);
    });

    overlay.appendChild(row);
    bar.appendChild(overlay);
  }

  /* ================= UI Rendering ================= */
  function renderMeldGroupHTML(m, isOwner) {
    var cls = 'meld-group' + (m.isNew ? ' meld-new' : '');
    if (m.isNew) m.isNew = false;
    var html = '<div class="' + cls + '">';
    if (m.kind === 'concealed') {
      // Concealed Kong: 3 face-down jade backs + 1 face-up for owner (or 4 backs for opponent)
      for (var i = 0; i < 4; i++) {
        if (isOwner && i === 3) {
          html += Engine.tileHTML(m.tiles[0], '', { badge: '暗', badgeClass: 'tile-corner-badge' });
        } else {
          html += Engine.backHTML();
        }
      }
    } else {
      (m.tiles || []).forEach(function(t) {
        var opts = (t === Engine.WILD && m.wildAs !== undefined && m.wildAs !== null) ? { wildAs: m.wildAs } : null;
        html += Engine.tileHTML(t, '', opts);
      });
    }
    html += '</div>';
    return html;
  }

  function render() {
    if (!S) return;

    // 1. Top HUD Round Badge & Center Electronic Compass
    var hudRound = document.getElementById('hudRoundBadge');
    if (hudRound) {
      var modeLabel = (MODE === 'single')
        ? '单人'
        : ('房号 ' + (Network.currentSession ? Network.currentSession.code : '----'));
      hudRound.textContent = '第 ' + S.round + ' 局 · ' + modeLabel;
    }

    var compRound = document.getElementById('compassRoundLabel');
    if (compRound) compRound.textContent = '第' + S.round + '局';

    var wallEl = document.getElementById('wallCountBadge');
    if (wallEl) wallEl.textContent = '余 ' + (S.wall ? S.wall.length : 0) + ' 张';

    var winds = ['bottom', 'right', 'top', 'left'];
    var windChars = ['东', '南', '西', '北'];
    winds.forEach(function(posClass, i) {
      var el = document.getElementById('windMarker' + i);
      if (el) {
        var windSeat = absSeatAt(i);
        var windIdx = (windSeat - (S ? S.dealer : 0) + 4) % 4;
        el.textContent = windChars[windIdx];
        el.className = 'wind-marker ' + posClass + (windSeat === S.current ? ' active-turn' : '');
      }
    });

    // Rotate active directional beam on electronic compass
    var beamEl = document.getElementById('compassTurnBeam');
    if (beamEl && S.current >= 0) {
      var posTurn = screenPos(S.current);
      var angleMap = [0, -90, 180, 90]; // 0=bottom, 1=right, 2=top, 3=left
      beamEl.style.transform = 'rotate(' + angleMap[posTurn] + 'deg)';
      beamEl.style.opacity = '1';
    } else if (beamEl) {
      beamEl.style.opacity = '0.2';
    }

    // 2. Player Seat Badges, Discard Pools & Opponent Hands
    for (var pos = 0; pos < 4; pos++) {
      var absSeat = absSeatAt(pos);
      var p = S.players[absSeat];
      if (!p) continue;

      var prefix = (pos === 0 ? 'human' : (pos === 1 ? 'right' : (pos === 2 ? 'top' : 'left')));
      var seatBadge = document.getElementById('seatBadge_' + prefix);
      if (seatBadge) {
        seatBadge.className = 'seat-badge' + (absSeat === S.current ? ' active-turn' : '');
      }

      var nameEl = document.getElementById('seatNameText_' + prefix) || document.getElementById('seatName_' + prefix);
      if (nameEl) nameEl.textContent = p.name;

      var avEl = document.getElementById('avatarLetter_' + prefix);
      if (avEl) avEl.textContent = p.av || (p.name ? p.name.charAt(0) : '雀');

      var scoreEl = document.getElementById('seatScore_' + prefix);
      if (scoreEl) scoreEl.textContent = S.scores[absSeat] || 0;

      var dealerTag = document.getElementById('dealerTag_' + prefix);
      if (dealerTag) dealerTag.style.display = (absSeat === S.dealer ? 'block' : 'none');

      renderDiscardPool(pos, p.discards || []);

      if (pos !== 0) {
        renderOpponentHand(prefix, p);
      }
    }

    // 3. Human Player Hand & Melds
    renderHumanHand(S.players[ME]);
  }

  function buildDiscardTileHTML(d, isLast) {
    var t = (typeof d === 'object' && d !== null) ? d.tile : d;
    var isClaimed = (typeof d === 'object' && d !== null) && d.claimed;
    var claimType = (isClaimed && d.claimType) ? d.claimType : '';

    var extra = '';
    if (isLast && !isClaimed) extra += 'last-discard ';
    if (isClaimed) extra += 'claimed-pool-tile ';

    var claimOverlay = '';
    if (isClaimed) {
      var claimLabel = (claimType === 'peng' ? '碰' : (claimType === 'chi' ? '吃' : '杠'));
      claimOverlay = '<span class="claimed-badge">' + claimLabel + '</span>';
    }
    return Engine.tileHTML(t, extra.trim(), claimOverlay ? { overlayHtml: claimOverlay } : null);
  }

  function renderDiscardPool(pos, discards) {
    var prefix = (pos === 0 ? 'bottom' : (pos === 1 ? 'right' : (pos === 2 ? 'top' : 'left')));
    var poolEl = document.getElementById('discardPool_' + prefix);
    if (!poolEl) return;

    var absSeat = absSeatAt(pos);
    var lastSeat = S.lastDiscard ? S.lastDiscard.seat : -1;
    var lastTile = S.lastDiscard ? S.lastDiscard.tile : -1;

    var parts = new Array(discards.length);
    for (var i = 0; i < discards.length; i++) {
      var d = discards[i];
      var t = (typeof d === 'object' && d !== null) ? d.tile : d;
      var cl = (typeof d === 'object' && d !== null && d.claimed) ? (d.claimType || '1') : '';
      var isL = (lastSeat === absSeat && lastTile === t && i === discards.length - 1 && !cl);
      parts[i] = t + ':' + cl + (isL ? '*' : '');
    }
    var sig = parts.join(',');
    var baseSig = parts.join(',').replace(/\*$/, '');
    var cacheKey = 'pool_' + prefix;
    var prev = renderCache[cacheKey];
    if (prev && prev.sig === sig) return;

    // Fast path 1: 1 new tile appended to end -> append ONLY 1 DOM node (zero full-pool SVG rebuild!)
    if (prev && discards.length === prev.len + 1 && prev.baseSig === parts.slice(0, prev.len).join(',').replace(/\*$/, '')) {
      var oldLast = poolEl.querySelector('.mj-tile.last-discard');
      if (oldLast) oldLast.classList.remove('last-discard');
      var newD = discards[discards.length - 1];
      var newT = (typeof newD === 'object' && newD !== null) ? newD.tile : newD;
      var newIsLast = (lastSeat === absSeat && lastTile === newT);
      poolEl.insertAdjacentHTML('beforeend', buildDiscardTileHTML(newD, newIsLast));
      renderCache[cacheKey] = { sig: sig, len: discards.length, baseSig: baseSig };
      return;
    }

    // Fast path 2: only the last-discard highlight toggled (another seat discarded next)
    if (prev && discards.length === prev.len && prev.baseSig === baseSig) {
      var prevLast = poolEl.querySelector('.mj-tile.last-discard');
      if (prevLast) prevLast.classList.remove('last-discard');
      var lastEl = poolEl.lastElementChild;
      if (lastEl && parts.length > 0 && parts[parts.length - 1].slice(-1) === '*') {
        lastEl.classList.add('last-discard');
      }
      renderCache[cacheKey] = { sig: sig, len: discards.length, baseSig: baseSig };
      return;
    }

    // Full rebuild only when a tile was claimed/changed or a new round began
    var html = '';
    for (var j = 0; j < discards.length; j++) {
      var dj = discards[j];
      var tj = (typeof dj === 'object' && dj !== null) ? dj.tile : dj;
      var isLastJ = (lastSeat === absSeat && lastTile === tj && j === discards.length - 1);
      html += buildDiscardTileHTML(dj, isLastJ);
    }
    poolEl.innerHTML = html;
    renderCache[cacheKey] = { sig: sig, len: discards.length, baseSig: baseSig };
  }

  function meldsSignature(meldList) {
    if (!meldList || !meldList.length) return '';
    return meldList.map(function(m) {
      return m.kind + ':' + (m.tiles ? m.tiles.join('.') : '') + ':' + (m.wildAs != null ? m.wildAs : '') + ':' + (m.isNew ? '1' : '0');
    }).join('|');
  }

  function renderOpponentHand(prefix, player) {
    var backsEl = document.getElementById('oppHand_' + prefix);
    if (backsEl) {
      var count = player.hand.length;
      var backKey = 'oppHand_' + prefix;
      if (renderCache[backKey] !== count) {
        renderCache[backKey] = count;
        var html = '';
        for (var i = 0; i < count; i++) html += Engine.backHTML();
        backsEl.innerHTML = html;
      }
    }

    var meldsEl = document.getElementById('oppMelds_' + prefix);
    if (meldsEl) {
      var meldList = player.melds || [];
      var mSig = meldsSignature(meldList);
      var mKey = 'oppMelds_' + prefix;
      if (renderCache[mKey] !== mSig) {
        var meldHTML = '';
        if (meldList.length > 0) {
          var totalTiles = 0, pCount = 0, cCount = 0, gCount = 0;
          meldList.forEach(function(m) {
            totalTiles += m.tiles.length;
            if (m.kind === 'pon') pCount++;
            else if (m.kind === 'chi') cCount++;
            else if (m.kind === 'kong' || m.kind === 'concealed') gCount++;
          });
          var summary = [];
          if (pCount > 0) summary.push('碰×' + pCount);
          if (cCount > 0) summary.push('吃×' + cCount);
          if (gCount > 0) summary.push('杠×' + gCount);
          meldHTML += '<span class="melds-counter-pill opp">' + summary.join(' ') + ' · 共' + totalTiles + '张</span>';
        }
        meldList.forEach(function(m) {
          meldHTML += renderMeldGroupHTML(m, false);
        });
        meldsEl.innerHTML = meldHTML;
        renderCache[mKey] = meldsSignature(meldList);
      }
    }

    var flowersEl = document.getElementById('oppFlowers_' + prefix);
    if (flowersEl) {
      var flList = player.flowers || [];
      var fSig = flList.join(',');
      var fKey = 'oppFlowers_' + prefix;
      if (renderCache[fKey] !== fSig) {
        renderCache[fKey] = fSig;
        var flowerHTML = '';
        flList.forEach(function(f) { flowerHTML += Engine.tileHTML(f); });
        flowersEl.innerHTML = flowerHTML;
      }
    }
  }

  function bindDiscardPillClick(pEl, player) {
    pEl.addEventListener('click', function(e) {
      e.stopPropagation();
      var dt = parseInt(pEl.getAttribute('data-discard'), 10);
      if (dt === Engine.WILD) {
        Audio.playForbidden();
        showToast('✨「飛」为万能牌，禁止打出！');
        return;
      }
      if (player && player.forbiddenDiscard !== null && player.forbiddenDiscard !== undefined && dt === player.forbiddenDiscard) {
        Audio.playForbidden();
        showToast('⚠️ 吃牌禁打同张：本回合不能打出刚吃的【' + Engine.tileName(dt) + '】！');
        return;
      }
      if (S && S.pendingDiscardResolve) {
        var res = S.pendingDiscardResolve;
        S.selectedHandIndex = -1;
        S.selectedTile = null;
        hideTingTooltip();
        clearHighlightMatchingTiles();
        res(dt);
      }
    });
  }

  // Zero-rebuild tile selection update: toggles .selected & moves pill in 0ms without touching any SVG DOM!
  function updateHumanSelectionUI() {
    if (!S || !S.players[ME]) return;
    var player = S.players[ME];
    var handRow = document.getElementById('humanHandRow');
    if (!handRow) return;

    var canDiscardNow = (S.current === ME && !!S.pendingDiscardResolve);
    var tileEls = handRow.querySelectorAll('.mj-tile');
    tileEls.forEach(function(el) {
      var idx = parseInt(el.getAttribute('data-index'), 10);
      var t = parseInt(el.getAttribute('data-tile'), 10);
      var isSel = (S.selectedHandIndex === idx);
      el.classList.toggle('selected', isSel);

      var oldPill = el.querySelector('.discard-tap-pill, .wild-lock-pill');
      if (oldPill) oldPill.remove();

      if (isSel && canDiscardNow) {
        var isWildTile = (t === Engine.WILD);
        var isForbidden = (player.forbiddenDiscard !== null && player.forbiddenDiscard !== undefined && t === player.forbiddenDiscard);
        if (isWildTile) {
          var lockEl = document.createElement('div');
          lockEl.className = 'wild-lock-pill';
          lockEl.textContent = '✨ 万能牌不可打出';
          el.appendChild(lockEl);
        } else if (!isForbidden) {
          var pillEl = document.createElement('div');
          pillEl.className = 'discard-tap-pill';
          pillEl.setAttribute('data-discard', String(t));
          pillEl.textContent = '出牌 ⬆';
          bindDiscardPillClick(pillEl, player);
          el.appendChild(pillEl);
        }
      }
    });
  }

  function renderHumanHand(player) {
    if (!player) return;
    var handRow = document.getElementById('humanHandRow');
    if (!handRow) return;

    var handSig = player.hand.join(',') +
      '|d:' + (player.lastDrawn != null ? player.lastDrawn : '') +
      '|f:' + (player.forbiddenDiscard != null ? player.forbiddenDiscard : '') +
      '|a:' + (S.dealAnimActive ? '1' : '0');

    if (renderCache.humanHand === handSig) {
      // Hand tiles unchanged -> sync selection state & pills in 0ms without re-parsing SVGs!
      updateHumanSelectionUI();
    } else {
      renderCache.humanHand = handSig;
      var html = '';
      player.hand.forEach(function(t, i) {
        var isSelected = (S.selectedHandIndex === i);
        var isDrawn = (player.lastDrawn === t && i === player.hand.length - 1);
        var isWildTile = (t === Engine.WILD);
        var isForbidden = (player.forbiddenDiscard !== null && player.forbiddenDiscard !== undefined && t === player.forbiddenDiscard);
        var extra = (isSelected ? 'selected ' : '') +
          (isDrawn ? 'drawn-tile ' : '') +
          (isForbidden ? 'forbidden-discard ' : '') +
          (S.dealAnimActive ? 'deal-anim ' : '');

        var pillHtml = '';
        if (isSelected && S.current === ME && S.pendingDiscardResolve) {
          if (isWildTile) {
            pillHtml = '<div class="wild-lock-pill">✨ 万能牌不可打出</div>';
          } else if (!isForbidden) {
            pillHtml = '<div class="discard-tap-pill" data-discard="' + t + '">出牌 ⬆</div>';
          }
        }
        var forbiddenBadge = isForbidden ? '<span class="forbidden-discard-badge">🚫禁打</span>' : '';
        html += Engine.tileHTML(t, extra.trim(), {
          dataIndex: i,
          style: S.dealAnimActive ? ('animation-delay:' + (i * 22) + 'ms') : '',
          overlayHtml: pillHtml + forbiddenBadge
        });
      });
      handRow.innerHTML = html;

      var tileEls = handRow.querySelectorAll('.mj-tile');
      tileEls.forEach(function(el) {
        var t = parseInt(el.getAttribute('data-tile'), 10);
        var idx = parseInt(el.getAttribute('data-index'), 10);

        el.addEventListener('click', function(e) {
          e.stopPropagation();
          onHumanTileClick(t, idx);
        });

        attachDragToDiscard(el, t);
      });

      var pills = handRow.querySelectorAll('.discard-tap-pill');
      pills.forEach(function(pEl) {
        bindDiscardPillClick(pEl, player);
      });

      renderHandTingBadges();
    }

    // Human Melds (memoized!)
    var meldsEl = document.getElementById('humanMeldsArea');
    if (meldsEl) {
      var meldList = player.melds || [];
      var hmSig = meldsSignature(meldList);
      if (renderCache.humanMelds !== hmSig) {
        var mHtml = '';
        if (meldList.length > 0) {
          var totalTiles = 0, pCount = 0, cCount = 0, gCount = 0;
          meldList.forEach(function(m) {
            totalTiles += m.tiles.length;
            if (m.kind === 'pon') pCount++;
            else if (m.kind === 'chi') cCount++;
            else if (m.kind === 'kong' || m.kind === 'concealed') gCount++;
          });
          var summary = [];
          if (pCount > 0) summary.push('碰×' + pCount);
          if (cCount > 0) summary.push('吃×' + cCount);
          if (gCount > 0) summary.push('杠×' + gCount);
          mHtml += '<span class="melds-counter-pill">' + summary.join(' ') + ' · 共' + totalTiles + '张</span>';
        }
        meldList.forEach(function(m) {
          mHtml += renderMeldGroupHTML(m, true);
        });
        meldsEl.innerHTML = mHtml;
        renderCache.humanMelds = meldsSignature(meldList);
      }
    }

    // Human Flowers (memoized!)
    var flowersEl = document.getElementById('humanFlowersArea');
    if (flowersEl) {
      var flList = player.flowers || [];
      var hfSig = flList.join(',');
      if (renderCache.humanFlowers !== hfSig) {
        renderCache.humanFlowers = hfSig;
        var fHtml = '';
        flList.forEach(function(f) { fHtml += Engine.tileHTML(f); });
        flowersEl.innerHTML = fHtml;
      }
    }
  }

  function attachDragToDiscard(tileEl, tile) {
    var startY = 0;
    var isDragging = false;

    tileEl.addEventListener('touchstart', function(e) {
      if (S.current !== ME || !S.pendingDiscardResolve) return;
      if (tile === Engine.WILD) return;
      var mePlayer = S.players[ME];
      if (mePlayer && mePlayer.forbiddenDiscard !== null && mePlayer.forbiddenDiscard !== undefined && tile === mePlayer.forbiddenDiscard) {
        return;
      }
      startY = e.touches[0].clientY;
      isDragging = true;
    }, { passive: true });

    tileEl.addEventListener('touchmove', function(e) {
      if (!isDragging) return;
      var deltaY = e.touches[0].clientY - startY;
      if (deltaY < -14) {
        tileEl.style.transform = 'translateY(' + deltaY + 'px)';
      }
    }, { passive: true });

    tileEl.addEventListener('touchend', function(e) {
      if (!isDragging) return;
      isDragging = false;
      var deltaY = e.changedTouches[0].clientY - startY;
      tileEl.style.transform = '';

      if (deltaY < -44 && S.current === ME && S.pendingDiscardResolve) {
        if (tile === Engine.WILD) {
          Audio.playForbidden();
          showToast('✨「飛」为万能牌，禁止打出！');
          return;
        }
        var mePlayer = S.players[ME];
        if (mePlayer && mePlayer.forbiddenDiscard !== null && mePlayer.forbiddenDiscard !== undefined && tile === mePlayer.forbiddenDiscard) {
          Audio.playForbidden();
          showToast('⚠️ 吃牌禁打同张：本回合不能打出刚吃的【' + Engine.tileName(tile) + '】！');
          return;
        }
        var resolve = S.pendingDiscardResolve;
        S.selectedHandIndex = -1;
        S.selectedTile = null;
        hideTingTooltip();
        clearHighlightMatchingTiles();
        resolve(tile);
      }
    });
  }

  function onHumanTileClick(t, i) {
    var mePlayer = S.players[ME];

    // Wild "飞" is strictly forbidden to discard!
    if (t === Engine.WILD) {
      Audio.playForbidden();
      showToast('✨「飛」为万能牌，禁止打出！');
      S.selectedHandIndex = (S.selectedHandIndex === i) ? -1 : i;
      S.selectedTile = (S.selectedHandIndex === i) ? t : null;
      hideTingTooltip();
      updateHumanSelectionUI();
      return;
    }

    if (mePlayer && mePlayer.forbiddenDiscard !== null && mePlayer.forbiddenDiscard !== undefined && t === mePlayer.forbiddenDiscard) {
      Audio.playForbidden();
      showToast('⚠️ 吃牌禁打同张：本回合不能打出刚吃的【' + Engine.tileName(t) + '】！请打出其他手牌');
      highlightMatchingTiles(t);
      return;
    }

    if (S.current !== ME || !S.pendingDiscardResolve) {
      highlightMatchingTiles(t);
      Audio.playTileClick();
      return;
    }

    if (S.selectedHandIndex === i) {
      var resolve = S.pendingDiscardResolve;
      S.selectedHandIndex = -1;
      S.selectedTile = null;
      hideTingTooltip();
      clearHighlightMatchingTiles();
      resolve(t);
    } else {
      S.selectedHandIndex = i;
      S.selectedTile = t;
      Audio.playTileClick();
      updateHumanSelectionUI();
      highlightMatchingTiles(t);
      showTingTooltip(t);
    }
  }

  function highlightMatchingTiles(t) {
    clearHighlightMatchingTiles();
    var tableTiles = document.querySelectorAll('.discard-pool .mj-tile[data-tile="' + t + '"], .opp-melds .mj-tile[data-tile="' + t + '"], .opp-flowers .mj-tile[data-tile="' + t + '"], .human-melds-area .mj-tile[data-tile="' + t + '"]');
    tableTiles.forEach(function(el) { el.classList.add('highlight-match'); });
  }

  function clearHighlightMatchingTiles() {
    document.querySelectorAll('.highlight-match').forEach(function(el) {
      el.classList.remove('highlight-match');
    });
  }

  /* ================= Cinematic Ink-Gold VFX Callout Banner ================= */
  var vfxTimer = null;
  function showVFX(text, subText) {
    var banner = document.getElementById('vfxBanner');
    var subEl = document.getElementById('vfxSubBanner');
    var wave = document.getElementById('vfxShockwave');
    if (!banner) return;

    banner.textContent = text;
    banner.classList.remove('play');
    void banner.offsetWidth;
    banner.classList.add('play');

    if (wave) {
      wave.classList.remove('play');
      void wave.offsetWidth;
      wave.classList.add('play');
    }

    if (subEl) {
      if (subText) {
        subEl.textContent = subText;
        subEl.style.display = 'block';
        subEl.classList.remove('play');
        void subEl.offsetWidth;
        subEl.classList.add('play');
      } else {
        subEl.style.display = 'none';
        subEl.classList.remove('play');
      }
    }

    clearTimeout(vfxTimer);
    vfxTimer = setTimeout(function() {
      banner.classList.remove('play');
      if (wave) wave.classList.remove('play');
      if (subEl) subEl.classList.remove('play');
    }, 1450);
  }

  /* ================= Floating Speech Bubbles & Toast ================= */
  function showSpeechBubble(seat, text) {
    var pos = screenPos(seat);
    var prefix = (pos === 0 ? 'human' : (pos === 1 ? 'right' : (pos === 2 ? 'top' : 'left')));
    var avatarEl = document.getElementById('avatar_' + prefix);
    if (!avatarEl) return;

    var oldBubble = avatarEl.parentElement.querySelector('.speech-bubble');
    if (oldBubble) oldBubble.remove();

    var bubble = document.createElement('div');
    bubble.className = 'speech-bubble';
    bubble.textContent = text;

    avatarEl.parentElement.style.position = 'relative';
    avatarEl.parentElement.appendChild(bubble);

    setTimeout(function() { bubble.remove(); }, 2600);
  }

  var toastTimer = null;
  function showToast(msg) {
    var el = document.getElementById('toastMsg');
    if (!el) return;
    el.textContent = msg;
    el.classList.add('show');
    clearTimeout(toastTimer);
    toastTimer = setTimeout(function() {
      el.classList.remove('show');
    }, 2200);
  }

  /* ================= Rich Settlement Modal ================= */
  function showSettlementModal(winnerSeat, isZimo, deltas, winTile, patternInfo) {
    var titleEl = document.getElementById('settleTitle');
    var subEl = document.getElementById('settleSub');
    var patEl = document.getElementById('settlePatternBadges');
    var listEl = document.getElementById('settleList');

    if (winnerSeat < 0) {
      titleEl.textContent = '流 局';
      subEl.textContent = '牌墙摸完未有人胡牌，本局不计分（庄家连庄）';
      if (patEl) patEl.innerHTML = '';
    } else {
      var isMe = (winnerSeat === ME);
      var pTitle = (patternInfo && patternInfo.primaryTitle) ? patternInfo.primaryTitle : (isZimo ? '自摸胡' : '胡牌');
      titleEl.textContent = (isMe ? '🎉 你赢了 · ' + pTitle + '！' : '🏆 ' + S.players[winnerSeat].name + ' · ' + pTitle + '！');
      subEl.textContent = (isZimo ? '自摸胡 · 三家各付 4 分（下局坐庄）' : '点炮胡 · 点炮付 4 分，另两家各付 2 分（下局坐庄）');
      if (patEl) {
        var bHtml = '';
        var badges = (patternInfo && patternInfo.badges) ? patternInfo.badges : [];
        badges.forEach(function(b) {
          bHtml += '<span class="pattern-pill">' + b + '</span>';
        });
        patEl.innerHTML = bHtml;
      }
    }

    var html = '';
    for (var i = 0; i < 4; i++) {
      var pl = S.players[i];
      var isWin = (i === winnerSeat);
      var delta = deltas[i] || 0;
      var deltaStr = (delta > 0 ? '+' + delta : String(delta));
      var deltaCls = (delta > 0 ? 'plus' : (delta < 0 ? 'minus' : ''));
      var totalScore = S.scores ? (S.scores[i] || 0) : 0;

      html += '<div class="settle-row' + (isWin ? ' winner' : '') + '">' +
        '<div class="seat-avatar av-' + i + '">' + pl.av + (isWin ? '<span class="seat-dealer-tag">赢</span>' : '') + '</div>' +
        '<div class="settle-player-col">' +
          '<div class="settle-player-name">' + pl.name + '</div>' +
          '<div class="settle-player-total">总分 ' + totalScore + '</div>' +
        '</div>' +
        '<div class="settle-hand-display">';

      // 1. Render exposed & concealed melds
      if (pl.melds && pl.melds.length > 0) {
        pl.melds.forEach(function(m) {
          (m.tiles || []).forEach(function(t) {
            var opts = (t === Engine.WILD && m.wildAs !== undefined && m.wildAs !== null) ? { wildAs: m.wildAs } : null;
            html += Engine.tileHTML(t, '', opts);
          });
          html += '<span class="settle-meld-sep"></span>';
        });
      }

      // 2. Render concealed hand tiles
      var handCopy = (pl.hand || []).slice();
      var highlightedWinTile = false;
      if (isWin && isZimo && winTile !== null && winTile !== undefined && handCopy.length > 0) {
        var wIdx = handCopy.lastIndexOf(winTile);
        if (wIdx >= 0) {
          handCopy.splice(wIdx, 1);
          handCopy.forEach(function(t) { html += Engine.tileHTML(t); });
          html += Engine.tileHTML(winTile, 'settle-win-tile', { badge: '自摸', badgeClass: 'tile-corner-badge' });
          highlightedWinTile = true;
        }
      }
      if (!highlightedWinTile) {
        handCopy.forEach(function(t) { html += Engine.tileHTML(t); });
        // If 点炮胡, append the claimed winning tile so full 14-tile hand is shown!
        if (isWin && !isZimo && winTile !== null && winTile !== undefined) {
          html += Engine.tileHTML(winTile, 'settle-win-tile', { badge: '胡', badgeClass: 'tile-corner-badge' });
        }
      }

      // 3. Render flowers if any
      if (pl.flowers && pl.flowers.length > 0) {
        html += '<span class="settle-meld-sep"></span>';
        pl.flowers.forEach(function(f) { html += Engine.tileHTML(f); });
      }

      html += '</div>' +
        '<div class="settle-score-delta ' + deltaCls + '">' + deltaStr + '</div>' +
      '</div>';
    }
    listEl.innerHTML = html;
    showModal('modalSettle');
  }

  function showModal(id) {
    var el = document.getElementById(id);
    if (el) el.classList.add('show');
  }

  function hideModal(id) {
    var el = document.getElementById(id);
    if (el) el.classList.remove('show');
  }

  function sleep(ms) {
    return new Promise(function(resolve) { setTimeout(resolve, ms); });
  }

  /* ================= History Scoreboard Table (Dynamic Player Names) ================= */
  function renderHistoryTable() {
    var headRow = document.getElementById('historyTableHead');
    if (headRow && S && S.players && S.players.length === 4) {
      headRow.innerHTML =
        '<th>对局</th><th>事件</th>' +
        '<th>' + S.players[0].name + '</th>' +
        '<th>' + S.players[1].name + '</th>' +
        '<th>' + S.players[2].name + '</th>' +
        '<th>' + S.players[3].name + '</th>';
    }

    var tbody = document.getElementById('historyTableBody');
    if (!tbody || !S) return;
    if (!S.history || S.history.length === 0) {
      tbody.innerHTML = '<tr><td colspan="6" style="color:var(--text-muted);padding:16px;">暂无历史对局记录</td></tr>';
      return;
    }

    var html = '';
    S.history.forEach(function(item) {
      html += '<tr><td>第 ' + item.round + ' 局</td><td style="text-align:left;font-weight:bold;">' + item.label + '</td>';
      for (var s = 0; s < 4; s++) {
        var d = item.deltas ? item.deltas[s] : 0;
        var dStr = (d > 0 ? '+' + d : String(d));
        var col = (d > 0 ? '#2ecc71' : (d < 0 ? '#ff6b6b' : 'var(--text-muted)'));
        html += '<td style="color:' + col + ';font-weight:bold;">' + dStr + '</td>';
      }
      html += '</tr>';
    });

    html += '<tr style="background:rgba(214,177,69,0.18);font-weight:bold;"><td colspan="2">当前总分</td>';
    for (var s2 = 0; s2 < 4; s2++) {
      var total = S.scores ? S.scores[s2] : 0;
      var col2 = (total > 0 ? '#2ecc71' : (total < 0 ? '#ff6b6b' : '#fff'));
      html += '<td style="color:' + col2 + ';font-size:14px;">' + total + '</td>';
    }
    html += '</tr>';
    tbody.innerHTML = html;
  }

  /* ================= UI Wiring & Listeners ================= */
  function initUI() {
    var welcomeInput = document.getElementById('inputWelcomeName');
    var lobbyInput = document.getElementById('inputMyName');
    var settingsInput = document.getElementById('inputSettingsName');
    var quickInput = document.getElementById('inputQuickRename');

    try {
      var savedTheme = localStorage.getItem('mj_theme') || 'emerald';
      document.body.setAttribute('data-theme', savedTheme);
      document.querySelectorAll('.theme-choice-btn').forEach(function(b) {
        b.classList.toggle('active', b.getAttribute('data-theme') === savedTheme);
      });
    } catch (e) {}

    var initialSavedName = getSavedPlayerName();
    setPlayerName(initialSavedName || '', false);

    function onNameInputChange() {
      setPlayerName((this.value || '').trim(), false);
    }
    [welcomeInput, lobbyInput, settingsInput, quickInput].forEach(function(inp) {
      if (inp) {
        inp.addEventListener('input', onNameInputChange);
        inp.addEventListener('change', onNameInputChange);
      }
    });

    var btnRandom = document.getElementById('btnRandomName');
    if (btnRandom) {
      btnRandom.addEventListener('click', function() {
        Audio.playButton();
        var pick = pickRandomMahjongName();
        setPlayerName(pick, false);
        showToast('已随机生成大名：' + pick);
      });
    }

    var btnLobbyRandom = document.getElementById('btnLobbyRandomName');
    if (btnLobbyRandom) {
      btnLobbyRandom.addEventListener('click', function() {
        Audio.playButton();
        var pick = pickRandomMahjongName();
        setPlayerName(pick, false);
        showToast('已随机生成大名：' + pick);
      });
    }

    var btnSettingsRandom = document.getElementById('btnSettingsRandomName');
    if (btnSettingsRandom) {
      btnSettingsRandom.addEventListener('click', function() {
        Audio.playButton();
        var pick = pickRandomMahjongName();
        setPlayerName(pick, true);
        showToast('已随机生成大名：' + pick);
      });
    }

    var btnSettingsSave = document.getElementById('btnSettingsSaveName');
    if (btnSettingsSave) {
      btnSettingsSave.addEventListener('click', function() {
        Audio.playButton();
        var val = (settingsInput ? settingsInput.value : '').trim();
        if (!val) {
          val = pickRandomMahjongName();
          showToast('未输入名字，已为你分配好运封号：' + val);
        } else {
          showToast('✅ 雀神大名已保存为：' + val);
        }
        setPlayerName(val, true);
      });
    }

    var btnQuickRandom = document.getElementById('btnQuickRandomName');
    if (btnQuickRandom) {
      btnQuickRandom.addEventListener('click', function() {
        Audio.playButton();
        var pick = pickRandomMahjongName();
        setPlayerName(pick, false);
        showToast('已随机生成大名：' + pick);
      });
    }

    var btnConfirmQuick = document.getElementById('btnConfirmQuickRename');
    if (btnConfirmQuick) {
      btnConfirmQuick.addEventListener('click', function() {
        Audio.playButton();
        var val = (quickInput ? quickInput.value : '').trim();
        if (!val) {
          val = pickRandomMahjongName();
          showToast('未输入名字，已为你分配好运封号：' + val);
        } else {
          showToast('✅ 雀神大名已修改为：' + val);
        }
        setPlayerName(val, true);
        hideModal('modalRename');
      });
    }

    var humanSeatBadge = document.getElementById('seatBadge_human');
    if (humanSeatBadge) {
      humanSeatBadge.addEventListener('click', function() {
        Audio.playButton();
        var cur = getSavedPlayerName() || (S && S.players && S.players[ME] ? S.players[ME].name : '');
        setPlayerName(cur, false);
        showModal('modalRename');
        if (quickInput) setTimeout(function() { quickInput.focus(); }, 150);
      });
    }

    // Toolbar buttons
    var btnChooseMode = document.getElementById('btnChooseMode');
    if (btnChooseMode) {
      btnChooseMode.addEventListener('click', function() {
        Audio.playButton();
        showModal('modalModeSelect');
      });
    }

    document.getElementById('btnStartNew').addEventListener('click', function() {
      Audio.playButton();
      startNewGame();
    });

    document.getElementById('btnRules').addEventListener('click', function() {
      Audio.playButton();
      showModal('modalRules');
    });

    document.getElementById('btnHistory').addEventListener('click', function() {
      Audio.playButton();
      renderHistoryTable();
      showModal('modalHistory');
    });

    document.getElementById('btnSettings').addEventListener('click', function() {
      Audio.playButton();
      showModal('modalSettings');
    });

    document.getElementById('btnSoundToggle').addEventListener('click', function() {
      Audio.muted = !Audio.muted;
      this.textContent = Audio.muted ? '🔇 静音' : '🔊 音效';
      document.getElementById('btnSettingsSoundToggle').textContent = Audio.muted ? '🔇 关闭' : '🔊 开启';
      Audio.playButton();
    });

    document.getElementById('btnSettingsSoundToggle').addEventListener('click', function() {
      Audio.muted = !Audio.muted;
      this.textContent = Audio.muted ? '🔇 关闭' : '🔊 开启';
      document.getElementById('btnSoundToggle').textContent = Audio.muted ? '🔇 静音' : '🔊 音效';
      Audio.playButton();
    });

    var btnSettingsVoice = document.getElementById('btnSettingsVoiceToggle');
    function syncVoiceDisplay() {
      if (btnSettingsVoice) btnSettingsVoice.textContent = Audio.voiceMuted ? '🔇 关闭' : '🗣️ 开启';
    }
    syncVoiceDisplay();
    if (btnSettingsVoice) {
      btnSettingsVoice.addEventListener('click', function() {
        Audio.voiceMuted = !Audio.voiceMuted;
        syncVoiceDisplay();
        Audio.playButton();
      });
    }

    var btnForceUpdate = document.getElementById('btnForceUpdateApp');
    if (btnForceUpdate) {
      btnForceUpdate.addEventListener('click', async function() {
        btnForceUpdate.disabled = true;
        btnForceUpdate.textContent = '⏳ 正在更新...';
        showToast('🔄 正在清除旧缓存并更新至 v' + APP_VERSION + '...');
        try {
          if ('serviceWorker' in navigator) {
            var regs = await navigator.serviceWorker.getRegistrations();
            for (var r of regs) await r.unregister();
          }
          if ('caches' in window) {
            var keys = await caches.keys();
            for (var k of keys) await caches.delete(k);
          }
        } catch (e) {}
        setTimeout(function() {
          window.location.href = window.location.pathname + '?update=' + Date.now();
        }, 300);
      });
    }

    // BGM Controls
    var btnBgm = document.getElementById('btnBgmToggle');
    var btnSettingsBgm = document.getElementById('btnSettingsBgmToggle');
    var sliderBgmVol = document.getElementById('sliderBgmVolume');

    function syncBgmDisplay() {
      var active = !Audio.bgmMuted;
      if (btnBgm) btnBgm.textContent = active ? '🎵 音乐' : '🔇 音乐';
      if (btnSettingsBgm) btnSettingsBgm.textContent = active ? '🎵 开启' : '🔇 关闭';
      if (sliderBgmVol) sliderBgmVol.value = Audio.bgmVolume;
    }
    syncBgmDisplay();

    if (btnBgm) {
      btnBgm.addEventListener('click', function() {
        Audio.toggleBGM();
        syncBgmDisplay();
        Audio.playButton();
      });
    }
    if (btnSettingsBgm) {
      btnSettingsBgm.addEventListener('click', function() {
        Audio.toggleBGM();
        syncBgmDisplay();
        Audio.playButton();
      });
    }
    if (sliderBgmVol) {
      sliderBgmVol.addEventListener('input', function() {
        Audio.bgmVolume = parseFloat(this.value);
      });
    }

    document.querySelectorAll('.theme-choice-btn').forEach(function(btn) {
      btn.addEventListener('click', function() {
        document.querySelectorAll('.theme-choice-btn').forEach(function(b) { b.classList.remove('active'); });
        this.classList.add('active');
        var theme = this.getAttribute('data-theme');
        document.body.setAttribute('data-theme', theme);
        try { localStorage.setItem('mj_theme', theme); } catch (e) {}
        Audio.playButton();
      });
    });

    document.getElementById('btnLobby').addEventListener('click', function() {
      Audio.playButton();
      var inRoom = (MODE !== 'single');
      document.getElementById('lobbyCreateJoinArea').style.display = inRoom ? 'none' : 'flex';
      document.getElementById('lobbyRoomActiveArea').style.display = inRoom ? 'block' : 'none';
      showModal('modalLobby');
    });

    document.getElementById('btnLeaveRoom').addEventListener('click', function() {
      Audio.playButton();
      leaveOnlineRoom();
    });

    document.querySelectorAll('.close-btn, .modal-close-action').forEach(function(btn) {
      btn.addEventListener('click', function() {
        var modal = this.closest('.modal-overlay');
        if (modal) modal.classList.remove('show');
      });
    });

    document.getElementById('btnSettleNext').addEventListener('click', function() {
      Audio.playButton();
      hideModal('modalSettle');
      if (MODE === 'single') {
        if (S) S.round++;
        startRound();
      } else if (MODE === 'host') {
        if (S) S.round++;
        Network.resetAllReady();
        showModal('modalLobby');
        showToast('请等待全员准备后开启第 ' + (S ? S.round : 1) + ' 局');
      }
    });

    // Quick Chat
    var chatPillBtn = document.getElementById('chatPillBtn');
    var chatPopup = document.getElementById('chatPopup');
    chatPillBtn.addEventListener('click', function() {
      Audio.playButton();
      chatPopup.classList.toggle('show');
    });
    document.addEventListener('click', function(e) {
      if (!e.target.closest('#chatPopup') && !e.target.closest('#chatPillBtn')) {
        chatPopup.classList.remove('show');
      }
    });

    document.getElementById('tabChatPhrases').addEventListener('click', function() {
      this.classList.add('active');
      document.getElementById('tabChatEmojis').classList.remove('active');
      document.getElementById('chatPhrasesList').style.display = 'flex';
      document.getElementById('chatEmojiGrid').style.display = 'none';
    });
    document.getElementById('tabChatEmojis').addEventListener('click', function() {
      this.classList.add('active');
      document.getElementById('tabChatPhrases').classList.remove('active');
      document.getElementById('chatPhrasesList').style.display = 'none';
      document.getElementById('chatEmojiGrid').style.display = 'grid';
    });

    document.querySelectorAll('.chat-item').forEach(function(item) {
      item.addEventListener('click', function() {
        var text = this.textContent;
        chatPopup.classList.remove('show');
        showSpeechBubble(ME, text);
        Audio.speakPhrase(text, ME);
        if (MODE !== 'single' && S && S.players[ME]) {
          Network.sendChat('phrase', text, S.players[ME].name, ME);
        }
      });
    });

    document.querySelectorAll('.chat-emoji-item').forEach(function(item) {
      item.addEventListener('click', function() {
        var emoji = this.textContent;
        chatPopup.classList.remove('show');
        showSpeechBubble(ME, emoji);
        Audio.playEmojiSound(emoji);
        if (MODE !== 'single' && S && S.players[ME]) {
          Network.sendChat('emoji', emoji, S.players[ME].name, ME);
        }
      });
    });

    // Online Room Actions
    document.getElementById('btnCreateRoom').addEventListener('click', function() {
      Audio.playButton();
      var code = Network.genRoomCode();
      var lInput = document.getElementById('inputMyName');
      var entered = (lInput ? lInput.value : '').trim();
      var name = entered || getSavedPlayerName() || pickRandomMahjongName();
      setPlayerName(name, false);
      connectOnlineRoom(code, true, name);
    });

    document.getElementById('btnJoinRoom').addEventListener('click', function() {
      Audio.playButton();
      var code = (document.getElementById('inputJoinCode').value || '').toUpperCase().trim();
      var lInput = document.getElementById('inputMyName');
      var entered = (lInput ? lInput.value : '').trim();
      var name = entered || getSavedPlayerName() || pickRandomMahjongName();
      setPlayerName(name, false);
      if (code.length !== 4) {
        showToast('请输入正确的4位房号');
        return;
      }
      connectOnlineRoom(code, false, name);
    });

    document.getElementById('btnCopyLink').addEventListener('click', function() {
      var link = document.getElementById('lobbyShareLink').value;
      if (navigator.clipboard && navigator.clipboard.writeText) {
        navigator.clipboard.writeText(link).then(function() { showToast('房间邀请链接已复制！'); });
      } else {
        showToast('长按链接即可复制');
      }
    });

    var btnStartSingle = document.getElementById('btnStartSingle');
    if (btnStartSingle) {
      btnStartSingle.addEventListener('click', function() {
        Audio.playButton();
        var wInput = document.getElementById('inputWelcomeName');
        var entered = (wInput ? wInput.value : '').trim();
        var name = entered || getSavedPlayerName() || pickRandomMahjongName();
        setPlayerName(name, true);
        hideModal('modalModeSelect');
        Audio.startBGM();
        MODE = 'single';
        ME = 0;
        VIEW = 0;
        startNewGame();
      });
    }

    var btnStartMulti = document.getElementById('btnStartMulti');
    if (btnStartMulti) {
      btnStartMulti.addEventListener('click', function() {
        Audio.playButton();
        var wInput = document.getElementById('inputWelcomeName');
        var entered = (wInput ? wInput.value : '').trim();
        if (entered) setPlayerName(entered, false);
        hideModal('modalModeSelect');
        Audio.startBGM();
        var inRoom = (MODE !== 'single');
        document.getElementById('lobbyCreateJoinArea').style.display = inRoom ? 'none' : 'flex';
        document.getElementById('lobbyRoomActiveArea').style.display = inRoom ? 'block' : 'none';
        showModal('modalLobby');
      });
    }

    var btnModeQuickBgm = document.getElementById('btnModeQuickBgm');
    var btnModeQuickSfx = document.getElementById('btnModeQuickSfx');
    var btnModeQuickRules = document.getElementById('btnModeQuickRules');

    function syncModeQuickToggles() {
      if (btnModeQuickBgm) btnModeQuickBgm.textContent = Audio.bgmMuted ? '🎵 音乐: 关' : '🎵 音乐: 开';
      if (btnModeQuickSfx) btnModeQuickSfx.textContent = Audio.muted ? '🔇 音效: 关' : '🔊 音效: 开';
    }
    syncModeQuickToggles();

    if (btnModeQuickBgm) {
      btnModeQuickBgm.addEventListener('click', function() {
        Audio.toggleBGM();
        syncBgmDisplay();
        syncModeQuickToggles();
        Audio.playButton();
      });
    }
    if (btnModeQuickSfx) {
      btnModeQuickSfx.addEventListener('click', function() {
        Audio.muted = !Audio.muted;
        document.getElementById('btnSoundToggle').textContent = Audio.muted ? '🔇 静音' : '🔊 音效';
        document.getElementById('btnSettingsSoundToggle').textContent = Audio.muted ? '🔇 关闭' : '🔊 开启';
        syncModeQuickToggles();
        Audio.playButton();
      });
    }
    if (btnModeQuickRules) {
      btnModeQuickRules.addEventListener('click', function() {
        Audio.playButton();
        showModal('modalRules');
      });
    }

    var btnManualReconnect = document.getElementById('btnManualReconnect');
    if (btnManualReconnect) {
      btnManualReconnect.addEventListener('click', function() {
        Audio.playButton();
        var sess = Network.currentSession;
        if (sess && sess.code) {
          showToast('正在重新连线...');
          connectOnlineRoom(sess.code, sess.isHost, sess.myName);
        } else {
          var activeMatch = null;
          try { activeMatch = JSON.parse(localStorage.getItem('mj_active_match')); } catch (e) {}
          if (activeMatch && activeMatch.code) {
            connectOnlineRoom(activeMatch.code, activeMatch.isHost, activeMatch.name);
          } else {
            hideReconnectPill();
            showModal('modalModeSelect');
          }
        }
      });
    }

    initOrientationControl();
  }

  /* ================= Screen Orientation Control ================= */
  var currentOrientationMode = 'auto';

  function initOrientationControl() {
    try {
      var saved = localStorage.getItem('mj_orientation_mode');
      if (saved) currentOrientationMode = saved;
    } catch (e) {}
    applyOrientationMode(currentOrientationMode);

    var btn = document.getElementById('btnRotateToggle');
    if (btn) {
      btn.addEventListener('click', function() {
        Audio.playButton();
        if (currentOrientationMode === 'auto') currentOrientationMode = 'landscape';
        else if (currentOrientationMode === 'landscape') currentOrientationMode = 'portrait';
        else currentOrientationMode = 'auto';
        try { localStorage.setItem('mj_orientation_mode', currentOrientationMode); } catch (e) {}
        applyOrientationMode(currentOrientationMode);
        var tipMap = {
          'auto': '屏幕旋转：自适应横屏（直屏握持自动全屏横显）',
          'landscape': '屏幕旋转：强制横屏（90°旋转）',
          'portrait': '屏幕旋转：标准直屏（0°不旋转）'
        };
        showToast(tipMap[currentOrientationMode]);
      });
    }

    window.addEventListener('resize', function() {
      applyOrientationMode(currentOrientationMode);
    });
  }

  function applyOrientationMode(mode) {
    document.body.classList.remove('orient-auto', 'orient-force-landscape', 'orient-force-portrait');
    if (mode === 'landscape') document.body.classList.add('orient-force-landscape');
    else if (mode === 'portrait') document.body.classList.add('orient-force-portrait');
    else document.body.classList.add('orient-auto');

    var btn = document.getElementById('btnRotateToggle');
    if (btn) {
      var labelMap = { 'auto': '🔄 旋转', 'landscape': '🔄 强制横屏', 'portrait': '🔄 保持竖屏' };
      btn.textContent = labelMap[mode] || '🔄 旋转';
    }
  }

  /* ================= Multiplayer Connection ================= */
  function connectOnlineRoom(code, asHost, name) {
    showToast('正在连接房间 ' + code + ' ...');
    guestLastEventSeq = 0;
    guestLastTurnWid = -1;
    guestLastClaimWid = -1;
    resetRenderCache();

    Network.connect(code, asHost, name, {
      onConnected: function(isHost, roomCode) {
        MODE = isHost ? 'host' : 'guest';
        ME = isHost ? 0 : -1;
        VIEW = 0;
        saveActiveMatch(roomCode, isHost, name);
        hideReconnectPill();

        document.getElementById('lobbyRoomCode').textContent = roomCode;
        var shareLink = Network.getShareLink(roomCode);
        document.getElementById('lobbyShareLink').value = shareLink;
        document.getElementById('btnLeaveRoom').style.display = 'inline-flex';
        document.getElementById('lobbyCreateJoinArea').style.display = 'none';
        document.getElementById('lobbyRoomActiveArea').style.display = 'block';

        var qrCanvas = document.getElementById('lobbyQRCodeCanvas');
        if (window.drawQRCode && qrCanvas) {
          window.drawQRCode(shareLink, qrCanvas, 110);
        }

        if (!S || S.over) showModal('modalLobby');
        showToast('已进入房间 ' + roomCode);
      },
      onChannelConnected: function() { hideReconnectPill(); },
      onChannelDisconnected: function() { showReconnectPill('⚠️ 网络连接中断，正在自动重连...'); },
      onHostTemporaryGone: function(seconds) {
        showReconnectPill('⏳ 房主暂时掉线，等待重连中 (' + seconds + 's)...');
        showToast('房主网络波动暂时离开，保留席位等待重连...');
      },
      onHostRestored: function() {
        hideReconnectPill();
        showToast('🟢 房主已重新连回，对局继续！');
      },
      onLobbyUpdate: function(payload) { renderLobbyUI(payload); },
      onSeatAssigned: function(seat) {
        ME = seat;
        VIEW = seat;
        resetRenderCache();
        hideModal('modalModeSelect');
        hideModal('modalReconnect');
        hideReconnectPill();
        var sess = Network.currentSession;
        if (sess && sess.started) {
          // Mid-game rejoin: close lobby and return directly to the live table
          hideModal('modalLobby');
          render();
        } else if (sess && sess.lobbySeats) {
          // Still waiting in lobby before game starts: keep lobby open so Guest can click Ready!
          renderLobbyUI({ code: sess.code, started: false, seats: sess.lobbySeats });
        }
        showToast('分配到座位：' + (seat + 1) + '号位');
      },
      onStateReceived: function(snap) { onGuestStateReceived(snap); },
      onHandReceived: function(hand, lastDrawn) { onGuestHandReceived(hand, lastDrawn); },
      onGuestTurn: function(payload) { onGuestTurnReceived(payload); },
      onGuestClaim: function(payload) { onGuestClaimReceived(payload); },
      onGuestAction: function(payload) { onHostGuestAction(payload); },
      onGuestClaimAnswer: function(payload) { onHostGuestClaimAnswer(payload); },
      onGuestBye: function(payload) {
        if (MODE === 'host' && S) {
          var seat = seatOfClient(payload.from);
          if (seat >= 0) {
            S.players[seat].ctrl = 'bot';
            S.players[seat].isBot = true;
            showToast(S.players[seat].name + ' 离线，转由机器人代打');
            render();
            scheduleSync();
          }
        }
      },
      onPlayerOnlineChange: function(seat, isOnline, pName) {
        if (MODE === 'host' && S && S.players[seat]) {
          S.players[seat].online = isOnline;
          showToast(pName + (isOnline ? ' 回来了' : ' 暂时掉线'));
          render();
          scheduleSync();
        }
      },
      onGuestRejoin: function(rejoinName, clientId) {
        if (S) {
          for (var i = 1; i < 4; i++) {
            var pl = S.players[i];
            if (pl.clientId === clientId || pl.name === rejoinName) {
              pl.clientId = clientId;
              pl.online = true;
              pl.ctrl = 'remote';
              pl.isBot = false;
              if (Network.currentSession && Network.currentSession.seats[i]) {
                Network.currentSession.seats[i].clientId = clientId;
                Network.currentSession.seats[i].online = true;
                Network.currentSession.seats[i].ready = true;
              }
              showToast(pl.name + ' 成功重新连回对局！');
              render();
              doSync();

              var pd = hostPending[i];
              if (pd) {
                if (pd.type === 'discard') {
                  Network.send('turn', {
                    to: clientId,
                    wid: pd.wid,
                    canTsumo: Engine.canWinHand(pl.hand, pl.melds.length),
                    isOpeningFourWilds: !!(pd.payload && pd.payload.isOpeningFourWilds),
                    kongs: S.wall.length ? Engine.findKongs(pl) : []
                  });
                } else if (pd.type === 'claim' && pd.payload) {
                  pd.payload.to = clientId;
                  Network.send('claim', pd.payload);
                }
              }
              return i;
            }
          }
        }
        return -1;
      },
      onChatReceived: function(msg) {
        showSpeechBubble(msg.seat, msg.content);
        if (msg.type === 'phrase') Audio.speakPhrase(msg.content, msg.seat);
        else if (msg.type === 'emoji') Audio.playEmojiSound(msg.content);
      },
      onGameStarted: function() {
        guestLastTurnWid = -1;
        guestLastClaimWid = -1;
        resetRenderCache();
        hideModal('modalLobby');
        hideModal('modalSettle');
        hideModal('modalModeSelect');
        hideModal('modalReconnect');
        hideReconnectPill();
        showToast('全员已就绪，游戏开始！');
      },
      onHostGone: function() {
        showToast('房主已离开，房间已关闭');
        leaveOnlineRoom();
      },
      onError: function(err) { showToast(err); }
    });
  }

  function renderLobbyUI(payload) {
    var seatsEl = document.getElementById('lobbySeatsGrid');
    if (!seatsEl || !payload.seats) return;

    var isHost = (Network.currentSession && Network.currentSession.isHost);
    var startBtn = document.getElementById('btnStartOnlineGame');
    var readyBtn = document.getElementById('btnToggleReady');
    var hintEl = document.getElementById('lobbyStatusHint');

    var html = '';
    payload.seats.forEach(function(s, idx) {
      if (!s) {
        html += '<div class="lobby-seat-card empty">' +
          '<div class="seat-avatar" style="background:#555;">' + (idx + 1) + '</div>' +
          '<div><div style="font-size:13px;color:#aaa;">空位</div><span class="status-tag">🤖 机器人补位</span></div>' +
        '</div>';
      } else if (idx === 0) {
        html += '<div class="lobby-seat-card host">' +
          '<div class="seat-avatar av-0">' + s.name.charAt(0) + '</div>' +
          '<div><div style="font-weight:bold;">' + s.name + '</div>' +
          '<span class="status-tag" style="background:#d4af37;color:#111;font-weight:bold;">👑 房主 (已就绪)</span>' +
          '</div></div>';
      } else {
        var isReady = !!s.ready;
        var cardClass = 'lobby-seat-card ' + (isReady ? 'ready' : 'unready');
        var tagHtml = isReady
          ? '<span class="status-tag" style="background:#2ecc71;color:#fff;font-weight:bold;">✅ 已准备</span>'
          : '<span class="status-tag" style="background:rgba(231,76,60,0.25);color:#ff7675;font-weight:bold;">⏳ 未准备</span>';
        html += '<div class="' + cardClass + '">' +
          '<div class="seat-avatar av-' + idx + '">' + s.name.charAt(0) + '</div>' +
          '<div><div style="font-weight:bold;">' + s.name + '</div>' + tagHtml + '</div></div>';
      }
    });
    seatsEl.innerHTML = html;

    var seatedGuests = payload.seats.filter(function(s, i) { return s && i !== 0; });
    var unreadyGuests = seatedGuests.filter(function(s) { return !s.ready; });
    var allReady = (unreadyGuests.length === 0);

    if (isHost) {
      if (startBtn) startBtn.style.display = 'block';
      if (readyBtn) readyBtn.style.display = 'none';

      if (allReady) {
        startBtn.disabled = false;
        startBtn.classList.remove('disabled');
        startBtn.textContent = '🚀 开始游戏（全员已就绪' + (seatedGuests.length > 0 ? '' : '，空位由机器人补齐') + '）';
        if (hintEl) {
          hintEl.textContent = '✨ 所有玩家均已准备完毕，房主可随时开局！';
          hintEl.style.color = '#2ecc71';
        }
      } else {
        startBtn.disabled = true;
        startBtn.classList.add('disabled');
        var readyCount = seatedGuests.length - unreadyGuests.length;
        startBtn.textContent = '⏳ 等待玩家准备中 (' + readyCount + '/' + seatedGuests.length + ' 就绪)';
        if (hintEl) {
          hintEl.textContent = '还有 ' + unreadyGuests.length + ' 位玩家尚未准备，须等待全员准备后方可开始对战';
          hintEl.style.color = '#ff9f43';
        }
      }

      startBtn.onclick = function() {
        if (!allReady) {
          Audio.playButton();
          showToast('尚有玩家未准备，请等待全员准备！');
          return;
        }
        Audio.playButton();
        hideModal('modalLobby');
        Network.broadcastStartGame();
        startNewGame();
      };
    } else {
      if (startBtn) startBtn.style.display = 'none';
      if (readyBtn) readyBtn.style.display = 'block';

      var mySeatObj = (ME >= 0 && payload.seats[ME]) ? payload.seats[ME] : null;
      var amIReady = mySeatObj ? !!mySeatObj.ready : false;

      if (amIReady) {
        readyBtn.className = 'ghost-btn';
        readyBtn.textContent = '✅ 已准备 (点击取消准备)';
        readyBtn.style.cssText = 'display:block;width:100%;padding:12px 20px;font-size:16px;font-weight:bold;background:rgba(46,204,113,0.2);border-color:#2ecc71;color:#2ecc71;';
        if (hintEl) {
          hintEl.textContent = allReady
            ? '✨ 全员准备完毕，等待房主开始对战...'
            : '你已准备，正在等待其他玩家准备 (' + (seatedGuests.length - unreadyGuests.length) + '/' + seatedGuests.length + ')';
          hintEl.style.color = allReady ? '#2ecc71' : 'var(--text-muted)';
        }
      } else {
        readyBtn.className = 'primary-btn orange';
        readyBtn.textContent = '✋ 点击准备 (Ready)';
        readyBtn.style.cssText = 'display:block;width:100%;padding:12px 20px;font-size:16px;font-weight:bold;';
        if (hintEl) {
          hintEl.textContent = '⚠️ 请先点击上方按钮准备，全员就绪后房主才可开局';
          hintEl.style.color = '#ff9f43';
        }
      }

      readyBtn.onclick = function() {
        Audio.playButton();
        Network.setMyReady(!amIReady);
      };
    }
  }

  function leaveOnlineRoom() {
    clearActiveMatch();
    hideReconnectPill();
    Network.leave();
    MODE = 'single';
    ME = 0;
    VIEW = 0;
    document.getElementById('btnLeaveRoom').style.display = 'none';
    document.getElementById('lobbyCreateJoinArea').style.display = 'flex';
    document.getElementById('lobbyRoomActiveArea').style.display = 'none';
    hideModal('modalLobby');
    showToast('已退出房间，返回大厅');
    showModal('modalModeSelect');
  }

  window.MahjongApp = {
    startNewGame: startNewGame,
    render: render,
    getGameState: function() { return S; },
    endRoundWin: endRoundWin,
    endRoundDraw: endRoundDraw,
    startRound: startRound,
    renderActionBar: renderActionBar,
    showChiChoicePopup: showChiChoicePopup,
    showKongChoicePopup: showKongChoicePopup,
    showVFX: showVFX
  };
})();
