/// Mahjong Master Native Dart Rules Engine (v4.0.0)
/// Exact DP Hu Detection (including 8/9+飞, Seven Pairs, Thirteen Orphans, Opening 四飞天胡),
/// Wild Chi & Wild Peng combinations, 4-Real-Tile Kongs, Winning Pattern Analyzer,
/// Ting Assistant, and Master AI heuristics.
library;

import 'dart:math' as math;

const int kWildTile = 34;
const List<String> kHonors = ['东', '南', '西', '北', '中', '发', '白'];
const List<String> kFlowerNames = ['春', '夏', '秋', '冬', '梅', '兰', '竹', '菊'];
const List<String> kWinds = ['东', '南', '西', '北'];
const List<String> kBotNames = ['雀神阿强', '千王小美', '稳健老王'];
const List<String> kCnNum = ['一', '二', '三', '四', '五', '六', '七', '八', '九'];
const List<int> kYaojiu = [0, 8, 9, 17, 18, 26, 27, 28, 29, 30, 31, 32, 33];
const Set<int> kYaojiuSet = {0, 8, 9, 17, 18, 26, 27, 28, 29, 30, 31, 32, 33};

bool isFlower(int t) => t >= 35 && t <= 42;
bool isWild(int t) => t == kWildTile;
bool isHonor(int t) => t >= 27 && t <= 33;
bool isSuit(int t) => t >= 0 && t < 27;

String tileName(int t) {
  if (t == kWildTile) return '飞';
  if (isFlower(t)) return kFlowerNames[t - 35];
  if (t >= 0 && t < 9) return '${kCnNum[t]}万';
  if (t >= 9 && t < 18) return '${kCnNum[t - 9]}条';
  if (t >= 18 && t < 27) return '${kCnNum[t - 18]}筒';
  if (t >= 27 && t <= 33) return kHonors[t - 27];
  return '?';
}

String tileShortName(int t) {
  if (t == kWildTile) return '飞';
  if (isFlower(t)) return kFlowerNames[t - 35];
  if (t >= 0 && t < 9) return '${t + 1}万';
  if (t >= 9 && t < 18) return '${t - 8}条';
  if (t >= 18 && t < 27) return '${t - 17}筒';
  if (t >= 27 && t <= 33) return kHonors[t - 27];
  return '?';
}

String tileSpokenName(int t) {
  const spoken = [
    '一万', '二万', '三万', '四万', '五万', '六万', '七万', '八万', '九万',
    '一条', '二条', '三条', '四条', '五条', '六条', '七条', '八条', '九条',
    '一筒', '二筒', '三筒', '四筒', '五筒', '六筒', '七筒', '八筒', '九筒',
    '东风', '南风', '西风', '北风', '红中', '发财', '白板',
    '飞牌',
    '春', '夏', '秋', '冬', '梅', '兰', '竹', '菊',
  ];
  if (t >= 0 && t < spoken.length) return spoken[t];
  return '';
}

class Meld {
  String kind; // 'chi' | 'pon' | 'kong' | 'concealed'
  final List<int> tiles;
  final List<int>? seq;
  final bool usesWild;
  final int? wildAs;
  final int? from;
  bool isNew;

  Meld({
    required this.kind,
    required this.tiles,
    this.seq,
    this.usesWild = false,
    this.wildAs,
    this.from,
    this.isNew = false,
  });

  Map<String, dynamic> toJson() => {
        'kind': kind,
        'tiles': tiles,
        if (seq != null) 'seq': seq,
        'usesWild': usesWild,
        if (wildAs != null) 'wildAs': wildAs,
        if (from != null) 'from': from,
      };

  factory Meld.fromJson(Map<String, dynamic> j) {
    final rawTiles = (j['tiles'] as List? ?? []).map((e) => (e as num).toInt()).toList();
    final rawSeq = j['seq'] != null
        ? (j['seq'] as List).map((e) => (e as num).toInt()).toList()
        : null;
    return Meld(
      kind: (j['kind'] as String?) ?? 'pon',
      tiles: rawTiles,
      seq: rawSeq,
      usesWild: j['usesWild'] == true || rawTiles.contains(kWildTile),
      wildAs: j['wildAs'] != null ? (j['wildAs'] as num).toInt() : null,
      from: j['from'] != null ? (j['from'] as num).toInt() : null,
    );
  }
}

class DiscardEntry {
  final int tile;
  final bool claimed;
  final String? claimType; // 'peng' | 'chi' | 'gang'
  final int? by;

  const DiscardEntry({
    required this.tile,
    this.claimed = false,
    this.claimType,
    this.by,
  });

  dynamic toWireJson() {
    if (!claimed) return tile;
    return {
      'tile': tile,
      'claimed': true,
      if (claimType != null) 'claimType': claimType,
      if (by != null) 'by': by,
    };
  }

  factory DiscardEntry.fromWireJson(dynamic raw) {
    if (raw is num) {
      return DiscardEntry(tile: raw.toInt());
    }
    if (raw is Map) {
      return DiscardEntry(
        tile: (raw['tile'] as num).toInt(),
        claimed: raw['claimed'] == true,
        claimType: raw['claimType'] as String?,
        by: raw['by'] != null ? (raw['by'] as num).toInt() : null,
      );
    }
    return const DiscardEntry(tile: 0);
  }
}

class ChiOption {
  final List<int> tiles;
  final List<int> seq;
  final List<int> remove;
  final bool usesWild;
  final int? wildAs;
  final int claimTile;

