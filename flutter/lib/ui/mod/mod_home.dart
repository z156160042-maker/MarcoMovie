// SPDX-License-Identifier: GPL-3.0-only
// Mod port (Windows) home: phone-style hero carousel (TMDB backdrop
// original, uncropped) + curated discovery shelves mirroring the mobile
// home sections. Data comes from the existing Douban curated modules and
// the user's own sources; shelves with no live data are hidden, never
// faked. Tapping a curated item opens detail via the curated sentinel,
// which searches only the user's own sources.
import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import '../../core/curated_discovery.dart';
import '../../core/mod/manual_match_store.dart';
import '../../core/mod/mod_prefs.dart';
import '../../core/mod/tmdb_client.dart';
import '../../core/models.dart';
import '../poster_image.dart';
import '../windows_appearance.dart';

typedef ModHomeOpenVideo = void Function(CmsVideo video);

String _scoreLabel(CmsVideo v) {
  if (v.doubanScore != null) return '豆瓣 ${v.doubanScore!.toStringAsFixed(1)}';
  if (v.rtScore != null) return '新鲜度 ${v.rtScore}%';
  return '';
}

String _metaLabel(CmsVideo v) => [
      v.year,
      v.area,
      CuratedDiscoveryService.genreFor(v),
      _scoreLabel(v),
    ].where((s) => s.trim().isNotEmpty).join(' · ');

/// Live items only: seed placeholders carry no poster URL, so filtering
/// on poster keeps shelves honest (hidden until real data arrives).
List<CmsVideo> _liveItems(String moduleId) {
  for (final spec in CuratedDiscoveryService.modules) {
    if (spec.id == moduleId) {
      return CuratedDiscoveryService.peekModule(spec)
          .where((v) => v.poster.trim().isNotEmpty)
          .toList();
    }
  }
  return const [];
}

/// Entrance fade + rise, staggered by [index] (mobile shelf feel).
class _Entrance extends StatelessWidget {
  final int index;
  final Widget child;
  const _Entrance({required this.index, required this.child});
  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) return child;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: 420 + math.min(index, 8) * 55),
      curve: Curves.easeOutCubic,
      builder: (context, t, child) => Opacity(
        opacity: t,
        child: Transform.translate(
            offset: Offset(0, (1 - t) * 18), child: child),
      ),
      child: child,
    );
  }
}

/// Hover lift + scale for desktop cards.
class _HoverLift extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  final double radius;
  const _HoverLift({required this.child, this.onTap, this.radius = 18});
  @override
  State<_HoverLift> createState() => _HoverLiftState();
}

class _HoverLiftState extends State<_HoverLift> {
  bool _hover = false;
  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: AnimatedScale(
        scale: _hover ? 1.035 : 1.0,
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOut,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(widget.radius),
            boxShadow: _hover
                ? [
                    BoxShadow(
                        color: Colors.black.withValues(alpha: .28),
                        blurRadius: 22,
                        offset: const Offset(0, 10))
                  ]
                : const [],
          ),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: BorderRadius.circular(widget.radius),
              onTap: widget.onTap,
              child: widget.child,
            ),
          ),
        ),
      ),
    );
  }
}

bool _isFolderVideo(CmsVideo v) =>
    v.tag == 'folder' || v.tag == 'media-folder' || v.id.startsWith('mmfolder://');

Widget _poster(BuildContext context, CmsVideo v,
        {BoxFit fit = BoxFit.cover}) =>
    _isFolderVideo(v)
        ? ColoredBox(
            color: winDark(context)
                ? Colors.white.withValues(alpha: .08)
                : const Color(0xFFE8EEF7),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(CupertinoIcons.folder_fill,
                        color: winAccent(context), size: 44),
                    const SizedBox(height: 10),
                    Text(v.title.isEmpty ? '文件夹' : v.title,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                            color: winInk(context),
                            fontSize: 14,
                            fontWeight: FontWeight.w600)),
                  ]),
            ),
          )
        : PosterImage(
      url: v.poster,
      title: v.title,
      year: v.year,
      fit: fit,
      placeholder: ColoredBox(
        color: winDark(context)
            ? Colors.white.withValues(alpha: .08)
            : const Color(0xFFE5E9F0),
        child: Center(
            child: Icon(CupertinoIcons.film,
                color: winMuted(context).withValues(alpha: .5), size: 30)),
      ),
    );

// ---------------------------------------------------------------------
// Hero carousel
// ---------------------------------------------------------------------

class _HeroInfo {
  final String backdrop;
  final String logo;
  final double rating;
  final String year;
  final String overview;
  final String typeLabel;
  const _HeroInfo({
    this.backdrop = '',
    this.logo = '',
    this.rating = 0,
    this.year = '',
    this.overview = '',
    this.typeLabel = '',
  });
}

class ModHomeCarousel extends StatefulWidget {
  /// Preferred items (current source recommendations). When empty, the
  /// carousel falls back to live curated trending items.
  final List<CmsVideo> items;
  final ModHomeOpenVideo onOpenSourceVideo;
  final ModHomeOpenVideo onOpenCuratedVideo;

  /// Immersive mode: full-bleed hero to the window top, no card radius
  /// or margins, bottom gradient fading into the page background.
  final bool immersive;
  const ModHomeCarousel({
    super.key,
    required this.items,
    required this.onOpenSourceVideo,
    required this.onOpenCuratedVideo,
    this.immersive = false,
  });
  @override
  State<ModHomeCarousel> createState() => _ModHomeCarouselState();
}

class _ModHomeCarouselState extends State<ModHomeCarousel> {
  final _page = PageController();
  Timer? _timer;
  int _index = 0;
  int _offset = 0;
  bool _hover = false;
  final Map<String, _HeroInfo> _heroCache = {};

