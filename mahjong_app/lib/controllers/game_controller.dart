import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../engine/mahjong_engine.dart';
import '../services/audio_service.dart';
import '../services/network_service.dart';
import '../services/update_service.dart';

enum TableTheme { emerald, obsidian, crimson }

enum GameMode { single, host, guest }

class PlayerState {
  String name;
  String ctrl; // 'local' | 'bot' | 'remote'
  String? clientId;
  bool online;
  String av;
  List<int> hand;
  List<Meld> melds;
  List<int> flowers;
  List<bool> flowerKong;
  List<DiscardEntry> discards;
  int? lastDrawn;
  bool guoshui;
  int? forbiddenDiscard;
  bool justPeng;

  bool get isBot => ctrl == 'bot';

  PlayerState({
    required this.name,
    required this.ctrl,
    this.clientId,
    this.online = true,
    required this.av,
    List<int>? hand,
    List<Meld>? melds,
    List<int>? flowers,
    List<bool>? flowerKong,
    List<DiscardEntry>? discards,
    this.lastDrawn,
    this.guoshui = false,
    this.forbiddenDiscard,
    this.justPeng = false,
  })  : hand = hand ?? [],
        melds = melds ?? [],
        flowers = flowers ?? [],
        flowerKong = flowerKong ?? [false, false],
        discards = discards ?? [];
}

class HistoryEntry {
  final int round;
  final String label;
  final List<int> deltas;

  const HistoryEntry({
    required this.round,
    required this.label,
    required this.deltas,
  });

  Map<String, dynamic> toJson() => {'round': round, 'label': label, 'deltas': deltas};

  factory HistoryEntry.fromJson(Map<String, dynamic> j) => HistoryEntry(
        round: (j['round'] as num?)?.toInt() ?? 1,
        label: (j['label'] as String?) ?? '',
        deltas: (j['deltas'] as List? ?? [0, 0, 0, 0]).map((e) => (e as num).toInt()).toList(),
      );
}

class VfxEvent {
  final int id;
  final String title;
  final String sub;
  final String kind; // 'chi' | 'peng' | 'gang' | 'hu' | 'zimo' | 'tianhu' | 'draw'
  const VfxEvent({required this.id, required this.title, required this.sub, required this.kind});
}

class PendingHumanTurn {
  final bool canHu;
  final String huLabel;
  final bool isOpeningFourWilds;
  final List<KongOption> kongs;
  final void Function(String type, {int? tile, KongOption? kong}) onSubmit;

  const PendingHumanTurn({
    required this.canHu,
    required this.huLabel,
    this.isOpeningFourWilds = false,
    required this.kongs,
    required this.onSubmit,
  });
}

class PendingHumanClaim {
  final ClaimOptions options;
  final void Function(String act, {dynamic meld}) onSubmit;

  const PendingHumanClaim({required this.options, required this.onSubmit});
}

class _RemoteWait {
  final String type; // 'discard' | 'claim'
  final int wid;
  final Map<String, dynamic> payload;
  final Completer<dynamic> completer;
  Timer? timeoutTimer;
  Timer? resendTimer;

  _RemoteWait({
    required this.type,
    required this.wid,
    required this.payload,
    required this.completer,
  });

  void dispose() {
    timeoutTimer?.cancel();
    resendTimer?.cancel();
  }
}

class GameController extends ChangeNotifier {
  static const int turnTimeLimit = 60;
  static const List<String> defaultNames = [
    '雀仙发哥', '十三幺', '逢赌必赢', '天胡一色', '九莲宝灯',
    '自摸手软', '海底捞月', '杠上开花', '大四喜', '一把自摸',
    '清一色雀王', '胡牌狂魔', '雀神小李', '东风不败', '雀圣',
  ];

  static const List<String> quickPhrases = [
    '快点出牌啊，花儿都谢了！',
    '手气太旺了，谁来挡我？',
    '碰得漂亮！多谢各位！',
    '这把我要自摸，通通给钱！',
    '不要慌，牌局才刚刚开始。',
    '这牌也能点炮？太可惜了！',
  ];

  static const List<String> quickEmojis = ['🀄', '🔥', '☕', '😂', '🤑', '💣', '👍', '👑'];

  final AudioService audio = AudioService.instance;
  final NetworkService network = NetworkService();
  final UpdateService updater = UpdateService.instance;
  AppUpdateInfo? availableUpdate;
  bool checkingUpdate = false;
  bool _disposed = false;

  // Preferences & UI state
  String playerName = '';
  TableTheme theme = TableTheme.emerald;
  bool lockLandscape = true;
  bool inGame = false;
  bool showLobbyDialog = false;
  bool showSettlementDialog = false;

  // Match State
  GameMode mode = GameMode.single;
  int me = 0;
  int view = 0;
  int gen = 0;
  int round = 1;
  int dealer = 0;
  int turnCount = 0;
  List<int> scores = [0, 0, 0, 0];
  List<int>? lastDeltas;
  List<HistoryEntry> history = [];
  List<int> wall = [];
  List<PlayerState> players = [];
  int current = -1;
  ({int seat, int tile})? lastDiscard;
  bool over = false;
  int winnerSeat = -1;
  bool isZimo = false;
  int? winTile;
  WinPatternResult? winPatterns;

  // Interactive UI State
  int selectedHandIndex = -1;
  int? highlightedTile;
  Map<int, List<TingWait>> tingMap = {};
  PendingHumanTurn? pendingTurn;
  PendingHumanClaim? pendingClaim;
  List<ChiOption>? chiChoiceOptions;
  List<KongOption>? kongChoiceOptions;
  String? turnPromptText;
  String? toastText;
  Timer? _toastTimer;
  final Map<int, String> speechBubbles = {};
  final Map<int, Timer> _bubbleTimers = {};
  VfxEvent? activeVfx;
  int _vfxSeq = 0;
  Timer? _vfxClearTimer;

  // Timer
  int timerRemaining = turnTimeLimit;
  Timer? _turnTimer;
  Timer? _settlementTimer;

  // Multiplayer state
  List<LobbySeatInfo?> lobbySeats = [null, null, null, null];
  bool lobbyStarted = false;
  String? reconnectBanner;
  int _eventSeq = 0;
  Map<String, dynamic>? _lastEvent;
  int _guestLastEventSeq = 0;
  int _guestLastTurnWid = -1;
  int _guestLastClaimWid = -1;
  List<int> _guestMyHand = [];
  int? _guestMyDrawn;
  Timer? _syncTimer;
  int _hostWaitSeq = 0;
  final Map<int, _RemoteWait> _hostPending = {};
  List<PlayerState> _spec = [];

  int screenPos(int absSeat) => (absSeat - view + 4) % 4; // 0=bottom, 1=right, 2=top, 3=left
  int absSeatAt(int pos) => (pos + view) % 4;

  Future<void> init() async {
    await audio.init();
    await updater.loadInstalledVersion();
    try {
      final prefs = await SharedPreferences.getInstance();
      playerName = prefs.getString('mj_player_name') ?? '';
      final th = prefs.getString('mj_theme') ?? 'emerald';
      theme = th == 'obsidian'
          ? TableTheme.obsidian
          : (th == 'crimson' ? TableTheme.crimson : TableTheme.emerald);
      lockLandscape = prefs.getBool('mj_lock_landscape') ?? true;
    } catch (_) {}
    await applyOrientation();
    if (!_disposed) notifyListeners();
    // Silent background check against SideStore apps.json (non-blocking)
    unawaited(checkForUpdates(silent: true));
  }

  Future<AppUpdateInfo?> checkForUpdates({bool silent = false}) async {
    if (checkingUpdate) return availableUpdate;
    checkingUpdate = true;
    if (!silent && !_disposed) notifyListeners();
    try {
      final found = await updater.fetchLatestUpdate();
      availableUpdate = found;
      if (!silent) {
        if (found != null) {
          showToast('✨ 发现新版本 v${found.version}，可在 SideStore 一键更新！');
        } else {
          showToast('✅ 当前已是最新版本 (${updater.versionFooterLabel})');
        }
      }
      return found;
    } finally {
      checkingUpdate = false;
      if (!_disposed) notifyListeners();
    }
  }

  Future<void> openSideStoreSource() async {
    audio.playButton();
    await Clipboard.setData(const ClipboardData(text: UpdateService.sideStoreSourceUrl));
    final ok = await updater.openSideStoreSource();
    if (!ok) {
      showToast('已复制 SideStore 更新源地址，请打开 SideStore → Sources → + 粘贴');
    }
  }

  Future<void> openAltStoreSource() async {
    audio.playButton();
    await Clipboard.setData(const ClipboardData(text: UpdateService.sideStoreSourceUrl));
    final ok = await updater.openAltStoreSource();
    if (!ok) {
      showToast('已复制 AltStore 更新源地址');
    }
  }

  Future<void> openUpdateDownload() async {
    audio.playButton();
    final url = availableUpdate?.downloadUrl ?? UpdateService.releasesPageUrl;
    final ok = await updater.openUrl(url);
    if (!ok) {
      await Clipboard.setData(ClipboardData(text: url));
      showToast('已复制新版本下载链接');
    }
  }

  String pickRandomName() => defaultNames[Random().nextInt(defaultNames.length)];

