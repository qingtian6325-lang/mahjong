import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mahjong_master/controllers/game_controller.dart';
import 'package:mahjong_master/engine/mahjong_engine.dart';
import 'package:mahjong_master/main.dart';
import 'package:mahjong_master/services/network_service.dart';
import 'package:mahjong_master/services/update_service.dart';
import 'package:mahjong_master/widgets/compass_console.dart';
import 'package:mahjong_master/widgets/mahjong_tile_widget.dart';

void main() {
  Future<void> pumpViewport(
    WidgetTester tester,
    GameController ctrl,
    Size size,
  ) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(MahjongMasterApp(controller: ctrl));
    await tester.pump(const Duration(milliseconds: 350));
  }

  test('NetworkService wraps & unwraps Supabase broadcast envelopes symmetrically with Web (supabase-js)', () {
    // 1. Outgoing wrap matches supabase-js and prevents realtime_client from clobbering inner 'type'
    final wrappedChat = NetworkService.wrapBroadcastPayload({
      'type': 'phrase',
      'content': '碰得漂亮！',
      'seat': 2,
    });
    // Simulate realtime_client.send() mutating the outer map with type='broadcast' and event='chat'
    final wireFrame = Map<String, dynamic>.from(wrappedChat)
      ..['type'] = 'broadcast'
      ..['event'] = 'chat';
    expect(wireFrame['payload'], isA<Map>());
    expect((wireFrame['payload'] as Map)['type'], equals('phrase'));

    // 2. Unwrap Web (supabase-js) standard broadcast envelope
    final fromWeb = NetworkService.unwrapBroadcastPayload({
      'type': 'broadcast',
      'event': 'join',
      'payload': {'clientId': 'c_web_1', 'name': '网页好友'},
    });
    expect(fromWeb['clientId'], equals('c_web_1'));
    expect(fromWeb['name'], equals('网页好友'));

    // 3. Unwrap chat frame preserving inner type='phrase'
    final chatOut = NetworkService.unwrapBroadcastPayload(wireFrame);
    expect(chatOut['type'], equals('phrase'));
    expect(chatOut['content'], equals('碰得漂亮！'));

    // 4. Unwrap double-wrapped REST fallback frame
    final fromRest = NetworkService.unwrapBroadcastPayload({
      'type': 'broadcast',
      'event': 'assign',
      'payload': {
        'type': 'broadcast',
        'event': 'assign',
        'payload': {'to': 'c_ios_1', 'seat': 1},
      },
    });
    expect(fromRest['to'], equals('c_ios_1'));
    expect(fromRest['seat'], equals(1));

    // 5. Backwards compatibility with legacy flat payload
    final fromLegacy = NetworkService.unwrapBroadcastPayload({
      'clientId': 'c_old',
      'name': '旧版',
      'type': 'broadcast',
      'event': 'join',
    });
    expect(fromLegacy['clientId'], equals('c_old'));
  });

  test('UpdateService compares semver and SideStore buildVersion accurately', () {
    expect(
      UpdateService.isNewerVersion(
        remoteVersion: '4.3.0',
        remoteBuild: '30',
        localVersion: '4.2.0',
        localBuild: '22',
      ),
      isTrue,
    );
    expect(
      UpdateService.isNewerVersion(
        remoteVersion: '4.2.0',
        remoteBuild: '25',
        localVersion: '4.2.0',
        localBuild: '22',
      ),
      isTrue,
    );
    expect(
      UpdateService.isNewerVersion(
        remoteVersion: '4.2.0',
        remoteBuild: '22',
        localVersion: '4.2.0',
        localBuild: '22',
      ),
      isFalse,
    );
    expect(
      UpdateService.isNewerVersion(
        remoteVersion: '4.1.0',
        remoteBuild: '99',
        localVersion: '4.2.0',
        localBuild: '22',
      ),
      isFalse,
    );
  });

  testWidgets('LobbyScreen renders luxury title, update badge & launches single player cleanly', (tester) async {
    final ctrl = GameController();
    addTearDown(ctrl.dispose);

    await pumpViewport(tester, ctrl, const Size(844, 390));

    expect(find.text('打 麻 将'), findsOneWidget);
    expect(find.text('开始单人对局'), findsOneWidget);
    expect(find.text('好友联机对战'), findsOneWidget);
    expect(find.text('v4.3.2 Native'), findsOneWidget);

    // Simulate SideStore update discovery -> glowing update pill appears cleanly!
    ctrl.availableUpdate = const AppUpdateInfo(
      version: '4.4.0',
      buildVersion: '40',
      date: '2026-12-04T00:00:00Z',
      notes: '测试新版本更新内容',
      downloadUrl: 'https://example.com/app.ipa',
      sizeBytes: 12800000,
    );
    ctrl.notifyListeners();
    await tester.pump(const Duration(milliseconds: 150));
    expect(find.text('✨ 新版 v4.4.0'), findsOneWidget);

    await tester.tap(find.text('开始单人对局'));
    await tester.pump(const Duration(milliseconds: 500));

    expect(ctrl.inGame, isTrue);
    expect(find.byType(CompassConsole), findsOneWidget);
    expect(find.byType(MahjongTileWidget), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('TableScreen has ZERO overflow AND ZERO geometric overlap (Prompt vs Hand, Compass Winds vs LED) across iPhone sizes', (tester) async {
    for (final viewport in const [Size(740, 360), Size(844, 390), Size(932, 430), Size(1280, 720)]) {
      final ctrl = GameController();
      await pumpViewport(tester, ctrl, viewport);
      ctrl.startSinglePlayer();
      await tester.pump(const Duration(milliseconds: 600));

      // Verify crisp native gold HUD labels exist
      expect(find.text('音效'), findsOneWidget);
      expect(find.text('音乐'), findsOneWidget);

      // 1. Verify Turn Prompt does NOT overlap human hand tiles!
      ctrl.turnPromptText = '🔔 轮到您出牌，点击或上滑手牌即可出牌';
      ctrl.notifyListeners();
      await tester.pump();
      final promptFinder = find.text('🔔 轮到您出牌，点击或上滑手牌即可出牌');
      expect(promptFinder, findsOneWidget);
      final promptRect = tester.getRect(promptFinder);

      // Find the lowest row of MahjongTileWidgets (human hand tiles)
      final tileWidgets = find.byType(MahjongTileWidget);
      var handTop = double.infinity;
      for (final el in tileWidgets.evaluate()) {
        final box = el.renderObject as RenderBox;
        final rect = box.localToGlobal(Offset.zero) & box.size;
        if (rect.bottom > viewport.height - 40 && rect.height >= 38) {
          if (rect.top < handTop) handTop = rect.top;
        }
      }
      expect(
        promptRect.bottom,
        lessThanOrEqualTo(handTop),
        reason: 'Turn prompt overlapped hand tiles at $viewport! promptBottom=${promptRect.bottom} > handTop=$handTop',
      );

      // 2. Verify CompassConsole 4 wind badges have ZERO overlap with center timer text!
      final compassFinder = find.byType(CompassConsole);
      expect(compassFinder, findsOneWidget);
      final compassRect = tester.getRect(compassFinder);
      final innerDiameter = compassRect.width * 0.52;
      final innerRect = Rect.fromCenter(
        center: compassRect.center,
        width: innerDiameter,
        height: innerDiameter,
      );
      for (final wind in const ['东', '南', '西', '北']) {
        final wf = find.descendant(of: compassFinder, matching: find.text(wind));
        expect(wf, findsOneWidget);
        final wRect = tester.getRect(wf);
        expect(
          wRect.overlaps(innerRect),
          isFalse,
          reason: 'Compass wind "$wind" ($wRect) overlapped inner LED ($innerRect) at $viewport!',
        );
      }

      expect(tester.takeException(), isNull, reason: 'Overflow or error at viewport $viewport');

      ctrl.dispose();
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });

  testWidgets('Wild Chi Choice Tray & Wild Tile discard lock work as specified', (tester) async {
    final ctrl = GameController();
    addTearDown(ctrl.dispose);

    await pumpViewport(tester, ctrl, const Size(844, 390));
    ctrl.startSinglePlayer();
    await tester.pump(const Duration(milliseconds: 400));

    // Inject a wild tile into human hand and tap it -> MUST show forbidden toast & keep tile!
    ctrl.players[0].hand[0] = kWildTile;
    final lenBefore = ctrl.players[0].hand.length;
    ctrl.onHumanTileTap(kWildTile, 0);
    await tester.pump();
    expect(ctrl.players[0].hand.length, equals(lenBefore));
    expect(ctrl.toastText, contains('禁止打出'));

    // Open Wild Chi choice tray (3万 + 飞 eating 4万 -> 代2万 & 代5万)
    final opts = MahjongEngine.findChiOptions([2, kWildTile], 3);
    ctrl.openChiChoices(opts);
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.text('✨ 飞代2万'), findsOneWidget);
    expect(find.text('✨ 飞代5万'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Settlement overlay displays pattern badges & revealed hands cleanly', (tester) async {
    final ctrl = GameController();
    addTearDown(ctrl.dispose);

    await pumpViewport(tester, ctrl, const Size(844, 390));
    ctrl.startSinglePlayer();
    await tester.pump(const Duration(milliseconds: 400));

    // Force a clean 四飞天胡 win and display Settlement dialog
    ctrl.players[0].hand = [0, 1, 2, 5, 6, 7, 12, 13, 14, kWildTile, kWildTile, kWildTile, kWildTile];
    ctrl.endRoundWin(0, 0, true, isOpening: true, isOpeningFourWilds: true);
    ctrl.reopenSettlement();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.textContaining('四飞天胡'), findsWidgets);
    expect(find.text('再来一局'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Chi/Peng/Gang VFX plays once and NEVER replays when toasts or banners toggle', (tester) async {
    final ctrl = GameController();
    addTearDown(ctrl.dispose);

    await pumpViewport(tester, ctrl, const Size(844, 390));
    ctrl.startSinglePlayer();
    await tester.pump(const Duration(milliseconds: 400));

    // 1. Trigger Chi VFX -> should appear cleanly while animating
    ctrl.triggerVfx('吃', '飞代2万', 'chi');
    final playedChiEvent = ctrl.activeVfx!;
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.text('吃'), findsOneWidget);
    expect(find.text('飞代2万'), findsOneWidget);

    // 2. Let the 1150ms Chi animation finish -> must auto-clear both UI and controller state
    await tester.pump(const Duration(milliseconds: 1050));
    await tester.pump();
    expect(find.text('吃'), findsNothing);
    expect(ctrl.activeVfx, isNull);

    // 3. Repeatedly toggle toastText & reconnectBanner (the exact sequence that used to remount VfxOverlay on every discard!)
    for (var i = 0; i < 4; i++) {
      ctrl.toastText = '雀神阿强 打出【${i + 1}万】';
      ctrl.notifyListeners();
      await tester.pump(const Duration(milliseconds: 120));
      expect(find.text('吃'), findsNothing, reason: 'Chi VFX replayed when toast appeared (iter $i)');

      ctrl.reconnectBanner = i.isEven ? '网络重连中...' : null;
      ctrl.notifyListeners();
      await tester.pump(const Duration(milliseconds: 120));
      expect(find.text('吃'), findsNothing, reason: 'Chi VFX replayed when reconnectBanner toggled (iter $i)');

      ctrl.toastText = null;
      ctrl.notifyListeners();
      await tester.pump(const Duration(milliseconds: 120));
      expect(find.text('吃'), findsNothing, reason: 'Chi VFX replayed when toast dismissed (iter $i)');
    }
    ctrl.reconnectBanner = null;
    ctrl.notifyListeners();
    await tester.pump();

    // 4. Even if the exact same completed VfxEvent object were re-fed, Expando dedup prevents replay
    ctrl.activeVfx = playedChiEvent;
    ctrl.toastText = '模拟旧事件残留';
    ctrl.notifyListeners();
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.text('吃'), findsNothing);

    // 5. A genuinely new VFX event ('碰') MUST still play normally once and clear cleanly
    ctrl.triggerVfx('碰', '碰五万', 'peng');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.text('碰'), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 1050));
    await tester.pump();
    expect(find.text('碰'), findsNothing);
    expect(ctrl.activeVfx, isNull);
    expect(tester.takeException(), isNull);
  });
}