  const ChiOption({
    required this.tiles,
    required this.seq,
    required this.remove,
    required this.usesWild,
    required this.wildAs,
    required this.claimTile,
  });

  Map<String, dynamic> toJson() => {
        'tiles': tiles,
        'seq': seq,
        'remove': remove,
        'usesWild': usesWild,
        'wildAs': wildAs,
        'claimTile': claimTile,
      };

  factory ChiOption.fromJson(dynamic raw, int fallbackClaimTile) {
    if (raw is List) {
      final t = raw.map((e) => (e as num).toInt()).toList();
      final rem = List<int>.from(t);
      final idx = rem.indexOf(fallbackClaimTile);
      if (idx >= 0) rem.removeAt(idx);
      return ChiOption(
        tiles: t,
        seq: t,
        remove: rem,
        usesWild: t.contains(kWildTile),
        wildAs: null,
        claimTile: fallbackClaimTile,
      );
    }
    final m = Map<String, dynamic>.from(raw as Map);
    final tiles = (m['tiles'] as List).map((e) => (e as num).toInt()).toList();
    final seq = m['seq'] != null
        ? (m['seq'] as List).map((e) => (e as num).toInt()).toList()
        : List<int>.from(tiles);
    final rem = (m['remove'] as List).map((e) => (e as num).toInt()).toList();
    return ChiOption(
      tiles: tiles,
      seq: seq,
      remove: rem,
      usesWild: m['usesWild'] == true,
      wildAs: m['wildAs'] != null ? (m['wildAs'] as num).toInt() : null,
      claimTile: m['claimTile'] != null
          ? (m['claimTile'] as num).toInt()
          : fallbackClaimTile,
    );
  }
}

class PengOption {
  final List<int> tiles;
  final List<int> remove;
  final bool usesWild;
  final int? wildAs;
  final int claimTile;

  const PengOption({
    required this.tiles,
    required this.remove,
    required this.usesWild,
    required this.wildAs,
    required this.claimTile,
  });

  Map<String, dynamic> toJson() => {
        'tiles': tiles,
        'remove': remove,
        'usesWild': usesWild,
        'wildAs': wildAs,
        'claimTile': claimTile,
      };

  factory PengOption.fromJson(Map<String, dynamic> m, [int fallbackClaimTile = 0]) => PengOption(
        tiles: (m['tiles'] as List? ?? []).map((e) => (e as num).toInt()).toList(),
        remove: (m['remove'] as List? ?? []).map((e) => (e as num).toInt()).toList(),
        usesWild: m['usesWild'] == true,
        wildAs: m['wildAs'] != null ? (m['wildAs'] as num).toInt() : null,
        claimTile: m['claimTile'] != null ? (m['claimTile'] as num).toInt() : fallbackClaimTile,
      );
}

class KongOption {
  final String kind; // 'concealed' | 'added'
  final int tile;

  const KongOption({required this.kind, required this.tile});

  Map<String, dynamic> toJson() => {'kind': kind, 'tile': tile};

  factory KongOption.fromJson(Map<String, dynamic> m) => KongOption(
        kind: (m['kind'] as String?) ?? 'concealed',
        tile: (m['tile'] as num).toInt(),
      );
}

class TingWait {
  final int tile;
  final int remaining;
  final String name;

  const TingWait({
    required this.tile,
    required this.remaining,
    required this.name,
  });
}

class WinPatternResult {
  final String primaryTitle;
  final List<String> badges;
  final String voiceLabel;

  const WinPatternResult({
    required this.primaryTitle,
    required this.badges,
    required this.voiceLabel,
  });

  Map<String, dynamic> toJson() => {
        'primaryTitle': primaryTitle,
        'badges': badges,
        'voiceLabel': voiceLabel,
      };

  factory WinPatternResult.fromJson(Map<String, dynamic> j) => WinPatternResult(
        primaryTitle: (j['primaryTitle'] as String?) ?? '胡牌',
        badges: (j['badges'] as List? ?? []).map((e) => e.toString()).toList(),
        voiceLabel: (j['voiceLabel'] as String?) ?? '胡牌！',
      );
}

class ClaimOptions {
  final bool canHu;
  final bool canGang;
  final bool canPeng;
  final bool pengUsesWild;
  final List<PengOption> pengOpts;
  final bool canChi;
  final bool chiOnlyWild;
  final List<ChiOption> chiOpts;
  final int tile;
  final int from;

  const ClaimOptions({
    required this.canHu,
    required this.canGang,
    required this.canPeng,
    required this.pengUsesWild,
    required this.pengOpts,
    required this.canChi,
    required this.chiOnlyWild,
    required this.chiOpts,
    required this.tile,
    required this.from,
  });
}

class ClaimDecision {
  final String act; // 'hu' | 'gang' | 'peng' | 'chi' | 'pass'
  final dynamic meld; // ChiOption | PengOption | null
  final bool couldHu;

  const ClaimDecision({
    required this.act,
    this.meld,
    this.couldHu = false,
  });
}

class AIContext {
  final Map<int, int> visibleCounts;
  final Map<int, int> discardedSet;
  final int wallRemaining;
  final int maxOpponentMelds;
  final int? forbiddenDiscard;

  const AIContext({
    this.visibleCounts = const {},
    this.discardedSet = const {},
    this.wallRemaining = 70,
    this.maxOpponentMelds = 0,
    this.forbiddenDiscard,
  });
}

