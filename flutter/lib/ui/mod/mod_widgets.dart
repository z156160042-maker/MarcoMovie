// SPDX-License-Identifier: GPL-3.0-only
// Mod port (Windows) UI: clearlogo + media-badge title group, episode
// still thumbnail (full-frame, no zoom-crop), manual TMDB match dialog,
// intro/outro skip-or-mark button with per-show opt-out.
import 'dart:async';
import 'package:flutter/material.dart';
import '../../core/mod/intro_skip.dart';
import '../../core/mod/manual_match_store.dart';
import '../../core/mod/mod_prefs.dart';
import '../../core/mod/season_episode_parser.dart';
import '../../core/mod/tmdb_client.dart';

export '../../core/mod/mod_prefs.dart';

/// Top-left player/detail title group: clearlogo (text fallback),
/// media badge row below. No playback-source row (Android round 2 rule).
class BadgeTitleGroup extends StatelessWidget {
  final String title;
  final String clearLogoUrl;
  final List<String> badges;
  final double logoHeight;
  final double titleFontSize;
  const BadgeTitleGroup({
    super.key,
    required this.title,
    this.clearLogoUrl = '',
    this.badges = const [],
    this.logoHeight = 56,
    this.titleFontSize = 26,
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
            height: logoHeight,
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
                      style: TextStyle(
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
        style: TextStyle(
          color: Colors.white,
          fontSize: titleFontSize,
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
                        style: TextStyle(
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
  var statusText = '';

  return showDialog<ManualMatch>(
    context: context,
    builder: (dialogContext) {
      return StatefulBuilder(
        builder: (context, setState) {
          Future<void> runSearch() async {
            setState(() {
              loading = true;
              statusText = '';
            });
            configured = await TmdbClient.isConfigured;
            final result = await TmdbClient.searchWithStatus(controller.text);
            hits = result.hits;
            statusText = result.message;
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
                  if (loading) ...[
                    const LinearProgressIndicator(),
                    const SizedBox(height: 8),
                    const Text('搜索中…（最多等待 10 秒）'),
                  ],
                  if (!loading && statusText.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Text(statusText,
                          style: TextStyle(
                              color: Theme.of(context).colorScheme.error)),
                    ),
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

// ---- Batch 2: embedded loaders / overlays / settings ----

/// Loads the manual match + clearlogo and renders [BadgeTitleGroup];
/// unmatched falls back to plain title text + badges (never filename-only
/// when a match exists: matched title wins).
class ModBadgeTitleLoader extends StatefulWidget {
  final String title;
  final String episodeName;
  final List<String> badges;
  const ModBadgeTitleLoader({
    super.key,
    required this.title,
    this.episodeName = '',
    this.badges = const [],
  });
  @override
  State<ModBadgeTitleLoader> createState() => _ModBadgeTitleLoaderState();
}

class _ModBadgeTitleLoaderState extends State<ModBadgeTitleLoader> {
  ManualMatch? _match;
  String _logo = '';
  String _loadedKey = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(ModBadgeTitleLoader old) {
    super.didUpdateWidget(old);
    if (old.title != widget.title || old.episodeName != widget.episodeName) {
      _load();
    }
  }

  Future<void> _load() async {
    final key = '${widget.title}|${widget.episodeName}';
    if (key == _loadedKey) return;
    _loadedKey = key;
    final match = await ManualMatchStore.lookup(
        title: widget.title, fileName: widget.episodeName);
    var logo = '';
    if (match != null) {
      logo = await TmdbClient.clearLogo(match.tmdbId, match.mediaType);
    }
    if (!mounted || key != _loadedKey) return;
    setState(() {
      _match = match;
      _logo = logo;
    });
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: ModPrefs.badgeTitle,
      builder: (_, enabled, __) => enabled
          ? _group()
          : Text(widget.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                  color: Colors.white,
                  fontSize: 17,
                  fontWeight: FontWeight.w700)),
    );
  }

  Widget _group() {
    return BadgeTitleGroup(
      title: _match?.title.isNotEmpty == true ? _match!.title : widget.title,
      clearLogoUrl: _logo,
      badges: widget.badges,
      logoHeight: 34,
      titleFontSize: 17,
    );
  }
}

/// Movie detection for intro/outro gating. A movie line often lists
/// several quality/file variants as "episodes" (count > 1), so count
/// alone is not enough: TMDB mediaType=movie, or no SxxExx/episode
/// marker with a >60min runtime, or a single-episode line all count
/// as a movie. Only clear multi-episode series enable skip/mark.
bool modIsMovieContent({
  required int episodeCount,
  required String title,
  required String episodeName,
  int durationSec = 0,
  String mediaType = '',
}) {
  if (mediaType == 'movie') return true;
  final parsed = SeasonEpisodeParser.parse('$title $episodeName');
  final episodic = parsed.hasSeason || parsed.hasEpisode;
  if (episodic) return false;
  if (durationSec > 3600) return true;
  if (episodeCount <= 1) return true;
  // Count > 1 but no episode marker and runtime unknown/short: treat
  // as series only once a plausible episode runtime is known.
  return durationSec == 0;
}

/// Bottom-right intro/outro skip-or-mark overlay (three tiers).
class ModSkipOverlay extends StatefulWidget {
  final String site;
  final String title;
  final String episodeName;
  final int episodeIndex;
  final int episodeCount;
  final int positionSec;
  final int durationSec;
  final void Function(int sec) onSeek;
  final List<(int, String)> Function() danmuLoader;
  const ModSkipOverlay({
    super.key,
    required this.site,
    required this.title,
    required this.episodeName,
    required this.episodeIndex,
    this.episodeCount = 0,
    required this.positionSec,
    required this.durationSec,
    required this.onSeek,
    required this.danmuLoader,
  });
  @override
  State<ModSkipOverlay> createState() => _ModSkipOverlayState();
}

class _ModSkipOverlayState extends State<ModSkipOverlay> {
  SkipWindow? _window;
  bool _dismissed = false;
  bool _optedOut = false;
  bool _loaded = false;
  String _loadedKey = '';
  Timer? _retry;
  int _retries = 0;

  String get _key => '${widget.site}|${widget.title}|${widget.episodeName}';

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(ModSkipOverlay old) {
    super.didUpdateWidget(old);
    if (_key != _loadedKey ||
        (old.durationSec == 0 && widget.durationSec > 0)) {
      _dismissed = false;
      _retries = 0;
      _load();
    }
  }

  @override
  void dispose() {
    _retry?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    final key = _key;
    _loadedKey = key;
    final parsed = SeasonEpisodeParser.parse(
        '${widget.title} ${widget.episodeName}');
    final match = await ManualMatchStore.lookup(
        title: widget.title, fileName: widget.episodeName);
    // Movies: no skip-or-mark button, no auto-skip (see modIsMovieContent;
    // quality-variant "episodes" on a movie line must not enable it).
    if (!ModPrefs.skipEnabled.value ||
        (ModPrefs.movieNoSkip.value &&
            modIsMovieContent(
              episodeCount: widget.episodeCount,
              title: widget.title,
              episodeName: widget.episodeName,
              durationSec: widget.durationSec,
              mediaType: match?.mediaType ?? '',
            ))) {
      if (mounted && key == _loadedKey) {
        setState(() {
          _window = null;
          _loaded = true;
        });
      }
      return;
    }
    final season = parsed.season ?? 1;
    final episode = parsed.episode ?? (widget.episodeIndex + 1);
    final opted = await IntroSkipStore.isOptedOut(widget.site, widget.title);
    final window = opted
        ? null
        : await resolveSkipWindow(
            site: widget.site,
            title: widget.title,
            tmdbId: match?.tmdbId ?? 0,
            season: season,
            episode: episode,
            danmu: widget.danmuLoader(),
            durationSec: widget.durationSec,
          );
    if (!mounted || key != _loadedKey) return;
    setState(() {
      _optedOut = opted;
      _window = window;
      _loaded = true;
    });
    // Danmaku arrives in segments: retry estimation a few times.
    if (window == null && !opted && _retries < 12) {
      _retry?.cancel();
      _retry = Timer(const Duration(seconds: 5), () {
        if (!mounted) return;
        _retries++;
        _loadedKey = '';
        _load();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_loaded || _dismissed || _optedOut) return const SizedBox.shrink();
    if (!ModPrefs.skipEnabled.value) return const SizedBox.shrink();
    // Runtime may arrive after load; re-check movie gate at build time.
    if (ModPrefs.movieNoSkip.value &&
        modIsMovieContent(
      episodeCount: widget.episodeCount,
      title: widget.title,
      episodeName: widget.episodeName,
      durationSec: widget.durationSec,
    )) {
      return const SizedBox.shrink();
    }
    final pos = widget.positionSec;
    final dur = widget.durationSec;
    final w = _window;
    String? label;
    VoidCallback? action;
    if (w != null && w.hasIntro && pos < w.introEndSec) {
      label = '跳过片头';
      action = () => widget.onSeek(w.introEndSec);
    } else if (w != null &&
        w.hasOutro &&
        dur > 0 &&
        pos >= w.outroStartSec &&
        pos < dur - 3) {
      label = '跳过片尾';
      action = () => widget.onSeek(dur - 2);
    } else if (w == null && pos >= 8 && pos <= 240) {
      label = '标记片头结束';
      action = () async {
        await IntroSkipStore.markIntroEnd(widget.site, widget.title, pos);
        if (mounted) {
          setState(() => _window =
              SkipWindow(introEndSec: pos, source: 'manual'));
        }
      };
    } else if (w == null && dur > 0 && pos >= dur - 240 && pos < dur - 10) {
      label = '标记片尾开始';
      action = () async {
        await IntroSkipStore.markOutroStart(widget.site, widget.title, pos);
        if (mounted) setState(() => _dismissed = true);
      };
    }
    if (label == null || action == null) return const SizedBox.shrink();
    return IntroSkipButton(
      label: label,
      onTap: action,
      onDismissEpisode: () => setState(() => _dismissed = true),
      onOptOutShow: () async {
        await IntroSkipStore.setOptOut(widget.site, widget.title, true);
        if (mounted) setState(() => _optedOut = true);
      },
    );
  }
}

/// Loads manual match + exact-season TMDB data for detail/episode UI.
/// Season data is strictly the parsed season; empty when unavailable
/// (never another season's details).
class ModSeasonEnrichment extends StatefulWidget {
  final String title;
  final List<String> episodeNames;
  final Widget Function(BuildContext context, ManualMatch? match,
      TmdbSeason? season, int seasonNumber, String artUrl) builder;
  const ModSeasonEnrichment({
    super.key,
    required this.title,
    required this.episodeNames,
    required this.builder,
  });
  @override
  State<ModSeasonEnrichment> createState() => _ModSeasonEnrichmentState();
}

class _ModSeasonEnrichmentState extends State<ModSeasonEnrichment> {
  ManualMatch? _match;
  TmdbSeason? _season;
  int _seasonNumber = 1;
  String _artUrl = '';
  String _loadedKey = '';

  int _detectSeason() {
    final fromTitle = SeasonEpisodeParser.parse(widget.title).season;
    if (fromTitle != null) return fromTitle;
    for (final name in widget.episodeNames) {
      final s = SeasonEpisodeParser.parse(name).season;
      if (s != null) return s;
    }
    return 1;
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(ModSeasonEnrichment old) {
    super.didUpdateWidget(old);
    if (old.title != widget.title) _load();
  }

  Future<void> _load() async {
    final key = widget.title;
    if (key == _loadedKey) return;
    _loadedKey = key;
    final seasonNumber = _detectSeason();
    final match = await ManualMatchStore.lookup(
      title: widget.title,
      fileName: widget.episodeNames.isNotEmpty ? widget.episodeNames.first : '',
    );
    TmdbSeason? season;
    var art = '';
    if (match != null) {
      art = await ManualMatchStore.seasonArt(match.tmdbId, seasonNumber) ?? '';
      if (match.mediaType == 'tv') {
        season = await TmdbClient.season(match.tmdbId, seasonNumber);
        if (art.isEmpty) art = season.posterUrl;
      }
      if (art.isEmpty) art = match.posterUrl;
    }
    if (!mounted || key != _loadedKey) return;
    setState(() {
      _match = match;
      _season = season;
      _seasonNumber = seasonNumber;
      _artUrl = art;
    });
  }

  @override
  Widget build(BuildContext context) =>
      widget.builder(context, _match, _season, _seasonNumber, _artUrl);
}

/// Catalog/folder card art when the source gives no poster: matched
/// per-season art/poster if available, else labelled gradient placeholder
/// (never a plain grey box).
class ModMatchedPosterThumb extends StatefulWidget {
  final String title;
  final String label;
  const ModMatchedPosterThumb(
      {super.key, required this.title, this.label = ''});
  @override
  State<ModMatchedPosterThumb> createState() => _ModMatchedPosterThumbState();
}

class _ModMatchedPosterThumbState extends State<ModMatchedPosterThumb> {
  String _url = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final match = await ManualMatchStore.lookup(title: widget.title);
    if (match == null) return;
    final season = SeasonEpisodeParser.parse(widget.title).season ?? 1;
    var url = await ManualMatchStore.seasonArt(match.tmdbId, season) ?? '';
    if (url.isEmpty && match.mediaType == 'tv') {
      url = await TmdbClient.seasonPoster(match.tmdbId, season);
    }
    if (url.isEmpty) url = match.posterUrl;
    if (mounted && url.isNotEmpty) setState(() => _url = url);
  }

  @override
  Widget build(BuildContext context) {
    if (_url.isEmpty) {
      return EpisodeStillThumb(
          stillUrl: '', label: widget.label.isEmpty ? widget.title : widget.label);
    }
    return Image.network(
      _url,
      fit: BoxFit.cover,
      errorBuilder: (_, __, ___) =>
          EpisodeStillThumb(stillUrl: '', label: widget.title),
    );
  }
}

/// Album picker for per-season manual header art. Returns chosen URL.
Future<String?> showSeasonArtPicker(
  BuildContext context, {
  required ManualMatch match,
  required int season,
}) async {
  final images = await TmdbClient.images(match.tmdbId, match.mediaType);
  if (!context.mounted) return null;
  if (images.isEmpty) {
    ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('TMDB 没有可用图片（或未配置 Token）')));
    return null;
  }
  return showDialog<String>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text('设为第$season季头图'),
      content: SizedBox(
        width: 720,
        height: 480,
        child: GridView.builder(
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 3,
            crossAxisSpacing: 10,
            mainAxisSpacing: 10,
            childAspectRatio: 16 / 9,
          ),
          itemCount: images.length,
          itemBuilder: (_, i) => InkWell(
            onTap: () => Navigator.of(c).pop(images[i]),
            child: Image.network(images[i], fit: BoxFit.cover),
          ),
        ),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.of(c).pop(),
            child: const Text('取消')),
      ],
    ),
  );
}

/// Mod settings: independent window, minimize main, auto-update (default
/// off), TMDB token entry, restore per-show skip opt-outs.
class ModSettingsSection extends StatefulWidget {
  const ModSettingsSection({super.key});
  @override
  State<ModSettingsSection> createState() => _ModSettingsSectionState();
}

class _ModSettingsSectionState extends State<ModSettingsSection> {
  bool _independent = true;
  bool _minimize = true;
  bool _autoUpdate = false;
  bool _allWhite = false;
  int _optOuts = 0;
  bool _loaded = false;
  // TMDB 个人 API 与反代 panel
  bool _tmdbEnabled = true;
  bool _tmdbHasKey = false;
  bool _tmdbTesting = false;
  String _tmdbStatus = '';
  final _tmdbKeyController = TextEditingController();
  final _tmdbApiBaseController = TextEditingController();
  final _tmdbImageBaseController = TextEditingController();

  @override
  void dispose() {
    _tmdbKeyController.dispose();
    _tmdbApiBaseController.dispose();
    _tmdbImageBaseController.dispose();
    super.dispose();
  }

  Future<void> _saveTmdb() async {
    await ModPrefs.setTmdbEnabled(_tmdbEnabled);
    if (_tmdbKeyController.text.trim().isNotEmpty) {
      await ModPrefs.setTmdbToken(_tmdbKeyController.text);
      _tmdbKeyController.clear();
      _tmdbHasKey = true;
    }
    await ModPrefs.setTmdbApiBase(_tmdbApiBaseController.text);
    await ModPrefs.setTmdbImageBase(_tmdbImageBaseController.text);
    TmdbClient.clearCache();
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    await ModPrefs.ensureLoaded();
    _allWhite = await ModPrefs.allWhiteDanmu();
    final independent = await ModPrefs.independentPlayerWindow();
    final minimize = await ModPrefs.minimizeMainOnPlay();
    final autoUpdate = await ModPrefs.autoUpdateCheck();
    final optOuts = await IntroSkipStore.optOutCount();
    final tmdbEnabled = await ModPrefs.tmdbEnabled();
    final tmdbHasKey = (await ModPrefs.tmdbToken()).isNotEmpty;
    _tmdbApiBaseController.text = await ModPrefs.tmdbApiBase();
    _tmdbImageBaseController.text = await ModPrefs.tmdbImageBase();
    if (!mounted) return;
    setState(() {
      _independent = independent;
      _minimize = minimize;
      _autoUpdate = autoUpdate;
      _optOuts = optOuts;
      _tmdbEnabled = tmdbEnabled;
      _tmdbHasKey = tmdbHasKey;
      _loaded = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (!_loaded) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SwitchListTile(
          title: const Text('独立播放窗口'),
          subtitle: const Text('播放时打开独立播放器窗口'),
          value: _independent,
          onChanged: (v) async {
            await ModPrefs.setIndependentPlayerWindow(v);
            if (mounted) setState(() => _independent = v);
          },
        ),
        SwitchListTile(
          title: const Text('播放时最小化主界面'),
          subtitle: const Text('独立窗口播放期间主界面最小化，关闭播放后恢复'),
          value: _minimize,
          onChanged: (v) async {
            await ModPrefs.setMinimizeMainOnPlay(v);
            if (mounted) setState(() => _minimize = v);
          },
        ),
        SwitchListTile(
          title: const Text('自动检查更新'),
          subtitle: const Text('默认关闭，冻结可用版本'),
          value: _autoUpdate,
          onChanged: (v) async {
            await ModPrefs.setAutoUpdateCheck(v);
            if (mounted) setState(() => _autoUpdate = v);
          },
        ),
        const Divider(),
        ValueListenableBuilder<bool>(
          valueListenable: ModPrefs.carouselEnabled,
          builder: (_, v, __) => SwitchListTile(
            title: const Text('首页轮播图'),
            subtitle: const Text('顶部横图轮播（TMDB backdrop 铺满）'),
            value: v,
            onChanged: ModPrefs.setCarouselEnabled,
          ),
        ),
        ValueListenableBuilder<int>(
          valueListenable: ModPrefs.carouselIntervalSec,
          builder: (_, v, __) => ListTile(
            title: const Text('轮播自动切换间隔'),
            subtitle: Text(v <= 0 ? '不自动切换' : '$v 秒'),
            trailing: DropdownButton<int>(
              value: v,
              items: const [
                DropdownMenuItem(value: 0, child: Text('关闭')),
                DropdownMenuItem(value: 4, child: Text('4 秒')),
                DropdownMenuItem(value: 6, child: Text('6 秒')),
                DropdownMenuItem(value: 10, child: Text('10 秒')),
              ],
              onChanged: (nv) {
                if (nv != null) ModPrefs.setCarouselIntervalSec(nv);
              },
            ),
          ),
        ),
        ValueListenableBuilder<bool>(
          valueListenable: ModPrefs.depotSiteButtons,
          builder: (_, v, __) => SwitchListTile(
            title: const Text('首页多仓 / 换源按钮'),
            subtitle: const Text('标题旁显示多仓与换源入口'),
            value: v,
            onChanged: ModPrefs.setDepotSiteButtons,
          ),
        ),
        ValueListenableBuilder<int>(
          valueListenable: ModPrefs.playerWindowSize,
          builder: (_, v, __) => ListTile(
            title: const Text('独立窗口默认尺寸'),
            trailing: DropdownButton<int>(
              value: v,
              items: const [
                DropdownMenuItem(value: 0, child: Text('1024×576')),
                DropdownMenuItem(value: 1, child: Text('1280×720')),
                DropdownMenuItem(value: 2, child: Text('1600×900')),
              ],
              onChanged: (nv) {
                if (nv != null) ModPrefs.setPlayerWindowSize(nv);
              },
            ),
          ),
        ),
        ValueListenableBuilder<bool>(
          valueListenable: ModPrefs.playerSlimLayout,
          builder: (_, v, __) => SwitchListTile(
            title: const Text('简洁播放器布局'),
            subtitle: const Text('开：视频铺满+底部简洁控制行；关：经典右侧工具栏'),
            value: v,
            onChanged: ModPrefs.setPlayerSlimLayout,
          ),
        ),
        ValueListenableBuilder<bool>(
          valueListenable: ModPrefs.skipEnabled,
          builder: (_, v, __) => SwitchListTile(
            title: const Text('片头尾跳过 / 标记'),
            subtitle: const Text('三级识别：社区数据→弹幕估算→一键标记'),
            value: v,
            onChanged: ModPrefs.setSkipEnabled,
          ),
        ),
        ValueListenableBuilder<bool>(
          valueListenable: ModPrefs.movieNoSkip,
          builder: (_, v, __) => SwitchListTile(
            title: const Text('电影不跳片头尾'),
            subtitle: const Text('电影/单集不显示跳过与标记按钮、不自动跳'),
            value: v,
            onChanged: ModPrefs.setMovieNoSkip,
          ),
        ),
        ValueListenableBuilder<bool>(
          valueListenable: ModPrefs.badgeTitle,
          builder: (_, v, __) => SwitchListTile(
            title: const Text('徽章标题组'),
            subtitle: const Text('播放器左上 clearlogo + 媒体徽章'),
            value: v,
            onChanged: ModPrefs.setBadgeTitle,
          ),
        ),
        SwitchListTile(
          title: const Text('全白弹幕'),
          subtitle: const Text('所有弹幕统一白色（与弹幕设置同步）'),
          value: _allWhite,
          onChanged: (v) async {
            await ModPrefs.setAllWhiteDanmu(v);
            if (mounted) setState(() => _allWhite = v);
          },
        ),
        ValueListenableBuilder<bool>(
          valueListenable: ModPrefs.historyDedupe,
          builder: (_, v, __) => SwitchListTile(
            title: const Text('历史按剧去重'),
            subtitle: const Text('同一部剧只显示最新一条历史，海报封面'),
            value: v,
            onChanged: ModPrefs.setHistoryDedupe,
          ),
        ),
        const Divider(),
        SwitchListTile(
          title: const Text('TMDB 个人 API 与反代'),
          subtitle: const Text('使用开关：手动匹配、集详情、海报与 Logo 走此配置'),
          value: _tmdbEnabled,
          onChanged: (v) async {
            setState(() => _tmdbEnabled = v);
            await _saveTmdb();
          },
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: _tmdbKeyController,
                obscureText: true,
                decoration: InputDecoration(
                  labelText: 'API Key 或 Read Access Token',
                  hintText: _tmdbHasKey
                      ? '已保存，留空保留；填新值则覆盖'
                      : '填入你自己的 v3 API Key 或 v4 Token（自动识别）',
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _tmdbApiBaseController,
                decoration: const InputDecoration(
                  labelText: 'TMDB API 反代域名（选填）',
                  hintText: '如 https://api.tmdb.org/3，留空直连 api.themoviedb.org',
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _tmdbImageBaseController,
                decoration: const InputDecoration(
                  labelText: '图片反代域名（选填）',
                  hintText: '如 https://image.tmdb.org/t/p，留空直连 image.tmdb.org',
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  FilledButton(
                    onPressed: () async {
                      await _saveTmdb();
                      if (mounted) {
                        setState(() => _tmdbStatus = '已保存。');
                      }
                    },
                    child: const Text('保存'),
                  ),
                  const SizedBox(width: 12),
                  OutlinedButton(
                    onPressed: _tmdbTesting
                        ? null
                        : () async {
                            setState(() {
                              _tmdbTesting = true;
                              _tmdbStatus = '测试中…（最多等待 10 秒）';
                            });
                            await _saveTmdb();
                            final result =
                                await TmdbClient.testConnection();
                            if (mounted) {
                              setState(() {
                                _tmdbTesting = false;
                                _tmdbStatus = result;
                              });
                            }
                          },
                    child: const Text('测试连接'),
                  ),
                  const SizedBox(width: 12),
                  TextButton(
                    onPressed: !_tmdbHasKey
                        ? null
                        : () async {
                            await ModPrefs.clearTmdbToken();
                            TmdbClient.clearCache();
                            if (mounted) {
                              setState(() {
                                _tmdbHasKey = false;
                                _tmdbStatus = '已移除保存的密钥。';
                              });
                            }
                          },
                    child: const Text('移除已保存密钥'),
                  ),
                ],
              ),
              if (_tmdbStatus.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 8, bottom: 8),
                  child: Text(_tmdbStatus),
                ),
            ],
          ),
        ),
        const Divider(),
        ListTile(
          title: const Text('恢复已关闭剧集的片头提示'),
          subtitle: Text('已关闭 $_optOuts 部剧'),
          trailing: TextButton(
            onPressed: _optOuts == 0
                ? null
                : () async {
                    await IntroSkipStore.clearAllOptOuts();
                    if (mounted) setState(() => _optOuts = 0);
                  },
            child: const Text('全部恢复'),
          ),
        ),
      ],
    );
  }
}