  List<CmsVideo> get _items {
    final src = widget.items.take(8).toList();
    final base = src.isNotEmpty
        ? src
        : () {
            final curated = _liveItems('weekly_trending');
            return (curated.isNotEmpty ? curated : _liveItems('cn_hot'))
                .take(8)
                .toList();
          }();
    if (base.length < 2 || _offset == 0) return base;
    final o = _offset % base.length;
    return [...base.sublist(o), ...base.sublist(0, o)];
  }

  bool get _fromCurated => widget.items.isEmpty;

  @override
  void initState() {
    super.initState();
    CuratedDiscoveryService.warmupRevision.addListener(_onData);
    ModPrefs.carouselEnabled.addListener(_onData);
    ModPrefs.carouselIntervalSec.addListener(_startTimer);
    _startTimer();
  }

  void _onData() {
    if (mounted) setState(() {});
  }

  void _startTimer() {
    _timer?.cancel();
    final interval = ModPrefs.carouselIntervalSec.value;
    if (interval <= 0) return; // auto-rotate off
    _timer = Timer.periodic(Duration(seconds: interval), (_) {
      if (!mounted || _hover || _items.length < 2) return;
      final next = (_index + 1) % _items.length;
      _page.animateToPage(next,
          duration: const Duration(milliseconds: 650),
          curve: Curves.easeOutCubic);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _page.dispose();
    CuratedDiscoveryService.warmupRevision.removeListener(_onData);
    ModPrefs.carouselEnabled.removeListener(_onData);
    ModPrefs.carouselIntervalSec.removeListener(_startTimer);
    super.dispose();
  }

  /// Hero artwork + metadata: manual TMDB match first, then TMDB
  /// search, then the curated landscape still / poster. Clearlogo is
  /// preferred for the big title; rating/overview fall back to the
  /// video's own fields. Resolved lazily per title and cached.
  Future<_HeroInfo> _heroFor(CmsVideo v) async {
    final key = '${v.id}|${v.title}';
    final hit = _heroCache[key];
    if (hit != null) return hit;
    var backdrop = v.backdrop.trim();
    var logo = v.clearLogo.trim();
    var rating = v.doubanScore ?? 0;
    var year = v.year.trim();
    var overview = v.description.trim();
    var typeLabel = '';
    try {
      final match = await ManualMatchStore.lookup(title: v.title);
      TmdbSearchHit? tmdb;
      if (match != null) {
        if (backdrop.isEmpty) backdrop = match.backdropUrl.trim();
        if (year.isEmpty) year = match.year.trim();
        typeLabel = match.mediaType == 'movie' ? '电影' : '剧集';
        if (logo.isEmpty) {
          logo = await TmdbClient.clearLogo(match.tmdbId, match.mediaType);
        }
      }
      if (backdrop.isEmpty || logo.isEmpty || overview.isEmpty) {
        final hits = await TmdbClient.search(v.title);
        for (final h in hits) {
          if (h.title.trim() == v.title.trim()) {
            tmdb = h;
            break;
          }
        }
        tmdb ??= hits.where((h) => h.backdropUrl.isNotEmpty).firstOrNull;
        final found = tmdb;
        if (found != null) {
          if (backdrop.isEmpty && found.backdropUrl.isNotEmpty) {
            backdrop = found.backdropUrl.replaceFirst('/w1280/', '/original/');
          }
          if (rating <= 0) rating = found.voteAverage;
          if (year.isEmpty) year = found.year;
          if (overview.isEmpty) overview = found.overview.trim();
          if (typeLabel.isEmpty) {
            typeLabel = found.mediaType == 'movie' ? '电影' : '剧集';
          }
          if (logo.isEmpty) {
            logo = await TmdbClient.clearLogo(found.id, found.mediaType);
          }
        }
      }
    } catch (_) {}
    if (backdrop.isEmpty) backdrop = CuratedDiscoveryService.backdropFor(v);
    final info = _HeroInfo(
      backdrop: backdrop,
      logo: logo,
      rating: rating,
      year: year,
      overview: overview,
      typeLabel: typeLabel,
    );
    _heroCache[key] = info;
    return info;
  }

  @override
  Widget build(BuildContext context) {
    if (!ModPrefs.carouselEnabled.value) return const SizedBox.shrink();
    final items = _items;
    if (items.isEmpty) return const SizedBox.shrink();
    if (_index >= items.length) _index = 0;
    return LayoutBuilder(builder: (context, box) {
      final immersive = widget.immersive;
      final height = immersive
          ? (MediaQuery.sizeOf(context).height * 0.75).clamp(520.0, 980.0)
          : (box.maxWidth * 0.42).clamp(360.0, 540.0);
      return MouseRegion(
        onEnter: (_) => _hover = true,
        onExit: (_) => _hover = false,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(immersive ? 0 : 26),
          child: SizedBox(
            height: height,
            child: Stack(children: [
              PageView.builder(
                controller: _page,
                itemCount: items.length,
                onPageChanged: (i) => setState(() => _index = i),
                itemBuilder: (context, i) =>
                    immersive ? _immersiveSlide(items[i]) : _slide(items[i]),
              ),
              if (items.length > 1) ...[
                if (!immersive) ...[
                  Positioned(
                    left: 18,
                    top: 0,
                    bottom: 0,
                    child:
                        Center(child: _arrow(CupertinoIcons.chevron_left, -1)),
                  ),
                  Positioned(
                    right: 18,
                    top: 0,
                    bottom: 0,
                    child: Center(
                        child: _arrow(CupertinoIcons.chevron_right, 1)),
                  ),
                ],
                Positioned(
                  right: immersive ? 32 : 22,
                  bottom: immersive ? 22 : 14,
                  child: Material(
                    color: immersive
                        ? (winDark(context)
                            ? Colors.white.withValues(alpha: .14)
                            : Colors.white.withValues(alpha: .72))
                        : Colors.black.withValues(alpha: .38),
                    borderRadius: BorderRadius.circular(999),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(999),
                      onTap: () => setState(() {
                        _offset += 4;
                        _index = 0;
                      }),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 7),
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          Icon(CupertinoIcons.arrow_2_circlepath,
                              color: immersive && !winDark(context)
                                  ? const Color(0xFF18212F)
                                  : Colors.white,
                              size: 14),
                          const SizedBox(width: 6),
                          Text('换一批',
                              style: TextStyle(
                                  color: immersive && !winDark(context)
                                      ? const Color(0xFF18212F)
                                      : Colors.white,
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600)),
                        ]),
                      ),
                    ),
                  ),
                ),
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: immersive ? 26 : 16,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      for (var i = 0; i < items.length; i++)
                        GestureDetector(
                          onTap: () => _page.animateToPage(i,
                              duration: const Duration(milliseconds: 500),
                              curve: Curves.easeOutCubic),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 300),
                            margin: const EdgeInsets.symmetric(horizontal: 3),
                            width: i == _index ? 22 : 7,
                            height: 7,
                            decoration: BoxDecoration(
                              color: immersive && !winDark(context)
                                  ? (i == _index
                                      ? const Color(0xFF18212F)
                                      : const Color(0xFF18212F)
                                          .withValues(alpha: .28))
                                  : (i == _index
                                      ? Colors.white
                                      : Colors.white.withValues(alpha: .45)),
                              borderRadius: BorderRadius.circular(999),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ]),
          ),
        ),
      );
    });
  }

  Widget _arrow(IconData icon, int dir) {
    return Material(
      color: Colors.black.withValues(alpha: .38),
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: () {
          final n = _items.length;
          if (n < 2) return;
          _page.animateToPage((_index + dir + n) % n,
              duration: const Duration(milliseconds: 500),
              curve: Curves.easeOutCubic);
        },
        child: Padding(
          padding: const EdgeInsets.all(9),
          child: Icon(icon, color: Colors.white, size: 18),
        ),
      ),
    );
  }

  Widget _slide(CmsVideo v) {
    final meta = _metaLabel(v);
    return FutureBuilder<_HeroInfo>(
      future: _heroFor(v),
      builder: (context, snap) {
        final url =
            snap.data?.backdrop ?? CuratedDiscoveryService.backdropFor(v);
        return Stack(fit: StackFit.expand, children: [
          const ColoredBox(color: Color(0xFF10141C)),
          // Yumilo-style hero: TMDB backdrop landscape frame fills the
          // whole carousel (cover). Portrait-poster fallback also covers
          // (top-anchored) instead of a blurred contain layout.
          if (url.isNotEmpty)
            PosterImage(
              url: url,
              title: v.title,
              fit: BoxFit.cover,
              alignment: url == v.poster
                  ? Alignment.topCenter
                  : Alignment.center,
              placeholder: const ColoredBox(color: Color(0xFF10141C)),
            ),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.bottomLeft,
                end: Alignment.topRight,
                colors: [
                  Color(0xE60A0D12),
                  Color(0x730A0D12),
                  Color(0x000A0D12),
                ],
                stops: [0.0, 0.45, 0.9],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(44, 36, 44, 48),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: .16),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                        color: Colors.white.withValues(alpha: .22)),
                  ),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    const Icon(CupertinoIcons.sparkles,
                        color: Color(0xFF7DD3FC), size: 13),
                    const SizedBox(width: 6),
                    Text(
                      _fromCurated ? '豆瓣近期热榜 · 电影' : '豆瓣近期热榜',
                      style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                          fontWeight: FontWeight.w600),
                    ),
                  ]),
                ),
                const SizedBox(height: 16),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 560),
                  child: Text(
                    v.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 44,
                      height: 1.15,
                      letterSpacing: -0.5,
                      fontWeight: FontWeight.w700,
                      shadows: [
                        Shadow(color: Colors.black54, blurRadius: 18)
                      ],
                    ),
                  ),
                ),
                if (meta.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Text(meta,
                      style: const TextStyle(
                          color: Color(0xE6FFFFFF), fontSize: 14)),
                ],
                if (v.description.trim().isNotEmpty) ...[
                  const SizedBox(height: 8),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 520),
                    child: Text(
                      v.description.trim(),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          color: Color(0xCCFFFFFF), fontSize: 13, height: 1.45),
                    ),
                  ),
                ],
                const SizedBox(height: 22),
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFF2E7CF6),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(
                        horizontal: 26, vertical: 14),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(999)),
                  ),
                  onPressed: () => _fromCurated
                      ? widget.onOpenCuratedVideo(v)
                      : widget.onOpenSourceVideo(v),
                  icon: const Icon(CupertinoIcons.play_fill, size: 15),
                  label: const Text('立即观看',
                      style:
                          TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                ),
              ],
            ),
          ),
        ]);
      },
    );
  }

  /// Immersive slide: full-bleed backdrop, clearlogo (or big title)
  /// bottom-left, rating · year · type, two-line synopsis, and a bottom
  /// gradient that fades into the page background. Tap opens the title.
  Widget _immersiveSlide(CmsVideo v) {
    final dark = winDark(context);
    final fade = dark ? const Color(0xFF0E1116) : const Color(0xFFF4F6F9);
    return FutureBuilder<_HeroInfo>(
      future: _heroFor(v),
      builder: (context, snap) {
        final info = snap.data ?? const _HeroInfo();
        final url = info.backdrop.isNotEmpty
            ? info.backdrop
            : CuratedDiscoveryService.backdropFor(v);
        final genre = CuratedDiscoveryService.genreFor(v);
        final metaParts = <String>[
          if (info.year.isNotEmpty) info.year,
          if (info.typeLabel.isNotEmpty) info.typeLabel,
          if (genre.isNotEmpty) genre,
          if (v.area.trim().isNotEmpty && genre.isEmpty) v.area.trim(),
        ];
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => _fromCurated
              ? widget.onOpenCuratedVideo(v)
              : widget.onOpenSourceVideo(v),
          child: Stack(fit: StackFit.expand, children: [
            const ColoredBox(color: Color(0xFF10141C)),
            if (url.isNotEmpty) ...[
              // Blurred cover fill behind, then the TMDB backdrop shown
              // complete (contain) so nothing key is cropped away.
              ImageFiltered(
                imageFilter: ui.ImageFilter.blur(sigmaX: 28, sigmaY: 28),
                child: PosterImage(
                  url: url,
                  title: v.title,
                  fit: BoxFit.cover,
                  alignment: Alignment.center,
                  placeholder: const ColoredBox(color: Color(0xFF10141C)),
                ),
              ),
              PosterImage(
                url: url,
                title: v.title,
                fit: BoxFit.contain,
                alignment: Alignment.topCenter,
                placeholder: const SizedBox.shrink(),
              ),
            ],
            // Top scrim so the floating glass top bar stays legible.
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0x59000000), Color(0x00000000)],
                  stops: [0.0, 0.28],
                ),
              ),
            ),
            // Bottom fade into the page background.
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    fade.withValues(alpha: 0),
                    fade.withValues(alpha: .55),
                    fade,
                  ],
                  stops: const [0.52, 0.8, 1.0],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(44, 96, 44, 58),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  if (info.logo.isNotEmpty)
                    ConstrainedBox(
                      constraints:
                          const BoxConstraints(maxWidth: 460, maxHeight: 120),
                      child: Image.network(
                        info.logo,
                        fit: BoxFit.contain,
                        alignment: Alignment.bottomLeft,
                        errorBuilder: (_, __, ___) => _immersiveTitle(v),
                      ),
                    )
                  else
                    _immersiveTitle(v),
                  const SizedBox(height: 14),
                  Row(mainAxisSize: MainAxisSize.min, children: [
                    if (info.rating > 0) ...[
                      const Icon(CupertinoIcons.star_fill,
                          color: Color(0xFFFFB020), size: 15),
                      const SizedBox(width: 5),
                      Text(info.rating.toStringAsFixed(1),
                          style: TextStyle(
                              color: dark
                                  ? const Color(0xFFFFC24B)
                                  : const Color(0xFFB45309),
                              fontSize: 15,
                              fontWeight: FontWeight.w700)),
                      if (metaParts.isNotEmpty)
                        Text('  ·  ',
                            style: TextStyle(
                                color: winMuted(context), fontSize: 14)),
                    ],
                    if (metaParts.isNotEmpty)
                      Flexible(
                        child: Text(metaParts.join(' · '),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                color: winMuted(context), fontSize: 14.5)),
                      ),
                  ]),
                  if (info.overview.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 640),
                      child: Text(
                        info.overview,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            color: winMuted(context),
                            fontSize: 14,
                            height: 1.5),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ]),
        );
      },
    );
  }

  Widget _immersiveTitle(CmsVideo v) {
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 720),
      child: Text(
        v.title,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 58,
          height: 1.12,
          letterSpacing: -0.5,
          fontWeight: FontWeight.w800,
          shadows: [Shadow(color: Colors.black54, blurRadius: 22)],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------
// Curated shelves
// ---------------------------------------------------------------------

class ModHomeSections extends StatefulWidget {
  final ModHomeOpenVideo onOpenCuratedVideo;
  final ModHomeOpenVideo onOpenSourceVideo;
  final List<CmsVideo> sourceVideos;
  final VoidCallback onOpenSettings;
  final VoidCallback onBrowseAll;

  /// Immersive home: category tag row on top, and this widget （继续观看）
  /// slotted between the tags and the shelves.
  final bool showTags;
  final Widget? betweenTagsAndSections;
  const ModHomeSections({
    super.key,
    required this.onOpenCuratedVideo,
    required this.onOpenSourceVideo,
    required this.sourceVideos,
    required this.onOpenSettings,
    required this.onBrowseAll,
    this.showTags = false,
    this.betweenTagsAndSections,
  });
  @override
  State<ModHomeSections> createState() => _ModHomeSectionsState();
}

class _ModHomeSectionsState extends State<ModHomeSections> {
  /// Selected curated module id from the tag row; '' = all shelves.
  String _selectedModule = '';

  /// Tag labels for the curated modules that actually have live data.
  static const _tagLabels = <String, String>{
    'weekly_trending': '本周趋势',
    'cn_hot': '近期热榜',
    'cn_variety': '热门综艺',
    'douban_top': '豆瓣高分',
    'rotten_tomatoes': '烂番茄',
    'disney': '迪士尼',
    'marvel': '漫威',
    'dc': 'DC',
  };

  Widget? _tagRow() {
    final tags = <(String, String)>[
      for (final entry in _tagLabels.entries)
        if (_liveItems(entry.key).isNotEmpty) (entry.key, entry.value),
    ];
    if (tags.isEmpty) return null;
    Widget chip(String id, String label) {
      final selected = _selectedModule == id;
      return Padding(
        padding: const EdgeInsets.only(right: 10),
        child: Material(
          color: selected
              ? winAccent(context).withValues(alpha: .16)
              : (winDark(context)
                  ? Colors.white.withValues(alpha: .06)
                  : Colors.black.withValues(alpha: .04)),
          borderRadius: BorderRadius.circular(999),
          child: InkWell(
            borderRadius: BorderRadius.circular(999),
            onTap: () => setState(() => _selectedModule = id),
            child: Container(
              padding:
                  const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(999),
                border: Border.all(
                  color: selected
                      ? winAccent(context).withValues(alpha: .55)
                      : winSurfaceBorder(context),
                ),
              ),
              child: Text(label,
                  style: TextStyle(
                      color: selected ? winAccent(context) : winInk(context),
                      fontSize: 13.5,
                      fontWeight:
                          selected ? FontWeight.w700 : FontWeight.w500)),
            ),
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.only(top: 18, bottom: 4),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        child: Row(children: [
          chip('', '全部'),
          for (final tag in tags) chip(tag.$1, tag.$2),
        ]),
      ),
    );
  }

  /// Selected tag: that module's poster grid replaces the shelves.
  Widget? _selectedGrid() {
    if (_selectedModule.isEmpty) return null;
    final items = _liveItems(_selectedModule);
    if (items.isEmpty) return null;
    final title = _tagLabels[_selectedModule] ?? _selectedModule;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _header(title, onAll: () => _openCollection(title, items)),
      LayoutBuilder(builder: (context, box) {
        final columns = (box.maxWidth / 170).floor().clamp(3, 10);
        final w = (box.maxWidth - (columns - 1) * 18) / columns;
        return Wrap(spacing: 18, runSpacing: 20, children: [
          for (var i = 0; i < items.length; i++)
            _Entrance(
              index: i,
              child: _posterCard(items[i], rank: i + 1, width: w),
            ),
        ]);
      }),
    ]);
  }

  @override
  void initState() {
    super.initState();
    CuratedDiscoveryService.warmupRevision.addListener(_onData);
    if (!CuratedDiscoveryService.isInitialized) {
      unawaited(CuratedDiscoveryService.warmFromDisk());
    }
    unawaited(CuratedDiscoveryService.refreshAllModules(
        onModuleUpdated: _onData));
  }

  void _onData() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    CuratedDiscoveryService.warmupRevision.removeListener(_onData);
    super.dispose();
  }

  Widget _header(String title, {String badge = '', VoidCallback? onAll}) {
    return Padding(
      padding: const EdgeInsets.only(top: 30, bottom: 14),
      child: Row(children: [
        Text(title,
            style: TextStyle(
                color: winInk(context),
                fontSize: 21,
                fontWeight: FontWeight.w700)),
        if (badge.isNotEmpty) ...[
          const SizedBox(width: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
            decoration: BoxDecoration(
              color: winAccent(context).withValues(alpha: .14),
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(badge,
                style: TextStyle(
                    color: winAccent(context),
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600)),
          ),
        ],
        const Spacer(),
        if (onAll != null)
          TextButton.icon(
            onPressed: onAll,
            icon: const Icon(CupertinoIcons.chevron_right, size: 13),
            label: const Text('全部'),
          ),
      ]),
    );
  }

  void _openCollection(String title, List<CmsVideo> items) {
    if (items.isEmpty) return;
    showDialog<void>(
      context: context,
      builder: (dialogContext) => Dialog(
        backgroundColor:
            winDark(context) ? const Color(0xFF171C26) : Colors.white,
        shape:
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 980, maxHeight: 720),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 20, 24, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [
                  Expanded(
                    child: Text(title,
                        style: TextStyle(
                            color: winInk(context),
                            fontSize: 20,
                            fontWeight: FontWeight.w700)),
                  ),
                  IconButton(
                    icon: Icon(CupertinoIcons.xmark, color: winMuted(context)),
                    onPressed: () => Navigator.of(dialogContext).pop(),
                  ),
                ]),
                const SizedBox(height: 6),
                Text('点选后自动在你的片源里匹配播放',
                    style: TextStyle(color: winMuted(context), fontSize: 12.5)),
                const SizedBox(height: 16),
                Expanded(
                  child: GridView.builder(
                    gridDelegate:
                        const SliverGridDelegateWithMaxCrossAxisExtent(
                      maxCrossAxisExtent: 150,
                      mainAxisSpacing: 18,
                      crossAxisSpacing: 16,
                      childAspectRatio: 0.5,
                    ),
                    itemCount: items.length,
                    itemBuilder: (context, i) => _posterCard(items[i],
                        rank: i + 1, onTap: () {
                      Navigator.of(dialogContext).pop();
                      widget.onOpenCuratedVideo(items[i]);
                    }),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _posterCard(CmsVideo v,
      {int? rank, double width = 148, VoidCallback? onTap}) {
    return SizedBox(
      width: width,
      child: _HoverLift(
        radius: 16,
        onTap: onTap ?? () => widget.onOpenCuratedVideo(v),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          AspectRatio(
            aspectRatio: 2 / 3,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: Stack(fit: StackFit.expand, children: [
                _poster(context, v),
                if (rank != null)
                  Positioned(
                    left: 8,
                    top: 8,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: const Color(0xFFE4572E),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(rank.toString().padLeft(2, '0'),
                          style: const TextStyle(
                              color: Colors.white,
                              fontSize: 12,
                              fontWeight: FontWeight.w700)),
                    ),
                  ),
                if (_scoreLabel(v).isNotEmpty)
                  Positioned(
                    right: 8,
                    top: 8,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 7, vertical: 3),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: .55),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                          v.doubanScore != null
                              ? '豆 ${v.doubanScore!.toStringAsFixed(1)}'
                              : '${v.rtScore}%',
                          style: const TextStyle(
                              color: Color(0xFFFFC24B),
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700)),
                    ),
                  ),
              ]),
            ),
          ),
          const SizedBox(height: 9),
          Text(v.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                  color: winInk(context),
                  fontSize: 14,
                  fontWeight: FontWeight.w600)),
          const SizedBox(height: 3),
          Text(
              [v.year, CuratedDiscoveryService.genreFor(v)]
                  .where((s) => s.isNotEmpty)
                  .join(' · '),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: winMuted(context), fontSize: 11.5)),
        ]),
      ),
    );
  }

  Widget _hScroll(List<Widget> children) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      physics: const BouncingScrollPhysics(),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0) const SizedBox(width: 16),
            _Entrance(index: i, child: children[i]),
          ],
        ],
      ),
    );
  }

  // 光影风向标: 16:9 landscape frames.
  Widget? _widescreen() {
    final items = _liveItems('weekly_trending');
    if (items.isEmpty) return null;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _header('光影风向标',
          onAll: () => _openCollection('光影风向标', items)),
      _hScroll([
        for (final v in items.take(10))
          SizedBox(
            width: 330,
            child: _HoverLift(
              radius: 18,
              onTap: () => widget.onOpenCuratedVideo(v),
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    AspectRatio(
                      aspectRatio: 16 / 9,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(18),
                        child: Stack(fit: StackFit.expand, children: [
                          PosterImage(
                            url: CuratedDiscoveryService.backdropFor(v),
                            title: v.title,
                            year: v.year,
                            fit: BoxFit.cover,
                            placeholder: _poster(context, v),
                          ),
                          if (_scoreLabel(v).isNotEmpty)
                            Positioned(
                              right: 10,
                              top: 10,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 8, vertical: 3),
                                decoration: BoxDecoration(
                                  color: Colors.black.withValues(alpha: .55),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(_scoreLabel(v),
                                    style: const TextStyle(
                                        color: Color(0xFFFFC24B),
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w700)),
                              ),
                            ),
                        ]),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(v.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            color: winInk(context),
                            fontSize: 15,
                            fontWeight: FontWeight.w600)),
                    const SizedBox(height: 3),
                    Text(_metaLabel(v),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style:
                            TextStyle(color: winMuted(context), fontSize: 12)),
                  ]),
            ),
          ),
      ]),
    ]);
  }

  // 近期热榜策划: one big editorial card + small collection cards.
  Widget? _editorial() {
    final cnHot = _liveItems('cn_hot');
    final collections = <(String, String, List<CmsVideo>)>[
      ('近期热追 · 全球剧集', 'cn_hot', cnHot),
      ('当月欢笑 · 热门综艺', 'cn_variety', _liveItems('cn_variety')),
      ('高分必刷 · 影迷片单', 'douban_top', _liveItems('douban_top')),
      ('口碑风向 · 全球严选', 'rotten_tomatoes',
          _liveItems('rotten_tomatoes')),
    ].where((c) => c.$3.isNotEmpty).toList();
    if (collections.isEmpty) return null;
    final big = collections.first;
    final hero = big.$3.first;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _header('近期热榜策划', badge: '实时更新'),
      LayoutBuilder(builder: (context, box) {
        final wide = box.maxWidth >= 900;
        final bigCard = _HoverLift(
          radius: 22,
          onTap: () => _openCollection(big.$1, big.$3),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(22),
            child: SizedBox(
              height: wide ? 430 : 340,
              child: Stack(fit: StackFit.expand, children: [
                PosterImage(
                  url: CuratedDiscoveryService.backdropFor(hero),
                  title: hero.title,
                  year: hero.year,
                  fit: BoxFit.cover,
                  placeholder: _poster(context, hero),
                ),
                const DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Color(0x00000000), Color(0xD9000000)],
                      stops: [0.35, 1.0],
                    ),
                  ),
                ),
                Positioned(
                  right: 16,
                  top: 16,
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: .5),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text('共${big.$3.length}部 ›',
                        style: const TextStyle(
                            color: Colors.white, fontSize: 12)),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(22),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      Row(children: [
                        const Icon(CupertinoIcons.sparkles,
                            color: Color(0xFFFFC24B), size: 16),
                        const SizedBox(width: 8),
                        Text(big.$1,
                            style: const TextStyle(
                                color: Colors.white,
                                fontSize: 22,
                                fontWeight: FontWeight.w700)),
                      ]),
                      const SizedBox(height: 6),
                      Text(hero.title,
                          style: const TextStyle(
                              color: Color(0xE6FFFFFF), fontSize: 14)),
                      const SizedBox(height: 14),
                      Row(children: [
                        for (final v in big.$3.skip(1).take(2)) ...[
                          Expanded(
                            child: GestureDetector(
                              onTap: () => widget.onOpenCuratedVideo(v),
                              child: Row(children: [
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(10),
                                  child: SizedBox(
                                      width: 74,
                                      height: 46,
                                      child: PosterImage(
                                        url: CuratedDiscoveryService
                                            .backdropFor(v),
                                        title: v.title,
                                        fit: BoxFit.cover,
                                        placeholder: _poster(context, v),
                                      )),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(v.title,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                              color: Colors.white,
                                              fontSize: 13.5,
                                              fontWeight: FontWeight.w600)),
                                      Text(_metaLabel(v),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                              color: Color(0xBFFFFFFF),
                                              fontSize: 11.5)),
                                    ],
                                  ),
                                ),
                              ]),
                            ),
                          ),
                          const SizedBox(width: 16),
                        ],
                      ]),
                    ],
                  ),
                ),
              ]),
            ),
          ),
        );
        final smallCards = [
          for (final c in collections.skip(1))
            _HoverLift(
              radius: 20,
              onTap: () => _openCollection(c.$1, c.$3),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(20),
                child: SizedBox(
                  height: wide ? 136 : 120,
                  child: Stack(fit: StackFit.expand, children: [
                    PosterImage(
                      url: CuratedDiscoveryService.backdropFor(c.$3.first),
                      title: c.$3.first.title,
                      fit: BoxFit.cover,
                      placeholder: _poster(context, c.$3.first),
                    ),
                    const DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.centerLeft,
                          end: Alignment.centerRight,
                          colors: [Color(0xCC000000), Color(0x33000000)],
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.all(18),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(c.$1,
                              style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 17,
                                  fontWeight: FontWeight.w700)),
                          const SizedBox(height: 5),
                          Text('共${c.$3.length}部 · ${c.$3.first.title}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                  color: Color(0xCCFFFFFF), fontSize: 12.5)),
                        ],
                      ),
                    ),
                  ]),
                ),
              ),
            ),
        ];
        if (!wide) {
          return Column(children: [
            bigCard,
            for (final card in smallCards) ...[
              const SizedBox(height: 14),
              card,
            ],
          ]);
        }
        return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(flex: 3, child: _Entrance(index: 0, child: bigCard)),
          const SizedBox(width: 16),
          Expanded(
            flex: 2,
            child: Column(children: [
              for (var i = 0; i < smallCards.length; i++) ...[
                if (i > 0) const SizedBox(height: 11),
                _Entrance(index: i + 1, child: smallCards[i]),
              ],
            ]),
          ),
        ]);
      }),
    ]);
  }

  // 近期热播剧影榜: ranked posters.
  Widget? _hotStream() {
    final items = _liveItems('cn_hot');
    if (items.isEmpty) return null;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _header('近期热播剧影榜',
          onAll: () => _openCollection('近期热播剧影榜', items)),
      _hScroll([
        for (var i = 0; i < math.min(items.length, 12); i++)
          _posterCard(items[i], rank: i + 1),
      ]),
    ]);
  }

  // 热门分类片单: category pills with stacked posters.
  Widget? _categories() {
    final cats = <(String, List<CmsVideo>)>[
      ('近期电影', _liveItems('weekly_trending')),
      ('全球热剧', _liveItems('cn_hot')),
      ('热门综艺', _liveItems('cn_variety')),
      ('高分必刷', _liveItems('douban_top')),
      ('口碑新片', _liveItems('rotten_tomatoes')),
      ('热血超英', _liveItems('marvel')),
    ].where((c) => c.$2.isNotEmpty).toList();
    if (cats.isEmpty) return null;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _header('热门分类片单'),
      _hScroll([
        for (final c in cats)
          SizedBox(
            width: 248,
            child: _HoverLift(
              radius: 18,
              onTap: () => _openCollection(c.$1, c.$2),
              child: Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: winDark(context)
                      ? Colors.white.withValues(alpha: .06)
                      : Colors.black.withValues(alpha: .04),
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: winSurfaceBorder(context)),
                ),
                child: Row(children: [
                  SizedBox(
                    width: 58,
                    height: 58,
                    child: Stack(children: [
                      for (var i = 0; i < math.min(3, c.$2.length); i++)
                        Positioned(
                          left: i * 14.0,
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(9),
                            child: SizedBox(
                                width: 34,
                                height: 50,
                                child: _poster(context, c.$2[i])),
                          ),
                        ),
                    ]),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(c.$1,
                            style: TextStyle(
                                color: winInk(context),
                                fontSize: 15.5,
                                fontWeight: FontWeight.w700)),
                        const SizedBox(height: 4),
                        Text('共${c.$2.length}部',
                            style: TextStyle(
                                color: winMuted(context), fontSize: 12)),
                      ],
                    ),
                  ),
                  Icon(CupertinoIcons.chevron_right,
                      color: winMuted(context), size: 15),
                ]),
              ),
            ),
          ),
      ]),
    ]);
  }

  // 影业档案室: studio brand cards, tap to auto-match in user sources.
  Widget? _studios() {
    final studios = <(String, String, Color, List<CmsVideo>)>[
      ('Disney+', 'PIXAR · 动画经典', const Color(0xFF123B7A),
          _liveItems('disney')),
      ('MARVEL', '超级英雄宇宙', const Color(0xFF7A1220), _liveItems('marvel')),
      ('DC', '暗黑英雄宇宙', const Color(0xFF1B2430), _liveItems('dc')),
    ].where((s) => s.$4.isNotEmpty).toList();
    if (studios.isEmpty) return null;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _header('影业档案室', badge: '点播自动匹配片源'),
      _hScroll([
        for (final s in studios)
          SizedBox(
            width: 380,
            child: _HoverLift(
              radius: 22,
              onTap: () => _openCollection(s.$1, s.$4),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(22),
                child: Container(
                  height: 208,
                  color: s.$3,
                  child: Stack(children: [
                    Positioned(
                      right: -10,
                      top: 14,
                      bottom: 14,
                      child: Row(children: [
                        for (var i = 0; i < math.min(3, s.$4.length); i++)
                          Padding(
                            padding: const EdgeInsets.only(left: 8),
                            child: Transform.rotate(
                              angle: (i - 1) * 0.06,
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(12),
                                child: SizedBox(
                                    width: 82,
                                    height: 180,
                                    child: _poster(context, s.$4[i])),
                              ),
                            ),
                          ),
                      ]),
                    ),
                    const DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.centerLeft,
                          end: Alignment.centerRight,
                          colors: [Color(0xB3000000), Color(0x00000000)],
                          stops: [0.0, 0.62],
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.all(22),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(s.$1,
                              style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 30,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 0.4)),
                          const SizedBox(height: 7),
                          Text(s.$2,
                              style: const TextStyle(
                                  color: Color(0xD9FFFFFF), fontSize: 13)),
                          const SizedBox(height: 12),
                          Text('共${s.$4.length}部 ›',
                              style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600)),
                        ],
                      ),
                    ),
                  ]),
                ),
              ),
            ),
          ),
      ]),
    ]);
  }

  // 口碑典藏馆: mosaic collection cards.
  Widget? _mosaics() {
    final heroUniverse = [..._liveItems('marvel'), ..._liveItems('dc')];
    final cards = <(String, String, List<CmsVideo>)>[
      ('近期高分殿堂', '近期口碑高分随榜更新', _liveItems('douban_top')),
      ('实时热议新片', '全球热榜新鲜直击', _liveItems('rotten_tomatoes')),
      ('英雄宇宙', '漫威 · DC 史诗巡礼', heroUniverse),
    ].where((c) => c.$3.length >= 4).toList();
    if (cards.isEmpty) return null;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _header('口碑典藏馆'),
      _hScroll([
        for (final c in cards)
          SizedBox(
            width: 420,
            child: _HoverLift(
              radius: 22,
              onTap: () => _openCollection(c.$1, c.$3),
              child: Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: winDark(context)
                      ? Colors.white.withValues(alpha: .05)
                      : Colors.black.withValues(alpha: .035),
                  borderRadius: BorderRadius.circular(22),
                  border: Border.all(color: winSurfaceBorder(context)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(children: [
                      for (var i = 0; i < 4; i++) ...[
                        if (i > 0) const SizedBox(width: 8),
                        Expanded(
                          child: AspectRatio(
                            aspectRatio: 2 / 3,
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(11),
                              child: _poster(context, c.$3[i]),
                            ),
                          ),
                        ),
                      ],
                    ]),
                    const SizedBox(height: 14),
                    Row(children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(c.$1,
                                style: TextStyle(
                                    color: winInk(context),
                                    fontSize: 18,
                                    fontWeight: FontWeight.w700)),
                            const SizedBox(height: 4),
                            Text(c.$2,
                                style: TextStyle(
                                    color: winMuted(context), fontSize: 12.5)),
                          ],
                        ),
                      ),
                      Container(
                        width: 38,
                        height: 38,
                        decoration: const BoxDecoration(
                          color: Color(0xFF22C55E),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(CupertinoIcons.chevron_right,
                            color: Colors.white, size: 17),
                      ),
                    ]),
                  ],
                ),
              ),
            ),
          ),
      ]),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final selected = widget.showTags ? _selectedGrid() : null;
    final sections = <Widget?>[
      _widescreen(),
      _editorial(),
      _hotStream(),
      _categories(),
      _studios(),
      _mosaics(),
    ].whereType<Widget>().toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (widget.showTags) ...[
          if (_tagRow() case final tags?) tags,
          if (widget.betweenTagsAndSections case final between?) between,
        ],
        if (selected != null) selected else ...sections,
      ],
    );
  }
}

