import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';
import '../controllers/game_controller.dart';
import '../engine/mahjong_engine.dart';
import '../services/network_service.dart';
import '../services/update_service.dart';
import '../theme/parlor_theme.dart';
import 'mahjong_tile_widget.dart';

/// Shared luxury emerald-gold modal shell that cleanly fits compact landscape phone screens.
class ParlorDialogShell extends StatelessWidget {
  final TableTheme theme;
  final String title;
  final String? subtitle;
  final Widget child;
  final Widget? footer;
  final VoidCallback? onClose;
  final double maxWidth;
  final double maxHeightFactor;

  const ParlorDialogShell({
    super.key,
    required this.theme,
    required this.title,
    this.subtitle,
    required this.child,
    this.footer,
    this.onClose,
    this.maxWidth = 640,
    this.maxHeightFactor = 0.88,
  });

  @override
  Widget build(BuildContext context) {
    final pal = ParlorPalette.of(theme);
    final mq = MediaQuery.of(context);
    final maxH = mq.size.height * maxHeightFactor;
    final maxW = (mq.size.width * 0.92).clamp(280.0, maxWidth);

    return Material(
      color: Colors.black.withValues(alpha: 0.68),
      child: Center(
        child: Container(
          constraints: BoxConstraints(maxWidth: maxW, maxHeight: maxH),
          decoration: BoxDecoration(
            color: pal.panelBg,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: pal.goldMid.withValues(alpha: 0.85), width: 1.8),
            boxShadow: const [
              BoxShadow(color: Colors.black87, blurRadius: 28, spreadRadius: 2),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Header
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      pal.goldDark.withValues(alpha: 0.35),
                      pal.goldMid.withValues(alpha: 0.14),
                    ],
                  ),
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
                  border: Border(bottom: BorderSide(color: pal.goldMid.withValues(alpha: 0.45))),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            title,
                            style: parlorText(
                              size: 16,
                              weight: FontWeight.w900,
                              color: pal.goldBright,
                              letterSpacing: 1,
                            ),
                          ),
                          if (subtitle != null && subtitle!.isNotEmpty)
                            Text(
                              subtitle!,
                              style: parlorText(
                                size: 11,
                                weight: FontWeight.w500,
                                color: Colors.white70,
                              ),
                            ),
                        ],
                      ),
                    ),
                    if (onClose != null)
                      InkWell(
                        onTap: onClose,
                        borderRadius: BorderRadius.circular(20),
                        child: Container(
                          padding: const EdgeInsets.all(5),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.10),
                            shape: BoxShape.circle,
                            border: Border.all(color: pal.goldMid.withValues(alpha: 0.5)),
                          ),
                          child: Icon(Icons.close_rounded, size: 18, color: pal.goldBright),
                        ),
                      ),
                  ],
                ),
              ),

              // Scrollable body
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  child: child,
                ),
              ),

              // Optional Footer
              if (footer != null)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.25),
                    borderRadius: const BorderRadius.vertical(bottom: Radius.circular(16)),
                    border: Border(top: BorderSide(color: pal.goldMid.withValues(alpha: 0.3))),
                  ),
                  child: footer,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/* ==================== 1. Online Multiplayer Lobby Dialog ==================== */
class OnlineLobbyOverlay extends StatefulWidget {
  final GameController controller;
  const OnlineLobbyOverlay({super.key, required this.controller});

  @override
  State<OnlineLobbyOverlay> createState() => _OnlineLobbyOverlayState();
}

class _OnlineLobbyOverlayState extends State<OnlineLobbyOverlay> {
  final TextEditingController _codeCtrl = TextEditingController();
  late final TextEditingController _nameCtrl;

  @override
  void initState() {
    super.initState();
    _nameCtrl = TextEditingController(text: widget.controller.playerName);
  }

  @override
  void dispose() {
    _codeCtrl.dispose();
    _nameCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    final pal = ParlorPalette.of(c.theme);
    final connected = c.network.isConnected;
    final roomCode = c.network.code;
    final shareLink = connected ? NetworkService.getShareLink(roomCode) : '';

    return ParlorDialogShell(
      theme: c.theme,
      title: connected ? '🌐 联机房间 · $roomCode' : '🌐 好友联机对局',
      subtitle: connected
          ? '支持 iOS / Android 原生 App 与网页端跨平台同桌'
          : '创建 4 位房号邀请好友，空位自动补强力 AI',
      maxWidth: 660,
      onClose: () {
        if (connected && !c.lobbyStarted && c.players.isEmpty) {
          c.leaveOnlineRoom();
        } else {
          c.closeOnlineLobby();
        }
      },
      footer: connected ? _buildRoomFooter(c, pal) : null,
      child: connected ? _buildRoomBody(c, pal, roomCode, shareLink) : _buildJoinCreateBody(c, pal),
    );
  }