class CountsResult {
  final List<int> c;
  final int w;
  const CountsResult(this.c, this.w);
}

class MahjongEngine {
  MahjongEngine._();

  static final Map<int, int> _suitMeldMemo = {};

  static CountsResult countsOf(List<int> hand) {
    final c = List<int>.filled(34, 0);
    var w = 0;
    for (final t in hand) {
      if (t == kWildTile) {
        w++;
      } else if (t >= 0 && t < 34) {
        c[t]++;
      }
    }
    return CountsResult(c, w);
  }

  static bool hasFourWilds(List<int> hand) => countsOf(hand).w >= 4;

  /// Exact memoized DP: minimum wilds needed to partition a 9-tile suit array into valid melds.
  /// Handles EVERY wild placement including 8+9+飞 -> [7(飞), 8, 9]!
  static int _minWildsForSuitArr(List<int> s) {
    var key = 0;
    for (var k = 0; k < 9; k++) {
      key = key * 5 + s[k];
    }
    if (key == 0) return 0;
    final cached = _suitMeldMemo[key];
    if (cached != null) return cached;

    var i = 0;
    while (i < 9 && s[i] == 0) {
      i++;
    }
    var best = 99;

    // 1. Triplet anchored at i
    if (s[i] >= 3) {
      s[i] -= 3;
      final r3 = _minWildsForSuitArr(s);
      if (r3 < best) best = r3;
      s[i] += 3;
    }
    if (s[i] >= 2) {
      s[i] -= 2;
      final r2 = 1 + _minWildsForSuitArr(s);
      if (r2 < best) best = r2;
      s[i] += 2;
    }
    s[i] -= 1;
    final r1 = 2 + _minWildsForSuitArr(s);
    if (r1 < best) best = r1;
    s[i] += 1;

    // 2. Sequence starting at i: [i, i+1, i+2]
    if (i <= 6) {
      var wNeed = 0;
      final u1 = s[i + 1] > 0 ? 1 : 0;
      if (u1 == 0) wNeed++;
      final u2 = s[i + 2] > 0 ? 1 : 0;
      if (u2 == 0) wNeed++;
      s[i]--;
      s[i + 1] -= u1;
      s[i + 2] -= u2;
      final rs1 = wNeed + _minWildsForSuitArr(s);
      if (rs1 < best) best = rs1;
      s[i]++;
      s[i + 1] += u1;
      s[i + 2] += u2;
    }

    // 3. Sequence centered at i: [i-1(wild), i, i+1] (essential for 8+9+飞!)
    if (i >= 1 && i <= 7 && s[i + 1] > 0) {
      s[i]--;
      s[i + 1]--;
      final rs2 = 1 + _minWildsForSuitArr(s);
      if (rs2 < best) best = rs2;
      s[i]++;
      s[i + 1]++;
    }

    _suitMeldMemo[key] = best;
    return best;
  }

  static int _minWildsForAllMelds(List<int> c) {
    var need = 0;
    for (var suit = 0; suit < 3; suit++) {
      final b = suit * 9;
      final sArr = [
        c[b], c[b + 1], c[b + 2],
        c[b + 3], c[b + 4], c[b + 5],
        c[b + 6], c[b + 7], c[b + 8],
      ];
      need += _minWildsForSuitArr(sArr);
    }
    for (var h = 27; h < 34; h++) {
      final rem = c[h] % 3;
      if (rem == 1) {
        need += 2;
      } else if (rem == 2) {
        need += 1;
      }
    }
    return need;
  }

  static bool _meldsOk(List<int> c, int w) {
    final need = _minWildsForAllMelds(c);
    return need <= w && ((w - need) % 3 == 0);
  }

  static bool _isSevenPairsCounts(List<int> c0, int w0) {
    var sum = 0, odd = 0;
    for (var t = 0; t < 34; t++) {
      sum += c0[t];
      if (c0[t] % 2 == 1) odd++;
    }
    if (sum + w0 != 14) return false;
    return odd <= w0 && ((w0 - odd) % 2 == 0);
  }

  static bool _isThirteenOrphansCounts(List<int> c0, int w0) {
    var sum = 0;
    for (var t = 0; t < 34; t++) {
      if (c0[t] > 0 && !kYaojiuSet.contains(t)) return false;
      sum += c0[t];
    }
    if (sum + w0 != 14) return false;
    var missing = 0;
    var pairCount = 0;
    for (final y in kYaojiu) {
      final cnt = c0[y];
      if (cnt == 0) {
        missing++;
      } else if (cnt == 2) {
        pairCount++;
      } else if (cnt >= 3) {
        return false;
      }
    }
    if (pairCount > 1) return false;
    final need = missing + (pairCount == 0 ? 1 : 0);
    return need == w0;
  }

  static bool _isStandardWinCounts(List<int> c0, int w0) {
    for (var t = 0; t < 34; t++) {
      if (c0[t] >= 2) {
        c0[t] -= 2;
        final ok1 = _meldsOk(c0, w0);
        c0[t] += 2;
        if (ok1) return true;
      }
      if (c0[t] >= 1 && w0 >= 1) {
        c0[t] -= 1;
        final ok2 = _meldsOk(c0, w0 - 1);
        c0[t] += 1;
        if (ok2) return true;
      }
    }
    if (w0 >= 2 && _meldsOk(c0, w0 - 2)) return true;
    return false;
  }

