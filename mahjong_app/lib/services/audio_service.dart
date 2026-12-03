import 'dart:async';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../engine/mahjong_engine.dart';

/// Native iOS/Android Studio Audio, 4-Character Voice Pack & Haptic Engine (v4.1.0)
///
/// Architecture:
/// - 4-Channel SFX Pool (`audio/sfx/*.mp3`): 3-layer physical bone-porcelain tile impacts,
///   Tanggu drum, bronze gong, bamboo clapper & gold coin cascade.
/// - Dedicated Character Voice Channel (`audio/voice/v0..v3/*.mp3`): Pre-recorded studio-mastered
///   4-seat persona voice pack (v0: 爽朗女声, v1: 霸气男声, v2: 俏皮女生, v3: 沉稳大叔) with
///   zero-latency playback & automatic BGM ducking. Drop any real recording into those paths to replace!
/// - Seamless Guzheng BGM Loop (`audio/sfx/bgm_guzheng.mp3`).
/// - Silent native TTS fallback only for unrecognized custom text.
class AudioService {
  AudioService._();
  static final AudioService instance = AudioService._();

  static const List<String> _phraseTable = [
    '快点出牌啊，花儿都谢了',
    '手气太旺了，谁来挡我',
    '碰得漂亮！多谢各位',
    '这把我要自摸，通通给钱',
    '不要慌，牌局才刚刚开始',
    '这牌也能点炮？太可惜了',
  ];

  static const Map<String, String> _patternClipMap = {
    '四飞天胡': 'pat_sifeitianhu',
    '天胡': 'pat_tianhu',
    '四飞齐聚': 'pat_sifeiqiju',
    '十三幺': 'pat_shisanyao',
    '字一色': 'pat_ziyise',
    '清一色': 'pat_qingyise',
    '大三元': 'pat_dasanyuan',
    '豪华七对': 'pat_haohuaqidui',
    '七对子': 'pat_qiduizi',
    '混一色': 'pat_hunyise',
    '碰碰胡': 'pat_pengpenghu',
    '杠上开花': 'pat_gangshangkaihua',
    '海底捞月': 'pat_haidilaoyue',
  };

  final List<AudioPlayer> _sfxPool = [];
  int _sfxCursor = 0;
  AudioPlayer? _voicePlayer;
  AudioPlayer? _bgmPlayer;
  FlutterTts? _tts;
  Timer? _duckRestoreTimer;

  bool _initialized = false;
  bool _muted = false;
  bool _voiceMuted = false;
  bool _bgmMuted = false;
  double _bgmVolume = 0.30;
  bool _bgmStarted = false;

  bool get muted => _muted;
  bool get voiceMuted => _voiceMuted;
  bool get bgmMuted => _bgmMuted;
  double get bgmVolume => _bgmVolume;

  Future<void> init() async {
    if (_initialized) return;
    _initialized = true;

    try {
      final prefs = await SharedPreferences.getInstance();
      _muted = prefs.getBool('mj_muted') ?? false;
      _voiceMuted = prefs.getBool('mj_voice_muted') ?? false;
      _bgmMuted = prefs.getBool('mj_bgm_muted') ?? false;
      _bgmVolume = prefs.getDouble('mj_bgm_vol') ?? 0.30;
    } catch (_) {}

    // Configure global audio context so BGM + 3-Layer SFX + Voice Pack mix cleanly on iOS & Android
    try {
      await AudioPlayer.global.setAudioContext(AudioContext(
        iOS: AudioContextIOS(
          category: AVAudioSessionCategory.playback,
          options: const {AVAudioSessionOptions.mixWithOthers},
        ),
        android: const AudioContextAndroid(
          isSpeakerphoneOn: false,
          stayAwake: false,
          contentType: AndroidContentType.sonification,
          usageType: AndroidUsageType.game,
          audioFocus: AndroidAudioFocus.none,
        ),
      ));
    } catch (_) {}

    // 4-channel SFX pool + dedicated Voice channel + looping BGM channel
    try {
      for (var i = 0; i < 4; i++) {
        final p = AudioPlayer();
        await p.setReleaseMode(ReleaseMode.stop);
        _sfxPool.add(p);
      }
      _voicePlayer = AudioPlayer();
      await _voicePlayer!.setReleaseMode(ReleaseMode.stop);

      _bgmPlayer = AudioPlayer();
      await _bgmPlayer!.setReleaseMode(ReleaseMode.loop);
    } catch (_) {}

    // Initialize native Mandarin TTS strictly as fallback for unknown custom chat strings
    try {
      _tts = FlutterTts();
      await _tts!.setLanguage('zh-CN');
      await _tts!.setSpeechRate(0.54);
      await _tts!.setVolume(1.0);
      await _tts!.awaitSpeakCompletion(false);
    } catch (_) {}
  }

