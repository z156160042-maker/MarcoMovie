// SPDX-License-Identifier: GPL-3.0-only
// Mod port (Windows) UI: clearlogo + media-badge title group, episode
// still thumbnail (full-frame, no zoom-crop), manual TMDB match dialog,
// intro/outro skip-or-mark button with per-show opt-out.
import 'package:flutter/material.dart';
import '../../core/mod/intro_skip.dart';
import '../../core/mod/manual_match_store.dart';
import '../../core/mod/mod_prefs.dart';
import '../../core/mod/season_episode_parser.dart';
import '../../core/mod/tmdb_client.dart';

/// Top-left player/detail title group: clearlogo (text fallback),
/// media badge row below. No playback-source row (Android round 2 rule).
class BadgeTitleGroup extends StatelessWidget {
  final String title;
  final String clearLogoUrl;
  final List<String> badges;
  const BadgeTitleGroup({
    super.key,
    required this.title,
    this.clearLogoUrl = '',
    this.badges = const [],
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (clearLogoUrl.isNotEmpty)
          Image.network(
            clearLogoUrl,
            height: 56,
            fit: BoxFit.contain,
            alignment: Alignment.centerLeft,
            errorBuilder: (_, __, ___) => _textTitle(),
          )
        else
          _textTitle(),
        if (badges.isNotEmpty) ...[
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            children: [
              for (final b in badges.take(5))
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.45),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: Colors.white24),
                  ),
                  child: Text(b,
                      style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                          fontWeight: FontWeight.w600)),
                ),
            ],
          ),
        ],
      ],
    );
  }

  Widget _textTitle() => Text(
        title,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 26,
          fontWeight: FontWeight.w700,
          shadows: [Shadow(color: Colors.black54, blurRadius: 8)],
        ),
      );
}

/// Episode still in a portrait card: 16:9 still shown complete
/// (BoxFit.contain over a labelled gradient), never zoom-cropped.
class EpisodeStillThumb extends StatelessWidget {
  final String stillUrl;
  final String label;
  const EpisodeStillThumb({super.key, required this.stillUrl, this.label = ''});

  @override
  Widget build(BuildContext context) {
    final seed = label.hashCode.abs();
    final base = HSLColor.fromAHSL(1, (seed % 360).toDouble(), 0.45, 0.32)
        .toColor();
    return Stack(
      fit: StackFit.expand,
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [base, base.withValues(alpha: 0.55)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
          ),
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.play_circle_outline,
                    color: Colors.white70, size: 30),
                if (label.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(label,
                        style: const TextStyle(
                            color: Colors.white,
                            fontSize: 13,
                            fontWeight: FontWeight.w600)),
                  ),
              ],
            ),
          ),
        ),
        if (stillUrl.isNotEmpty)
          Image.network(
            stillUrl,
            fit: BoxFit.contain,
            errorBuilder: (_, __, ___) => const SizedBox.shrink(),
          ),
      ],
    );
  }
}