  static bool _isPureTripletsCounts(List<int> c0, int w0) {
    bool tripletsOk(List<int> c, int w) {
      var need = 0;
      for (var k = 0; k < 34; k++) {
        final r = c[k] % 3;
        if (r == 1) {
          need += 2;
        } else if (r == 2) {
          need += 1;
        }
      }
      return need <= w && ((w - need) % 3 == 0);
    }

    for (var t = 0; t < 34; t++) {
      if (c0[t] >= 2) {
        c0[t] -= 2;
        final ok1 = tripletsOk(c0, w0);
        c0[t] += 2;
        if (ok1) return true;
      }
      if (c0[t] >= 1 && w0 >= 1) {
        c0[t] -= 1;
        final ok2 = tripletsOk(c0, w0 - 1);
        c0[t] += 1;
        if (ok2) return true;
      }
    }
    if (w0 >= 2 && tripletsOk(c0, w0 - 2)) return true;
    return false;
  }

  static bool canWinCounts(List<int> c0, int w0, int meldCount) {
    var sum = 0;
    for (var k = 0; k < 34; k++) {
      sum += c0[k];
    }
    final total = sum + w0;
    if (total + meldCount * 3 != 14 || total % 3 != 2) return false;

    // 1. 四飞齐聚 (4 wilds instant win)
    if (w0 >= 4) return true;

    // 2. Standard 4 melds + 1 pair
    if (_isStandardWinCounts(c0, w0)) return true;

    // 3. Special closed hands: 七对子 & 十三幺
    if (meldCount == 0 && total == 14) {
      if (_isSevenPairsCounts(c0, w0)) return true;
      if (_isThirteenOrphansCounts(c0, w0)) return true;
    }

    return false;
  }

  static bool canWinHand(List<int> hand, int meldCount) {
    final o = countsOf(hand);
    return canWinCounts(o.c, o.w, meldCount);
  }

  static bool canWinWithTile(List<int> hand, int meldCount, int tile) {
    if (tile == kWildTile) {
      final o = countsOf(hand);
      return canWinCounts(o.c, o.w + 1, meldCount);
    }
    return canWinHand([...hand, tile], meldCount);
  }

  /// Winning pattern title & badge analyzer (keep fixed 4/2 scoring, display prestige badges!)
  static WinPatternResult analyzeWinPatterns(
    List<int> hand,
    List<Meld> melds,
    List<int> flowers, {
    required bool isZimo,
    bool isOpening = false,
    bool isOpeningFourWilds = false,
    bool isAfterKong = false,
    bool isLastTile = false,
    int? winTile,
  }) {
    final fullHand = List<int>.from(hand);
    if (winTile != null && !isZimo && !isOpeningFourWilds) {
      if (fullHand.length + melds.length * 3 == 13) {
        fullHand.add(winTile);
      }
    }

    final o = countsOf(fullHand);
    final badges = <String>[];
    var primaryTitle = isZimo ? '自摸胡' : '胡牌';

    final allSuits = <int>{};
    var hasHonors = false;
    var hasAnyWild = o.w > 0;
    var hasChi = false;
    var hasExposedMeld = false;

    for (final ht in fullHand) {
      if (ht == kWildTile) continue;
      if (isSuit(ht)) {
        allSuits.add(ht ~/ 9);
      } else if (isHonor(ht)) {
        hasHonors = true;
      }
    }
    for (final md in melds) {
      if (md.kind == 'chi') hasChi = true;
      if (md.kind != 'concealed') hasExposedMeld = true;
      if (md.usesWild) hasAnyWild = true;
      for (final rawMt in md.tiles) {
        var mt = rawMt;
        if (mt == kWildTile) {
          hasAnyWild = true;
          if (md.wildAs != null) {
            mt = md.wildAs!;
          } else {
            continue;
          }
        }
        if (isSuit(mt)) {
          allSuits.add(mt ~/ 9);
        } else if (isHonor(mt)) {
          hasHonors = true;
        }
      }
    }

    // 1. 四飞天胡 / 天胡 / 四飞齐聚
    if (isOpeningFourWilds || (isOpening && o.w >= 4)) {
      badges.add('四飞天胡');
      primaryTitle = '四飞天胡';
    } else if (isOpening) {
      badges.add('天胡');
      primaryTitle = '天胡';
    } else if (o.w >= 4) {
      badges.add('四飞齐聚');
      primaryTitle = '四飞齐聚';
    }

    // 2. 十三幺
    if (melds.isEmpty && _isThirteenOrphansCounts(o.c, o.w)) {
      badges.add('十三幺');
      if (primaryTitle == '自摸胡' || primaryTitle == '胡牌') primaryTitle = '十三幺';
    }

    // 3. 字一色 / 清一色 / 混一色
    if (allSuits.isEmpty && hasHonors) {
      badges.add('字一色');
      if (primaryTitle == '自摸胡' || primaryTitle == '胡牌') primaryTitle = '字一色';
    } else if (allSuits.length == 1 && !hasHonors) {
      badges.add('清一色');
      if (primaryTitle == '自摸胡' || primaryTitle == '胡牌') primaryTitle = '清一色';
    } else if (allSuits.length == 1 && hasHonors) {
      badges.add('混一色');
      if (primaryTitle == '自摸胡' || primaryTitle == '胡牌') primaryTitle = '混一色';
    }

    // 4. 七对子 / 豪华七对
    if (melds.isEmpty && _isSevenPairsCounts(o.c, o.w) && o.w < 4) {
      final hasQuad = o.c.any((cnt) => cnt == 4);
      if (!_isStandardWinCounts(o.c, o.w)) {
        final qd = hasQuad ? '豪华七对' : '七对子';
        badges.add(qd);
        if (primaryTitle == '自摸胡' || primaryTitle == '胡牌') primaryTitle = qd;
      } else if (hasQuad) {
        badges.add('豪华七对');
        if (primaryTitle == '自摸胡' || primaryTitle == '胡牌') primaryTitle = '豪华七对';
      }
    }

    // 5. 大三元
    var dragonMelds = 0;
    for (var d = 31; d <= 33; d++) {
      final hasDM = melds.any(
        (m) => m.kind != 'chi' && ((m.tiles.isNotEmpty && m.tiles[0] == d) || m.wildAs == d),
      );
      if (hasDM || o.c[d] >= 3) dragonMelds++;
    }
    if (dragonMelds == 3) {
      badges.add('大三元');
      if (primaryTitle == '自摸胡' || primaryTitle == '胡牌') primaryTitle = '大三元';
    }

    // 6. 碰碰胡
    if (!hasChi && o.w < 4 && _isPureTripletsCounts(o.c, o.w)) {
      badges.add('碰碰胡');
      if (primaryTitle == '自摸胡' || primaryTitle == '胡牌') primaryTitle = '碰碰胡';
    }

    // 7. Contextual badges
    if (isAfterKong && isZimo) {
      badges.add('杠上开花');
      if (primaryTitle == '自摸胡' || primaryTitle == '胡牌') primaryTitle = '杠上开花';
    }
    if (isLastTile) {
      badges.add('海底捞月');
      if (primaryTitle == '自摸胡' || primaryTitle == '胡牌') primaryTitle = '海底捞月';
    }
    if (melds.length == 4 && hasExposedMeld) badges.add('全求人');
    if (!hasExposedMeld && !isOpeningFourWilds) badges.add('门前清');
    if (!hasAnyWild) badges.add('无飞硬胡');
    if (isZimo && !badges.contains('四飞天胡') && !badges.contains('天胡')) {
      badges.add('自摸');
    } else if (!isZimo && !isOpeningFourWilds) {
      badges.add('点炮胡');
    }
    if (badges.isEmpty) badges.add('平胡');

    String voiceLabel;
    if (primaryTitle == '自摸胡') {
      voiceLabel = '自摸！';
    } else if (primaryTitle == '胡牌') {
      voiceLabel = '胡牌！';
    } else if (isZimo && !primaryTitle.contains('自摸') && !primaryTitle.contains('天胡')) {
      voiceLabel = '$primaryTitle！自摸！';
    } else {
      voiceLabel = '$primaryTitle！';
    }

    return WinPatternResult(
      primaryTitle: primaryTitle,
      badges: badges,
      voiceLabel: voiceLabel,
    );
  }

