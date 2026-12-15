// SPDX-License-Identifier: GPL-3.0-only
// Mod port (Windows): minimal TMDB client using the user's own v4 Read
// Access Token. Strict season rule (Android round 21): episode details
// come from the requested season only; if that season has no usable data
// we return empty rather than substituting another season's details.
import 'dart:convert';
import 'dart:io';
import 'mod_prefs.dart';

class TmdbSearchHit {
  final int id;
  final String mediaType;
  final String title;
  final String year;
  final String posterUrl;
  final String backdropUrl;
  final String overview;
  final double voteAverage;
  const TmdbSearchHit({
    required this.id, required this.mediaType, required this.title,
    this.year = '', this.posterUrl = '', this.backdropUrl = '',
    this.overview = '', this.voteAverage = 0,
  });
}

class TmdbEpisode {
  final int episodeNumber;
  final String name;
  final String overview;
  final String stillUrl;
  final int runtimeMinutes;
  final String airDate;
  const TmdbEpisode({
    required this.episodeNumber, this.name = '', this.overview = '',
    this.stillUrl = '', this.runtimeMinutes = 0, this.airDate = '',
  });
  bool get hasText => name.trim().isNotEmpty || overview.trim().isNotEmpty;
}

class TmdbSeason {
  final int seasonNumber;
  final String posterUrl;
  final List<TmdbEpisode> episodes;
  const TmdbSeason({
    required this.seasonNumber, this.posterUrl = '',
    this.episodes = const [],
  });
}

class TmdbClient {
  static const _base = 'https://api.themoviedb.org/3';
  static const _img = 'https://image.tmdb.org/t/p';
  static final HttpClient _http = HttpClient()
    ..connectionTimeout = const Duration(seconds: 12);

  // 1h in-memory cache (zh-CN contributor lag: empty results must not stick).
  static final Map<String, (DateTime, Object?)> _cache = {};

  static String _poster(String? path) =>
      (path == null || path.isEmpty) ? '' : '$_img/w500$path';
  static String _backdrop(String? path) =>
      (path == null || path.isEmpty) ? '' : '$_img/w1280$path';
  static String _still(String? path) =>
      (path == null || path.isEmpty) ? '' : '$_img/w780$path';
  static String _logo(String? path) =>
      (path == null || path.isEmpty) ? '' : '$_img/w500$path';

  static Future<Map<String, dynamic>?> _get(String pathAndQuery) async {
    final token = await ModPrefs.tmdbToken();
    if (token.isEmpty) return null;
    final cached = _cache[pathAndQuery];
    if (cached != null &&
        DateTime.now().difference(cached.$1) < const Duration(hours: 1)) {
      return cached.$2 as Map<String, dynamic>?;
    }
    try {
      final req = await _http.getUrl(Uri.parse('$_base$pathAndQuery'));
      req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
      req.headers.set(HttpHeaders.acceptHeader, 'application/json');
      final resp = await req.close().timeout(const Duration(seconds: 20));
      if (resp.statusCode != 200) {
        await resp.drain<void>();
        return null;
      }
      final body = await resp.transform(utf8.decoder).join();
      final decoded = jsonDecode(body);
      final map = decoded is Map<String, dynamic> ? decoded : null;
      _cache[pathAndQuery] = (DateTime.now(), map);
      return map;
    } catch (_) {
      return null;
    }
  }

  static Future<bool> get isConfigured async =>
      (await ModPrefs.tmdbToken()).isNotEmpty;

  static Future<List<TmdbSearchHit>> search(String query) async {
    final q = Uri.encodeQueryComponent(query.trim());
    if (q.isEmpty) return const [];
    final json = await _get('/search/multi?query=$q&language=zh-CN');
    final results = json?['results'];
    if (results is! List) return const [];
    final hits = <TmdbSearchHit>[];
    for (final r in results) {
      if (r is! Map) continue;
      final type = (r['media_type'] ?? '').toString();
      if (type != 'tv' && type != 'movie') continue;
      final date = (r['first_air_date'] ?? r['release_date'] ?? '').toString();
      hits.add(TmdbSearchHit(
        id: (r['id'] as num?)?.toInt() ?? 0,
        mediaType: type,
        title: (r['name'] ?? r['title'] ?? '').toString(),
        year: date.length >= 4 ? date.substring(0, 4) : '',
        posterUrl: _poster(r['poster_path']?.toString()),
        backdropUrl: _backdrop(r['backdrop_path']?.toString()),
        overview: (r['overview'] ?? '').toString(),
        voteAverage: (r['vote_average'] as num?)?.toDouble() ?? 0,
      ));
    }
    return hits.where((h) => h.id > 0).toList();
  }