  Future<void> setMuted(bool val) async {
    _muted = val;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('mj_muted', _muted);
      if (_muted) {
        await _voicePlayer?.stop();
        await _tts?.stop();
      }
    } catch (_) {}
  }

  Future<void> setVoiceMuted(bool val) async {
    _voiceMuted = val;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('mj_voice_muted', _voiceMuted);
      if (_voiceMuted) {
        await _voicePlayer?.stop();
        await _tts?.stop();
      }
    } catch (_) {}
  }

  Future<void> setBgmMuted(bool val) async {
    _bgmMuted = val;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('mj_bgm_muted', _bgmMuted);
    } catch (_) {}
    if (_bgmMuted) {
      await stopBGM();
    } else {
      await startBGM();
    }
  }

  Future<void> setBgmVolume(double vol) async {
    _bgmVolume = vol.clamp(0.0, 1.0);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setDouble('mj_bgm_vol', _bgmVolume);
      if (!_bgmMuted) {
        await _bgmPlayer?.setVolume(_bgmVolume);
      }
    } catch (_) {}
  }

  Future<void> startBGM() async {
    if (_bgmMuted || _bgmPlayer == null) return;
    try {
      if (!_bgmStarted) {
        _bgmStarted = true;
        await _bgmPlayer!.play(
          AssetSource('audio/sfx/bgm_guzheng.mp3'),
          volume: _bgmVolume,
        );
      } else {
        await _bgmPlayer!.setVolume(_bgmVolume);
        await _bgmPlayer!.resume();
      }
    } catch (_) {
      _bgmStarted = false;
    }
  }

  Future<void> stopBGM() async {
    try {
      await _bgmPlayer?.pause();
    } catch (_) {}
  }

  /// Gently dip BGM volume briefly when a character speaks a phrase or declares Hu/Zimo
  void _duckBgmTemporarily({int durationMs = 1500}) {
    if (_bgmMuted || !_bgmStarted || _bgmPlayer == null) return;
    _duckRestoreTimer?.cancel();
    try {
      _bgmPlayer!.setVolume((_bgmVolume * 0.45).clamp(0.0, 1.0));
    } catch (_) {}
    _duckRestoreTimer = Timer(Duration(milliseconds: durationMs), () {
      if (!_bgmMuted && _bgmStarted) {
        try {
          _bgmPlayer?.setVolume(_bgmVolume);
        } catch (_) {}
      }
    });
  }

  Future<void> _playSfx(String fileName, {double volume = 1.0}) async {
    if (_muted || _sfxPool.isEmpty) return;
    try {
      final p = _sfxPool[_sfxCursor % _sfxPool.length];
      _sfxCursor++;
      await p.stop();
      await p.play(AssetSource('audio/sfx/$fileName'), volume: volume);
    } catch (e) {
      if (kDebugMode) debugPrint('SFX error ($fileName): $e');
    }
  }

  Future<bool> _playVoiceClip(int seat, String clipName, {double volume = 1.0, int duckMs = 0}) async {
    if (_muted || _voiceMuted || _voicePlayer == null) return true;
    final vIdx = seat.abs() % 4;
    final assetPath = 'audio/voice/v$vIdx/$clipName.mp3';
    try {
      if (duckMs > 0) _duckBgmTemporarily(durationMs: duckMs);
      await _voicePlayer!.stop();
      await _voicePlayer!.play(AssetSource(assetPath), volume: volume);
      return true;
    } catch (e) {
      if (kDebugMode) debugPrint('Voice clip fallback ($assetPath): $e');
      return false;
    }
  }

  /* ==================== 3-Layer Physical Mahjong Table SFX ==================== */
  void playShuffle() {
    _playSfx('shuffle.mp3', volume: 0.92);
    HapticFeedback.lightImpact();
  }

  void playTileClick() {
    _playSfx('tile_click.mp3', volume: 0.72);
    HapticFeedback.selectionClick();
  }

  void playTileDraw() {
    _playSfx('tile_draw.mp3', volume: 0.80);
    HapticFeedback.selectionClick();
  }

  void playTileDrop() {
    _playSfx('tile_drop.mp3', volume: 1.0);
    HapticFeedback.mediumImpact();
  }

  void playForbidden() {
    _playSfx('forbidden.mp3', volume: 0.88);
    HapticFeedback.heavyImpact();
  }

  void playFlower() {
    _playSfx('flower.mp3', volume: 0.88);
    HapticFeedback.lightImpact();
  }

  void playChi() {
    _playSfx('chi.mp3', volume: 0.92);
    HapticFeedback.mediumImpact();
  }

  void playPeng() {
    _playSfx('peng.mp3', volume: 0.96);
    HapticFeedback.heavyImpact();
  }

  void playGang() {
    _playSfx('gang.mp3', volume: 0.98);
    HapticFeedback.heavyImpact();
  }

  void playHu() {
    _duckBgmTemporarily(durationMs: 2200);
    _playSfx('hu.mp3', volume: 0.96);
    HapticFeedback.heavyImpact();
  }

  void playZimo() {
    _duckBgmTemporarily(durationMs: 2400);
    _playSfx('zimo.mp3', volume: 0.98);
    HapticFeedback.heavyImpact();
  }

  void playTianhu() {
    _duckBgmTemporarily(durationMs: 2800);
    _playSfx('tianhu.mp3', volume: 1.0);
    HapticFeedback.heavyImpact();
  }

  void playTick() {
    _playSfx('tick.mp3', volume: 0.74);
    HapticFeedback.selectionClick();
  }

  void playButton() {
    _playSfx('button.mp3', volume: 0.65);
    HapticFeedback.selectionClick();
  }

  void playEmojiSound(String emoji) {
    if (emoji.contains('🤑') || emoji.contains('👑')) {
      _playSfx('coin.mp3', volume: 0.92);
    } else if (emoji.contains('💣')) {
      _playSfx('gang.mp3', volume: 0.85);
    } else if (emoji.contains('🔥') || emoji.contains('👍')) {
      _playSfx('flower.mp3', volume: 0.85);
    } else {
      _playSfx('tile_click.mp3', volume: 0.80);
    }
  }

  /* ==================== 4-Character Expressive Voice Pack ==================== */
  Future<void> speak(String text, {int seat = 0, double? pitch, double? rate}) async {
    if (_muted || _voiceMuted || _tts == null || text.trim().isEmpty) return;
    const seatPitches = [1.03, 0.94, 1.12, 0.90];
    const seatRates = [0.55, 0.52, 0.56, 0.50];
    final idx = seat.abs() % 4;
    try {
      await _tts!.stop();
      await _tts!.setPitch(pitch ?? seatPitches[idx]);
      await _tts!.setSpeechRate(rate ?? seatRates[idx]);
      await _tts!.speak(text);
    } catch (_) {}
  }

  void speakTile(int tile, int seat) {
    if (_muted || _voiceMuted) return;
    if (tile >= 0 && tile < 34) {
      // Slight 45ms delay so bone-tile clack lands right before the voice callout!
      Future.delayed(const Duration(milliseconds: 45), () async {
        final ok = await _playVoiceClip(seat, 'tile_$tile', volume: 0.96);
        if (!ok) {
          final name = tileSpokenName(tile);
          if (name.isNotEmpty) speak(name, seat: seat);
        }
      });
    }
  }

  void speakAction(String action, int seat) {
    if (_muted || _voiceMuted) return;
    final clean = action.replaceAll('！', '').replaceAll('!', '').trim().toLowerCase();
    String? clip;
    if (clean == 'chi' || clean == '吃') {
      clip = 'act_chi';
    } else if (clean == 'peng' || clean == 'pon' || clean == '碰') {
      clip = 'act_peng';
    } else if (clean == '暗杠') {
      clip = 'act_angang';
    } else if (clean == '补杠') {
      clip = 'act_bugang';
    } else if (clean == 'gang' || clean == 'kong' || clean == '杠' || clean == '明杠') {
      clip = 'act_gang';
    } else if (clean == 'hu' || clean == '胡' || clean == '胡牌') {
      clip = 'act_hu';
    } else if (clean == 'zimo' || clean == '自摸') {
      clip = 'act_zimo';
    } else if (clean == 'tianhu' || clean == '天胡' || clean == '四飞天胡') {
      clip = 'act_tianhu';
    } else if (clean == '花杠' || clean == '天花杠') {
      clip = 'act_flower';
    }

    if (clip != null) {
      // 3-Layer Timing: let bone-clack/drum transient hit for 35ms, then voice bursts cleanly on top!
      Future.delayed(const Duration(milliseconds: 35), () async {
        final ok = await _playVoiceClip(seat, clip!, volume: 1.0, duckMs: 1200);
        if (!ok) speak('$action！', seat: seat);
      });
    } else {
      speak('$action！', seat: seat);
    }
  }

  void speakPattern(String patternLabel, int seat) {
    if (_muted || _voiceMuted) return;
    String? clip;
    for (final entry in _patternClipMap.entries) {
      if (patternLabel.contains(entry.key)) {
        clip = entry.value;
        break;
      }
    }
    clip ??= patternLabel.contains('自摸') ? 'act_zimo' : 'act_hu';

    Future.delayed(const Duration(milliseconds: 65), () async {
      final ok = await _playVoiceClip(seat, clip!, volume: 1.0, duckMs: 2200);
      if (!ok) speak(patternLabel, seat: seat, rate: 0.52);
    });
  }

  void speakPhrase(String phrase, int seat) {
    if (_muted || _voiceMuted) return;
    _playSfx('flower.mp3', volume: 0.28);

    final normalized = phrase.replaceAll(RegExp(r'[！!。？?～~\s]'), '');
    int? matchedIdx;
    for (var i = 0; i < _phraseTable.length; i++) {
      final target = _phraseTable[i].replaceAll(RegExp(r'[！!。？?～~\s]'), '');
      if (normalized == target || normalized.contains(target) || target.contains(normalized)) {
        matchedIdx = i;
        break;
      }
    }

    if (matchedIdx != null) {
      Future.delayed(const Duration(milliseconds: 60), () async {
        final ok = await _playVoiceClip(seat, 'phrase_$matchedIdx', volume: 1.0, duckMs: 2400);
        if (!ok) speak(phrase, seat: seat, rate: 0.50);
      });
    } else {
      final clean = phrase.replaceAll(RegExp(r'[～~]'), '！').trim();
      if (clean.isNotEmpty) speak(clean, seat: seat, rate: 0.50);
    }
  }
}