  /// Ting Assistant: key -1 represents current 13-tile waits; keys 0..33 represent discard tile waits.
  static Map<int, List<TingWait>> analyzeTing(
    List<int> hand,
    int meldCount,
    Map<int, int> visibleCounts,
  ) {
    final result = <int, List<TingWait>>{};
    if (hand.isEmpty) return result;

    if (hand.length % 3 == 2) {
      final checked = <int>{};
      for (var i = 0; i < hand.length; i++) {
        final dTile = hand[i];
        if (dTile == kWildTile || checked.contains(dTile)) continue;
        checked.add(dTile);

        final subHand = List<int>.from(hand)..removeAt(i);
        final waits = <TingWait>[];
        for (var w = 0; w <= 34; w++) {
          if (canWinWithTile(subHand, meldCount, w)) {
            final seen = visibleCounts[w] ?? 0;
            waits.add(TingWait(
              tile: w,
              remaining: math.max(0, 4 - seen),
              name: tileName(w),
            ));
          }
        }
        if (waits.isNotEmpty) result[dTile] = waits;
      }
    } else if (hand.length % 3 == 1) {
      final waits = <TingWait>[];
      for (var w = 0; w <= 34; w++) {
        if (canWinWithTile(hand, meldCount, w)) {
          final seen = visibleCounts[w] ?? 0;
          waits.add(TingWait(
            tile: w,
            remaining: math.max(0, 4 - seen),
            name: tileName(w),
          ));
        }
      }
      if (waits.isNotEmpty) result[-1] = waits;
    }
    return result;
  }