  Widget _buildJoinCreateBody(GameController c, ParlorPalette pal) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // Nickname input
        Row(
          children: [
            Text('我的昵称：', style: parlorText(size: 13, color: pal.goldBright)),
            const SizedBox(width: 8),
            Expanded(
              child: TextField(
                controller: _nameCtrl,
                maxLength: 8,
                style: parlorText(size: 13, color: Colors.white),
                onChanged: (v) => c.setPlayerName(v, updateTable: false),
                decoration: InputDecoration(
                  counterText: '',
                  isDense: true,
                  hintText: '输入昵称（留空随机）',
                  hintStyle: parlorText(size: 12, color: Colors.white38),
                  contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  filled: true,
                  fillColor: Colors.black38,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: BorderSide(color: pal.goldMid.withValues(alpha: 0.5)),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            OutlinedButton(
              onPressed: () {
                final rnd = c.pickRandomName();
                _nameCtrl.text = rnd;
                c.setPlayerName(rnd, updateTable: false);
                c.audio.playButton();
              },
              style: OutlinedButton.styleFrom(
                side: BorderSide(color: pal.goldMid),
                foregroundColor: pal.goldBright,
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              ),
              child: const Text('🎲 随机'),
            ),
          ],
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            // Create Room Card
            Expanded(
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.05),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: pal.goldMid.withValues(alpha: 0.45)),
                ),
                child: Column(
                  children: [
                    Text('🏮 创建新房间', style: parlorText(size: 14, weight: FontWeight.w800, color: pal.goldBright)),
                    const SizedBox(height: 6),
                    Text(
                      '生成专属 4 位房号与二维码，邀好友扫码入座',
                      textAlign: TextAlign.center,
                      style: parlorText(size: 11, color: Colors.white70),
                    ),
                    const SizedBox(height: 10),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        onPressed: () => c.createOnlineRoom(),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFFD97706),
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                        child: Text('立即创建', style: parlorText(size: 13, weight: FontWeight.w900)),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 12),
            // Join Room Card
            Expanded(
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.05),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: pal.goldMid.withValues(alpha: 0.45)),
                ),
                child: Column(
                  children: [
                    Text('🔑 输入房号加入', style: parlorText(size: 14, weight: FontWeight.w800, color: pal.goldBright)),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _codeCtrl,
                      maxLength: 4,
                      textCapitalization: TextCapitalization.characters,
                      textAlign: TextAlign.center,
                      style: parlorText(size: 16, weight: FontWeight.w900, letterSpacing: 5, color: pal.goldBright),
                      decoration: InputDecoration(
                        counterText: '',
                        isDense: true,
                        hintText: '4位房号',
                        hintStyle: parlorText(size: 13, color: Colors.white38, letterSpacing: 1),
                        contentPadding: const EdgeInsets.symmetric(vertical: 8),
                        filled: true,
                        fillColor: Colors.black38,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                    ),
                    const SizedBox(height: 8),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        onPressed: () => c.joinOnlineRoom(_codeCtrl.text),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF059669),
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                        child: Text('加入房间', style: parlorText(size: 13, weight: FontWeight.w900)),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildRoomBody(GameController c, ParlorPalette pal, String roomCode, String shareLink) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Left: QR + Room Code + Copy buttons
        Container(
          width: 175,
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: Colors.black26,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: pal.goldMid.withValues(alpha: 0.4)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('房号', style: parlorText(size: 11, color: Colors.white70)),
              Text(
                roomCode,
                style: parlorText(size: 24, weight: FontWeight.w900, color: pal.goldBright, letterSpacing: 4),
              ),
              const SizedBox(height: 6),
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(8)),
                child: QrImageView(
                  data: shareLink,
                  version: QrVersions.auto,
                  size: 86,
                  padding: EdgeInsets.zero,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                alignment: WrapAlignment.center,
                children: [
                  _miniActionChip('复制房号', Icons.copy_rounded, () {
                    Clipboard.setData(ClipboardData(text: roomCode));
                    c.showToast('已复制房号：$roomCode');
                  }),
                  _miniActionChip('邀请链接', Icons.link_rounded, () {
                    Clipboard.setData(ClipboardData(text: shareLink));
                    c.showToast('已复制跨平台邀请链接');
                  }),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(width: 12),

        // Right: 4 Seat Cards
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '牌桌席位（空位开局自动由高手 AI 补齐）',
                style: parlorText(size: 12, color: pal.goldBright),
              ),
              const SizedBox(height: 8),
              GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: 4,
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 2,
                  mainAxisSpacing: 8,
                  crossAxisSpacing: 8,
                  childAspectRatio: 2.35,
                ),
                itemBuilder: (_, idx) {
                  final seat = idx < c.lobbySeats.length ? c.lobbySeats[idx] : null;
                  final isMe = c.me == idx;
                  return Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: seat != null
                          ? Colors.white.withValues(alpha: 0.08)
                          : Colors.black.withValues(alpha: 0.22),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: isMe
                            ? pal.goldBright
                            : (seat?.ready == true
                                ? const Color(0xFF34D399)
                                : pal.goldMid.withValues(alpha: 0.3)),
                        width: isMe ? 1.5 : 1.0,
                      ),
                    ),
                    child: Row(
                      children: [
                        CircleAvatar(
                          radius: 15,
                          backgroundColor: seat != null ? pal.goldDark : Colors.white12,
                          child: Text(
                            seat != null
                                ? (seat.name.isEmpty ? '雀' : String.fromCharCode(seat.name.runes.first))
                                : kWinds[idx],
                            style: parlorText(size: 13, weight: FontWeight.w900, color: pal.goldBright),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                seat != null ? '${seat.name}${isMe ? " (我)" : ""}' : '空位 · AI 候补',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: parlorText(
                                  size: 12,
                                  weight: FontWeight.w800,
                                  color: seat != null ? Colors.white : Colors.white54,
                                ),
                              ),
                              Text(
                                seat == null
                                    ? '${kWinds[idx]}风位'
                                    : (seat.host
                                        ? '👑 房主'
                                        : (seat.ready ? '✅ 已准备' : '⏳ 等待准备')),
                                style: parlorText(
                                  size: 10,
                                  color: seat == null
                                      ? Colors.white38
                                      : (seat.ready || seat.host
                                          ? const Color(0xFF6EE7B7)
                                          : const Color(0xFFFBBF24)),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildRoomFooter(GameController c, ParlorPalette pal) {
    final isHost = c.mode == GameMode.host;
    final guests = c.lobbySeats.skip(1).whereType<LobbySeatInfo>().toList();
    final allReady = guests.every((g) => g.ready);

    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        TextButton.icon(
          onPressed: () => c.leaveOnlineRoom(),
          icon: const Icon(Icons.exit_to_app_rounded, size: 16, color: Color(0xFFFCA5A5)),
          label: Text('退出房间', style: parlorText(size: 12, color: const Color(0xFFFCA5A5))),
        ),
        if (isHost)
          ElevatedButton.icon(
            onPressed: allReady ? () => c.hostStartOnlineGame() : null,
            icon: const Icon(Icons.play_arrow_rounded, size: 18),
            label: Text(
              allReady ? '开局发牌' : '等待全员准备...',
              style: parlorText(size: 13, weight: FontWeight.w900),
            ),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFD97706),
              disabledBackgroundColor: Colors.white12,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
          )
        else
          ElevatedButton.icon(
            onPressed: () => c.toggleMyReady(),
            icon: Icon(c.network.myReady ? Icons.check_circle_rounded : Icons.radio_button_unchecked, size: 18),
            label: Text(
              c.network.myReady ? '已准备（点击取消）' : '点击准备',
              style: parlorText(size: 13, weight: FontWeight.w900),
            ),
            style: ElevatedButton.styleFrom(
              backgroundColor: c.network.myReady ? const Color(0xFF059669) : const Color(0xFFD97706),
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
          ),
      ],
    );
  }

  Widget _miniActionChip(String label, IconData icon, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: Colors.white24),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 12, color: const Color(0xFFFFE58F)),
            const SizedBox(width: 4),
            Text(label, style: parlorText(size: 10.5, color: Colors.white)),
          ],
        ),
      ),
    );
  }
}

