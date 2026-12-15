// SPDX-License-Identifier: GPL-3.0-only
// Mod port (Windows): watch history deduped per show — only the latest
// entry per folder/show is shown (poster thumbnail), storage untouched.
import '../models.dart';
import 'season_episode_parser.dart';

class HistoryDedupe {
  /// Group key: site + normalized show name. File-style titles
  /// (housewives.s07e01.2160p.mp4) normalize to the show name, so
  /// episodes of one folder collapse into a single latest entry.
  static String groupKey(WatchHistoryEntry e) {
    final show = SeasonEpisodeParser.normalizedShowKey(e.title);
    if (show.isEmpty) return '${e.site}|id:${e.id}';
    return '${e.site}|$show';
  }

  static List<WatchHistoryEntry> dedupe(List<WatchHistoryEntry> entries) {
    final latest = <String, WatchHistoryEntry>{};
    for (final e in entries) {
      final k = groupKey(e);
      final cur = latest[k];
      if (cur == null || e.updated > cur.updated) latest[k] = e;
    }
    final out = latest.values.toList()
      ..sort((a, b) => b.updated.compareTo(a.updated));
    return out;
  }
}
