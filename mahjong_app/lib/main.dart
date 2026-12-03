import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'controllers/game_controller.dart';
import 'screens/lobby_screen.dart';
import 'screens/table_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Fullscreen immersive native mobile gaming experience
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  await SystemChrome.setPreferredOrientations([
    DeviceOrientation.landscapeLeft,
    DeviceOrientation.landscapeRight,
  ]);

  runApp(const MahjongMasterApp());
}

class MahjongMasterApp extends StatefulWidget {
  final GameController? controller;
  const MahjongMasterApp({super.key, this.controller});

  @override
  State<MahjongMasterApp> createState() => _MahjongMasterAppState();
}

class _MahjongMasterAppState extends State<MahjongMasterApp> {
  late final GameController _controller;
  late final bool _ownsController;

  @override
  void initState() {
    super.initState();
    _ownsController = widget.controller == null;
    _controller = widget.controller ?? GameController();
    if (_ownsController) {
      _controller.init();
    }
  }

  @override
  void dispose() {
    if (_ownsController) {
      _controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: '打麻将',
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark(useMaterial3: true).copyWith(
        scaffoldBackgroundColor: const Color(0xFF072617),
        colorScheme: const ColorScheme.dark(
          primary: Color(0xFFD8AF4E),
          secondary: Color(0xFF10B981),
          surface: Color(0xFF092418),
        ),
      ),
      home: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          return AnimatedSwitcher(
            duration: const Duration(milliseconds: 280),
            child: _controller.inGame
                ? TableScreen(key: const ValueKey('table'), controller: _controller)
                : LobbyScreen(key: const ValueKey('lobby'), controller: _controller),
          );
        },
      ),
    );
  }
}