/* ==================== 2. Rich Settlement Dialog ==================== */
class SettlementOverlay extends StatelessWidget {
  final GameController controller;
  const SettlementOverlay({super.key, required this.controller});

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final pal = ParlorPalette.of(c.theme);
    final isDraw = c.winnerSeat < 0 || c.winnerSeat >= c.players.length;
    final winnerName = isDraw ? '' : c.players[c.winnerSeat].name;
    final pat = c.winPatterns;
    final title = isDraw
        ? '🀄 第 ${c.round} 局 · 流 局'
        : '🎉 $winnerName · ${pat?.primaryTitle ?? (c.isZimo ? "自摸胡" : "胡牌")}！';
    final sub = isDraw
        ? '牌墙已摸完，本局无人胡牌（庄家连庄）'
        : (c.isZimo ? '三家各付 4 分 (+12) · 下局由 $winnerName 坐庄' : '点炮者付 4 分，其余两家各 2 分 (+8) · 下局坐庄');

    return ParlorDialogShell(
      theme: c.theme,
      title: title,
      subtitle: sub,
      maxWidth: 740,
      maxHeightFactor: 0.90,
      onClose: c.dismissSettlement,
      footer: Row(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          OutlinedButton(
            onPressed: c.dismissSettlement,
            style: OutlinedButton.styleFrom(
              side: BorderSide(color: pal.goldMid),
              foregroundColor: pal.goldBright,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            child: Text('查看牌桌', style: parlorText(size: 13, color: pal.goldBright)),
          ),
          const SizedBox(width: 10),
          if (c.mode != GameMode.guest)
            ElevatedButton.icon(
              onPressed: c.nextRound,
              icon: const Icon(Icons.skip_next_rounded, size: 18),
              label: Text('再来一局', style: parlorText(size: 13.5, weight: FontWeight.w900)),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFD97706),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
            )
          else
            Text('等待房主开启下一局...', style: parlorText(size: 12, color: Colors.white70)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          // Pattern Prestige Badges
          if (!isDraw && pat != null && pat.badges.isNotEmpty) ...[
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: pat.badges.map((b) {
                return Container(
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(colors: [Color(0xFFB91C1C), Color(0xFF92400E)]),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFFFFE58F), width: 1),
                  ),
                  child: Text(
                    '✦ $b',
                    style: parlorText(size: 11, weight: FontWeight.w800, color: const Color(0xFFFFF8DC)),
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 10),
          ],

          // 4 Players Reveal Rows
          ...List.generate(c.players.length, (idx) {
            final p = c.players[idx];
            final isWin = idx == c.winnerSeat;
            final delta = (c.lastDeltas != null && idx < c.lastDeltas!.length) ? c.lastDeltas![idx] : 0;
            final total = idx < c.scores.length ? c.scores[idx] : 0;

            final handDisplay = List<int>.from(p.hand);
            int? winTileHighlight;
            if (isWin && c.winTile != null) {
              winTileHighlight = c.winTile;
              if (c.isZimo) {
                final wi = handDisplay.lastIndexOf(c.winTile!);
                if (wi >= 0) handDisplay.removeAt(wi);
              }
            }

            return Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: isWin
                    ? const Color(0x33D97706)
                    : Colors.white.withValues(alpha: 0.045),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: isWin ? pal.goldBright : pal.goldMid.withValues(alpha: 0.25),
                  width: isWin ? 1.5 : 1.0,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        '${isWin ? "🏆 " : ""}${p.name}（${kWinds[idx]}）',
                        style: parlorText(
                          size: 12.5,
                          weight: FontWeight.w800,
                          color: isWin ? pal.goldBright : Colors.white,
                        ),
                      ),
                      if (idx == c.dealer) ...[
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                          decoration: BoxDecoration(
                            color: const Color(0xFFB91C1C),
                            borderRadius: BorderRadius.circular(5),
                          ),
                          child: Text('下局庄', style: parlorText(size: 9.5, weight: FontWeight.w800)),
                        ),
                      ],
                      const Spacer(),
                      Text(
                        delta > 0 ? '+$delta' : '$delta',
                        style: parlorText(
                          size: 13.5,
                          weight: FontWeight.w900,
                          color: delta > 0
                              ? const Color(0xFF4ADE80)
                              : (delta < 0 ? const Color(0xFFF87171) : Colors.white70),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Text(
                        '总分 $total',
                        style: parlorText(size: 11.5, color: pal.goldBright.withValues(alpha: 0.9)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        // Exposed Melds
                        for (final m in p.melds) ...[
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: List.generate(m.tiles.length, (ti) {
                              final t = m.tiles[ti];
                              return Padding(
                                padding: const EdgeInsets.only(right: 1.5),
                                child: MahjongTileWidget(
                                  tile: t,
                                  width: 24,
                                  height: 33,
                                  theme: c.theme,
                                  flat: true,
                                  wildAs: (t == kWildTile && m.wildAs != null) ? m.wildAs : null,
                                ),
                              );
                            }),
                          ),
                          const SizedBox(width: 6),
                        ],

                        // Concealed Hand
                        for (final t in handDisplay)
                          Padding(
                            padding: const EdgeInsets.only(right: 1.5),
                            child: MahjongTileWidget(
                              tile: t,
                              width: 25,
                              height: 35,
                              theme: c.theme,
                              flat: true,
                            ),
                          ),

                        // Highlighted Win Tile
                        if (winTileHighlight != null) ...[
                          const SizedBox(width: 7),
                          MahjongTileWidget(
                            tile: winTileHighlight,
                            width: 27,
                            height: 37,
                            theme: c.theme,
                            flat: true,
                            isWinTile: true,
                          ),
                        ],

                        // Flowers
                        if (p.flowers.isNotEmpty) ...[
                          const SizedBox(width: 8),
                          for (final f in p.flowers)
                            Padding(
                              padding: const EdgeInsets.only(right: 1.5),
                              child: MahjongTileWidget(
                                tile: f,
                                width: 20,
                                height: 28,
                                theme: c.theme,
                                flat: true,
                              ),
                            ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }
}

/* ==================== 3. Rules Dialog ==================== */
Future<void> showRulesDialog(BuildContext context, TableTheme theme) {
  return showDialog(
    context: context,
    barrierColor: Colors.transparent,
    builder: (ctx) {
      final pal = ParlorPalette.of(theme);
      Widget ruleCard(String heading, List<String> lines) {
        return Container(
          width: double.infinity,
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.all(11),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.05),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: pal.goldMid.withValues(alpha: 0.35)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(heading, style: parlorText(size: 13.5, weight: FontWeight.w900, color: pal.goldBright)),
              const SizedBox(height: 5),
              for (final ln in lines)
                Padding(
                  padding: const EdgeInsets.only(bottom: 3),
                  child: Text('• $ln', style: parlorText(size: 12, color: Colors.white.withValues(alpha: 0.9), height: 1.35)),
                ),
            ],
          ),
        );
      }

      return ParlorDialogShell(
        theme: theme,
        title: '📖 麻将玩法与「飛」万能牌规则',
        subtitle: 'v4.1.0 豪华立体国风雀馆 · 纯原生引擎',
        onClose: () => Navigator.of(ctx).pop(),
        child: Column(
          children: [
            ruleCard('✨「飛」万能牌核心规则（4张）', const [
              '胡牌全万能：可代替任意万/条/筒/风/箭牌凑成顺子、刻子、将眼，全面支持 8/9+飞 顺子、七对子、豪华七对与十三幺！',
              '四飞齐聚 / 四飞天胡：起手补花后若摸齐 4 张「飛」，开局立即触发【四飞天胡】；对局中凑齐 4 张「飛」亦可直接胡牌。',
              '飞牌吃牌：2 张真牌 或 1 张真牌 + 1 张「飛」皆可吃上家打出的牌，并可自由选择「飛」替代哪个位置（亮牌标注「代X」）；2 张飞不可吃牌。',
              '飞牌碰牌：优先消耗 2 张真牌碰；若仅持 1 张真牌 + 1 张「飛」也可碰牌（按钮标注「含飞」）；2 张飞不可碰牌。',
              '严格禁打：手牌中的「飛」永久锁定禁止打出，点击或上滑均会被拦截保护。',
              '杠牌规则：明杠、暗杠、补杠均须 4 张真实同牌（含飞的碰不可补杠）。',
            ]),
            ruleCard('⚖️ 行牌与优先级', const [
              '全牌共 148 张：万条筒 108 + 风箭 28 + 万能牌「飛」4 + 花牌（春夏秋冬梅兰竹菊）8。',
              '抢牌优先级：胡 > 杠 > 碰 > 吃（仅限吃上家打出的牌）。',
              '吃牌禁打同张：吃牌后本回合禁止立刻打出刚吃进的同张牌（若无其他可出真牌则自动豁免）。',
              '点炮过水：放弃点炮胡牌后，本轮在自己下次摸牌前不可再点炮胡牌。',
            ]),
            ruleCard('💰 简洁计分与牌型荣耀', const [
              '自摸 / 天胡：其余三家各付 4 分（赢家 +12 分）。',
              '点炮胡：点炮者付 4 分，其余两家各付 2 分（赢家 +8 分）。',
              '即时杠分：暗杠、开局天花杠每家 4 分；明杠、补杠、局中花杠每家 2 分。',
              '坐庄规则：谁胡谁下局坐庄，流局则庄家连庄。胡牌自动识别展示清一色、七对子、十三幺、大三元、碰碰胡等 16 种尊贵牌型徽章！',
            ]),
          ],
        ),
      );
    },
  );
}

/* ==================== 4. History Scoreboard Dialog ==================== */
Future<void> showHistoryDialog(BuildContext context, GameController controller) {
  return showDialog(
    context: context,
    barrierColor: Colors.transparent,
    builder: (ctx) {
      final pal = ParlorPalette.of(controller.theme);
      final names = controller.players.length == 4
          ? controller.players.map((p) => p.name).toList()
          : ['东家', '南家', '西家', '北家'];

      return ParlorDialogShell(
        theme: controller.theme,
        title: '🏆 对局战绩与记分册',
        subtitle: '累计共 ${controller.history.length} 笔结算记录',
        onClose: () => Navigator.of(ctx).pop(),
        child: Column(
          children: [
            // Score Summary Banner
            Row(
              children: List.generate(4, (i) {
                final sc = i < controller.scores.length ? controller.scores[i] : 0;
                return Expanded(
                  child: Container(
                    margin: EdgeInsets.only(right: i < 3 ? 6 : 0),
                    padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.06),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: pal.goldMid.withValues(alpha: 0.4)),
                    ),
                    child: Column(
                      children: [
                        Text(names[i], maxLines: 1, overflow: TextOverflow.ellipsis, style: parlorText(size: 11.5, color: pal.goldBright)),
                        const SizedBox(height: 2),
                        Text(
                          sc > 0 ? '+$sc' : '$sc',
                          style: parlorText(
                            size: 17,
                            weight: FontWeight.w900,
                            color: sc > 0 ? const Color(0xFF4ADE80) : (sc < 0 ? const Color(0xFFF87171) : Colors.white),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }),
            ),
            const SizedBox(height: 10),
            if (controller.history.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 20),
                child: Text('暂无结算记录，胡牌或杠牌后将自动记入账本', style: parlorText(size: 12.5, color: Colors.white54)),
              )
            else
              ...controller.history.reversed.map((h) {
                return Container(
                  margin: const EdgeInsets.only(bottom: 6),
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                  decoration: BoxDecoration(
                    color: Colors.black26,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: Colors.white12),
                  ),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: pal.goldDark.withValues(alpha: 0.45),
                          borderRadius: BorderRadius.circular(5),
                        ),
                        child: Text('第${h.round}局', style: parlorText(size: 10.5, color: pal.goldBright)),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        flex: 2,
                        child: Text(h.label, maxLines: 1, overflow: TextOverflow.ellipsis, style: parlorText(size: 12)),
                      ),
                      for (var i = 0; i < 4; i++)
                        SizedBox(
                          width: 36,
                          child: Text(
                            h.deltas[i] > 0 ? '+${h.deltas[i]}' : '${h.deltas[i]}',
                            textAlign: TextAlign.right,
                            style: parlorText(
                              size: 11.5,
                              weight: FontWeight.w800,
                              color: h.deltas[i] > 0
                                  ? const Color(0xFF4ADE80)
                                  : (h.deltas[i] < 0 ? const Color(0xFFF87171) : Colors.white38),
                            ),
                          ),
                        ),
                    ],
                  ),
                );
              }),
          ],
        ),
      );
    },
  );
}

/* ==================== 5. Settings & Theme Dialog ==================== */
Future<void> showSettingsDialog(BuildContext context, GameController controller) {
  return showDialog(
    context: context,
    barrierColor: Colors.transparent,
    builder: (ctx) => _SettingsDialogBody(controller: controller),
  );
}

class _SettingsDialogBody extends StatefulWidget {
  final GameController controller;
  const _SettingsDialogBody({required this.controller});

