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
import '../windows_appearance.dart';

class ModPlayerPayload {
  final String siteKey;
  final String videoId;
  final String title;
  final String poster;
  final int lineIndex;
  final int episodeIndex;
  final int positionMs;
  // mod: carry the selected line's episodes so personal netdisk
  // (mmcloudlib) fid/path survive into the child process.
  final String lineName;
  final List<Map<String, String>> episodes;
  const ModPlayerPayload({
    required this.siteKey,
    required this.videoId,
    required this.title,
    this.poster = '',
    this.lineIndex = 0,
    this.episodeIndex = 0,
    this.positionMs = 0,
    this.lineName = '',
    this.episodes = const [],
  });
  Map<String, dynamic> toJson() => {
        'siteKey': siteKey, 'videoId': videoId, 'title': title,
        'poster': poster, 'lineIndex': lineIndex,
        'episodeIndex': episodeIndex, 'positionMs': positionMs,
        'lineName': lineName, 'episodes': episodes,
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
      lineName: (raw['lineName'] ?? '').toString(),
      episodes: [
        for (final e in (raw['episodes'] as List? ?? const []))
          if (e is Map)
            {
              'name': (e['name'] ?? '').toString(),
              'url': (e['url'] ?? '').toString(),
            },
      ],
    );
  }
}

class IndependentPlayerWindow {
  static const argPrefix = '--mod-player=';

  /// Child exits with this code when it fails to boot (payload unreadable,
  /// site missing, detail fetch failed) so the parent can fall back to
  /// in-window playback instead of leaving a black error window.
  static const bootFailureExitCode = 42;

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
          'marco_mod_player_${pid}_'
          '${DateTime.now().microsecondsSinceEpoch}.json');
      // Flush to disk before spawning so the child never races a
      // half-written (or not-yet-visible) payload file.
      await payloadFile.writeAsString(jsonEncode(payload.toJson()),
          flush: true);
      if (!await payloadFile.exists() || await payloadFile.length() == 0) {
        return false;
      }
      final forwarded = parentArgs
          .where((a) => a.startsWith('--data-dir'))
          .toList();
      // NOTE: must NOT use ProcessStartMode.detached/detachedWithStdio:
      // for detached processes exitCode completes immediately, so the
      // finally-block deleted the payload before the child read it
      // (PathNotFoundException on the temp json) and the main window
      // restored instantly. Normal mode makes exitCode wait for the
      // real child exit; drain stdio so a chatty child cannot block
      // on a full pipe.
      final process = await Process.start(
        Platform.resolvedExecutable,
        ['$argPrefix${payloadFile.path}', ...forwarded],
      );
      process.stdout.listen((_) {}, onError: (_) {});
      process.stderr.listen((_) {}, onError: (_) {});
      if (minimizeMain) {
        try {
          await windowManager.minimize();
        } catch (_) {}
      }
      final code = await process.exitCode;
      if (minimizeMain) {
        try {
          await windowManager.restore();
          await windowManager.focus();
        } catch (_) {}
      }
      // Child boot failure -> caller falls back to in-window playback.
      return code != bootFailureExitCode;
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
  StorageService? _storage;
  String _error = '';

  @override
  void initState() {
    super.initState();
    _boot();
  }

  Future<void> _boot() async {
    try {
      // Retry briefly: antivirus/indexing can delay temp-file visibility
      // for a freshly spawned process on Windows.
      String? raw;
      for (var attempt = 0; attempt < 25 && raw == null; attempt++) {
        try {
          raw = await File(widget.payloadPath).readAsString();
        } catch (_) {
          await Future<void>.delayed(const Duration(milliseconds: 200));
        }
      }
      if (raw == null) {
        throw PathNotFoundException(widget.payloadPath, const OSError());
      }
      // Payload consumed; remove it now (parent also cleans up).
      try {
        await File(widget.payloadPath).delete();
      } catch (_) {}
      final payload = ModPlayerPayload.fromJson(jsonDecode(raw));
      if (payload == null) throw StateError('bad payload');
      final storage = await StorageService.init();
      _storage = storage;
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
      // mod: episodes in payload -> play directly, no detail rebuild
      // (personal netdisk aggregate detail loses fid/path otherwise).
      final video = payload.episodes.isNotEmpty
          ? CmsVideo(
              id: payload.videoId,
              title: payload.title,
              poster: payload.poster,
              lines: [
                CmsLine(
                  name: payload.lineName.isEmpty ? '播放' : payload.lineName,
                  episodes: [
                    for (final e in payload.episodes)
                      CmsEpisode(name: e['name'] ?? '', url: e['url'] ?? ''),
                  ],
                ),
              ],
            )
          : await client.fetchDetail(site, fallback);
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
      // Do not sit on a black error screen: exit with the boot-failure
      // code so the parent restores itself and falls back to in-window
      // playback. Keep the message briefly in case exit is delayed.
      if (mounted) setState(() => _error = '独立播放窗口启动失败，正在回退窗内播放…');
      await Future<void>.delayed(const Duration(milliseconds: 300));
      exit(IndependentPlayerWindow.bootFailureExitCode);
    }
  }

  @override
  Widget build(BuildContext context) {
    // WindowsAppearanceHost is required for the slim desktop player
    // chrome (DesktopPlayerHud: full-bleed video, thin progress bar,
    // compact bottom icon row). Without it the player fell back to the
    // crowded generic overlay with the right-side tool dock.
    final home = _player == null
        ? null
        : (_storage == null
            ? _player
            : WindowsAppearanceHost(
                directory: _storage!.dataDirectory,
                child: _player!,
              ));
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark(useMaterial3: true),
      home: home ??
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