  /// Number of seasons the entry actually has (0 when unknown).
  static Future<int> seasonCount(int tvId) async {
    final json = await _get('/tv/$tvId?language=zh-CN');
    return (json?['number_of_seasons'] as num?)?.toInt() ?? 0;
  }

  /// Episodes of exactly [season]. Empty list when TMDB has no such
  /// season or no usable text — never another season's data.
  /// zh-CN blanks are backfilled from zh-TW then en-US (same season only).
  static Future<TmdbSeason> season(int tvId, int season) async {
    Future<TmdbSeason?> fetch(String lang) async {
      final json = await _get('/tv/$tvId/season/$season?language=$lang');
      if (json == null) return null;
      final eps = json['episodes'];
      if (eps is! List || eps.isEmpty) return null;
      return TmdbSeason(
        seasonNumber: season,
        posterUrl: _poster(json['poster_path']?.toString()),
        episodes: [
          for (final e in eps)
            if (e is Map)
              TmdbEpisode(
                episodeNumber: (e['episode_number'] as num?)?.toInt() ?? 0,
                name: (e['name'] ?? '').toString(),
                overview: (e['overview'] ?? '').toString(),
                stillUrl: _still(e['still_path']?.toString()),
                runtimeMinutes: (e['runtime'] as num?)?.toInt() ?? 0,
                airDate: (e['air_date'] ?? '').toString(),
              ),
        ],
      );
    }

    final primary = await fetch('zh-CN');
    if (primary == null) return TmdbSeason(seasonNumber: season);
    if (primary.episodes.every((e) => e.hasText)) return primary;
    // Backfill missing text from other languages, same season/episode only.
    final byNumber = {for (final e in primary.episodes) e.episodeNumber: e};
    for (final lang in ['zh-TW', 'en-US']) {
      if (byNumber.values.every((e) => e.hasText)) break;
      final alt = await fetch(lang);
      if (alt == null) continue;
      for (final e in alt.episodes) {
        final cur = byNumber[e.episodeNumber];
        if (cur == null || cur.hasText) continue;
        byNumber[e.episodeNumber] = TmdbEpisode(
          episodeNumber: cur.episodeNumber,
          name: cur.name.isNotEmpty ? cur.name : e.name,
          overview: cur.overview.isNotEmpty ? cur.overview : e.overview,
          stillUrl: cur.stillUrl.isNotEmpty ? cur.stillUrl : e.stillUrl,
          runtimeMinutes:
              cur.runtimeMinutes > 0 ? cur.runtimeMinutes : e.runtimeMinutes,
          airDate: cur.airDate.isNotEmpty ? cur.airDate : e.airDate,
        );
      }
    }
    final merged = byNumber.values.toList()
      ..sort((a, b) => a.episodeNumber.compareTo(b.episodeNumber));
    return TmdbSeason(
        seasonNumber: season, posterUrl: primary.posterUrl, episodes: merged);
  }

  /// Clearlogo URL (zh first, then en, then language-neutral), '' if none.
  static Future<String> clearLogo(int id, String mediaType) async {
    final json = await _get(
        '/$mediaType/$id/images?include_image_language=zh,en,null');
    final logos = json?['logos'];
    if (logos is! List || logos.isEmpty) return '';
    Map? pick(String? lang) {
      for (final l in logos) {
        if (l is Map && l['iso_639_1'] == lang) return l;
      }
      return null;
    }

    final chosen = pick('zh') ?? pick('en') ?? pick(null) ??
        (logos.first is Map ? logos.first as Map : null);
    return _logo(chosen?['file_path']?.toString());
  }

  /// Album images (backdrops + posters) for manual per-season header art.
  static Future<List<String>> images(int id, String mediaType) async {
    final json = await _get(
        '/$mediaType/$id/images?include_image_language=zh,en,null');
    final out = <String>[];
    for (final key in ['backdrops', 'posters']) {
      final list = json?[key];
      if (list is! List) continue;
      for (final e in list) {
        if (e is Map) {
          final url = _backdrop(e['file_path']?.toString());
          if (url.isNotEmpty && !out.contains(url)) out.add(url);
        }
      }
    }
    return out;
  }

  /// Per-season poster ('' when TMDB has none; caller falls back to show poster).
  static Future<String> seasonPoster(int tvId, int season) async =>
      (await TmdbClient.season(tvId, season)).posterUrl;
}
