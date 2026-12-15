// SPDX-License-Identifier: GPL-3.0-only
// Mod port (Windows): season/episode parsing + normalized show keys.
// Mirrors the Android mod semantics: S07E01 / 7x01 / 第七季第一集 / EP01,
// resolution strings like 1920x1080 must never parse as season/episode.

class SeasonEpisode {
  final int? season;
  final int? episode;
  const SeasonEpisode({this.season, this.episode});
  bool get hasSeason => season != null && season! > 0;
  bool get hasEpisode => episode != null && episode! > 0;
}

class SeasonEpisodeParser {
  static final RegExp _sxxExx =
      RegExp(r'[Ss](\d{1,2})[Ee](\d{1,3})');
  static final RegExp _nxN = RegExp(r'(?<![\dxX])(\d{1,2})[xX](\d{1,3})(?!\d)');
  static final RegExp _seasonOnly = RegExp(r'[Ss](\d{1,2})(?![Ee\d])');
  static final RegExp _epOnly =
      RegExp(r'(?:EP|Ep|ep|E)(\d{1,3})(?!\d)');
  static final RegExp _cnSeason = RegExp(r'第([一二三四五六七八九十\d]+)季');
  static final RegExp _cnEpisode = RegExp(r'第([一二三四五六七八九十\d]+)[集话回]');
  static final RegExp _enSeasonEp = RegExp(
      r'[Ss]eason\s*(\d{1,2}).{0,12}?[Ee]pisode\s*(\d{1,3})');

  static int? _cnInt(String t) {
    final n = int.tryParse(t);
    if (n != null) return n;
    const digits = {
      '一': 1, '二': 2, '三': 3, '四': 4, '五': 5,
      '六': 6, '七': 7, '八': 8, '九': 9,
    };
    if (t == '十') return 10;
    if (t.startsWith('十')) return 10 + (digits[t.substring(1)] ?? 0);
    if (t.endsWith('十')) return (digits[t[0]] ?? 0) * 10;
    if (t.contains('十')) {
      final p = t.split('十');
      return (digits[p[0]] ?? 0) * 10 + (digits[p[1]] ?? 0);
    }
    return digits[t];
  }

  static SeasonEpisode parse(String raw) {
    final text = raw.trim();
    if (text.isEmpty) return const SeasonEpisode();
    var m = _enSeasonEp.firstMatch(text) ?? _sxxExx.firstMatch(text);
    if (m != null) {
      return SeasonEpisode(
          season: int.parse(m.group(1)!), episode: int.parse(m.group(2)!));
    }
    m = _nxN.firstMatch(text);
    if (m != null) {
      final s = int.parse(m.group(1)!);
      final e = int.parse(m.group(2)!);
      // Guard against resolutions / years accidentally matching.
      if (s <= 40 && e <= 500) return SeasonEpisode(season: s, episode: e);
    }
    int? season;
    int? episode;
    final cs = _cnSeason.firstMatch(text);
    if (cs != null) season = _cnInt(cs.group(1)!);
    final ce = _cnEpisode.firstMatch(text);
    if (ce != null) episode = _cnInt(ce.group(1)!);
    if (season == null) {
      final so = _seasonOnly.firstMatch(text);
      if (so != null) season = int.parse(so.group(1)!);
    }
    if (episode == null) {
      final eo = _epOnly.firstMatch(text);
      if (eo != null) episode = int.parse(eo.group(1)!);
    }
    return SeasonEpisode(season: season, episode: episode);
  }

  static final RegExp _ext = RegExp(
      r'\.(mkv|mp4|avi|mov|wmv|flv|ts|m2ts|webm|rmvb|iso)$',
      caseSensitive: false);
  static final RegExp _noise = RegExp(
      r'(\b(2160p|1080p|720p|480p|4k|8k|hdr10\+?|hdr|dv|dolby|vision|atmos|'
      r'x264|x265|h\.?264|h\.?265|hevc|avc|aac|dts|truehd|bluray|blu-ray|'
      r'web-?dl|webrip|hdrip|remux|proper|repack|internal|limited|'
      r'netflix|amzn|hulu|dsnp|hmax|atvp|nf)\b|[\[\(].*?[\]\)])',
      caseSensitive: false);

  /// Cleaned display/search title: strip extension, SxxExx, release noise.
  static String cleanTitle(String raw) {
    var t = raw.trim().replaceAll(_ext, '');
    t = t.replaceAll(_sxxExx, ' ').replaceAll(_cnSeason, ' ');
    t = t.replaceAll(_cnEpisode, ' ');
    t = t.replaceAll(_noise, ' ');
    t = t.replaceAll(RegExp(r'[._\-]+'), ' ');
    t = t.replaceAll(RegExp(r'\b(19|20)\d{2}\b'), ' ');
    return t.replaceAll(RegExp(r'\s+'), ' ').trim();
  }

  /// Normalized whole-show key: same folder / different seasons share a match.
  static String normalizedShowKey(String raw) {
    final cleaned = cleanTitle(raw).toLowerCase();
    return cleaned.replaceAll(RegExp(r'[^a-z0-9\u4e00-\u9fff]'), '');
  }

  /// True when a title is just an episode file name (S07E09.mkv etc.).
  static bool isBareEpisodeName(String raw) {
    final t = raw.trim().replaceAll(_ext, '');
    return RegExp(r'^(s\d{1,2}e\d{1,3}|\d{1,2}x\d{1,3}|ep?\d{1,3}|第.+[集话])$',
            caseSensitive: false)
        .hasMatch(t);
  }
}
