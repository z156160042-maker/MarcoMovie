// SPDX-License-Identifier: GPL-3.0-only
// Mod port (Windows): manual TMDB match remembered per whole show
// (normalized show name), propagated across a folder and across seasons;
// per-season manual header art is independent per season.
import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import 'season_episode_parser.dart';

class ManualMatch {
  final int tmdbId;
  final String mediaType; // 'tv' | 'movie'
  final String title;
  final String year;
  final String posterUrl;
  final String backdropUrl;
  const ManualMatch({
    required this.tmdbId,
    required this.mediaType,
    required this.title,
    this.year = '',
    this.posterUrl = '',
    this.backdropUrl = '',
  });
  Map<String, dynamic> toJson() => {
        'id': tmdbId, 'type': mediaType, 'title': title, 'year': year,
        'poster': posterUrl, 'backdrop': backdropUrl,
      };
  static ManualMatch? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final id = (raw['id'] as num?)?.toInt() ?? 0;
    if (id <= 0) return null;
    return ManualMatch(
      tmdbId: id,
      mediaType: (raw['type'] ?? 'tv').toString(),
      title: (raw['title'] ?? '').toString(),
      year: (raw['year'] ?? '').toString(),
      posterUrl: (raw['poster'] ?? '').toString(),
      backdropUrl: (raw['backdrop'] ?? '').toString(),
    );
  }
}

class ManualMatchStore {
  static const _kMatches = 'mod_manual_tmdb_matches_v1';
  static const _kSeasonArt = 'mod_manual_season_art_v1';

  static Future<Map<String, dynamic>> _load(String key) async {
    final prefs = await SharedPreferences.getInstance();
    try {
      final raw = prefs.getString(key);
      if (raw == null || raw.isEmpty) return {};
      final decoded = jsonDecode(raw);
      return decoded is Map<String, dynamic> ? decoded : {};
    } catch (_) {
      return {};
    }
  }

  static Future<void> _save(String key, Map<String, dynamic> map) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(key, jsonEncode(map));
  }

  /// Look up by any of: file name, folder name, show title.
  /// Bare episode names (S07E09.mkv) fall through to the folder context.
  static Future<ManualMatch?> lookup({
    String fileName = '',
    String folderName = '',
    String title = '',
  }) async {
    final map = await _load(_kMatches);
    for (final candidate in [title, folderName, fileName]) {
      if (candidate.trim().isEmpty) continue;
      if (SeasonEpisodeParser.isBareEpisodeName(candidate)) continue;
      final key = SeasonEpisodeParser.normalizedShowKey(candidate);
      if (key.isEmpty) continue;
      final hit = ManualMatch.fromJson(map[key]);
      if (hit != null) return hit;
    }
    return null;
  }

  /// mod: 默认背景 — forget the manual match so the detail page falls
  /// back to the default theme background.
  static Future<void> clearMatch({String title = '', String folderName = ''}) async {
    final map = await _load(_kMatches);
    for (final c in [title, folderName]) {
      if (c.trim().isEmpty) continue;
      map.remove(SeasonEpisodeParser.normalizedShowKey(c));
    }
    await _save(_kMatches, map);
  }

  /// Save once, effective for the whole folder / all seasons.
  /// Also stored under the TMDB title so folder names with season
  /// suffixes resolve, and propagated to sibling keys when provided.
  static Future<void> save(
    ManualMatch match, {
    String fileName = '',
    String folderName = '',
    String title = '',
    Iterable<String> siblingNames = const [],
  }) async {
    final map = await _load(_kMatches);
    final keys = <String>{
      SeasonEpisodeParser.normalizedShowKey(match.title),
      for (final c in [title, folderName, fileName, ...siblingNames])
        if (c.trim().isNotEmpty &&
            !SeasonEpisodeParser.isBareEpisodeName(c))
          SeasonEpisodeParser.normalizedShowKey(c),
    }..removeWhere((k) => k.isEmpty);
    for (final k in keys) {
      map[k] = match.toJson();
    }
    await _save(_kMatches, map);
  }

  static Future<void> clear(String title) async {
    final map = await _load(_kMatches);
    map.remove(SeasonEpisodeParser.normalizedShowKey(title));
    await _save(_kMatches, map);
  }

  // ---- Per-season manual header art (independent per season) ----

  static String _artKey(int tmdbId, int season) => 'tmdb_${tmdbId}_s$season';

  static Future<String?> seasonArt(int tmdbId, int season) async {
    final map = await _load(_kSeasonArt);
    final v = map[_artKey(tmdbId, season)]?.toString().trim();
    if (v != null && v.isNotEmpty) return v;
    // Whole-show art (pre-per-season) is only a fallback.
    final whole = map['tmdb_$tmdbId']?.toString().trim();
    return (whole != null && whole.isNotEmpty) ? whole : null;
  }

  static Future<void> setSeasonArt(int tmdbId, int season, String url) async {
    final map = await _load(_kSeasonArt);
    map[_artKey(tmdbId, season)] = url;
    await _save(_kSeasonArt, map);
  }
}