  String getOrAssignName() {
    if (playerName.trim().isNotEmpty) return playerName.trim();
    final pick = pickRandomName();
    setPlayerName(pick, updateTable: false);
    return pick;
  }

  Future<void> setPlayerName(String name, {bool updateTable = true}) async {
    playerName = name.trim();
    try {
      final prefs = await SharedPreferences.getInstance();
      if (playerName.isNotEmpty) {
        await prefs.setString('mj_player_name', playerName);
      } else {
        await prefs.remove('mj_player_name');
      }
    } catch (_) {}
    if (updateTable && players.length == 4 && me >= 0 && me < 4) {
      final finalName = playerName.isNotEmpty ? playerName : getOrAssignName();
      players[me].name = finalName;
      players[me].av = finalName.substring(0, 1);
      if (mode != GameMode.single) _scheduleSync();
    }
    notifyListeners();
  }

  Future<void> setTheme(TableTheme newTheme) async {
    theme = newTheme;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('mj_theme', newTheme.name);
    } catch (_) {}
    audio.playButton();
    notifyListeners();
  }

  Future<void> applyOrientation() async {
    try {
      if (lockLandscape) {
        await SystemChrome.setPreferredOrientations([
          DeviceOrientation.landscapeLeft,
          DeviceOrientation.landscapeRight,
        ]);
      } else {
        await SystemChrome.setPreferredOrientations(DeviceOrientation.values);
      }
    } catch (_) {}
  }

  Future<void> setLockLandscape(bool val) async {
    lockLandscape = val;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('mj_lock_landscape', val);
    } catch (_) {}
    await applyOrientation();
    audio.playButton();
    notifyListeners();
  }

  Future<void> toggleMuted() async {
    await audio.setMuted(!audio.muted);
    if (!audio.muted) audio.playButton();
    notifyListeners();
  }

  Future<void> toggleVoiceMuted() async {
    await audio.setVoiceMuted(!audio.voiceMuted);
    audio.playButton();
    notifyListeners();
  }

  Future<void> toggleBgmMuted() async {
    await audio.setBgmMuted(!audio.bgmMuted);
    audio.playButton();
    notifyListeners();
  }

  Future<void> setBgmVolume(double vol) async {
    await audio.setBgmVolume(vol);
    notifyListeners();
  }

  void openOnlineLobby() {
    audio.playButton();
    showLobbyDialog = true;
    notifyListeners();
  }

  void closeOnlineLobby() {
    audio.playButton();
    showLobbyDialog = false;
    notifyListeners();
  }

  void dismissSettlement() {
    audio.playButton();
    showSettlementDialog = false;
    notifyListeners();
  }

  void reopenSettlement() {
    audio.playButton();
    showSettlementDialog = true;
    notifyListeners();
  }

  void showToast(String msg) {
    toastText = msg;
    _toastTimer?.cancel();
    _toastTimer = Timer(const Duration(milliseconds: 2200), () {
      toastText = null;
      notifyListeners();
    });
    notifyListeners();
  }

  void showSpeechBubble(int seat, String text) {
    speechBubbles[seat] = text;
    _bubbleTimers[seat]?.cancel();
    _bubbleTimers[seat] = Timer(const Duration(milliseconds: 2500), () {
      speechBubbles.remove(seat);
      notifyListeners();
    });
    notifyListeners();
  }

  void triggerVfx(String title, String sub, String kind) {
    final ev = VfxEvent(id: ++_vfxSeq, title: title, sub: sub, kind: kind);
    activeVfx = ev;
    _vfxClearTimer?.cancel();
    final isGrand = kind == 'hu' || kind == 'zimo' || kind == 'tianhu';
    _vfxClearTimer = Timer(Duration(milliseconds: isGrand ? 1850 : 1300), () {
      if (activeVfx?.id == ev.id) {
        activeVfx = null;
        if (!_disposed) notifyListeners();
      }
    });
    notifyListeners();
  }

  void clearVfx(int id) {
    if (activeVfx?.id == id) {
      _vfxClearTimer?.cancel();
      activeVfx = null;
      if (!_disposed) notifyListeners();
    }
  }

  void _emitEvent(String type, int seat, [Map<String, dynamic>? extra]) {
    _eventSeq++;
    _lastEvent = {'seq': _eventSeq, 'type': type, 'seat': seat, ...?extra};
  }

  /* ================= Start Single / Multiplayer Game ================= */
  void startSinglePlayer() {
    audio.playButton();
    audio.startBGM();
    network.leave();
    mode = GameMode.single;
    me = 0;
    view = 0;
    inGame = true;
    showLobbyDialog = false;
    showSettlementDialog = false;
    final myName = getOrAssignName();
    _spec = [
      PlayerState(name: myName, ctrl: 'local', av: myName.substring(0, 1)),
      PlayerState(name: kBotNames[0], ctrl: 'bot', av: '强'),
      PlayerState(name: kBotNames[1], ctrl: 'bot', av: '美'),
      PlayerState(name: kBotNames[2], ctrl: 'bot', av: '王'),
    ];
    round = 1;
    dealer = 0;
    scores = [0, 0, 0, 0];
    history = [];
    startNewGame(resetScores: true);
  }

  void startNewGame({bool resetScores = false}) {
    _clearHostPending();
    gen++;
    if (resetScores) {
      round = 1;
      dealer = 0;
      scores = [0, 0, 0, 0];
      history = [];
    }
    if (mode == GameMode.host) {
      _spec = _buildMultiplayerSpec();
    } else if (_spec.length != 4) {
      final myName = getOrAssignName();
      _spec = [
        PlayerState(name: myName, ctrl: 'local', av: myName.substring(0, 1)),
        PlayerState(name: kBotNames[0], ctrl: 'bot', av: '强'),
        PlayerState(name: kBotNames[1], ctrl: 'bot', av: '美'),
        PlayerState(name: kBotNames[2], ctrl: 'bot', av: '王'),
      ];
    }
    startRound();
  }

  List<PlayerState> _buildMultiplayerSpec() {
    var bi = 0;
    return List.generate(4, (idx) {
      if (idx == 0) {
        return PlayerState(
          name: network.myName,
          ctrl: 'local',
          av: network.myName.substring(0, 1),
          clientId: network.myId,
          online: true,
        );
      }
      final s = network.seats[idx];
      if (s != null && s.online) {
        return PlayerState(
          name: s.name,
          ctrl: 'remote',
          av: s.name.substring(0, 1),
          clientId: s.clientId,
          online: true,
        );
      }
      final bName = kBotNames[bi++ % 3];
      return PlayerState(name: bName, ctrl: 'bot', av: bName.substring(2, 3));
    });
  }

  void startRound() {
    _clearHostPending();
    _stopTurnTimer();
    final rnd = Random();
    wall = [];
    for (var t = 0; t < 34; t++) {
      for (var n = 0; n < 4; n++) {
        wall.add(t);
      }
    }
    for (var w = 0; w < 4; w++) {
      wall.add(kWildTile);
    }
    for (var f = 35; f <= 42; f++) {
      wall.add(f);
    }
    wall.shuffle(rnd);

    over = false;
    showSettlementDialog = false;
    turnCount = 0;
    lastDiscard = null;
    lastDeltas = null;
    winnerSeat = -1;
    isZimo = false;
    winTile = null;
    winPatterns = null;
    selectedHandIndex = -1;
    highlightedTile = null;
    tingMap = {};
    pendingTurn = null;
    pendingClaim = null;
    chiChoiceOptions = null;
    kongChoiceOptions = null;
    turnPromptText = null;
    _vfxClearTimer?.cancel();
    activeVfx = null;

    players = _spec
        .map((sp) => PlayerState(
              name: sp.name,
              ctrl: sp.ctrl,
              clientId: sp.clientId,
              online: sp.online,
              av: sp.av,
            ))
        .toList();

    for (var p = 0; p < 4; p++) {
      for (var d = 0; d < 13; d++) {
        players[p].hand.add(wall.removeAt(0));
      }
    }

    // Opening flower replacement
    for (var p = 0; p < 4; p++) {
      final pl = players[p];
      var guard = 0;
      while (pl.hand.any(isFlower) && wall.isNotEmpty && guard++ < 24) {
        final fi = pl.hand.indexWhere(isFlower);
        pl.flowers.add(pl.hand.removeAt(fi));
        pl.hand.add(wall.removeLast());
      }
      pl.hand.sort();
      _checkFlowerSettle(p, atDeal: true);
    }

    audio.playShuffle();
    showToast('第 $round 局开始 · ${players[dealer].name} 坐庄');
    notifyListeners();
    _scheduleSync();

    if (mode != GameMode.guest) {
      _runTurnLoop(gen);
    }
  }

  void nextRound() {
    audio.playButton();
    showSettlementDialog = false;
    if (mode == GameMode.single) {
      round++;
      startRound();
    } else if (mode == GameMode.host) {
      round++;
      network.resetAllReady();
      showLobbyDialog = true;
      showToast('请等待全员准备后开启第 $round 局');
      notifyListeners();
    } else {
      notifyListeners();
    }
  }

  void returnToTitle() {
    audio.playButton();
    _stopTurnTimer();
    _vfxClearTimer?.cancel();
    activeVfx = null;
    _clearHostPending();
    gen++;
    if (mode != GameMode.single) {
      network.leave();
      mode = GameMode.single;
    }
    inGame = false;
    showSettlementDialog = false;
    showLobbyDialog = false;
    notifyListeners();
  }

  /* ================= Opening 四飞天胡 Check ================= */
  Future<bool> _checkOpeningFourWilds(int loopGen) async {
    for (var k = 0; k < 4; k++) {
      final seat = (dealer + k) % 4;
      final pl = players[seat];
      if (!MahjongEngine.hasFourWilds(pl.hand)) continue;

      if (pl.isBot) {
        await Future.delayed(const Duration(milliseconds: 900));
        if (loopGen != gen || over) return true;
        endRoundWin(seat, seat, true, isOpening: true, isOpeningFourWilds: true);
        return true;
      }

      if (pl.ctrl == 'local') {
        final comp = Completer<bool>();
        turnPromptText = '✨ 奇迹起手！手握 4 张「飛」万能牌，可直接【四飞天胡】！';
        pendingTurn = PendingHumanTurn(
          canHu: true,
          huLabel: '四飞天胡！',
          isOpeningFourWilds: true,
          kongs: const [],
          onSubmit: (type, {tile, kong}) {
            pendingTurn = null;
            turnPromptText = null;
            notifyListeners();
            if (!comp.isCompleted) comp.complete(type == 'tsumo');
          },
        );
        notifyListeners();
        final won = await comp.future;
        if (loopGen != gen || over) return true;
        if (won) {
          endRoundWin(seat, seat, true, isOpening: true, isOpeningFourWilds: true);
          return true;
        }
      } else if (pl.ctrl == 'remote' && mode == GameMode.host) {
        final res = await _remoteOpeningTianhuWait(seat);
        if (loopGen != gen || over) return true;
        if (res['type'] == 'tsumo') {
          endRoundWin(seat, seat, true, isOpening: true, isOpeningFourWilds: true);
          return true;
        }
      }
    }
    return false;
  }

  /* ================= Turn Cycle Engine ================= */
  Future<void> _runTurnLoop(int loopGen) async {
    final endedOpen = await _checkOpeningFourWilds(loopGen);
    if (endedOpen || loopGen != gen || over) return;

    var cur = dealer;
    String? skip; // null | 'skip' | 'kong'

    while (loopGen == gen && !over) {
      if (wall.isEmpty) {
        endRoundDraw();
        return;
      }
      final r = await _doTurn(cur, skip, loopGen);
      if (loopGen != gen || over) return;
      if (r.end) return;
      cur = r.next;
      skip = r.skip;
    }
  }

  Future<({bool end, int next, String? skip})> _doTurn(int pIdx, String? skip, int loopGen) async {
    final p = players[pIdx];
    current = pIdx;
    final isAfterKong = skip == 'kong';
    _scheduleSync();
    _startTurnTimer(pIdx);
    notifyListeners();

    // 1. Draw Phase
    if (skip == 'kong') {
      await Future.delayed(Duration(milliseconds: p.isBot ? 850 : 90));
      if (loopGen != gen) return (end: true, next: 0, skip: null);
      if (_drawTile(pIdx, fromTail: true) == null) {
        endRoundDraw();
        return (end: true, next: 0, skip: null);
      }
    } else if (skip == null) {
      await Future.delayed(Duration(milliseconds: p.isBot ? 850 : 90));
      if (loopGen != gen) return (end: true, next: 0, skip: null);
      if (_drawTile(pIdx, fromTail: false) == null) {
        endRoundDraw();
        return (end: true, next: 0, skip: null);
      }
    }
    final isOpeningDraw = turnCount == 0 && pIdx == dealer && skip == null;
    final isLastTile = wall.isEmpty;
    notifyListeners();
    _scheduleSync();

    // 2. Action / Discard Phase
    late Map<String, dynamic> actionRes;
    while (true) {
      if (loopGen != gen) return (end: true, next: 0, skip: null);

      if (!p.isBot && p.ctrl == 'local') {
        actionRes = await _humanTurnAction(pIdx, isOpening: isOpeningDraw);
      } else if (p.ctrl == 'remote' && mode == GameMode.host) {
        actionRes = await _remoteDiscardWait(pIdx, isOpening: isOpeningDraw);
      } else {
        await Future.delayed(const Duration(milliseconds: 1050));
        if (loopGen != gen) return (end: true, next: 0, skip: null);
        actionRes = _botTurnDecision(p, pIdx);
      }

      if (loopGen != gen) return (end: true, next: 0, skip: null);

      if (actionRes['type'] == 'tsumo') {
        endRoundWin(
          pIdx,
          pIdx,
          true,
          isOpening: isOpeningDraw,
          isOpeningFourWilds: isOpeningDraw && MahjongEngine.hasFourWilds(p.hand),
          isAfterKong: isAfterKong,
          isLastTile: isLastTile,
          winTileArg: p.lastDrawn,
        );
        return (end: true, next: 0, skip: null);
      } else if (actionRes['type'] == 'kong') {
        _executeOwnKong(pIdx, actionRes['kong'] as KongOption);
        notifyListeners();
        _scheduleSync();
        return (end: false, next: pIdx, skip: 'kong');
      } else if (actionRes['type'] == 'discard') {
        break;
      }
    }

    _stopTurnTimer();

    // 3. Discard execution (strictly forbid discarding WILD)
    var dTile = actionRes['tile'] as int;
    if (dTile == kWildTile) {
      final safe = p.hand.where((x) => x != kWildTile).toList();
      if (safe.isNotEmpty) dTile = safe.last;
    }

    _removeFromHand(p, dTile, 1);
    for (final pl in players) {
      for (final md in pl.melds) {
        md.isNew = false;
      }
    }
    p.lastDrawn = null;
    p.hand.sort();
    p.discards.add(DiscardEntry(tile: dTile));
    lastDiscard = (seat: pIdx, tile: dTile);
    turnCount++;
    p.guoshui = false;
    p.forbiddenDiscard = null;
    p.justPeng = false;

    audio.playTileDrop();
    audio.speakTile(dTile, pIdx);
    _emitEvent('discard', pIdx, {'tile': dTile});
    showSpeechBubble(pIdx, tileName(dTile));
    notifyListeners();
    _scheduleSync();

    if (p.isBot) {
      showToast('${p.name} 打出【${tileName(dTile)}】');
      await Future.delayed(const Duration(milliseconds: 1350));
      if (loopGen != gen || over) return (end: true, next: 0, skip: null);
    }

    // 4. Claims (胡 > 杠 > 碰 > 吃)
    final claimRes = await _processClaims(pIdx, dTile, loopGen);
    if (loopGen != gen || over) return (end: true, next: 0, skip: null);
    if (claimRes != null) return claimRes;

    if (p.isBot) {
      await Future.delayed(const Duration(milliseconds: 240));
    }

    return (end: false, next: (pIdx + 1) % 4, skip: null);
  }

  int? _drawTile(int pIdx, {required bool fromTail}) {
    final p = players[pIdx];
    if (wall.isEmpty) return null;
    var t = fromTail ? wall.removeLast() : wall.removeAt(0);

    var guard = 0;
    while (isFlower(t) && guard++ < 24) {
      p.flowers.add(t);
      audio.playFlower();
      _checkFlowerSettle(pIdx, atDeal: false);
      showToast('${p.name} 补花【${tileName(t)}】');
      if (wall.isEmpty) return null;
      t = wall.removeLast();
    }

    p.hand.add(t);
    p.lastDrawn = t;
    p.guoshui = false;
    if (pIdx == me) audio.playTileDraw();
    return t;
  }

  void _removeFromHand(PlayerState p, int tile, int count) {
    for (var i = 0; i < count; i++) {
      final idx = p.hand.indexOf(tile);
      if (idx >= 0) p.hand.removeAt(idx);
    }
    if (p.lastDrawn == tile && !p.hand.contains(tile)) {
      p.lastDrawn = null;
    }
  }

  void _settleInstant(int pIdx, int perPlayer, String label) {
    final deltas = [0, 0, 0, 0];
    for (var i = 0; i < 4; i++) {
      if (i != pIdx) {
        deltas[i] = -perPlayer;
        deltas[pIdx] += perPlayer;
      }
    }
    for (var s = 0; s < 4; s++) {
      scores[s] += deltas[s];
    }
    lastDeltas = deltas;
    history.add(HistoryEntry(round: round, label: '${players[pIdx].name} $label', deltas: deltas));

    final isFlowerKong = label.contains('花');
    final actWord = isFlowerKong ? '花杠' : '杠';
    triggerVfx(actWord, '$label · 每家 $perPlayer 分', 'gang');
    audio.playGang();
    audio.speakAction(label, pIdx);
    showSpeechBubble(pIdx, '$label！');
    showToast('${players[pIdx].name} $label，每家给 $perPlayer 分');
    _emitEvent(isFlowerKong ? 'flower' : 'gang', pIdx, {'title': actWord, 'sub': label});
    notifyListeners();
    _scheduleSync();
  }

  void _checkFlowerSettle(int pIdx, {required bool atDeal}) {
    final p = players[pIdx];
    for (var g = 0; g < 2; g++) {
      if (p.flowerKong[g]) continue;
      final base = 35 + g * 4;
      final ok = List.generate(4, (k) => base + k).every((f) => p.flowers.contains(f));
      if (ok) {
        p.flowerKong[g] = true;
        _settleInstant(pIdx, atDeal ? 4 : 2, atDeal ? '天花杠' : '花杠');
      }
    }
  }

  void _executeOwnKong(int pIdx, KongOption kong) {
    final p = players[pIdx];
    if (kong.kind == 'concealed') {
      _removeFromHand(p, kong.tile, 4);
      p.melds.add(Meld(
        kind: 'concealed',
        tiles: [kong.tile, kong.tile, kong.tile, kong.tile],
        isNew: true,
      ));
      _settleInstant(pIdx, 4, '暗杠');
    } else if (kong.kind == 'added') {
      _removeFromHand(p, kong.tile, 1);
      for (final m in p.melds) {
        if (m.kind == 'pon' && !m.usesWild && m.tiles.isNotEmpty && m.tiles[0] == kong.tile) {
          m.kind = 'kong';
          m.tiles.add(kong.tile);
          m.isNew = true;
          break;
        }
      }
      _settleInstant(pIdx, 2, '补杠');
    }
  }

  /* ================= Claims (胡 > 杠 > 碰 > 吃, with Wild 飞 support!) ================= */
  Future<({bool end, int next, String? skip})?> _processClaims(
    int discarder,
    int tile,
    int loopGen,
  ) async {
    final futures = <Future<ClaimDecision>>[];
    final responders = <int>[];

    for (var i = 1; i <= 3; i++) {
      final seat = (discarder + i) % 4;
      final pl = players[seat];
      final canHu = !pl.guoshui && MahjongEngine.canWinWithTile(pl.hand, pl.melds.length, tile);
      final pengOpts = MahjongEngine.findPengOptions(pl.hand, tile);
      final canPeng = pengOpts.isNotEmpty;
      final pengUsesWild = canPeng && pengOpts.first.usesWild;
      final canGang = pl.hand.where((x) => x == tile).length >= 3 && wall.isNotEmpty;
      final chiOpts = i == 1 ? MahjongEngine.findChiOptions(pl.hand, tile) : <ChiOption>[];
      final canChi = chiOpts.isNotEmpty;
      final chiOnlyWild = canChi && chiOpts.every((o) => o.usesWild);

      if (canHu || canPeng || canGang || canChi) {
        responders.add(seat);
        futures.add(_askClaim(
          seat,
          ClaimOptions(
            canHu: canHu,
            canGang: canGang,
            canPeng: canPeng,
            pengUsesWild: pengUsesWild,
            pengOpts: pengOpts,
            canChi: canChi,
            chiOnlyWild: chiOnlyWild,
            chiOpts: chiOpts,
            tile: tile,
            from: discarder,
          ),
        ));
      }
    }

    if (futures.isEmpty) return null;

    final answers = await Future.wait(futures);
    if (loopGen != gen || over) return null;

    // 1. 胡
    for (var h = 0; h < answers.length; h++) {
      if (answers[h].act == 'hu') {
        endRoundWin(
          responders[h],
          discarder,
          false,
          winTileArg: tile,
          isLastTile: wall.isEmpty,
        );
        return (end: true, next: 0, skip: null);
      }
    }

    // 2. 明杠 (4 real tiles only)
    for (var g = 0; g < answers.length; g++) {
      if (answers[g].act == 'gang') {
        final gs = responders[g];
        final gp = players[gs];
        _removeFromHand(gp, tile, 3);
        gp.melds.add(Meld(kind: 'kong', tiles: [tile, tile, tile, tile], from: discarder, isNew: true));
        _markDiscardClaimed(discarder, tile, 'gang', gs);
        _settleInstant(gs, 2, '明杠');
        return (end: false, next: gs, skip: 'kong');
      }
    }

    // 3. 碰 (Normal OR Wild 飞 Peng)
    for (var p = 0; p < answers.length; p++) {
      if (answers[p].act == 'peng') {
        final ps = responders[p];
        final pp = players[ps];
        final pOpts = MahjongEngine.findPengOptions(pp.hand, tile);
        final pOpt = (answers[p].meld is PengOption)
            ? answers[p].meld as PengOption
            : (pOpts.isNotEmpty ? pOpts.first : null);
        if (pOpt == null) continue;
        for (final rt in pOpt.remove) {
          _removeFromHand(pp, rt, 1);
        }
        pp.melds.add(Meld(
          kind: 'pon',
          tiles: List<int>.from(pOpt.tiles),
          usesWild: pOpt.usesWild,
          wildAs: pOpt.wildAs,
          from: discarder,
          isNew: true,
        ));
        _markDiscardClaimed(discarder, tile, 'peng', ps);
        pp.justPeng = true;
        final sub = pOpt.usesWild ? '飞牌搭碰 · ${tileName(tile)}' : tileName(tile);
        triggerVfx('碰', sub, 'peng');
        audio.playPeng();
        audio.speakAction('碰', ps);
        showSpeechBubble(ps, pOpt.usesWild ? '飞碰！' : '碰！');
        _emitEvent('peng', ps, {'tile': tile, 'title': '碰', 'sub': sub});
        notifyListeners();
        _scheduleSync();
        return (end: false, next: ps, skip: 'skip');
      }
    }

    // 4. 吃 (Normal OR Wild 飞 Chi)
    for (var c = 0; c < answers.length; c++) {
      if (answers[c].act == 'chi' && answers[c].meld != null) {
        final cs = responders[c];
        final cp = players[cs];
        final opt = answers[c].meld is ChiOption
            ? answers[c].meld as ChiOption
            : ChiOption.fromJson(answers[c].meld, tile);
        for (final rt in opt.remove) {
          _removeFromHand(cp, rt, 1);
        }
        cp.melds.add(Meld(
          kind: 'chi',
          tiles: List<int>.from(opt.tiles),
          seq: List<int>.from(opt.seq),
          usesWild: opt.usesWild,
          wildAs: opt.wildAs,
          from: discarder,
          isNew: true,
        ));
        _markDiscardClaimed(discarder, tile, 'chi', cs);
        final otherLegal = cp.hand.any((x) => x != kWildTile && x != tile);
        cp.forbiddenDiscard = otherLegal ? tile : null;

        final sub = (opt.usesWild && opt.wildAs != null)
            ? '飞代${tileName(opt.wildAs!)}'
            : tileName(tile);
        triggerVfx('吃', sub, 'chi');
        audio.playChi();
        audio.speakAction('吃', cs);
        showSpeechBubble(cs, opt.usesWild ? '飞吃！' : '吃！');
        _emitEvent('chi', cs, {'tile': tile, 'title': '吃', 'sub': sub});
        notifyListeners();
        _scheduleSync();
        return (end: false, next: cs, skip: 'skip');
      }
    }

    // 5. 过水记录
    for (var qs = 0; qs < answers.length; qs++) {
      if (answers[qs].couldHu && answers[qs].act == 'pass') {
        players[responders[qs]].guoshui = true;
      }
    }

    return null;
  }

  void _markDiscardClaimed(int discarderSeat, int tile, String claimType, int claimerSeat) {
    final dp = players[discarderSeat];
    for (var i = dp.discards.length - 1; i >= 0; i--) {
      final d = dp.discards[i];
      if (d.tile == tile && !d.claimed) {
        dp.discards[i] = DiscardEntry(tile: tile, claimed: true, claimType: claimType, by: claimerSeat);
        break;
      }
    }
  }

  Future<ClaimDecision> _askClaim(int seat, ClaimOptions options) async {
    final p = players[seat];
    if (p.isBot) {
      await Future.delayed(const Duration(milliseconds: 450));
      return MahjongEngine.aiDecideClaim(p.hand, p.melds.length, options, _buildAIContext(seat));
    }

    if (p.ctrl == 'local') {
      final comp = Completer<ClaimDecision>();
      pendingClaim = PendingHumanClaim(
        options: options,
        onSubmit: (act, {meld}) {
          pendingClaim = null;
          chiChoiceOptions = null;
          notifyListeners();
          if (!comp.isCompleted) {
            comp.complete(ClaimDecision(act: act, meld: meld, couldHu: options.canHu));
          }
        },
      );
      notifyListeners();
      return comp.future;
    }

    if (p.ctrl == 'remote' && mode == GameMode.host) {
      return _remoteClaimWait(seat, options);
    }

    return const ClaimDecision(act: 'pass');
  }

  /* ================= Human Turn & Interaction API ================= */
  Future<Map<String, dynamic>> _humanTurnAction(int pIdx, {required bool isOpening}) {
    final comp = Completer<Map<String, dynamic>>();
    final p = players[pIdx];
    final canHu = MahjongEngine.canWinHand(p.hand, p.melds.length);
    final kongs = wall.isNotEmpty ? MahjongEngine.findKongs(p.hand, p.melds) : <KongOption>[];
    final is4W = MahjongEngine.hasFourWilds(p.hand);

    _updateTingAssistant(p);

    if (!canHu && kongs.isEmpty) {
      if (p.forbiddenDiscard != null) {
        turnPromptText = '🔔 吃牌成功！请打出一张手牌（禁打刚吃的【${tileName(p.forbiddenDiscard!)}】）';
      } else if (p.justPeng) {
        p.justPeng = false;
        turnPromptText = '🔔 碰牌成功！请点击或上滑手牌打出一张牌';
      } else {
        turnPromptText = '🔔 轮到您出牌，点击或上滑手牌即可出牌';
      }
    } else {
      turnPromptText = null;
    }

    pendingTurn = PendingHumanTurn(
      canHu: canHu,
      huLabel: (isOpening && is4W) ? '四飞天胡' : (is4W ? '四飞胡牌' : '自摸'),
      kongs: kongs,
      onSubmit: (type, {tile, kong}) {
        pendingTurn = null;
        kongChoiceOptions = null;
        turnPromptText = null;
        selectedHandIndex = -1;
        highlightedTile = null;
        notifyListeners();
        if (!comp.isCompleted) {
          comp.complete({'type': type, 'tile': tile, 'kong': kong});
        }
      },
    );
    notifyListeners();
    return comp.future;
  }

  void onHumanTileTap(int tile, int index) {
    if (players.length != 4 || me < 0 || me >= 4) return;
    final meP = players[me];

    if (tile == kWildTile) {
      audio.playForbidden();
      showToast('✨「飛」为万能牌，禁止打出！');
      selectedHandIndex = (selectedHandIndex == index) ? -1 : index;
      highlightedTile = null;
      notifyListeners();
      return;
    }

    if (meP.forbiddenDiscard != null && tile == meP.forbiddenDiscard) {
      audio.playForbidden();
      showToast('⚠️ 吃牌禁打同张：本回合不能打出刚吃的【${tileName(tile)}】！');
      highlightedTile = tile;
      notifyListeners();
      return;
    }

    if (current != me || pendingTurn == null || pendingTurn!.isOpeningFourWilds) {
      audio.playTileClick();
      highlightedTile = (highlightedTile == tile) ? null : tile;
      notifyListeners();
      return;
    }

    if (selectedHandIndex == index) {
      // Double tap -> discard!
      pendingTurn!.onSubmit('discard', tile: tile);
    } else {
      audio.playTileClick();
      selectedHandIndex = index;
      highlightedTile = tile;
      notifyListeners();
    }
  }

  void onHumanTileDragDiscard(int tile) {
    if (players.length != 4 || me < 0 || me >= 4) return;
    if (current != me || pendingTurn == null || pendingTurn!.isOpeningFourWilds) return;
    if (tile == kWildTile) {
      audio.playForbidden();
      showToast('✨「飛」为万能牌，禁止打出！');
      return;
    }
    final meP = players[me];
    if (meP.forbiddenDiscard != null && tile == meP.forbiddenDiscard) {
      audio.playForbidden();
      showToast('⚠️ 吃牌禁打同张：本回合不能打出刚吃的【${tileName(tile)}】！');
      return;
    }
    pendingTurn!.onSubmit('discard', tile: tile);
  }

  void openChiChoices(List<ChiOption> opts) {
    chiChoiceOptions = opts;
    notifyListeners();
  }

  void openKongChoices(List<KongOption> kongs) {
    kongChoiceOptions = kongs;
    notifyListeners();
  }

  void closeChoicePopups() {
    chiChoiceOptions = null;
    kongChoiceOptions = null;
    notifyListeners();
  }

  void sendQuickChat(String type, String content) {
    showSpeechBubble(me, content);
    if (type == 'phrase') {
      audio.speakPhrase(content, me);
    } else {
      audio.playEmojiSound(content);
    }
    if (mode != GameMode.single && players.length == 4) {
      network.sendChat(type, content, players[me].name, me);
    }
  }

  /* ================= Bot Decision ================= */
  Map<String, dynamic> _botTurnDecision(PlayerState p, int seatIdx) {
    if (MahjongEngine.canWinHand(p.hand, p.melds.length)) {
      return {'type': 'tsumo'};
    }
    final ctx = _buildAIContext(seatIdx);
    final kongs = MahjongEngine.findKongs(p.hand, p.melds);
    if (kongs.isNotEmpty && wall.isNotEmpty) {
      final tingBefore = MahjongEngine.analyzeTing(p.hand, p.melds.length, ctx.visibleCounts);
      final k0 = kongs.first;
      if (tingBefore.isEmpty || k0.kind == 'added' || k0.tile >= 27) {
        return {'type': 'kong', 'kong': k0};
      }
    }
    var chosen = MahjongEngine.aiChooseDiscard(p.hand, p.melds.length, ctx);
    if (chosen == kWildTile) {
      final nonWild = p.hand.where((x) => x != kWildTile && x != p.forbiddenDiscard).toList();
      if (nonWild.isNotEmpty) {
        chosen = nonWild.first;
      } else {
        final anyNW = p.hand.where((x) => x != kWildTile).toList();
        if (anyNW.isNotEmpty) chosen = anyNW.first;
      }
    }
    return {'type': 'discard', 'tile': chosen};
  }

  /* ================= Round End & Scoring ================= */
  void endRoundWin(
    int winSeat,
    int loserSeat,
    bool zimo, {
    bool isOpening = false,
    bool isOpeningFourWilds = false,
    bool isAfterKong = false,
    bool isLastTile = false,
    int? winTileArg,
  }) {
    over = true;
    dealer = winSeat; // 谁胡谁坐庄
    winnerSeat = winSeat;
    isZimo = zimo;
    winTile = winTileArg ?? (zimo ? players[winSeat].lastDrawn : lastDiscard?.tile);
    _stopTurnTimer();
    pendingTurn = null;
    pendingClaim = null;
    chiChoiceOptions = null;
    kongChoiceOptions = null;
    turnPromptText = null;

    final wp = players[winSeat];
    final pat = MahjongEngine.analyzeWinPatterns(
      wp.hand,
      wp.melds,
      wp.flowers,
      isZimo: zimo,
      isOpening: isOpening,
      isOpeningFourWilds: isOpeningFourWilds,
      isAfterKong: isAfterKong,
      isLastTile: isLastTile,
      winTile: winTile,
    );
    winPatterns = pat;

    final deltas = [0, 0, 0, 0];
    final isTianhu = pat.primaryTitle.contains('天胡');

    if (zimo) {
      for (var i = 0; i < 4; i++) {
        if (i != winSeat) {
          deltas[i] = -4;
          deltas[winSeat] += 4;
        }
      }
      final sub = isTianhu ? '开局四飞天胡 · 三家各付 4 分' : '自摸胡 · 三家各付 4 分';
      triggerVfx('${pat.primaryTitle}！', sub, isTianhu ? 'tianhu' : 'zimo');
      if (isTianhu) {
        audio.playTianhu();
      } else {
        audio.playZimo();
      }
      audio.speakPattern(pat.voiceLabel, winSeat);
      showSpeechBubble(winSeat, '${pat.primaryTitle}！');
      showToast('🎉 ${wp.name} ${pat.primaryTitle}！下局坐庄');
    } else {
      deltas[loserSeat] -= 4;
      deltas[winSeat] += 4;
      for (var j = 0; j < 4; j++) {
        if (j != winSeat && j != loserSeat) {
          deltas[j] -= 2;
          deltas[winSeat] += 2;
        }
      }
      final loserName = players[loserSeat].name;
      triggerVfx('${pat.primaryTitle}！', '$loserName 点炮', 'hu');
      audio.playHu();
      audio.speakPattern(pat.voiceLabel, winSeat);
      showSpeechBubble(winSeat, '${pat.primaryTitle}！');
      showToast('🎉 ${wp.name} ${pat.primaryTitle}！由 $loserName 点炮，下局坐庄');
    }

    for (var s = 0; s < 4; s++) {
      scores[s] += deltas[s];
    }
    lastDeltas = deltas;
    history.add(HistoryEntry(round: round, label: '${wp.name} ${pat.primaryTitle}', deltas: deltas));

    _emitEvent(isTianhu ? 'tianhu' : (zimo ? 'zimo' : 'hu'), winSeat, {
      'title': pat.primaryTitle,
      'patterns': pat.toJson(),
    });
    notifyListeners();
    _scheduleSync();

    final capGen = gen;
    _settlementTimer?.cancel();
    _settlementTimer = Timer(const Duration(milliseconds: 1250), () {
      if (capGen == gen && over) {
        showSettlementDialog = true;
        notifyListeners();
      }
    });
  }

  void endRoundDraw() {
    over = true;
    winnerSeat = -1;
    isZimo = false;
    winTile = null;
    winPatterns = null;
    _stopTurnTimer();
    pendingTurn = null;
    pendingClaim = null;
    turnPromptText = null;
    triggerVfx('流 局', '庄家连庄', 'draw');
    showToast('牌墙已摸完，本局流局（庄家连庄）');
    notifyListeners();
    _scheduleSync();

    final capGen = gen;
    _settlementTimer?.cancel();
    _settlementTimer = Timer(const Duration(milliseconds: 1200), () {
      if (capGen == gen && over) {
        showSettlementDialog = true;
        notifyListeners();
      }
    });
  }

  /* ================= Timer & Ting ================= */
  void _startTurnTimer(int seat) {
    _stopTurnTimer();
    timerRemaining = turnTimeLimit;
    _turnTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      timerRemaining--;
      if (timerRemaining <= 0) {
        _stopTurnTimer();
        _onTimerExpire(seat);
      } else {
        if (timerRemaining <= 8 && seat == me) audio.playTick();
        notifyListeners();
      }
    });
  }

  void _stopTurnTimer() {
    _turnTimer?.cancel();
    _turnTimer = null;
  }

  void _onTimerExpire(int seat) {
    if (pendingTurn != null && seat == me && players.length == 4) {
      final pl = players[seat];
      if (pendingTurn!.isOpeningFourWilds) {
        pendingTurn!.onSubmit('tsumo');
        return;
      }
      final nonWild = pl.hand.where((x) => x != kWildTile).toList();
      if (nonWild.isEmpty && MahjongEngine.canWinHand(pl.hand, pl.melds.length)) {
        pendingTurn!.onSubmit('tsumo');
        return;
      }
      final d = MahjongEngine.aiChooseDiscard(pl.hand, pl.melds.length, _buildAIContext(seat));
      pendingTurn!.onSubmit('discard', tile: d);
    }
  }

  void _updateTingAssistant(PlayerState player) {
    tingMap = MahjongEngine.analyzeTing(player.hand, player.melds.length, _getVisibleTileCounts(me));
  }

  Map<int, int> _getVisibleTileCounts(int observerSeat) {
    final counts = <int, int>{};
    for (var i = 0; i < players.length; i++) {
      final pl = players[i];
      for (final d in pl.discards) {
        if (d.claimed) continue;
        counts[d.tile] = (counts[d.tile] ?? 0) + 1;
      }
      for (final m in pl.melds) {
        if (m.kind == 'concealed' && i != observerSeat) continue;
        for (final t in m.tiles) {
          counts[t] = (counts[t] ?? 0) + 1;
        }
      }
      if (i == observerSeat) {
        for (final t in pl.hand) {
          counts[t] = (counts[t] ?? 0) + 1;
        }
      }
    }
    return counts;
  }

  AIContext _buildAIContext(int seat) {
    final discardedSet = <int, int>{};
    var maxOppMelds = 0;
    for (var i = 0; i < players.length; i++) {
      final pl = players[i];
      for (final d in pl.discards) {
        discardedSet[d.tile] = (discardedSet[d.tile] ?? 0) + 1;
      }
      if (i != seat && pl.melds.length > maxOppMelds) maxOppMelds = pl.melds.length;
    }
    return AIContext(
      visibleCounts: _getVisibleTileCounts(seat),
      discardedSet: discardedSet,
      wallRemaining: wall.length,
      maxOpponentMelds: maxOppMelds,
      forbiddenDiscard: seat < players.length ? players[seat].forbiddenDiscard : null,
    );
  }

  /* ================= Online Multiplayer (100% Web Cross-Play Compatible) ================= */
  Future<void> createOnlineRoom() async {
    final code = NetworkService.genRoomCode();
    final name = getOrAssignName();
    await _connectOnlineRoom(code, asHost: true, name: name);
  }

  Future<void> joinOnlineRoom(String rawCode) async {
    final code = rawCode.toUpperCase().trim();
    if (code.length != 4) {
      showToast('请输入正确的4位房号');
      return;
    }
    final name = getOrAssignName();
    await _connectOnlineRoom(code, asHost: false, name: name);
  }

  Future<void> _connectOnlineRoom(String roomCode, {required bool asHost, required String name}) async {
    showToast('正在连接房间 $roomCode ...');
    _guestLastEventSeq = 0;
    _guestLastTurnWid = -1;
    _guestLastClaimWid = -1;
    await audio.startBGM();

    await network.connect(
      roomCode,
      asHost: asHost,
      name: name,
      callbacks: NetworkCallbacks(
        onConnected: (isHostNow, code) {
          mode = isHostNow ? GameMode.host : GameMode.guest;
          me = isHostNow ? 0 : -1;
          view = 0;
          inGame = true;
          showLobbyDialog = true;
          reconnectBanner = null;
          showToast('已进入房间 $code');
          notifyListeners();
        },
        onChannelConnected: () {
          reconnectBanner = null;
          notifyListeners();
        },
        onChannelDisconnected: () {
          reconnectBanner = '⚠️ 网络连接中断，正在自动重连...';
          notifyListeners();
        },
        onHostTemporaryGone: (sec) {
          reconnectBanner = '⏳ 房主暂时掉线，保留席位等待重连 (${sec}s)...';
          notifyListeners();
        },
        onHostRestored: () {
          reconnectBanner = null;
          showToast('🟢 房主已重新连回，对局继续！');
          notifyListeners();
        },
        onHostGone: () {
          showToast('房主已离开，房间已关闭');
          leaveOnlineRoom();
        },
        onLobbyUpdate: (seatsList, started) {
          lobbySeats = List<LobbySeatInfo?>.from(seatsList);
          lobbyStarted = started;
          notifyListeners();
        },
        onSeatAssigned: (seat) {
          me = seat;
          view = seat;
          showToast('分配到座位：${seat + 1}号位');
          notifyListeners();
        },
        onStateReceived: _onGuestStateReceived,
        onHandReceived: _onGuestHandReceived,
        onGuestTurn: _onGuestTurnReceived,
        onGuestClaim: _onGuestClaimReceived,
        onGuestAction: _onHostGuestAction,
        onGuestClaimAnswer: _onHostGuestClaimAnswer,
        onGuestBye: (p) {
          if (mode == GameMode.host && players.length == 4) {
            final seat = _seatOfClient(p['from'] as String?);
            if (seat >= 0) {
              players[seat].ctrl = 'bot';
              showToast('${players[seat].name} 离线，转由机器人代打');
              notifyListeners();
              _scheduleSync();
            }
          }
        },
        onPlayerOnlineChange: (seat, online, pName) {
          if (mode == GameMode.host && seat < players.length) {
            players[seat].online = online;
            showToast('$pName${online ? " 回来了" : " 暂时掉线"}');
            notifyListeners();
            _scheduleSync();
          }
        },
        onGuestRejoin: (rejoinName, cid) {
          for (var i = 1; i < players.length; i++) {
            final pl = players[i];
            if (pl.clientId == cid || pl.name == rejoinName) {
              pl.clientId = cid;
              pl.online = true;
              pl.ctrl = 'remote';
              if (network.seats[i] != null) {
                network.seats[i] = LobbySeatInfo(clientId: cid, name: pl.name, online: true, ready: true);
              }
              showToast('${pl.name} 成功重新连回对局！');
              _doSync();
              final pd = _hostPending[i];
              if (pd != null) {
                pd.payload['to'] = cid;
                network.send(pd.type == 'discard' ? 'turn' : 'claim', pd.payload);
              }
              notifyListeners();
              return i;
            }
          }
          return -1;
        },
        onChatReceived: (msg) {
          final s = (msg['seat'] as num?)?.toInt() ?? 0;
          final c = (msg['content'] as String?) ?? '';
          showSpeechBubble(s, c);
          if (msg['type'] == 'phrase') {
            audio.speakPhrase(c, s);
          } else {
            audio.playEmojiSound(c);
          }
        },
        onGameStarted: () {
          _guestLastTurnWid = -1;
          _guestLastClaimWid = -1;
          showLobbyDialog = false;
          showSettlementDialog = false;
          showToast('全员已就绪，游戏开始！');
          notifyListeners();
        },
        onError: showToast,
        onToast: showToast,
      ),
    );
  }

  void hostStartOnlineGame() {
    if (mode != GameMode.host) return;
    final guests = lobbySeats.skip(1).whereType<LobbySeatInfo>().toList();
    if (guests.any((g) => !g.ready)) {
      audio.playButton();
      showToast('尚有玩家未准备，请等待全员准备！');
      return;
    }
    audio.playButton();
    showLobbyDialog = false;
    network.broadcastStartGame();
    startNewGame(resetScores: round == 1 && history.isEmpty);
  }

  void toggleMyReady() {
    audio.playButton();
    network.setMyReady(!network.myReady);
    notifyListeners();
  }

  Future<void> leaveOnlineRoom() async {
    _clearHostPending();
    _stopTurnTimer();
    gen++;
    await network.leave();
    mode = GameMode.single;
    me = 0;
    view = 0;
    showLobbyDialog = false;
    inGame = false;
    reconnectBanner = null;
    showToast('已退出房间');
    notifyListeners();
  }

  int _seatOfClient(String? cid) {
    if (cid == null) return -1;
    for (var i = 0; i < players.length; i++) {
      if (players[i].clientId == cid) return i;
    }
    return -1;
  }

  void _clearHostPending([int? seat]) {
    if (seat != null) {
      _hostPending.remove(seat)?.dispose();
    } else {
      for (final w in _hostPending.values) {
        w.dispose();
      }
      _hostPending.clear();
    }
  }

  Future<Map<String, dynamic>> _remoteOpeningTianhuWait(int seat) {
    final p = players[seat];
    if (p.clientId == null) return Future.value({'type': 'tsumo'});
    final comp = Completer<dynamic>();
    final wid = ++_hostWaitSeq;
    final payload = {'to': p.clientId, 'wid': wid, 'canTsumo': true, 'isOpeningFourWilds': true, 'kongs': []};
    final wait = _RemoteWait(type: 'discard', wid: wid, payload: payload, completer: comp);
    wait.timeoutTimer = Timer(const Duration(seconds: 25), () {
      if (_hostPending[seat] == wait) {
        _clearHostPending(seat);
        if (!comp.isCompleted) comp.complete({'type': 'tsumo'});
      }
    });
    _hostPending[seat] = wait;
    network.send('turn', payload);
    network.send('hand', {'to': p.clientId, 'hand': p.hand, 'lastDrawn': null});
    return comp.future.then((v) => Map<String, dynamic>.from(v as Map));
  }

  Future<Map<String, dynamic>> _remoteDiscardWait(int seat, {required bool isOpening}) {
    final p = players[seat];
    if (p.clientId == null) return Future.value(_botTurnDecision(p, seat));
    final comp = Completer<dynamic>();
    final wid = ++_hostWaitSeq;
    final kongs = wall.isNotEmpty ? MahjongEngine.findKongs(p.hand, p.melds) : <KongOption>[];
    final payload = {
      'to': p.clientId,
      'wid': wid,
      'canTsumo': MahjongEngine.canWinHand(p.hand, p.melds.length),
      'isOpeningFourWilds': isOpening && MahjongEngine.hasFourWilds(p.hand),
      'kongs': kongs.map((k) => k.toJson()).toList(),
    };
    final wait = _RemoteWait(type: 'discard', wid: wid, payload: payload, completer: comp);
    wait.timeoutTimer = Timer(Duration(seconds: p.online ? 65 : 8), () {
      if (_hostPending[seat] == wait) {
        _clearHostPending(seat);
        showToast('${p.name} 超时，由机器人代打出牌');
        if (!comp.isCompleted) comp.complete(_botTurnDecision(p, seat));
      }
    });
    wait.resendTimer = Timer.periodic(const Duration(milliseconds: 3500), (_) {
      if (_hostPending[seat] != wait) return;
      network.send('turn', payload);
      if (p.clientId != null) {
        network.send('hand', {'to': p.clientId, 'hand': p.hand, 'lastDrawn': p.lastDrawn});
      }
    });
    _hostPending[seat] = wait;
    network.send('turn', payload);
    network.send('hand', {'to': p.clientId, 'hand': p.hand, 'lastDrawn': p.lastDrawn});
    return comp.future.then((v) => Map<String, dynamic>.from(v as Map));
  }

  Future<ClaimDecision> _remoteClaimWait(int seat, ClaimOptions options) {
    final p = players[seat];
    if (p.clientId == null) return Future.value(const ClaimDecision(act: 'pass'));
    final comp = Completer<dynamic>();
    final wid = ++_hostWaitSeq;
    final payload = {
      'to': p.clientId,
      'wid': wid,
      'canHu': options.canHu,
      'canGang': options.canGang,
      'canPeng': options.canPeng,
      'pengUsesWild': options.pengUsesWild,
      'pengOpts': options.pengOpts.map((e) => e.toJson()).toList(),
      'canChi': options.canChi,
      'chiOnlyWild': options.chiOnlyWild,
      'chiOpts': options.chiOpts.map((e) => e.toJson()).toList(),
      'tile': options.tile,
    };
    final wait = _RemoteWait(type: 'claim', wid: wid, payload: payload, completer: comp);
    wait.timeoutTimer = Timer(Duration(seconds: p.online ? 25 : 6), () {
      if (_hostPending[seat] == wait) {
        _clearHostPending(seat);
        if (!comp.isCompleted) comp.complete(ClaimDecision(act: 'pass', couldHu: options.canHu));
      }
    });
    wait.resendTimer = Timer.periodic(const Duration(milliseconds: 3500), (_) {
      if (_hostPending[seat] == wait) network.send('claim', payload);
    });
    _hostPending[seat] = wait;
    network.send('claim', payload);
    return comp.future.then((v) => v as ClaimDecision);
  }

  void _onHostGuestAction(Map<String, dynamic> p) {
    if (mode != GameMode.host) return;
    final seat = _seatOfClient(p['from'] as String?);
    if (seat < 0) return;
    final pd = _hostPending[seat];
    if (pd == null || pd.type != 'discard') return;

    final pl = players[seat];
    final act = Map<String, dynamic>.from(p['act'] as Map? ?? {});
    Map<String, dynamic>? out;

    if ((act['type'] == 'tsumo' || act['type'] == 'hu') &&
        (MahjongEngine.canWinHand(pl.hand, pl.melds.length) || MahjongEngine.hasFourWilds(pl.hand))) {
      out = {'type': 'tsumo'};
    } else if (act['type'] == 'pass' && pd.payload['isOpeningFourWilds'] == true) {
      out = {'type': 'pass'};
    } else if (act['type'] == 'kong' && act['kong'] is Map) {
      out = {'type': 'kong', 'kong': KongOption.fromJson(Map<String, dynamic>.from(act['kong'] as Map))};
    } else if (act['type'] == 'discard' && act['tile'] is num) {
      final dt = (act['tile'] as num).toInt();
      if (dt != kWildTile && pl.hand.contains(dt)) {
        final isForb = pl.forbiddenDiscard != null && dt == pl.forbiddenDiscard;
        final hasAlt = pl.hand.any((x) => x != kWildTile && x != pl.forbiddenDiscard);
        if (!isForb || !hasAlt) {
          out = {'type': 'discard', 'tile': dt};
        }
      }
    }

    if (out != null) {
      _clearHostPending(seat);
      if (!pd.completer.isCompleted) pd.completer.complete(out);
    }
  }

  void _onHostGuestClaimAnswer(Map<String, dynamic> p) {
    if (mode != GameMode.host) return;
    final seat = _seatOfClient(p['from'] as String?);
    if (seat < 0) return;
    final pd = _hostPending[seat];
    if (pd == null || pd.type != 'claim') return;
    final act = (p['act'] as String?) ?? 'pass';
    final claimTile = (pd.payload['tile'] as num?)?.toInt() ?? 0;
    dynamic meldObj = p['meld'];
    if (act == 'chi' && meldObj != null) {
      meldObj = ChiOption.fromJson(meldObj, claimTile);
    } else if (act == 'peng' && meldObj is Map) {
      meldObj = PengOption.fromJson(Map<String, dynamic>.from(meldObj), claimTile);
    }
    _clearHostPending(seat);
    if (!pd.completer.isCompleted) {
      pd.completer.complete(ClaimDecision(act: act, meld: meldObj, couldHu: p['couldHu'] == true));
    }
  }

  void _scheduleSync() {
    if (mode != GameMode.host || _syncTimer != null) return;
    _syncTimer = Timer(const Duration(milliseconds: 60), () {
      _syncTimer = null;
      _doSync();
    });
  }

  void _doSync() {
    if (mode != GameMode.host || players.length != 4) return;
    final snap = {
      'round': round,
      'dealer': dealer,
      'current': current,
      'wallCount': wall.length,
      'over': over,
      'isZimo': isZimo,
      'winnerSeat': winnerSeat,
      'winTile': winTile,
      'winPatterns': winPatterns?.toJson(),
      'lastEvent': _lastEvent,
      'scores': scores,
      'lastDeltas': lastDeltas,
      'history': history.map((h) => h.toJson()).toList(),
      'lastDiscard': lastDiscard != null ? {'seat': lastDiscard!.seat, 'tile': lastDiscard!.tile} : null,
      'players': players
          .map((p) => {
                'name': p.name,
                'ctrl': p.ctrl,
                'online': p.online,
                'av': p.av,
                'handCount': p.hand.length,
                'melds': p.melds.map((m) => m.toJson()).toList(),
                'flowers': p.flowers,
                'flowerKong': p.flowerKong,
                'discards': p.discards.map((d) => d.toWireJson()).toList(),
                'guoshui': p.guoshui,
                'forbiddenDiscard': p.forbiddenDiscard,
              })
          .toList(),
      'reveal': over ? players.map((p) => p.hand).toList() : null,
    };
    network.send('state', snap);
    for (final pl in players) {
      if (pl.ctrl == 'remote' && pl.clientId != null) {
        network.send('hand', {'to': pl.clientId, 'hand': pl.hand, 'lastDrawn': pl.lastDrawn});
      }
    }
  }

  void _onGuestStateReceived(Map<String, dynamic> snap) {
    if (mode != GameMode.guest) return;
    round = (snap['round'] as num?)?.toInt() ?? 1;
    dealer = (snap['dealer'] as num?)?.toInt() ?? 0;
    current = (snap['current'] as num?)?.toInt() ?? -1;
    over = snap['over'] == true;
    isZimo = snap['isZimo'] == true;
    winnerSeat = (snap['winnerSeat'] as num?)?.toInt() ?? -1;
    winTile = snap['winTile'] != null ? (snap['winTile'] as num).toInt() : null;
    winPatterns = snap['winPatterns'] is Map
        ? WinPatternResult.fromJson(Map<String, dynamic>.from(snap['winPatterns'] as Map))
        : null;
    scores = (snap['scores'] as List? ?? [0, 0, 0, 0]).map((e) => (e as num).toInt()).toList();
    lastDeltas = snap['lastDeltas'] != null
        ? (snap['lastDeltas'] as List).map((e) => (e as num).toInt()).toList()
        : null;
    history = (snap['history'] as List? ?? [])
        .map((e) => HistoryEntry.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
    final ld = snap['lastDiscard'] as Map?;
    lastDiscard = ld != null
        ? (seat: (ld['seat'] as num).toInt(), tile: (ld['tile'] as num).toInt())
        : null;
    wall = List<int>.filled((snap['wallCount'] as num?)?.toInt() ?? 0, 0);

    final reveal = snap['reveal'] as List?;
    final rawPlayers = snap['players'] as List? ?? [];
    players = List.generate(rawPlayers.length, (idx) {
      final sp = Map<String, dynamic>.from(rawPlayers[idx] as Map);
      List<int> hand;
      if (reveal != null && idx < reveal.length) {
        hand = (reveal[idx] as List).map((e) => (e as num).toInt()).toList();
      } else if (idx == me) {
        hand = List<int>.from(_guestMyHand);
      } else {
        hand = List<int>.filled((sp['handCount'] as num?)?.toInt() ?? 0, 0);
      }
      return PlayerState(
        name: (sp['name'] as String?) ?? '玩家',
        ctrl: idx == me ? 'local' : ((sp['ctrl'] as String?) == 'bot' ? 'bot' : 'remote'),
        online: sp['online'] != false,
        av: (sp['av'] as String?) ?? '雀',
        hand: hand,
        melds: (sp['melds'] as List? ?? [])
            .map((e) => Meld.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList(),
        flowers: (sp['flowers'] as List? ?? []).map((e) => (e as num).toInt()).toList(),
        flowerKong: (sp['flowerKong'] as List? ?? [false, false]).map((e) => e == true).toList(),
        discards: (sp['discards'] as List? ?? []).map(DiscardEntry.fromWireJson).toList(),
        guoshui: sp['guoshui'] == true,
        forbiddenDiscard: idx == me && sp['forbiddenDiscard'] != null
            ? (sp['forbiddenDiscard'] as num).toInt()
            : null,
        lastDrawn: idx == me ? _guestMyDrawn : null,
      );
    });

    // Replay synchronized audio & VFX events on Guest
    final ev = snap['lastEvent'] as Map?;
    if (ev != null) {
      final seq = (ev['seq'] as num?)?.toInt() ?? 0;
      if (seq > _guestLastEventSeq) {
        _guestLastEventSeq = seq;
        final evType = ev['type'] as String? ?? '';
        final evSeat = (ev['seat'] as num?)?.toInt() ?? 0;
        if (evType == 'discard' && ev['tile'] is num) {
          final dt = (ev['tile'] as num).toInt();
          audio.playTileDrop();
          audio.speakTile(dt, evSeat);
          showSpeechBubble(evSeat, tileName(dt));
        } else if (evType == 'peng') {
          triggerVfx('碰', (ev['sub'] as String?) ?? '', 'peng');
          audio.playPeng();
          audio.speakAction('碰', evSeat);
          showSpeechBubble(evSeat, '碰！');
        } else if (evType == 'chi') {
          triggerVfx('吃', (ev['sub'] as String?) ?? '', 'chi');
          audio.playChi();
          audio.speakAction('吃', evSeat);
          showSpeechBubble(evSeat, '吃！');
        } else if (evType == 'gang' || evType == 'flower') {
          triggerVfx((ev['title'] as String?) ?? '杠', (ev['sub'] as String?) ?? '', 'gang');
          audio.playGang();
          audio.speakAction(evType == 'flower' ? '花杠' : '杠', evSeat);
          showSpeechBubble(evSeat, '${ev['sub'] ?? "杠"}！');
        }
      }
    }

    _startTurnTimer(current);
    if (players.length == 4 && !over && showLobbyDialog) {
      showLobbyDialog = false;
    }
    if (over && !showSettlementDialog) {
      if (winnerSeat >= 0) {
        final pat = winPatterns ?? WinPatternResult(primaryTitle: isZimo ? '自摸胡' : '胡牌', badges: const [], voiceLabel: isZimo ? '自摸！' : '胡牌！');
        final isTianhu = pat.primaryTitle.contains('天胡');
        triggerVfx('${pat.primaryTitle}！', isZimo ? '三家各付 4 分' : '点炮胡', isTianhu ? 'tianhu' : (isZimo ? 'zimo' : 'hu'));
        if (isTianhu) {
          audio.playTianhu();
        } else if (isZimo) {
          audio.playZimo();
        } else {
          audio.playHu();
        }
        audio.speakPattern(pat.voiceLabel, winnerSeat);
      }
      showSettlementDialog = true;
    }
    notifyListeners();
  }

  void _onGuestHandReceived(List<int> hand, int? lastDrawn) {
    _guestMyHand = List<int>.from(hand);
    _guestMyDrawn = lastDrawn;
    if (me >= 0 && me < players.length) {
      players[me].hand = List<int>.from(_guestMyHand);
      players[me].lastDrawn = _guestMyDrawn;
      notifyListeners();
    }
  }

  void _onGuestTurnReceived(Map<String, dynamic> payload) {
    if (mode != GameMode.guest || me < 0 || me >= players.length) return;
    final wid = (payload['wid'] as num?)?.toInt();
    if (wid != null && wid == _guestLastTurnWid) return;
    if (wid != null) _guestLastTurnWid = wid;

    final meP = players[me];
    final isOpen4W = payload['isOpeningFourWilds'] == true;
    final canTsumo = payload['canTsumo'] == true;
    final kongs = (payload['kongs'] as List? ?? [])
        .map((e) => KongOption.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();

    if (!isOpen4W) _updateTingAssistant(meP);

    turnPromptText = isOpen4W
        ? '✨ 奇迹起手！您手握 4 张「飛」万能牌，可直接【四飞天胡】！'
        : (canTsumo || kongs.isNotEmpty)
            ? null
            : (meP.forbiddenDiscard != null
                ? '🔔 吃牌成功！请打出一张手牌（禁打【${tileName(meP.forbiddenDiscard!)}】）'
                : '🔔 轮到您出牌，点击或上滑手牌即可出牌');

    pendingTurn = PendingHumanTurn(
      canHu: canTsumo,
      huLabel: isOpen4W ? '四飞天胡！' : '自摸',
      isOpeningFourWilds: isOpen4W,
      kongs: kongs,
      onSubmit: (type, {tile, kong}) {
        pendingTurn = null;
        kongChoiceOptions = null;
        turnPromptText = null;
        selectedHandIndex = -1;
        highlightedTile = null;
        notifyListeners();
        network.send('action', {
          'from': network.myId,
          'act': {
            'type': type,
            if (tile != null) 'tile': tile,
            if (kong != null) 'kong': kong.toJson(),
          },
        });
      },
    );
    notifyListeners();
  }

  void _onGuestClaimReceived(Map<String, dynamic> payload) {
    if (mode != GameMode.guest || me < 0 || me >= players.length) return;
    final wid = (payload['wid'] as num?)?.toInt();
    if (wid != null && wid == _guestLastClaimWid) return;
    if (wid != null) _guestLastClaimWid = wid;

    final claimTile = (payload['tile'] as num).toInt();
    final pengOpts = payload['pengOpts'] is List
        ? (payload['pengOpts'] as List)
            .map((e) => PengOption.fromJson(Map<String, dynamic>.from(e as Map), claimTile))
            .toList()
        : MahjongEngine.findPengOptions(players[me].hand, claimTile);
    final chiOpts = payload['chiOpts'] is List
        ? (payload['chiOpts'] as List).map((e) => ChiOption.fromJson(e, claimTile)).toList()
        : MahjongEngine.findChiOptions(players[me].hand, claimTile);

    pendingClaim = PendingHumanClaim(
      options: ClaimOptions(
        canHu: payload['canHu'] == true,
        canGang: payload['canGang'] == true,
        canPeng: payload['canPeng'] == true,
        pengUsesWild: payload['pengUsesWild'] == true || (pengOpts.isNotEmpty && pengOpts.first.usesWild),
        pengOpts: pengOpts,
        canChi: payload['canChi'] == true,
        chiOnlyWild: payload['chiOnlyWild'] == true || (chiOpts.isNotEmpty && chiOpts.every((o) => o.usesWild)),
        chiOpts: chiOpts,
        tile: claimTile,
        from: -1,
      ),
      onSubmit: (act, {meld}) {
        pendingClaim = null;
        chiChoiceOptions = null;
        notifyListeners();
        dynamic wireMeld;
        if (meld is ChiOption) {
          wireMeld = meld.toJson();
        } else if (meld is PengOption) {
          wireMeld = meld.toJson();
        }
        network.send('claim-answer', {
          'from': network.myId,
          'act': act,
          if (wireMeld != null) 'meld': wireMeld,
          'couldHu': payload['canHu'] == true,
        });
      },
    );
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _stopTurnTimer();
    _settlementTimer?.cancel();
    _vfxClearTimer?.cancel();
    _toastTimer?.cancel();
    _syncTimer?.cancel();
    for (final t in _bubbleTimers.values) {
      t.cancel();
    }
    _clearHostPending();
    network.leave();
    super.dispose();
  }
}
