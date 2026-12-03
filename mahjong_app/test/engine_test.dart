import 'dart:math';
import 'package:flutter_test/flutter_test.dart';
import 'package:mahjong_master/engine/mahjong_engine.dart';

/// Brute-force 1-wild oracle for verifying exact DP Hu detection
bool _bruteForceStandardOrSpecial1Wild(List<int> hand, int meldCount) {
  final idx = hand.indexOf(kWildTile);
  if (idx < 0) return MahjongEngine.canWinHand(hand, meldCount);
  for (var sub = 0; sub < 34; sub++) {
    final copy = List<int>.from(hand);
    copy[idx] = sub;
    if (MahjongEngine.canWinHand(copy, meldCount)) return true;
  }
  return false;
}

/// Brute-force 2-wild oracle
bool _bruteForce2Wilds(List<int> hand, int meldCount) {
  final idx = hand.indexOf(kWildTile);
  if (idx < 0) return MahjongEngine.canWinHand(hand, meldCount);
  for (var sub = 0; sub < 34; sub++) {
    final copy = List<int>.from(hand);
    copy[idx] = sub;
    if (_bruteForceStandardOrSpecial1Wild(copy, meldCount)) return true;
  }
  return false;
}

void main() {
  group('MahjongEngine - Exact Wildcard (飛) Hu Detection', () {
    test('Standard 0-wild winning & non-winning hands', () {
      // 1-2-3万, 4-5-6万, 7-8-9万, 东东东, 中中
      expect(
        MahjongEngine.canWinHand([0, 1, 2, 3, 4, 5, 6, 7, 8, 27, 27, 27, 31, 31], 0),
        isTrue,
      );
      // Missing pair
      expect(
        MahjongEngine.canWinHand([0, 1, 2, 3, 4, 5, 6, 7, 8, 27, 27, 27, 31, 32], 0),
        isFalse,
      );
      // With 2 exposed melds -> 8 tiles in hand (2 melds + 1 pair)
      expect(
        MahjongEngine.canWinHand([9, 10, 11, 18, 18, 18, 33, 33], 2),
        isTrue,
      );
    });

    test('Regression: 8+9+飞 forms [7(飞), 8, 9] across all 3 suits', () {
      // 8万(7) + 9万(8) + 飞(34) + 123条 + 123筒 + 东东东 + 中中
      expect(
        MahjongEngine.canWinHand([7, 8, kWildTile, 9, 10, 11, 18, 19, 20, 27, 27, 27, 31, 31], 0),
        isTrue,
      );
      // 8条(16) + 9条(17) + 飞(34)
      expect(
        MahjongEngine.canWinHand([16, 17, kWildTile, 0, 1, 2, 27, 27], 2),
        isTrue,
      );
      // 8筒(25) + 9筒(26) + 飞(34)
      expect(
        MahjongEngine.canWinHand([25, 26, kWildTile, 31, 31], 3),
        isTrue,
      );
    });

    test('Brute-force verification: 400 random 1-wild hands match exact DP 100%', () {
      final rnd = Random(42);
      for (var trial = 0; trial < 400; trial++) {
        final meldCount = rnd.nextInt(4); // 0..3 melds
        final handLen = 14 - meldCount * 3;
        final hand = <int>[kWildTile];
        final used = List<int>.filled(34, 0);
        // Bias toward clustered tiles so many hands actually win!
        final baseSuit = rnd.nextInt(3) * 9;
        while (hand.length < handLen) {
          final t = rnd.nextBool() ? (baseSuit + rnd.nextInt(9)) : rnd.nextInt(34);
          if (used[t] < 4) {
            used[t]++;
            hand.add(t);
          }
        }
        final dp = MahjongEngine.canWinHand(hand, meldCount);
        final bf = _bruteForceStandardOrSpecial1Wild(hand, meldCount);
        expect(dp, equals(bf), reason: 'Mismatch on 1-wild trial #$trial hand=$hand melds=$meldCount');
      }
    });

    test('Brute-force verification: 50 random 2-wild hands match exact DP 100%', () {
      final rnd = Random(1337);
      for (var trial = 0; trial < 50; trial++) {
        final meldCount = rnd.nextInt(3); // 0..2 melds
        final handLen = 14 - meldCount * 3;
        final hand = <int>[kWildTile, kWildTile];
        final used = List<int>.filled(34, 0);
        final baseSuit = rnd.nextInt(3) * 9;
        while (hand.length < handLen) {
          final t = rnd.nextInt(10) < 7 ? (baseSuit + rnd.nextInt(9)) : rnd.nextInt(34);
          if (used[t] < 4) {
            used[t]++;
            hand.add(t);
          }
        }
        final dp = MahjongEngine.canWinHand(hand, meldCount);
        final bf = _bruteForce2Wilds(hand, meldCount);
        expect(dp, equals(bf), reason: 'Mismatch on 2-wild trial #$trial hand=$hand melds=$meldCount');
      }
    });

    test('Seven Pairs (七对子) & Luxury Seven Pairs with 0..3 wilds', () {
      // Pure 7 pairs
      expect(MahjongEngine.canWinHand([0, 0, 2, 2, 5, 5, 9, 9, 14, 14, 27, 27, 31, 31], 0), isTrue);
      // 6 pairs + 1 odd + 1 wild
      expect(MahjongEngine.canWinHand([0, 0, 2, 2, 5, 5, 9, 9, 14, 14, 27, 27, 31, kWildTile], 0), isTrue);
      // 5 pairs + 2 odds + 2 wilds
      expect(MahjongEngine.canWinHand([0, 0, 2, 2, 5, 5, 9, 9, 14, 14, 27, 31, kWildTile, kWildTile], 0), isTrue);
      // 7 pairs NOT allowed if exposed melds > 0
      expect(MahjongEngine.canWinHand([0, 0, 2, 2, 5, 5, 9, 9, 14, 14, 27], 1), isFalse);
    });

    test('Thirteen Orphans (十三幺) with 0..3 wilds', () {
      // Pure 13 orphans + extra 1万
      expect(MahjongEngine.canWinHand([...kYaojiu, 0], 0), isTrue);
      // Missing 2 terminals replaced by 2 wilds
      final h2 = [...kYaojiu.sublist(2), 0, kWildTile, kWildTile];
      expect(MahjongEngine.canWinHand(h2, 0), isTrue);
      // Contains middle tile (2万 = 1) -> NOT 13 orphans
      final bad = [...kYaojiu.sublist(1), 1];
      expect(MahjongEngine.canWinHand(bad, 0), isFalse);
    });

    test('Four Wilds (四飞天胡 / 四飞齐聚) instant win', () {
      final junkWith4Wilds = [0, 3, 7, 10, 14, 17, 19, 23, 27, 32, kWildTile, kWildTile, kWildTile, kWildTile];
      expect(MahjongEngine.hasFourWilds(junkWith4Wilds), isTrue);
      expect(MahjongEngine.canWinHand(junkWith4Wilds, 0), isTrue);
      // Opening 13-tile hand with 4 wilds triggers hasFourWilds!
      final open13 = [0, 4, 8, 12, 16, 20, 24, 28, 31, kWildTile, kWildTile, kWildTile, kWildTile];
      expect(MahjongEngine.hasFourWilds(open13), isTrue);
    });
  });

  group('MahjongEngine - Wild Chi, Wild Peng & 4-Real Kong', () {
    test('Wild Chi offers EVERY legal wild placement (3万 + 飞 eating 4万 -> 代2万 & 代5万)', () {
      // 3万 = 2, 4万 = 3
      final opts = MahjongEngine.findChiOptions([2, kWildTile, 27, 28], 3);
      expect(opts.length, equals(2));
      expect(opts.every((o) => o.usesWild), isTrue);
      final wildAsSet = opts.map((o) => o.wildAs).toSet();
      expect(wildAsSet, containsAll([1, 4])); // 2万(1) and 5万(4)
    });

    test('Wild Chi edge placement (8万 + 飞 eating 9万 -> 代7万)', () {
      // 8万 = 7, 9万 = 8
      final opts = MahjongEngine.findChiOptions([7, kWildTile], 8);
      expect(opts.length, equals(1));
      expect(opts.first.usesWild, isTrue);
      expect(opts.first.wildAs, equals(6)); // 7万(6)
      expect(opts.first.tiles, equals([kWildTile, 7, 8]));
    });

    test('2 Wilds CANNOT Chi (must have at least 1 real partner)', () {
      final opts = MahjongEngine.findChiOptions([kWildTile, kWildTile, 27, 28], 4);
      expect(opts, isEmpty);
    });

    test('Normal Chi listed before Wild Chi when both available', () {
      // Eating 4万(3) while holding 2万(1), 3万(2), 飞(34)
      final opts = MahjongEngine.findChiOptions([1, 2, kWildTile], 3);
      expect(opts.first.usesWild, isFalse);
      expect(opts.first.tiles, equals([1, 2, 3]));
      expect(opts.any((o) => o.usesWild && o.wildAs == 4), isTrue); // 3-4-飞(5万)
    });

    test('Peng: 2 real strictly preferred; 1 real + 1 wild allowed; 2 wilds FORBIDDEN', () {
      // 2 real + 1 wild -> prefers 2 real
      final pReal = MahjongEngine.findPengOptions([5, 5, kWildTile], 5);
      expect(pReal.length, equals(1));
      expect(pReal.first.usesWild, isFalse);
      expect(pReal.first.remove, equals([5, 5]));

      // 1 real + 1 wild -> wild peng
      final pWild = MahjongEngine.findPengOptions([5, kWildTile], 5);
      expect(pWild.length, equals(1));
      expect(pWild.first.usesWild, isTrue);
      expect(pWild.first.wildAs, equals(5));
      expect(pWild.first.remove, equals([5, kWildTile]));

      // 2 wilds only -> FORBIDDEN
      final pTwoWild = MahjongEngine.findPengOptions([kWildTile, kWildTile, 27], 5);
      expect(pTwoWild, isEmpty);
    });

    test('Kong: 4 real identical tiles ONLY (NO wild concealed Kong, NO added Kong on wild Peng)', () {
      // 3 real + 1 wild -> NO Kong
      expect(MahjongEngine.findKongs([5, 5, 5, kWildTile], []), isEmpty);

      // 4 real -> concealed Kong
      final k4 = MahjongEngine.findKongs([5, 5, 5, 5], []);
      expect(k4.length, equals(1));
      expect(k4.first.kind, equals('concealed'));
      expect(k4.first.tile, equals(5));

      // Added Kong on pure real Peng -> allowed
      final realPon = Meld(kind: 'pon', tiles: [31, 31, 31], usesWild: false);
      final kAddOk = MahjongEngine.findKongs([31, 0, 1], [realPon]);
      expect(kAddOk.length, equals(1));
      expect(kAddOk.first.kind, equals('added'));

      // Added Kong on Wild Peng -> FORBIDDEN
      final wildPon = Meld(kind: 'pon', tiles: [31, 31, kWildTile], usesWild: true, wildAs: 31);
      expect(MahjongEngine.findKongs([31, 0, 1], [wildPon]), isEmpty);
    });
  });

  group('MahjongEngine - Patterns, Ting & Master AI Safety', () {
    test('Pattern analyzer detects prestige titles accurately', () {
      // 四飞天胡
      final p4w = MahjongEngine.analyzeWinPatterns(
        [0, 3, 7, 10, 14, 17, 19, 23, 27, kWildTile, kWildTile, kWildTile, kWildTile],
        [],
        [],
        isZimo: true,
        isOpening: true,
        isOpeningFourWilds: true,
      );
      expect(p4w.primaryTitle, equals('四飞天胡'));
      expect(p4w.badges, contains('四飞天胡'));

      // 清一色 + 门前清 + 无飞硬胡
      final pQing = MahjongEngine.analyzeWinPatterns(
        [0, 1, 2, 3, 4, 5, 6, 7, 8, 2, 2, 2, 5, 5],
        [],
        [],
        isZimo: true,
      );
      expect(pQing.primaryTitle, equals('清一色'));
      expect(pQing.badges, containsAll(['清一色', '门前清', '无飞硬胡', '自摸']));

      // 大三元
      final pSanyuan = MahjongEngine.analyzeWinPatterns(
        [31, 31, 31, 32, 32, 32, 33, 33, 33, 0, 1, 2, 5, 5],
        [],
        [],
        isZimo: false,
      );
      expect(pSanyuan.badges, contains('大三元'));
    });

    test('AI NEVER discards 飞 and respects forbiddenDiscard', () {
      // Hand with 3 wilds + forbidden tile + 1 other real tile
      final hand = [kWildTile, kWildTile, kWildTile, 4, 29];
      final d = MahjongEngine.aiChooseDiscard(
        hand,
        3,
        const AIContext(forbiddenDiscard: 4),
      );
      expect(d, isNot(equals(kWildTile)));
      expect(d, equals(29));

      // Even if ONLY 1 non-wild tile exists and it is forbiddenDiscard, AI must STILL NOT discard 飞!
      final deadlockHand = [kWildTile, kWildTile, 4];
      final d2 = MahjongEngine.aiChooseDiscard(
        deadlockHand,
        3,
        const AIContext(forbiddenDiscard: 4),
      );
      expect(d2, equals(4));
      expect(d2, isNot(equals(kWildTile)));
    });

    test('Ting assistant finds waits accurately', () {
      // Waiting on 1万(0) or 4万(3) to complete [1,2] + 3 melds + pair [31,31]
      final hand13 = [1, 2, 31, 31, 9, 10, 11, 18, 19, 20, 27, 27, 27];
      final ting = MahjongEngine.analyzeTing(hand13, 0, {});
      expect(ting[-1], isNotNull);
      final waitTiles = ting[-1]!.map((w) => w.tile).toSet();
      expect(waitTiles, containsAll([0, 3, kWildTile]));
    });
  });
}