  /// Chi combinations: 2 real tiles (first) OR 1 real tile + 1 "飞" (choosing which slot 飞 fills).
  static List<ChiOption> findChiOptions(List<int> hand, int discardTile) {
    if (discardTile < 0 || discardTile >= 27 || discardTile == kWildTile || isFlower(discardTile)) {
      return [];
    }
    final r = discardTile % 9;
    final count = <int, int>{};
    var wildCount = 0;
    for (final t in hand) {
      if (t == kWildTile) {
        wildCount++;
      } else {
        count[t] = (count[t] ?? 0) + 1;
      }
    }

    final normalOpts = <ChiOption>[];
    final wildOpts = <ChiOption>[];

    final windows = <List<int>>[];
    if (r >= 2) windows.add([discardTile - 2, discardTile - 1, discardTile]);
    if (r >= 1 && r <= 7) windows.add([discardTile - 1, discardTile, discardTile + 1]);
    if (r <= 6) windows.add([discardTile, discardTile + 1, discardTile + 2]);

    for (final seq in windows) {
      final partners = seq.where((x) => x != discardTile).toList();
      final a = partners[0];
      final b = partners[1];
      final hasA = (count[a] ?? 0) >= 1;
      final hasB = (count[b] ?? 0) >= 1;

      if (hasA && hasB) {
        normalOpts.add(ChiOption(
          tiles: List<int>.from(seq),
          seq: List<int>.from(seq),
          remove: [a, b],
          usesWild: false,
          wildAs: null,
          claimTile: discardTile,
        ));
      } else if (wildCount >= 1) {
        if (hasA && !hasB) {
          wildOpts.add(ChiOption(
            tiles: seq.map((x) => x == b ? kWildTile : x).toList(),
            seq: List<int>.from(seq),
            remove: [a, kWildTile],
            usesWild: true,
            wildAs: b,
            claimTile: discardTile,
          ));
        } else if (!hasA && hasB) {
          wildOpts.add(ChiOption(
            tiles: seq.map((x) => x == a ? kWildTile : x).toList(),
            seq: List<int>.from(seq),
            remove: [b, kWildTile],
            usesWild: true,
            wildAs: a,
            claimTile: discardTile,
          ));
        }
      }
    }
    return [...normalOpts, ...wildOpts];
  }

  /// Peng combinations: 2 real copies (preferred) OR 1 real copy + 1 "飞".
  static List<PengOption> findPengOptions(List<int> hand, int discardTile) {
    if (discardTile < 0 || discardTile >= 34 || discardTile == kWildTile || isFlower(discardTile)) {
      return [];
    }
    var realCount = 0;
    var wildCount = 0;
    for (final t in hand) {
      if (t == discardTile) {
        realCount++;
      } else if (t == kWildTile) {
        wildCount++;
      }
    }
    if (realCount >= 2) {
      return [
        PengOption(
          tiles: [discardTile, discardTile, discardTile],
          remove: [discardTile, discardTile],
          usesWild: false,
          wildAs: null,
          claimTile: discardTile,
        )
      ];
    }
    if (realCount == 1 && wildCount >= 1) {
      return [
        PengOption(
          tiles: [discardTile, discardTile, kWildTile],
          remove: [discardTile, kWildTile],
          usesWild: true,
          wildAs: discardTile,
          claimTile: discardTile,
        )
      ];
    }
    return [];
  }

  /// Kong search (4 real identical tiles only).
  static List<KongOption> findKongs(List<int> hand, List<Meld> melds) {
    final o = countsOf(hand);
    final res = <KongOption>[];
    for (var t = 0; t < 34; t++) {
      if (o.c[t] == 4) {
        res.add(KongOption(kind: 'concealed', tile: t));
      }
    }
    for (final md in melds) {
      if (md.kind == 'pon' &&
          !md.usesWild &&
          md.tiles.length == 3 &&
          md.tiles[0] == md.tiles[1] &&
          md.tiles[1] == md.tiles[2] &&
          md.tiles[0] != kWildTile &&
          o.c[md.tiles[0]] >= 1) {
        res.add(KongOption(kind: 'added', tile: md.tiles[0]));
      }
    }
    return res;
  }

  /* ================= Master AI Heuristics ================= */
  static int _liveLeftOf(int tile, List<int> c, Map<int, int> vis) {
    final seen = vis[tile] ?? (tile < 34 ? c[tile] : 0);
    return math.max(0, 4 - seen);
  }

  static double _evalSuitRecursive(
    List<int> s,
    int idx,
    int baseTile,
    List<int> fullCounts,
    Map<int, int> vis,
  ) {
    while (idx < 9 && s[idx] == 0) {
      idx++;
    }
    if (idx >= 9) return 0;

    var best = -1e9;
    final n = s[idx];
    final absTile = baseTile + idx;

    if (n >= 3) {
      s[idx] -= 3;
      final v = 125 + _evalSuitRecursive(s, idx, baseTile, fullCounts, vis);
      if (v > best) best = v;
      s[idx] += 3;
    }
    if (idx <= 6 && s[idx + 1] > 0 && s[idx + 2] > 0) {
      s[idx]--;
      s[idx + 1]--;
      s[idx + 2]--;
      final v = 122 + _evalSuitRecursive(s, idx, baseTile, fullCounts, vis);
      if (v > best) best = v;
      s[idx]++;
      s[idx + 1]++;
      s[idx + 2]++;
    }
    if (n >= 2) {
      final livePon = _liveLeftOf(absTile, fullCounts, vis);
      s[idx] -= 2;
      final v = 42 + livePon * 4.0 + _evalSuitRecursive(s, idx, baseTile, fullCounts, vis);
      if (v > best) best = v;
      s[idx] += 2;
    }
    if (idx <= 7 && s[idx + 1] > 0) {
      var liveAdj = 0;
      var baseAdj = 12.0;
      if (idx >= 1 && idx <= 6) {
        liveAdj = _liveLeftOf(absTile - 1, fullCounts, vis) +
            _liveLeftOf(absTile + 2, fullCounts, vis);
        baseAdj = 28.0;
      } else if (idx == 0) {
        liveAdj = _liveLeftOf(absTile + 2, fullCounts, vis);
      } else {
        liveAdj = _liveLeftOf(absTile - 1, fullCounts, vis);
      }
      final protVal = liveAdj > 0 ? (baseAdj + liveAdj * 3.2) : 2.0;
      s[idx]--;
      s[idx + 1]--;
      final v = protVal + _evalSuitRecursive(s, idx, baseTile, fullCounts, vis);
      if (v > best) best = v;
      s[idx]++;
      s[idx + 1]++;
    }
    if (idx <= 6 && s[idx + 2] > 0) {
      final liveGap = _liveLeftOf(absTile + 1, fullCounts, vis);
      final gapVal = liveGap > 0 ? (15.0 + liveGap * 2.8) : 2.0;
      s[idx]--;
      s[idx + 2]--;
      final v = gapVal + _evalSuitRecursive(s, idx, baseTile, fullCounts, vis);
      if (v > best) best = v;
      s[idx]++;
      s[idx + 2]++;
    }
    final centerBonus = (idx >= 2 && idx <= 6) ? 4.5 : ((idx == 1 || idx == 7) ? 2.5 : 0.8);
    final liveSelf = _liveLeftOf(absTile, fullCounts, vis);
    s[idx]--;
    final vIso = centerBonus + liveSelf * 0.4 + _evalSuitRecursive(s, idx, baseTile, fullCounts, vis);
    if (vIso > best) best = vIso;
    s[idx]++;
    return best;
  }

