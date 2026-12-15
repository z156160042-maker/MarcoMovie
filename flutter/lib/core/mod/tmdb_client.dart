// SPDX-License-Identifier: GPL-3.0-only
// Mod port (Windows): minimal TMDB client using the user's own v4 Read
// Access Token. Strict season rule (Android round 21): episode details
// come from the requested season only; if that season has no usable data
// we return empty rather than substituting another season's details.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'mod_prefs.dart';

/// Why a TMDB request failed, so the UI can say so instead of spinning.
enum TmdbError { none, disabled, noToken, unauthorized, network, http }

class TmdbSearchResult {
  final List<TmdbSearchHit> hits;
  final TmdbError error;
  final int httpStatus;
  const TmdbSearchResult(this.hits, this.error, [this.httpStatus = 0]);

  /// User-facing explanation ('' when there are hits to show).
  String get message {
    switch (error) {
      case TmdbError.disabled:
        return 'TMDB 已在设置中关闭，打开「TMDB 个人 API 与反代」的使用开关后再试。';
      case TmdbError.noToken:
        return '尚未配置 TMDB Read Access Token，请点下方「配置 Token」填入你自己的 Token。';
      case TmdbError.unauthorized:
        return 'Token 无效（TMDB 返回 $httpStatus），请检查填的是 v4 Read Access Token 且没有多余空格。';
      case TmdbError.network:
        return '连不上 TMDB（超时或网络错误）。TMDB 接口直连可能被墙，'
            '请检查网络/代理：代理软件需开启系统代理或 TUN 模式，'
            '仅浏览器能打开不代表本程序能连。';
      case TmdbError.http:
        return 'TMDB 返回错误（HTTP $httpStatus），稍后重试。';
      case TmdbError.none:
        return hits.isEmpty ? '没有搜到结果，换个剧名（或加年份/英文名）试试。' : '';
    }
  }
}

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
  static const _defaultBase = 'https://api.themoviedb.org/3';
  static const _defaultImg = 'https://image.tmdb.org/t/p';

  // Resolved from ModPrefs on every request (proxy bases user-filled);
  // _imgBase is cached synchronously for image-URL building after the
  // first request of a call chain has loaded config.
  static String _imgBase = _defaultImg;

  static void clearCache() => _cache.clear();

  /// Normalize a user-filled proxy base: add scheme, strip trailing
  /// slash, append the default path when only a domain was given.
  static String _normalizeBase(String raw, String fallback, String suffix) {
    var v = raw.trim();
    if (v.isEmpty) return fallback;
    if (!v.contains('://')) v = 'https://$v';
    while (v.endsWith('/')) {
      v = v.substring(0, v.length - 1);
    }
    final uri = Uri.tryParse(v);
    if (uri == null || uri.host.isEmpty) return fallback;
    if (uri.path.isEmpty) v = '$v$suffix';
    return v;
  }
  static final HttpClient _http = HttpClient()
    ..connectionTimeout = const Duration(seconds: 8);

  /// Hard cap per request so the UI never spins forever.
  static const _requestTimeout = Duration(seconds: 10);

  // 1h in-memory cache (zh-CN contributor lag: empty results must not stick).
  static final Map<String, (DateTime, Object?)> _cache = {};

  static String _poster(String? path) =>
      (path == null || path.isEmpty) ? '' : '$_imgBase/w500$path';
  static String _backdrop(String? path) =>
      (path == null || path.isEmpty) ? '' : '$_imgBase/w1280$path';
  static String _still(String? path) =>
      (path == null || path.isEmpty) ? '' : '$_imgBase/w780$path';
  static String _logo(String? path) =>
      (path == null || path.isEmpty) ? '' : '$_imgBase/w500$path';

  static Future<Map<String, dynamic>?> _get(String pathAndQuery) async =>
      (await _getResult(pathAndQuery)).$1;

  /// Returns (json, error, httpStatus). Never hangs past _requestTimeout.
  static Future<(Map<String, dynamic>?, TmdbError, int)> _getResult(
      String pathAndQuery) async {
    if (!await ModPrefs.tmdbEnabled()) {
      return (null, TmdbError.disabled, 0);
    }
    final token = await ModPrefs.tmdbToken();
    if (token.isEmpty) return (null, TmdbError.noToken, 0);
    _imgBase = _normalizeBase(
        await ModPrefs.tmdbImageBase(), _defaultImg, '/t/p');
    final base =
        _normalizeBase(await ModPrefs.tmdbApiBase(), _defaultBase, '/3');
    final cacheKey = '$base$pathAndQuery';
    final cached = _cache[cacheKey];
    if (cached != null &&
        DateTime.now().difference(cached.$1) < const Duration(hours: 1)) {
      return (cached.$2 as Map<String, dynamic>?, TmdbError.none, 200);
    }
    try {
      return await _fetch(base, pathAndQuery, token, cacheKey)
          .timeout(_requestTimeout);
    } on TimeoutException {
      return (null, TmdbError.network, 0);
    } on SocketException {
      return (null, TmdbError.network, 0);
    } on HandshakeException {
      return (null, TmdbError.network, 0);
    } catch (_) {
      return (null, TmdbError.network, 0);
    }
  }

  /// v4 Read Access Token is a JWT (long, dotted); v3 API Key is a
  /// 32-char hex string sent as ?api_key=.
  static bool _isV4Token(String credential) =>
      credential.contains('.') || credential.length > 40;

  static Future<(Map<String, dynamic>?, TmdbError, int)> _fetch(
      String base, String pathAndQuery, String token, String cacheKey) async {
    var url = '$base$pathAndQuery';
    if (!_isV4Token(token)) {
      url += '${pathAndQuery.contains('?') ? '&' : '?'}'
          'api_key=${Uri.encodeQueryComponent(token)}';
    }
    final req = await _http.getUrl(Uri.parse(url));
    if (_isV4Token(token)) {
      req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
    }
    req.headers.set(HttpHeaders.acceptHeader, 'application/json');
    final resp = await req.close();
    if (resp.statusCode != 200) {
      await resp.drain<void>();
      final err = (resp.statusCode == 401 || resp.statusCode == 403)
          ? TmdbError.unauthorized
          : TmdbError.http;
      return (null, err, resp.statusCode);
    }
    final body = await resp.transform(utf8.decoder).join();
    final decoded = jsonDecode(body);
    final map = decoded is Map<String, dynamic> ? decoded : null;
    _cache[cacheKey] = (DateTime.now(), map);
    return (map, TmdbError.none, 200);
  }

  static Future<bool> get isConfigured async =>
      await ModPrefs.tmdbEnabled() &&
      (await ModPrefs.tmdbToken()).isNotEmpty;

  /// Settings-panel test button: returns a user-facing result line.
  static Future<String> testConnection() async {
    clearCache();
    final (_, error, status) = await _getResult('/configuration');
    if (error == TmdbError.none) return '连接成功，TMDB 配置可用。';
    return TmdbSearchResult(const [], error, status).message;
  }

  static Future<List<TmdbSearchHit>> search(String query) async =>
      (await searchWithStatus(query)).hits;

  static Future<TmdbSearchResult> searchWithStatus(String query) async {
    final q = Uri.encodeQueryComponent(query.trim());
    if (q.isEmpty) return const TmdbSearchResult([], TmdbError.none);
    final (json, error, status) =
        await _getResult('/search/multi?query=$q&language=zh-CN');
    if (error != TmdbError.none) {
      return TmdbSearchResult(const [], error, status);
    }
    final results = json?['results'];
    if (results is! List) {
      return const TmdbSearchResult([], TmdbError.none);
    }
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
    return TmdbSearchResult(
        hits.where((h) => h.id > 0).toList(), TmdbError.none);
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