  @override
  State<_SettingsDialogBody> createState() => _SettingsDialogBodyState();
}

class _SettingsDialogBodyState extends State<_SettingsDialogBody> {
  late final TextEditingController _nameCtrl;

  @override
  void initState() {
    super.initState();
    _nameCtrl = TextEditingController(text: widget.controller.playerName);
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    return AnimatedBuilder(
      animation: c,
      builder: (context, _) {
        final pal = ParlorPalette.of(c.theme);
        return ParlorDialogShell(
          theme: c.theme,
          title: '⚙️ 雀馆设置与声效',
          subtitle: '打麻将 Native · ${c.updater.versionFooterLabel}',
          onClose: () => Navigator.of(context).pop(),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Nickname Row
              Row(
                children: [
                  Text('玩家昵称：', style: parlorText(size: 13, color: pal.goldBright)),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: _nameCtrl,
                      maxLength: 8,
                      style: parlorText(size: 13, color: Colors.white),
                      onSubmitted: (v) => c.setPlayerName(v),
                      onChanged: (v) => c.setPlayerName(v),
                      decoration: InputDecoration(
                        counterText: '',
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                        filled: true,
                        fillColor: Colors.black38,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  OutlinedButton(
                    onPressed: () {
                      final r = c.pickRandomName();
                      _nameCtrl.text = r;
                      c.setPlayerName(r);
                      c.audio.playButton();
                    },
                    style: OutlinedButton.styleFrom(side: BorderSide(color: pal.goldMid), foregroundColor: pal.goldBright),
                    child: const Text('🎲'),
                  ),
                ],
              ),
              const SizedBox(height: 12),

              // Table Themes
              Text('牌桌主题', style: parlorText(size: 13, color: pal.goldBright)),
              const SizedBox(height: 6),
              Row(
                children: TableTheme.values.map((th) {
                  final tp = ParlorPalette.of(th);
                  final active = c.theme == th;
                  return Expanded(
                    child: GestureDetector(
                      onTap: () => c.setTheme(th),
                      child: Container(
                        margin: const EdgeInsets.only(right: 8),
                        padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 8),
                        decoration: BoxDecoration(
                          gradient: LinearGradient(colors: [tp.feltCenter, tp.feltEdge]),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: active ? const Color(0xFFFFE58F) : Colors.white24,
                            width: active ? 2 : 1,
                          ),
                        ),
                        child: Column(
                          children: [
                            Text(tp.label, style: parlorText(size: 12.5, weight: FontWeight.w800, color: tp.goldBright)),
                            Text(active ? '● 使用中' : tp.subtitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: parlorText(size: 9.5, color: Colors.white70)),
                          ],
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: 12),

              // Audio & Screen Switches
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _togglePill('🔊 牌桌音效', !c.audio.muted, () => c.toggleMuted()),
                  _togglePill('🗣️ 普通话语音', !c.audio.voiceMuted, () => c.toggleVoiceMuted()),
                  _togglePill('🎵 古筝背景乐', !c.audio.bgmMuted, () => c.toggleBgmMuted()),
                  _togglePill('📱 锁定横屏', c.lockLandscape, () => c.setLockLandscape(!c.lockLandscape)),
                ],
              ),
              const SizedBox(height: 10),

              // BGM Volume Slider
              Row(
                children: [
                  Text('古筝音量：', style: parlorText(size: 12.5, color: Colors.white70)),
                  Expanded(
                    child: Slider(
                      value: c.audio.bgmVolume,
                      min: 0.0,
                      max: 1.0,
                      activeColor: pal.goldBright,
                      inactiveColor: Colors.white24,
                      onChanged: (v) => c.setBgmVolume(v),
                    ),
                  ),
                  SizedBox(
                    width: 38,
                    child: Text('${(c.audio.bgmVolume * 100).round()}%', style: parlorText(size: 11.5, color: pal.goldBright)),
                  ),
                ],
              ),
              const SizedBox(height: 10),

              // Version & SideStore Auto-Update Card
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(11),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.30),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: pal.goldMid.withValues(alpha: 0.45)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text('🔄 自动更新（SideStore / AltStore）', style: parlorText(size: 12.5, weight: FontWeight.w900, color: pal.goldBright)),
                        const Spacer(),
                        Text(c.updater.versionFooterLabel, style: parlorText(size: 11, color: Colors.white70)),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      c.availableUpdate != null
                          ? '✨ 发现新版本 v${c.availableUpdate!.version}（${c.availableUpdate!.sizeLabel}），可立即前往 SideStore 一键升级！'
                          : '添加官方 SideStore 更新源后，每次发版都会自动推送更新通知，一键无损升级。',
                      style: parlorText(size: 11, color: c.availableUpdate != null ? const Color(0xFF6EE7B7) : Colors.white70),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        _actionChip(
                          c.checkingUpdate ? '⏳ 检查中...' : (c.availableUpdate != null ? '🚀 查看新版本 v${c.availableUpdate!.version}' : '🔄 检查更新'),
                          highlight: c.availableUpdate != null,
                          onTap: () async {
                            if (c.availableUpdate != null) {
                              if (context.mounted) {
                                await showUpdateDialog(context, c, c.availableUpdate!);
                              }
                              return;
                            }
                            final found = await c.checkForUpdates(silent: false);
                            if (found != null && context.mounted) {
                              await showUpdateDialog(context, c, found);
                            }
                          },
                        ),
                        _actionChip(
                          '✨ 添加 SideStore 源',
                          highlight: true,
                          onTap: () => c.openSideStoreSource(),
                        ),
                        _actionChip(
                          '📋 复制源链接',
                          onTap: () {
                            Clipboard.setData(const ClipboardData(text: UpdateService.sideStoreSourceUrl));
                            c.showToast('已复制 SideStore 更新源链接');
                          },
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _actionChip(String label, {bool highlight = false, required VoidCallback onTap}) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(9),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          gradient: highlight
              ? const LinearGradient(colors: [Color(0xFFD97706), Color(0xFF92400E)])
              : null,
          color: highlight ? null : Colors.white.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(9),
          border: Border.all(
            color: highlight ? const Color(0xFFFFE58F) : Colors.white24,
          ),
        ),
        child: Text(label, style: parlorText(size: 11.5, weight: FontWeight.w800, color: const Color(0xFFFFF8DC))),
      ),
    );
  }

  Widget _togglePill(String label, bool enabled, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: enabled ? const Color(0x3310B981) : Colors.black26,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: enabled ? const Color(0xFF34D399) : Colors.white24),
        ),
        child: Text(
          '$label：${enabled ? "开" : "关"}',
          style: parlorText(size: 12, color: enabled ? const Color(0xFF6EE7B7) : Colors.white54),
        ),
      ),
    );
  }
}