  static double _handValue(List<int> c, int w, int meldCount, Map<int, int> vis) {
    var v = w * 124.0 + meldCount * 125.0;
    for (var suit = 0; suit < 3; suit++) {
      final base = suit * 9;
      final sArr = [
        c[base], c[base + 1], c[base + 2],
        c[base + 3], c[base + 4], c[base + 5],
        c[base + 6], c[base + 7], c[base + 8],
      ];
      v += _evalSuitRecursive(sArr, 0, base, c, vis);
    }
    for (var h = 27; h < 34; h++) {
      final nh = c[h];
      if (nh == 0) continue;
      final liveH = _liveLeftOf(h, c, vis);
      if (nh >= 3) {
        v += 126 + (nh - 3) * 15;
      } else if (nh == 2) {
        v += liveH > 0 ? (48 + liveH * 7.5) : 28;
      } else {
        if (liveH == 0) {
          v -= 14;
        } else if (liveH == 1) {
          v -= 8;
        } else if (liveH == 2) {
          v += 0.5;
        } else {
          v += 2.2;
        }
      }
    }
    if (meldCount == 0) {
      var pairs = 0;
      for (var t = 0; t < 34; t++) {
        pairs += c[t] ~/ 2;
      }
      if (pairs + w >= 4) v += (pairs + w) * 22;
    }
    return v;
  }

  static Map<int, int> _buildEffectiveVisible(List<int> c, AIContext ctx) {
    final vis = <int, int>{};
    for (var t = 0; t <= 34; t++) {
      if (ctx.visibleCounts.containsKey(t)) {
        vis[t] = ctx.visibleCounts[t]!;
      } else {
        vis[t] = t < 34 ? c[t] : 0;
      }
    }
    return vis;
  }

  static double _tileSafetyAdjustment(int tile, List<int> c, AIContext ctx) {
    final isLate = ctx.wallRemaining < 48 || ctx.maxOpponentMelds >= 2;
    final seen = ctx.visibleCounts[tile] ?? (tile < 34 ? c[tile] : 0);
    var adj = 0.0;
    if (tile >= 27 && tile < 34) {
      if (seen >= 3) {
        adj += 22;
      } else if (seen == 2) {
        adj += 14;
      } else if (seen == 1) {
        adj += 5;
      }
      if ((ctx.discardedSet[tile] ?? 0) > 0) adj += 5;
    } else if (tile < 27) {
      final r = tile % 9;
      if (r == 0 || r == 8) {
        adj += 4;
      } else if (r == 1 || r == 7) {
        adj += 1.5;
      } else if (isLate) {
        if ((ctx.discardedSet[tile] ?? 0) > 0) {
          adj += 6;
        } else {
          adj -= 7;
        }
      }
    }
    return adj;
  }

  static double _evaluate13TileHand(List<int> c13, int w, int meldCount, Map<int, int> vis) {
    final baseVal = _handValue(c13, w, meldCount, vis);
    var ukeire = 0.0;
    for (var d = 0; d < 34; d++) {
      final rem = math.max(0, 4 - (vis[d] ?? 0));
      if (rem <= 0) continue;
      var relevant = c13[d] > 0;
      if (!relevant && d < 27) {
        final r = d % 9;
        if ((r > 0 && c13[d - 1] > 0) ||
            (r < 8 && c13[d + 1] > 0) ||
            (r > 1 && c13[d - 2] > 0) ||
            (r < 7 && c13[d + 2] > 0)) {
          relevant = true;
        }
      }
      if (!relevant) continue;
      c13[d]++;
      final nextVal = _handValue(c13, w, meldCount, vis);
      c13[d]--;
      final gain = nextVal - baseVal;
      if (gain >= 22) ukeire += rem * (gain * 0.28);
    }
    return baseVal + ukeire;
  }

