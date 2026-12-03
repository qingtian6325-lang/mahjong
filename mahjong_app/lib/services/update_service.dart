import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

class AppUpdateInfo {
  final String version;
  final String? buildVersion;
  final String date;
  final String notes;
  final String downloadUrl;
  final int sizeBytes;

  const AppUpdateInfo({
    required this.version,
    this.buildVersion,
    required this.date,
    required this.notes,
    required this.downloadUrl,
    required this.sizeBytes,
  });

  String get sizeLabel => '${(sizeBytes / 1048576).toStringAsFixed(1)} MB';
}

/// Native iOS SideStore / AltStore & GitHub Releases Auto-Update Service (v4.2.0)
/// Uses zero external plugins: reads actual CFBundleShortVersionString & CFBundleVersion
/// via MethodChannel and checks `sidestore/apps.json` (with raw GitHub fallback).
class UpdateService {
  UpdateService._();
  static final UpdateService instance = UpdateService._();

  static const String sideStoreSourceUrl =
      'https://qingtian6325-lang.github.io/mahjong/sidestore/apps.json';
  static const String rawSourceUrl =
      'https://raw.githubusercontent.com/qingtian6325-lang/mahjong/main/sidestore/apps.json';
  static const String sideStoreGuideUrl =
      'https://qingtian6325-lang.github.io/mahjong/sidestore/';
  static const String sideStoreDeepLink =
      'sidestore://source?url=https://qingtian6325-lang.github.io/mahjong/sidestore/apps.json';
  static const String altStoreDeepLink =
      'altstore://source?url=https://qingtian6325-lang.github.io/mahjong/sidestore/apps.json';
  static const String releasesPageUrl =
      'https://github.com/qingtian6325-lang/mahjong/releases/latest';

  static const MethodChannel _channel = MethodChannel('com.qingtian.mahjong/platform');

  String installedVersion = '4.3.1';
  String installedBuild = '24';

  Future<void> loadInstalledVersion() async {
    try {
      final res = await _channel.invokeMapMethod<String, dynamic>('getAppVersion');
      if (res != null) {
        final v = res['version']?.toString().trim();
        final b = res['build']?.toString().trim();
        if (v != null && v.isNotEmpty) installedVersion = v;
        if (b != null && b.isNotEmpty) installedBuild = b;
      }
    } catch (_) {
      // Fallback safely in widget tests or non-mobile environments
    }
  }

  String get versionFooterLabel => '版本 $installedVersion (build $installedBuild)';

  Future<bool> openUrl(String url) async {
    try {
      final ok = await _channel.invokeMethod<bool>('openUrl', {'url': url});
      return ok == true;
    } catch (_) {
      return false;
    }
  }

  Future<bool> openSideStoreSource() async {
    final ok = await openUrl(sideStoreDeepLink);
    if (!ok) {
      return openUrl(sideStoreGuideUrl);
    }
    return true;
  }

  Future<bool> openAltStoreSource() async {
    final ok = await openUrl(altStoreDeepLink);
    if (!ok) {
      return openUrl(sideStoreGuideUrl);
    }
    return true;
  }

  /// Compare semantic versions + build numbers (matches SideStore/AltStore upgrade logic!)
  static bool isNewerVersion({
    required String remoteVersion,
    String? remoteBuild,
    required String localVersion,
    required String localBuild,
  }) {
    final rParts = _parseSemver(remoteVersion);
    final lParts = _parseSemver(localVersion);
    for (var i = 0; i < 3; i++) {
      if (rParts[i] > lParts[i]) return true;
      if (rParts[i] < lParts[i]) return false;
    }
    final rb = int.tryParse(remoteBuild ?? '') ?? 0;
    final lb = int.tryParse(localBuild) ?? 0;
    return rb > 0 && lb > 0 && rb > lb;
  }

  static List<int> _parseSemver(String raw) {
    final clean = raw.replaceFirst(RegExp(r'^v'), '').split('+').first.split('-').first;
    final parts = clean.split('.').map((p) => int.tryParse(p) ?? 0).toList();
    while (parts.length < 3) {
      parts.add(0);
    }
    return parts.sublist(0, 3);
  }

  Future<AppUpdateInfo?> fetchLatestUpdate() async {
    for (final baseUrl in [sideStoreSourceUrl, rawSourceUrl]) {
      final info = await _fetchFromUrl('$baseUrl?t=${DateTime.now().millisecondsSinceEpoch}');
      if (info != null) {
        if (isNewerVersion(
          remoteVersion: info.version,
          remoteBuild: info.buildVersion,
          localVersion: installedVersion,
          localBuild: installedBuild,
        )) {
          return info;
        }
        return null; // Successfully fetched and already up to date
      }
    }
    return null;
  }

  Future<AppUpdateInfo?> _fetchFromUrl(String url) async {
    HttpClient? client;
    try {
      client = HttpClient()..connectionTimeout = const Duration(seconds: 6);
      final req = await client.getUrl(Uri.parse(url));
      req.headers.set(HttpHeaders.acceptHeader, 'application/json');
      final resp = await req.close().timeout(const Duration(seconds: 8));
      if (resp.statusCode != 200) return null;
      final body = await resp.transform(utf8.decoder).join();
      final jsonMap = jsonDecode(body) as Map<String, dynamic>;
      final apps = jsonMap['apps'] as List?;
      if (apps == null || apps.isEmpty) return null;
      final app = Map<String, dynamic>.from(apps.first as Map);
      final versions = app['versions'] as List?;
      if (versions == null || versions.isEmpty) return null;
      final latest = Map<String, dynamic>.from(versions.first as Map);
      final ver = latest['version']?.toString() ?? '';
      if (ver.isEmpty) return null;
      return AppUpdateInfo(
        version: ver,
        buildVersion: latest['buildVersion']?.toString(),
        date: latest['date']?.toString() ?? '',
        notes: latest['localizedDescription']?.toString() ?? '发现新版本 v$ver',
        downloadUrl: latest['downloadURL']?.toString() ?? releasesPageUrl,
        sizeBytes: (latest['size'] as num?)?.toInt() ?? 0,
      );
    } catch (e) {
      if (kDebugMode) debugPrint('Update check error ($url): $e');
      return null;
    } finally {
      client?.close(force: true);
    }
  }
}