/// Manual TMDB match dialog. Returns the chosen match, or null.
/// Prefilled with the cleaned show title; choice is persisted per
/// whole show by the caller via ManualMatchStore.save.
Future<ManualMatch?> showManualTmdbMatchDialog(
  BuildContext context, {
  required String rawTitle,
  String folderName = '',
}) async {
  final initial = SeasonEpisodeParser.cleanTitle(
      SeasonEpisodeParser.isBareEpisodeName(rawTitle)
          ? folderName
          : rawTitle);
  final controller = TextEditingController(text: initial);
  var hits = <TmdbSearchHit>[];
  var loading = false;
  var configured = true;

  return showDialog<ManualMatch>(
    context: context,
    builder: (dialogContext) {
      return StatefulBuilder(
        builder: (context, setState) {
          Future<void> runSearch() async {
            setState(() => loading = true);
            configured = await TmdbClient.isConfigured;
            hits = configured
                ? await TmdbClient.search(controller.text)
                : const [];
            if (context.mounted) setState(() => loading = false);
          }

          return AlertDialog(
            title: const Text('手动匹配 TMDB'),
            content: SizedBox(
              width: 520,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: controller,
                          decoration:
                              const InputDecoration(hintText: '剧名'),
                          onSubmitted: (_) => runSearch(),
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.search),
                        onPressed: loading ? null : runSearch,
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  if (!configured)
                    const Text('尚未配置 TMDB Read Access Token，'
                        '请先在设置中填入你自己的 Token。'),
                  if (loading) const LinearProgressIndicator(),
                  Flexible(
                    child: ListView.builder(
                      shrinkWrap: true,
                      itemCount: hits.length,
                      itemBuilder: (_, i) {
                        final h = hits[i];
                        return ListTile(
                          leading: h.posterUrl.isEmpty
                              ? const Icon(Icons.movie_outlined)
                              : Image.network(h.posterUrl, width: 40),
                          title: Text(h.title),
                          subtitle: Text(
                            '${h.year} · ${h.mediaType == 'tv' ? '剧集' : '电影'}'
                            '${h.voteAverage > 0 ? ' · ${h.voteAverage.toStringAsFixed(1)}' : ''}',
                          ),
                          onTap: () => Navigator.of(dialogContext).pop(
                            ManualMatch(
                              tmdbId: h.id,
                              mediaType: h.mediaType,
                              title: h.title,
                              year: h.year,
                              posterUrl: h.posterUrl,
                              backdropUrl: h.backdropUrl,
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () async {
                  final tokenController = TextEditingController(
                      text: await ModPrefs.tmdbToken());
                  if (!dialogContext.mounted) return;
                  final saved = await showDialog<bool>(
                    context: dialogContext,
                    builder: (c) => AlertDialog(
                      title: const Text('TMDB Read Access Token'),
                      content: TextField(
                        controller: tokenController,
                        obscureText: true,
                        decoration: const InputDecoration(
                            hintText: '填入你自己的 TMDB v4 Token'),
                      ),
                      actions: [
                        TextButton(
                            onPressed: () => Navigator.of(c).pop(false),
                            child: const Text('取消')),
                        FilledButton(
                            onPressed: () => Navigator.of(c).pop(true),
                            child: const Text('保存')),
                      ],
                    ),
                  );
                  if (saved == true) {
                    await ModPrefs.setTmdbToken(tokenController.text);
                    await runSearch();
                  }
                },
                child: const Text('配置 Token'),
              ),
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(),
                child: const Text('取消'),
              ),
            ],
          );
        },
      );
    },
  );
}

/// Bottom-right skip-or-mark pill. Long-press / close opens the
/// "本集关闭 / 本剧不再提示" choice (Android round 18 semantics).
class IntroSkipButton extends StatelessWidget {
  final String label;
  final VoidCallback onTap;
  final VoidCallback onDismissEpisode;
  final Future<void> Function() onOptOutShow;
  const IntroSkipButton({
    super.key,
    required this.label,
    required this.onTap,
    required this.onDismissEpisode,
    required this.onOptOutShow,
  });

  Future<void> _menu(BuildContext context) async {
    final choice = await showModalBottomSheet<String>(
      context: context,
      builder: (c) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              title: const Text('本集关闭'),
              onTap: () => Navigator.of(c).pop('episode'),
            ),
            ListTile(
              title: const Text('本剧不再提示片头片尾'),
              onTap: () => Navigator.of(c).pop('show'),
            ),
          ],
        ),
      ),
    );
    if (choice == 'episode') onDismissEpisode();
    if (choice == 'show') await onOptOutShow();
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        GestureDetector(
          onLongPress: () => _menu(context),
          child: FilledButton.tonal(onPressed: onTap, child: Text(label)),
        ),
        IconButton(
          icon: const Icon(Icons.close, size: 18),
          color: Colors.white70,
          onPressed: () => _menu(context),
        ),
      ],
    );
  }
}

/// Convenience: resolve skip window by tier for one episode.
Future<SkipWindow?> resolveSkipWindow({
  required String site,
  required String title,
  int tmdbId = 0,
  int season = 1,
  int episode = 1,
  List<(int, String)> danmu = const [],
  int durationSec = 0,
}) async {
  if (await IntroSkipStore.isOptedOut(site, title)) return null;
  final manual = await IntroSkipStore.manualMarkers(site, title);
  if (manual != null && (manual.hasIntro || manual.hasOutro)) return manual;
  final community = await TheIntroDb.fetch(
      tmdbId: tmdbId, season: season, episode: episode);
  if (community != null) return community;
  return DanmuIntroEstimator.estimate(danmu, durationSec: durationSec);
}
