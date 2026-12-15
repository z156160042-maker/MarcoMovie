// SPDX-License-Identifier: GPL-3.0-only
// Mod port (Windows): independent player window.
//
// Flutter Windows is single-window per engine and Marco's player is a
// route inside the main window, so a true second window is done by
// re-launching the same executable as a child process that boots only
// the player. The main process minimizes itself while the child runs
// and restores when the child exits. Any spawn failure falls back to
// the normal in-window player route (caller handles the false return).
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:window_manager/window_manager.dart';
import '../../core/cms_client.dart';
import '../../core/models.dart';
import '../../core/storage_service.dart';
import '../player_screen.dart';

class ModPlayerPayload {
  final String siteKey;
  final String videoId;
  final String title;
  final String poster;
  final int lineIndex;
  final int episodeIndex;
  final int positionMs;
  const ModPlayerPayload({
    required this.siteKey,
    required this.videoId,
    required this.title,
    this.poster = '',
    this.lineIndex = 0,
    this.episodeIndex = 0,
    this.positionMs = 0,
  });
  Map<String, dynamic> toJson() => {
        'siteKey': siteKey, 'videoId': videoId, 'title': title,
        'poster': poster, 'lineIndex': lineIndex,
        'episodeIndex': episodeIndex, 'positionMs': positionMs,
      };
  static ModPlayerPayload? fromJson(Object? raw) {
    if (raw is! Map) return null;
    return ModPlayerPayload(
      siteKey: (raw['siteKey'] ?? '').toString(),
      videoId: (raw['videoId'] ?? '').toString(),
      title: (raw['title'] ?? '').toString(),
      poster: (raw['poster'] ?? '').toString(),
      lineIndex: (raw['lineIndex'] as num?)?.toInt() ?? 0,
      episodeIndex: (raw['episodeIndex'] as num?)?.toInt() ?? 0,
      positionMs: (raw['positionMs'] as num?)?.toInt() ?? 0,
    );
  }
}

class IndependentPlayerWindow {
  static const argPrefix = '--mod-player=';

  /// Parent process args, captured in main() so a --data-dir override
  /// is forwarded to the child (same profile/config).
  static List<String> parentArgs = const [];

  static String? payloadPathFromArgs(List<String> args) {
    for (final a in args) {
      if (a.startsWith(argPrefix)) return a.substring(argPrefix.length);
    }
    return null;
  }

  /// Spawn the child player window. Returns true when the child ran
  /// (main window was minimized and restored); false = use fallback.
  static Future<bool> launch(ModPlayerPayload payload,
      {bool minimizeMain = true}) async {
    if (!Platform.isWindows) return false;
    File? payloadFile;
    try {
      payloadFile = File(
          '${Directory.systemTemp.path}${Platform.pathSeparator}'
          'marco_mod_player_${DateTime.now().millisecondsSinceEpoch}.json');
      await payloadFile.writeAsString(jsonEncode(payload.toJson()));
      final forwarded = parentArgs
          .where((a) => a.startsWith('--data-dir'))
          .toList();
      final process = await Process.start(
        Platform.resolvedExecutable,
        ['$argPrefix${payloadFile.path}', ...forwarded],
        mode: ProcessStartMode.detachedWithStdio,
      );
      if (minimizeMain) {
        try {
          await windowManager.minimize();
        } catch (_) {}
      }
      await process.exitCode;
      if (minimizeMain) {
        try {
          await windowManager.restore();
          await windowManager.focus();
        } catch (_) {}
      }
      return true;
    } catch (_) {
      return false;
    } finally {
      try {
        await payloadFile?.delete();
      } catch (_) {}
    }
  }
}

/// Child-process app: boots storage + client, resolves the site/video,
/// shows only the player, exits when the player route is popped.
class ModPlayerWindowApp extends StatefulWidget {
  final String payloadPath;
  const ModPlayerWindowApp({super.key, required this.payloadPath});

  @override
  State<ModPlayerWindowApp> createState() => _ModPlayerWindowAppState();
}

class _ModPlayerWindowAppState extends State<ModPlayerWindowApp> {
  Widget? _player;
  String _error = '';

  @override
  void initState() {
    super.initState();
    _boot();
  }

  Future<void> _boot() async {
    try {
      final raw = await File(widget.payloadPath).readAsString();
      final payload = ModPlayerPayload.fromJson(jsonDecode(raw));
      if (payload == null) throw StateError('bad payload');
      final storage = await StorageService.init();
      final client = CmsClient();
      final sites = storage.loadAllKnownSitesForOfflinePrivacy();
      CmsSite? site;
      for (final s in sites) {
        if (s.key == payload.siteKey || s.sourceKey == payload.siteKey) {
          site = s;
          break;
        }
      }
      if (site == null) throw StateError('site not found: ${payload.siteKey}');
      final fallback = CmsVideo(
        id: payload.videoId,
        title: payload.title,
        poster: payload.poster,
      );
      final video = await client.fetchDetail(site, fallback);
      if (!mounted) return;
      setState(() {
        _player = PlayerScreen(
          site: site!,
          video: video,
          initialLineIndex: payload.lineIndex,
          initialEpisodeIndex: payload.episodeIndex,
          initialPositionMs: payload.positionMs,
          storage: storage,
          client: client,
        );
      });
    } catch (e) {
      if (mounted) setState(() => _error = '独立播放窗口启动失败：$e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark(useMaterial3: true),
      home: _player ??
          Scaffold(
            backgroundColor: Colors.black,
            body: Center(
              child: _error.isEmpty
                  ? const CircularProgressIndicator()
                  : Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(_error,
                          style: const TextStyle(color: Colors.white)),
                    ),
            ),
          ),
    );
  }
}