// Current-site section: the selected source site's own categories +
// listing grid (replaces the old 片源片单 shelf). Refreshes when the
// site changes (keyed by siteKey from the shell).
class ModCurrentSiteSection extends StatefulWidget {
  final String siteKey;
  final String siteName;
  final List<CmsCategory> categories;
  final List<CmsVideo> initialVideos;
  final Future<List<CmsVideo>> Function(String categoryId) loadCategory;
  final ModHomeOpenVideo onOpenVideo;
  const ModCurrentSiteSection({
    super.key,
    required this.siteKey,
    required this.siteName,
    required this.categories,
    required this.initialVideos,
    required this.loadCategory,
    required this.onOpenVideo,
  });
  @override
  State<ModCurrentSiteSection> createState() => _ModCurrentSiteSectionState();
}

class _ModCurrentSiteSectionState extends State<ModCurrentSiteSection> {
  String _catId = '';
  List<CmsVideo>? _videos;
  bool _loading = false;
  String _error = '';

  List<CmsCategory> get _cats =>
      widget.categories.where((c) => c.isTopLevel).toList();

  Future<void> _select(String id) async {
    setState(() {
      _catId = id;
      _loading = true;
      _error = '';
    });
    try {
      final videos = await widget.loadCategory(id);
      if (!mounted) return;
      setState(() {
        _videos = videos;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = '加载失败，换个分类或换源试试';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final videos = _videos ?? widget.initialVideos;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Padding(
        padding: const EdgeInsets.only(top: 30, bottom: 14),
        child: Row(children: [
          Text(widget.siteName.isEmpty ? '当前片源' : widget.siteName,
              style: TextStyle(
                  color: winInk(context),
                  fontSize: 21,
                  fontWeight: FontWeight.w700)),
          const SizedBox(width: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
            decoration: BoxDecoration(
              color: winAccent(context).withValues(alpha: .14),
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text('当前站点',
                style: TextStyle(
                    color: winAccent(context),
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600)),
          ),
        ]),
      ),
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(children: [
          Padding(
            padding: const EdgeInsets.only(right: 10),
            child: ChoiceChip(
              label: const Text('推荐'),
              selected: _catId.isEmpty,
              onSelected: (_) => _select(''),
            ),
          ),
          for (final c in _cats)
            Padding(
              padding: const EdgeInsets.only(right: 10),
              child: ChoiceChip(
                label: Text(c.name),
                selected: _catId == c.id,
                onSelected: (_) => _select(c.id),
              ),
            ),
        ]),
      ),
      const SizedBox(height: 16),
      if (_loading)
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 32),
          child: Center(child: CircularProgressIndicator()),
        )
      else if (_error.isNotEmpty)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 18),
          child: Text(_error,
              style: TextStyle(color: winMuted(context), fontSize: 13)),
        )
      else if (videos.isEmpty)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 18),
          child: Text('这个分类暂时没有内容，换个分类试试。',
              style: TextStyle(color: winMuted(context), fontSize: 13)),
        )
      else
        LayoutBuilder(builder: (context, grid) {
          final columns = (grid.maxWidth / 170).floor().clamp(3, 10);
          final w = (grid.maxWidth - (columns - 1) * 18) / columns;
          return Wrap(spacing: 18, runSpacing: 20, children: [
            for (var i = 0; i < videos.length; i++)
              _Entrance(
                index: i,
                child: SizedBox(
                  width: w,
                  child: _HoverLift(
                    radius: 16,
                    onTap: () => widget.onOpenVideo(videos[i]),
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          AspectRatio(
                            aspectRatio: 2 / 3,
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(16),
                              child: _poster(context, videos[i]),
                            ),
                          ),
                          const SizedBox(height: 9),
                          Text(videos[i].title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                  color: winInk(context),
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600)),
                          const SizedBox(height: 3),
                          Text(
                              [videos[i].year, videos[i].remarks]
                                  .where((s) => s.isNotEmpty)
                                  .join(' · '),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                  color: winMuted(context), fontSize: 11.5)),
                        ]),
                  ),
                ),
              ),
          ]);
        }),
    ]);
  }
}