/* ==================== 5b. Auto-Update Dialog (SideStore / AltStore) ==================== */
Future<void> showUpdateDialog(
  BuildContext context,
  GameController controller,
  AppUpdateInfo info,
) {
  return showDialog(
    context: context,
    barrierColor: Colors.transparent,
    builder: (ctx) {
      final pal = ParlorPalette.of(controller.theme);
      final buildStr = info.buildVersion != null ? ' (build ${info.buildVersion})' : '';
      return ParlorDialogShell(
        theme: controller.theme,
        title: '🚀 发现新版本 v${info.version}$buildStr',
        subtitle: '当前 ${controller.updater.versionFooterLabel} · 安装包 ${info.sizeLabel}',
        maxWidth: 540,
        onClose: () => Navigator.of(ctx).pop(),
        footer: Wrap(
          spacing: 8,
          runSpacing: 8,
          alignment: WrapAlignment.end,
          children: [
            OutlinedButton(
              onPressed: () {
                Clipboard.setData(const ClipboardData(text: UpdateService.sideStoreSourceUrl));
                controller.showToast('已复制 SideStore 更新源链接');
              },
              style: OutlinedButton.styleFrom(
                side: BorderSide(color: pal.goldMid),
                foregroundColor: pal.goldBright,
              ),
              child: Text('📋 复制源链接', style: parlorText(size: 12, color: pal.goldBright)),
            ),
            OutlinedButton(
              onPressed: () => controller.openUpdateDownload(),
              style: OutlinedButton.styleFrom(
                side: const BorderSide(color: Color(0xFF6EE7B7)),
                foregroundColor: const Color(0xFF6EE7B7),
              ),
              child: Text('⬇️ 直接下载 IPA', style: parlorText(size: 12, color: const Color(0xFF6EE7B7))),
            ),
            ElevatedButton.icon(
              onPressed: () => controller.openSideStoreSource(),
              icon: const Icon(Icons.system_update_rounded, size: 17),
              label: Text('SideStore 一键更新', style: parlorText(size: 12.5, weight: FontWeight.w900)),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFD97706),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('更新内容：', style: parlorText(size: 13, weight: FontWeight.w800, color: pal.goldBright)),
            const SizedBox(height: 6),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(11),
              decoration: BoxDecoration(
                color: Colors.black26,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: pal.goldMid.withValues(alpha: 0.35)),
              ),
              child: Text(
                info.notes,
                style: parlorText(size: 12.5, color: Colors.white, height: 1.45),
              ),
            ),
            const SizedBox(height: 10),
            Text(
              '提示：通过 SideStore 源安装后，打开 SideStore 刷新即可一键无损升级，保留全部本地战绩与偏好设置。',
              style: parlorText(size: 11, color: Colors.white60),
            ),
          ],
        ),
      );
    },
  );
}

