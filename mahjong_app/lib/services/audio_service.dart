import 'dart:async';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../engine/mahjong_engine.dart';

/// Native iOS/Android Audio, Haptic & Mandarin Voice Engine (v4.0.0)
/// Plays studio-synthesized bone-porcelain WAV SFX, seamless Guzheng pentatonic BGM,
/// native AVSpeechSynthesizer / Android TTS Mandarin voice callouts, and HapticFeedback.
class AudioService {
  AudioService._();
  static final AudioService instance = AudioService._();

  final List<AudioPlayer> _sfxPool = [];
  int _sfxCursor = 0;
  AudioPlayer? _bgmPlayer;
  FlutterTts? _tts;

  bool _initialized = false;
  bool _muted = false;
  bool _voiceMuted = false;
  bool _bgmMuted = false;
  double _bgmVolume = 0.34;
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
      _bgmVolume = prefs.getDouble('mj_bgm_vol') ?? 0.34;
    } catch (_) {}

    // Configure global audio context so BGM + SFX + TTS mix smoothly on iOS & Android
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

    // Create 4-channel SFX pool for zero-cutoff rapid mahjong clacks
    try {
      for (var i = 0; i < 4; i++) {
        final p = AudioPlayer();
        await p.setReleaseMode(ReleaseMode.stop);
        _sfxPool.add(p);
      }
      _bgmPlayer = AudioPlayer();
      await _bgmPlayer!.setReleaseMode(ReleaseMode.loop);
    } catch (_) {}

    // Initialize native Mandarin TTS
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
      if (_muted) await _tts?.stop();
    } catch (_) {}
  }

  Future<void> setVoiceMuted(bool val) async {
    _voiceMuted = val;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('mj_voice_muted', _voiceMuted);
      if (_voiceMuted) await _tts?.stop();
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
          AssetSource('audio/bgm_guzheng.wav'),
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

  Future<void> _playAsset(String fileName, {double volume = 1.0}) async {
    if (_muted || _sfxPool.isEmpty) return;
    try {
      final p = _sfxPool[_sfxCursor % _sfxPool.length];
      _sfxCursor++;
      await p.stop();
      await p.play(AssetSource('audio/$fileName'), volume: volume);
    } catch (e) {
      if (kDebugMode) debugPrint('SFX error ($fileName): $e');
    }
  }

  void playShuffle() {
    _playAsset('shuffle.wav', volume: 0.9);
    HapticFeedback.lightImpact();
  }

  void playTileClick() {
    _playAsset('tile_click.wav', volume: 0.72);
    HapticFeedback.selectionClick();
  }

  void playTileDraw() {
    _playAsset('tile_draw.wav', volume: 0.8);
    HapticFeedback.selectionClick();
  }

  void playTileDrop() {
    _playAsset('tile_drop.wav', volume: 1.0);
    HapticFeedback.mediumImpact();
  }

  void playForbidden() {
    _playAsset('forbidden.wav', volume: 0.85);
    HapticFeedback.heavyImpact();
  }

  void playFlower() {
    _playAsset('flower.wav', volume: 0.88);
    HapticFeedback.lightImpact();
  }

  void playChi() {
    _playAsset('chi.wav', volume: 0.95);
    HapticFeedback.mediumImpact();
  }

  void playPeng() {
    _playAsset('peng.wav', volume: 1.0);
    HapticFeedback.heavyImpact();
  }

  void playGang() {
    _playAsset('gang.wav', volume: 1.0);
    HapticFeedback.heavyImpact();
  }

  void playHu() {
    _playAsset('hu.wav', volume: 1.0);
    HapticFeedback.heavyImpact();
  }

  void playZimo() {
    _playAsset('zimo.wav', volume: 1.0);
    HapticFeedback.heavyImpact();
  }

  void playTianhu() {
    _playAsset('tianhu.wav', volume: 1.0);
    HapticFeedback.heavyImpact();
  }

  void playTick() {
    _playAsset('tick.wav', volume: 0.72);
    HapticFeedback.selectionClick();
  }

  void playButton() {
    _playAsset('button.wav', volume: 0.65);
    HapticFeedback.selectionClick();
  }

  void playEmojiSound(String emoji) {
    if (emoji.contains('🤑') || emoji.contains('👑')) {
      _playAsset('coin.wav', volume: 0.9);
    } else if (emoji.contains('💣')) {
      _playAsset('gang.wav', volume: 0.85);
    } else if (emoji.contains('🔥') || emoji.contains('👍')) {
      _playAsset('flower.wav', volume: 0.85);
    } else {
      _playAsset('tile_click.wav', volume: 0.8);
    }
  }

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
    final name = tileSpokenName(tile);
    if (name.isNotEmpty) {
      Future.delayed(const Duration(milliseconds: 55), () {
        speak(name, seat: seat);
      });
    }
  }

  void speakAction(String action, int seat) {
    final clean = action.replaceAll('！', '').replaceAll('!', '').trim();
    const map = {
      'peng': '碰！',
      'pon': '碰！',
      '碰': '碰！',
      'gang': '杠！',
      'kong': '杠！',
      '杠': '杠！',
      'chi': '吃！',
      '吃': '吃！',
      'hu': '胡牌！',
      '胡': '胡牌！',
      '胡牌': '胡牌！',
      'zimo': '自摸！',
      '自摸': '自摸！',
      '花杠': '花杠！',
      '天花杠': '天花杠！',
    };
    speak(map[clean.toLowerCase()] ?? '$clean！', seat: seat);
  }

  void speakPattern(String patternLabel, int seat) {
    speak(patternLabel, seat: seat, rate: 0.52);
  }

  void speakPhrase(String phrase, int seat) {
    _playAsset('flower.wav', volume: 0.35);
    final clean = phrase.replaceAll(RegExp(r'[～~]'), '！').trim();
    if (clean.isNotEmpty) {
      speak(clean, seat: seat, rate: 0.50);
    }
  }
}
