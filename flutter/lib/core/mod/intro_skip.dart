// SPDX-License-Identifier: GPL-3.0-only
// Mod port (Windows): intro/outro skip, three tiers like Android:
// TheIntroDB community data -> danmaku keyword-burst estimate ->
// one-tap marking. Per-show opt-out ("本剧不再提示") is persistent.
import 'dart:convert';
import 'dart:io';
import 'package:shared_preferences/shared_preferences.dart';
import 'season_episode_parser.dart';

class SkipWindow {
  final int introEndSec; // 0 = unknown
  final int outroStartSec; // 0 = unknown
  final String source; // 'community' | 'danmu' | 'manual' | ''
  const SkipWindow({this.introEndSec = 0, this.outroStartSec = 0, this.source = ''});
  bool get hasIntro => introEndSec > 0;
  bool get hasOutro => outroStartSec > 0;
}

class IntroSkipStore {
  static const _kOptOut = 'mod_skip_optout_shows_v1';
  static const _kMarkers = 'mod_skip_markers_v1';

  static String _key(String site, String title) =>
      '$site|${SeasonEpisodeParser.normalizedShowKey(title)}';

  static Future<Map<String, dynamic>> _load(String key) async {
    final prefs = await SharedPreferences.getInstance();
    try {
      final raw = prefs.getString(key);
      if (raw == null || raw.isEmpty) return {};
      final d = jsonDecode(raw);
      return d is Map<String, dynamic> ? d : {};
    } catch (_) {
      return {};
    }
  }

  static Future<void> _save(String key, Map<String, dynamic> m) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(key, jsonEncode(m));
  }

  static Future<bool> isOptedOut(String site, String title) async {
    final map = await _load(_kOptOut);
    return map[_key(site, title)] == true;
  }

  static Future<void> setOptOut(String site, String title, bool v) async {
    final map = await _load(_kOptOut);
    if (v) {
      map[_key(site, title)] = true;
    } else {
      map.remove(_key(site, title));
    }
    await _save(_kOptOut, map);
  }

  static Future<int> optOutCount() async => (await _load(_kOptOut)).length;

  static Future<void> clearAllOptOuts() async => _save(_kOptOut, {});

  /// One-tap markers recorded by the user, applied to later episodes.
  static Future<SkipWindow?> manualMarkers(String site, String title) async {
    final map = await _load(_kMarkers);
    final raw = map[_key(site, title)];
    if (raw is! Map) return null;
    return SkipWindow(
      introEndSec: (raw['introEnd'] as num?)?.toInt() ?? 0,
      outroStartSec: (raw['outroStart'] as num?)?.toInt() ?? 0,
      source: 'manual',
    );
  }

  static Future<void> markIntroEnd(String site, String title, int sec) async {
    final map = await _load(_kMarkers);
    final cur = map[_key(site, title)];
    final entry = cur is Map<String, dynamic> ? cur : <String, dynamic>{};
    entry['introEnd'] = sec;
    map[_key(site, title)] = entry;
    await _save(_kMarkers, map);
  }

  static Future<void> markOutroStart(String site, String title, int sec) async {
    final map = await _load(_kMarkers);
    final cur = map[_key(site, title)];
    final entry = cur is Map<String, dynamic> ? cur : <String, dynamic>{};
    entry['outroStart'] = sec;
    map[_key(site, title)] = entry;
    await _save(_kMarkers, map);
  }
}

/// Tier 1: TheIntroDB community segments (thin for domestic dramas).
class TheIntroDb {
  static Future<SkipWindow?> fetch({
    required int tmdbId,
    required int season,
    required int episode,
  }) async {
    if (tmdbId <= 0) return null;
    try {
      final http = HttpClient()
        ..connectionTimeout = const Duration(seconds: 8);
      final uri = Uri.parse(
          'https://api.theintrodb.org/v2/media?tmdb_id=$tmdbId&season=$season&episode=$episode');
      final req = await http.getUrl(uri);
      final resp = await req.close().timeout(const Duration(seconds: 12));
      if (resp.statusCode != 200) {
        await resp.drain<void>();
        return null;
      }
      final body = await resp.transform(utf8.decoder).join();
      final json = jsonDecode(body);
      if (json is! Map) return null;
      int secOf(Object? v) {
        if (v is num) return (v / 1000).round();
        return 0;
      }

      var introEnd = 0;
      var outroStart = 0;
      final intro = json['intro'];
      if (intro is List && intro.isNotEmpty && intro.first is Map) {
        introEnd = secOf((intro.first as Map)['end_ms']);
      }
      final outro = json['outro'];
      if (outro is List && outro.isNotEmpty && outro.first is Map) {
        outroStart = secOf((outro.first as Map)['start_ms']);
      }
      if (introEnd <= 0 && outroStart <= 0) return null;
      return SkipWindow(
          introEndSec: introEnd, outroStartSec: outroStart, source: 'community');
    } catch (_) {
      return null;
    }
  }
}

/// Tier 2: danmaku keyword-burst estimate (heuristic, may be off seconds).
class DanmuIntroEstimator {
  static const _introKeywords = ['正片开启', '正片开始', '开始了', '来了来了', '开播了'];
  static const _outroKeywords = ['片尾', '下集见', '撒花', '完结撒花', '下周见'];

  /// [danmu] entries are (timeSec, text). Returns null when no burst found.
  static SkipWindow? estimate(
    List<(int, String)> danmu, {
    required int durationSec,
  }) {
    int? burst(List<int> times) {
      if (times.length < 3) return null;
      times.sort();
      for (var i = 0; i + 2 < times.length; i++) {
        if (times[i + 2] - times[i] <= 20) {
          return times[i + 1]; // median of the burst window
        }
      }
      return null;
    }

    final introTimes = <int>[];
    final outroTimes = <int>[];
    for (final (t, text) in danmu) {
      if (t >= 15 && t <= 300 && _introKeywords.any(text.contains)) {
        introTimes.add(t);
      }
      if (durationSec > 0 &&
          t >= durationSec - 360 &&
          _outroKeywords.any(text.contains)) {
        outroTimes.add(t);
      }
    }
    final introEnd = burst(introTimes);
    final outroStart = burst(outroTimes);
    if (introEnd == null && outroStart == null) return null;
    return SkipWindow(
      introEndSec: introEnd ?? 0,
      outroStartSec: outroStart ?? 0,
      source: 'danmu',
    );
  }
}