/* ==================== 6. Anti-Misclick Hu Confirm Dialog ==================== */
Future<bool> showHuConfirmDialog(BuildContext context, TableTheme theme, String actionLabel) async {
  final res = await showDialog<bool>(
    context: context,
    barrierColor: Colors.black54,
    builder: (ctx) {
      final pal = ParlorPalette.of(theme);
      return AlertDialog(
        backgroundColor: pal.panelBg,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: pal.goldBright, width: 1.5),
        ),
        title: Text('⚠️ 当前已经可以胡牌！', style: parlorText(size: 16, weight: FontWeight.w900, color: pal.goldBright)),
        content: Text(
          '您现在可以直接胡牌，确定要放弃胡牌并改选「$actionLabel」吗？',
          style: parlorText(size: 13, color: Colors.white),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text('取消（我要胡牌）', style: parlorText(size: 13, weight: FontWeight.w800, color: pal.goldBright)),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFB91C1C), foregroundColor: Colors.white),
            child: Text('确认$actionLabel', style: parlorText(size: 12.5, weight: FontWeight.w800)),
          ),
        ],
      );
    },
  );
  return res == true;
}

/* ==================== 7. Quick Chat & Emoji Dialog ==================== */
Future<void> showQuickChatDialog(BuildContext context, GameController controller) {
  return showDialog(
    context: context,
    barrierColor: Colors.black45,
    builder: (ctx) {
      final pal = ParlorPalette.of(controller.theme);
      return ParlorDialogShell(
        theme: controller.theme,
        title: '💬 牌桌互动语音 & 表情',
        maxWidth: 460,
        onClose: () => Navigator.of(ctx).pop(),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: GameController.quickEmojis.map((em) {
                return InkWell(
                  onTap: () {
                    controller.sendQuickChat('emoji', em);
                    Navigator.of(ctx).pop();
                  },
                  borderRadius: BorderRadius.circular(10),
                  child: Container(
                    width: 44,
                    height: 40,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: pal.goldMid.withValues(alpha: 0.4)),
                    ),
                    child: Text(em, style: const TextStyle(fontSize: 22)),
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 12),
            ...GameController.quickPhrases.map((phrase) {
              return Container(
                width: double.infinity,
                margin: const EdgeInsets.only(bottom: 6),
                child: InkWell(
                  onTap: () {
                    controller.sendQuickChat('phrase', phrase);
                    Navigator.of(ctx).pop();
                  },
                  borderRadius: BorderRadius.circular(10),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.06),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: pal.goldMid.withValues(alpha: 0.3)),
                    ),
                    child: Text('🗣️ $phrase', style: parlorText(size: 12.5, color: Colors.white)),
                  ),
                ),
              );
            }),
          ],
        ),
      );
    },
  );
}