  static int aiChooseDiscard(List<int> hand, int meldCount, AIContext ctx) {
    final nonWild = hand.where((x) => x != kWildTile).toList();
    final hasNonForb = nonWild.any((x) => x != ctx.forbiddenDiscard);
    final effForbidden = hasNonForb ? ctx.forbiddenDiscard : null;

    final o = countsOf(hand);
    final vis = _buildEffectiveVisible(o.c, ctx);

    // Priority 1: Reach Ting with widest live waits
    final tingMap = analyzeTing(hand, meldCount, vis);
    int? bestTingTile;
    var bestTingScore = -1e9;
    tingMap.forEach((dTile, waits) {
      if (dTile < 0 || dTile == kWildTile || dTile == effForbidden) return;
      var totalRem = 0;
      for (final w in waits) {
        totalRem += w.remaining;
      }
      final score = totalRem * 120.0 + waits.length * 20.0 + _tileSafetyAdjustment(dTile, o.c, ctx);
      if (score > bestTingScore) {
        bestTingScore = score;
        bestTingTile = dTile;
      }
    });
    if (bestTingTile != null && bestTingScore > 0) return bestTingTile!;

    // Priority 2: Maximize hand structure + 1-step Ukeire + Safety (NEVER discard 飞)
    int? best;
    var bestScore = -1e9;
    final seen = <int>{};
    for (final t in hand) {
      if (t == kWildTile || t == effForbidden || seen.contains(t)) continue;
      seen.add(t);
      final c = List<int>.from(o.c);
      c[t]--;
      final totalScore =
          _evaluate13TileHand(c, o.w, meldCount, vis) + _tileSafetyAdjustment(t, o.c, ctx);
      if (totalScore > bestScore) {
        bestScore = totalScore;
        best = t;
      }
    }

    if (best != null) return best;
    final fallback = nonWild.where((x) => x != effForbidden).toList();
    if (fallback.isNotEmpty) return fallback.last;
    if (nonWild.isNotEmpty) return nonWild.last;
    return hand.last;
  }

  static ClaimDecision aiDecideClaim(
    List<int> hand,
    int meldCount,
    ClaimOptions options,
    AIContext ctx,
  ) {
    if (options.canHu) return const ClaimDecision(act: 'hu', couldHu: true);

    final o = countsOf(hand);
    final vis = _buildEffectiveVisible(o.c, ctx);

    final curTing = analyzeTing(hand, meldCount, vis);
    final curWaits = curTing[-1] ?? const <TingWait>[];
    final curTingRem = curWaits.fold<int>(0, (s, e) => s + e.remaining);
    final curScore = _evaluate13TileHand(List<int>.from(o.c), o.w, meldCount, vis);

    if (options.canGang && curTingRem < 4) {
      return const ClaimDecision(act: 'gang');
    }

    ({int tingRem, double score}) simulateAfter(List<int> removeTiles, int? forb) {
      final simHand = List<int>.from(hand);
      for (final r in removeTiles) {
        final idx = simHand.indexOf(r);
        if (idx >= 0) simHand.removeAt(idx);
      }
      final newMelds = meldCount + 1;
      final simCtx = AIContext(
        visibleCounts: ctx.visibleCounts,
        discardedSet: ctx.discardedSet,
        wallRemaining: ctx.wallRemaining,
        maxOpponentMelds: ctx.maxOpponentMelds,
        forbiddenDiscard: forb,
      );
      final bestD = aiChooseDiscard(simHand, newMelds, simCtx);
      final dIdx = simHand.indexOf(bestD);
      if (dIdx >= 0) simHand.removeAt(dIdx);

      final simO = countsOf(simHand);
      final simTing = analyzeTing(simHand, newMelds, vis);
      final simWaits = simTing[-1] ?? const <TingWait>[];
      final simTingRem = simWaits.fold<int>(0, (s, e) => s + e.remaining);
      final simScore = _evaluate13TileHand(simO.c, simO.w, newMelds, vis);
      return (tingRem: simTingRem, score: simScore);
    }

    // 2. Peng
    if (options.canPeng && options.pengOpts.isNotEmpty) {
      final pOpt = options.pengOpts.first;
      final res = simulateAfter(pOpt.remove, null);
      if (pOpt.usesWild) {
        if ((curTingRem == 0 && res.tingRem >= 4) ||
            (curTingRem > 0 && res.tingRem >= curTingRem + 4)) {
          return ClaimDecision(act: 'peng', meld: pOpt);
        }
      } else {
        if (curTingRem > 0) {
          if (res.tingRem > curTingRem) return ClaimDecision(act: 'peng', meld: pOpt);
        } else if (res.tingRem > 0 || res.score >= curScore + 12) {
          return ClaimDecision(act: 'peng', meld: pOpt);
        }
      }
    }

    // 3. Chi
    if (options.canChi && options.chiOpts.isNotEmpty) {
      ChiOption? bestOpt;
      ({int tingRem, double score})? bestRes;
      var bestMetric = -1e9;
      for (final opt in options.chiOpts) {
        final res = simulateAfter(opt.remove, options.tile);
        final metric = res.tingRem * 150.0 + res.score - (opt.usesWild ? 75.0 : 0.0);
        if (metric > bestMetric) {
          bestMetric = metric;
          bestOpt = opt;
          bestRes = res;
        }
      }
      if (bestOpt != null && bestRes != null) {
        if (bestOpt.usesWild) {
          if ((curTingRem == 0 && bestRes.tingRem >= 4) ||
              (curTingRem > 0 && bestRes.tingRem >= curTingRem + 4)) {
            return ClaimDecision(act: 'chi', meld: bestOpt);
          }
        } else {
          if (curTingRem > 0) {
            if (bestRes.tingRem > curTingRem + 1) return ClaimDecision(act: 'chi', meld: bestOpt);
          } else if (bestRes.tingRem > 0 || bestRes.score >= curScore + 15) {
            return ClaimDecision(act: 'chi', meld: bestOpt);
          }
        }
      }
    }

    return ClaimDecision(act: 'pass', couldHu: options.canHu);
  }
}
