part of 'detail_screen.dart';

extension _WindowsDetail on _DetailScreenState {
  static const Color _cinemaCanvas = Color(0xFF0A0D13);
  static const Color _cinemaBorder = Color(0x1EFFFFFF);
  static const Color _cinemaMuted = Color(0xB3FFFFFF);

  String _cleanWindowsSynopsis(String raw) {
    var text = raw.replaceAll(RegExp('<[^>]+>'), '').trim();
    if (text.isEmpty) return '';
    // Many CMS sources emit "short preview...[展开全部] full synopsis..."
    final expandMatch = RegExp(r'\[展开全部\]|【展开全部】').firstMatch(text);
    if (expandMatch != null) {
      final before = text.substring(0, expandMatch.start).trim();
      final after = text.substring(expandMatch.end).trim();
      if (after.length >= before.length && after.isNotEmpty) {
        text = after;
      } else {
        text = '$before $after'.trim();
      }
    }
    text = text
        .replaceAll(RegExp(r'【(?:玩偶哥哥|木偶|雷鲸|欧歌|闪电|多多|蜡笔)[^】]{0,12}】'), '')
        .replaceAll(RegExp(r'\s{2,}'), ' ')
        .trim();
    return text;
  }

  Widget _buildWindowsDetail(BuildContext context) {
    // Mod: phone-style immersive detail, toggleable in settings
    // (ModPrefs.immersiveDetail); off = legacy layout below.
    return ValueListenableBuilder<bool>(
      valueListenable: ModPrefs.immersiveDetail,
      builder: (context, immersive, _) => immersive
          ? _buildImmersiveWindowsDetail(context)
          : _buildLegacyWindowsDetail(context),
    );
  }

  Widget _buildLegacyWindowsDetail(BuildContext context) {
    final saved = _findBookmark();
    final bookmark = _video.lines.isNotEmpty &&
            saved?.line ==
                _video
                    .lines[_selectedLine.clamp(0, _video.lines.length - 1)].name
        ? saved
        : null;
    final hasCastSection =
        _video.actor.trim().isNotEmpty || _publicLookupTitle.trim().isNotEmpty;

    return Scaffold(
      backgroundColor: _cinemaCanvas,
      body: ColoredBox(
        color: _cinemaCanvas,
        child: LayoutBuilder(
          builder: (context, box) {
            final pad = box.maxWidth >= 1100 ? 40.0 : (box.maxWidth >= 820 ? 28.0 : 20.0);
            final compact = box.maxWidth < 820;
            final topInset = MediaQuery.paddingOf(context).top;
            final double maxHeroH = math.max(300.0, box.maxHeight - 88.0);
            final double heroHeight = compact
                ? (box.maxHeight * 0.64).clamp(290.0, maxHeroH).toDouble()
                : (box.maxHeight * 0.75)
                    .clamp(math.min(430.0, maxHeroH), maxHeroH)
                    .toDouble();

            return Stack(
              children: [
                // Full-bleed scrollable cinema detail page starting at y = 0
                ListView(
                  padding: const EdgeInsets.only(bottom: 48),
                  children: [
                    _windowsImmersiveHero(
                      context,
                      box: box,
                      pad: pad,
                      topInset: topInset,
                      heroHeight: heroHeight,
                      compact: compact,
                      bookmark: bookmark,
                    ),
                    Padding(
                      padding: EdgeInsets.fromLTRB(pad, 14, pad, 0),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _windowsCollapsibleControlsPanel(bookmark),
                          if (hasCastSection)
                            CastAvatarSection(
                              title: _effectiveLookupTitle.isNotEmpty
                                  ? _effectiveLookupTitle
                                  : _video.title,
                              actorRaw: _video.actor,
                              year: _effectiveLookupYear,
                              doubanId: _effectiveDoubanId,
                              wantMotionComic: _effectiveWantMotionComic,
                              forceDark: true,
                              allowExternalLookup:
                                  !_activeSite.isEffectivelyPrivate,
                              padding: EdgeInsets.zero,
                              containerMargin: const EdgeInsets.only(top: 28),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
                // Floating translucent top navigation overlay over the full-bleed poster
                Positioned(
                  top: topInset + 14,
                  left: pad,
                  right: pad,
                  child: Row(
                    children: [
                      _windowsFloatingGlassButton(
                        label: '返回',
                        icon: CupertinoIcons.back,
                        onPressed: () => Navigator.of(context).pop(),
                      ),
                      const Spacer(),
                      ConstrainedBox(
                        constraints: BoxConstraints(
                          maxWidth: box.maxWidth * 0.45,
                        ),
                        child: Tooltip(
                          message: _aggregatedSources.length > 1
                              ? '${_activeSite.name}（已聚合 ${_aggregatedSources.length} 个来源）'
                              : _activeSite.name,
                          child: _windowsFloatingGlassButton(
                            label: _aggregatedSources.length > 1
                                ? '${_activeSite.name} · ${_aggregatedSources.length} 个来源'
                                : _activeSite.name,
                            icon: CupertinoIcons.layers_alt,
                            onPressed: _showSourcePickerSheet,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _windowsFloatingGlassButton({
    required String label,
    required IconData icon,
    required VoidCallback onPressed,
  }) {
    return TextButton.icon(
      onPressed: onPressed,
      style: TextButton.styleFrom(
        foregroundColor: Colors.white,
        backgroundColor: const Color(0x990D1119),
        overlayColor: Colors.white.withValues(alpha: .16),
        side: const BorderSide(color: Color(0x33FFFFFF)),
        padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 10),
        shape: const StadiumBorder(),
        minimumSize: const Size(0, 38),
      ),
      icon: Icon(icon, size: 15),
      label: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
      ),
    );
  }

  Widget _windowsImmersiveHero(
    BuildContext context, {
    required BoxConstraints box,
    required double pad,
    required double topInset,
    required double heroHeight,
    required bool compact,
    required WatchHistoryEntry? bookmark,
  }) {
    final hasLines = !_loading && _video.lines.any((l) => l.episodes.isNotEmpty);
    final unifiedSlotsForCta = _unifiedEpisodeSlots();
    final hasAnyPlayable = hasLines || unifiedSlotsForCta.isNotEmpty;
    final activeLine = hasLines
        ? _video.lines[_selectedLine.clamp(0, _video.lines.length - 1)]
        : null;
    final douban = _effectiveDoubanScore();
    final rt = _effectiveRtScore();
    final specBadges =
        OhosRuntime.isOhos ? const <MediaBadge>[] : _specBadgesForHero(activeLine);
    final synopsis = _cleanWindowsSynopsis(_effectiveSeriesSynopsis());
    final metaLine = [_effectiveLookupYear, _video.area, _video.remarks]
        .where((s) => s.isNotEmpty)
        .join(' · ');
    final bool hasAnyPosterArt =
        _effectivePosterUrl.trim().isNotEmpty || _loadedPosterBytes != null;
    final bool showFramedPortraitCard =
        !_windowsHeroHasLandscape && hasAnyPosterArt && box.maxWidth >= 660;
    final double framedPosterHeight = showFramedPortraitCard
        ? (heroHeight * (compact ? 0.56 : 0.68))
            .clamp(compact ? 156.0 : 250.0, 456.0)
            .toDouble()
        : 0.0;
    final double framedPosterWidth = framedPosterHeight * (2.0 / 3.0);

    final actionButtons = Wrap(
      spacing: 10,
      runSpacing: 8,
      children: [
        FilledButton.icon(
          style: FilledButton.styleFrom(
            backgroundColor: Colors.white,
            foregroundColor: const Color(0xFF0E131D),
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
            shape: const StadiumBorder(),
          ),
          onPressed: hasLines
              ? () => _playPrimaryAction(bookmark)
              : (unifiedSlotsForCta.isNotEmpty
                  ? () => _openPlayerForOffer(
                        unifiedSlotsForCta.first.preferredOffer(
                          preferredSiteKey: _activeSite.key,
                        ),
                      )
                  : (_loading ? null : _searchOtherSources)),
          icon: const Icon(CupertinoIcons.play_fill, size: 15),
          label: Text(
            hasAnyPlayable
                ? (bookmark != null && bookmark.resumePosition > 0
                    ? '继续观看'
                    : '立即播放')
                : (_loading ? '加载片源中…' : '搜索其他片源'),
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
          ),
        ),
        _windowsHeroPillAction(
          label: _isFavorite ? '已收藏' : '收藏',
          icon: _isFavorite ? CupertinoIcons.heart_fill : CupertinoIcons.heart,
          active: _isFavorite,
          onPressed: () async {
            final value = await widget.storage.toggleFavorite(_activeSite, _video);
            if (mounted) _updateWindowsState(() => _isFavorite = value);
          },
        ),
        _windowsHeroPillAction(
          label: '下载',
          icon: CupertinoIcons.arrow_down_to_line,
          onPressed: _showDownloadSheet,
        ),
        _windowsHeroPillAction(
          label: '手动匹配',
          icon: CupertinoIcons.search,
          onPressed: () async {
            // Mod: manual TMDB match, remembered per whole show.
            final match = await showManualTmdbMatchDialog(
              context,
              rawTitle: _video.title,
            );
            if (match != null && match.tmdbId < 0) {
              await ManualMatchStore.clearMatch(title: _video.title);
              if (mounted) _updateWindowsState(() {});
            } else if (match != null) {
              await ManualMatchStore.save(match, title: _video.title);
              if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('已匹配 TMDB：${match.title}')),
                );
                _updateWindowsState(() {});
              }
            }
          },
        ),
        _windowsHeroPillAction(
          label: '本季头图',
          icon: CupertinoIcons.photo,
          onPressed: () async {
            // Mod: per-season manual header art, independent per season.
            final match = await ManualMatchStore.lookup(title: _video.title);
            if (!context.mounted) return;
            if (match == null) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('先手动匹配 TMDB，再设本季头图')),
              );
              return;
            }
            var season =
                SeasonEpisodeParser.parse(_video.title).season;
            if (season == null && _video.lines.isNotEmpty) {
              for (final ep in _video.lines.first.episodes) {
                season = SeasonEpisodeParser.parse(ep.name).season;
                if (season != null) break;
              }
            }
            final chosen = await showSeasonArtPicker(
              context,
              match: match,
              season: season ?? 1,
            );
            if (chosen != null) {
              await ManualMatchStore.setSeasonArt(
                  match.tmdbId, season ?? 1, chosen);
              if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('已设为本季头图')),
                );
                _updateWindowsState(() {});
              }
            }
          },
        ),
        _windowsHeroPillAction(
          label: '网盘账号',
          icon: CupertinoIcons.cloud,
          onPressed: () => showNetdiskAccountSheet(
            context,
            widget.storage,
            onChanged: () {
              if (mounted) _updateWindowsState(() {});
            },
          ),
        ),
      ],
    );

    final editorialInfo = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          _video.title,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: Colors.white,
            fontSize: compact ? 26 : 38,
            height: 1.15,
            letterSpacing: -0.5,
            fontWeight: FontWeight.w800,
            shadows: const [
              Shadow(
                color: Color(0x99000000),
                blurRadius: 18,
                offset: Offset(0, 3),
              ),
            ],
          ),
        ),
        if (metaLine.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text(
            metaLine,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: Color(0xE0FFFFFF),
              fontSize: 13.5,
              fontWeight: FontWeight.w500,
              height: 1.4,
            ),
          ),
        ],
        if ((douban != null && douban >= 2 && douban <= 10) ||
            (rt != null && rt >= 1 && rt <= 100) ||
            _effectiveWantMotionComic ||
            (_scrapeOverride != null &&
                (_scrapeOverride!.hasWorkBinding ||
                    _scrapeOverride!.hasEpisodeCalibration)) ||
            specBadges.isNotEmpty) ...[
          const SizedBox(height: 10),
          Wrap(
            spacing: 10,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (_effectiveWantMotionComic)
                Container(
                  key: const ValueKey('detail-motion-comic-badge'),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 3.5,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0x3DFF9F0A),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: const Color(0x80FF9F0A)),
                  ),
                  child: const Text(
                    '动态漫画',
                    style: TextStyle(
                      color: Color(0xFFFFE0A8),
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              if (douban != null && douban >= 2 && douban <= 10)
                Container(
                  key: const ValueKey('detail-douban-badge'),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 3.5,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0x3630D158),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: const Color(0x6630D158)),
                  ),
                  child: Text(
                    '豆瓣 ★ ${douban.toStringAsFixed(1)}',
                    style: const TextStyle(
                      color: Color(0xFFE9FBF0),
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              if (rt != null && rt >= 1 && rt <= 100)
                Container(
                  key: const ValueKey('detail-rt-badge'),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 3.5,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0x36FF453A),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: const Color(0x66FF453A)),
                  ),
                  child: Text(
                    '烂番茄 $rt%',
                    style: const TextStyle(
                      color: Color(0xFFFFECEA),
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              if (specBadges.isNotEmpty)
                MediaBadgeRow(
                  badges: specBadges,
                  maxBadges: 5,
                  windowsSolid: true,
                ),
            ],
          ),
        ],
        if (synopsis.isNotEmpty && !compact) ...[
          const SizedBox(height: 12),
          Text(
            synopsis,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: Color(0xCCFFFFFF),
              fontSize: 13,
              height: 1.55,
            ),
          ),
        ],
        const SizedBox(height: 18),
        actionButtons,
        if (bookmark != null) ...[
          const SizedBox(height: 10),
          Text(
            '${bookmark.episode} · 已看 ${_formatBookmarkTime(bookmark.position)}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: Color(0xB8FFFFFF),
              fontSize: 12,
            ),
          ),
        ],
      ],
    );

    final double editorialMaxWidth = showFramedPortraitCard
        ? math.max(
            240.0,
            math.min(
              620.0,
              box.maxWidth - pad * 2 - framedPosterWidth - (compact ? 24.0 : 48.0),
            ),
          )
        : (compact
            ? math.max(260.0, box.maxWidth - pad * 2)
            : math.min(640.0, box.maxWidth * 0.62));

    return SizedBox(
      width: double.infinity,
      height: heroHeight,
      child: Stack(
        fit: StackFit.expand,
        children: [
          // Orientation-aware full-bleed hero stage:
          // - True HD landscape still -> crisp unobstructed widescreen cinema hero
          // - Portrait-only fallback -> deep poster-matched ambient blur canvas
          //   (paired with an uncropped framed 2:3 key-art card on the right).
          Positioned.fill(
            key: _transitionPosterKey,
            child: ModSeasonEnrichment(
              title: _video.title,
              episodeNames: [
                if (_video.lines.isNotEmpty)
                  for (final ep in _video.lines.first.episodes.take(3))
                    ep.name,
              ],
              builder: (context, match, season, seasonNumber, artUrl) =>
                  LandscapePosterImage(
              key: const ValueKey('windows-detail-poster'),
              url: artUrl.isNotEmpty ? artUrl : _effectivePosterUrl,
              title: _effectiveLookupTitle,
              year: _effectiveLookupYear,
              preferredBackdropUrl: _effectiveBackdropUrl,
              preferredDoubanId: _effectiveDoubanId,
              preferredDoubanIsTv: _effectiveDoubanIsTv,
              wantMotionComic: _effectiveWantMotionComic,
              allowExternalLookup: !_activeSite.isEffectivelyPrivate,
              fit: BoxFit.cover,
              alignment: Alignment.topCenter,
              blurPortraitFallback: true,
              onBytesLoaded: (bytes) {
                if (mounted && !identical(_loadedPosterBytes, bytes)) {
                  _updateWindowsState(() {
                    _loadedPosterBytes = bytes;
                    _loadedPosterIdentity = _currentPosterIdentity;
                  });
                }
              },
              onLandscapeStatusChanged: (hasLandscape) {
                if (mounted && _windowsHeroHasLandscape != hasLandscape) {
                  _updateWindowsState(
                    () => _windowsHeroHasLandscape = hasLandscape,
                  );
                }
              },
              placeholder: const ColoredBox(
                color: Color(0xFF141923),
                child: Center(
                  child: Icon(
                    CupertinoIcons.film,
                    color: Color(0x55FFFFFF),
                    size: 56,
                  ),
                ),
              ),
                  ),
            ),
          ),
          // Feather-light top gradient solely for floating back/source pills
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Color(0x5E0A0D13),
                  Color(0x140A0D13),
                  Color(0x000A0D13),
                ],
                stops: [0.0, 0.10, 0.22],
              ),
            ),
          ),
          // Localized lower-zone gradient fade ONLY where title, intro & action
          // buttons sit — keeping the entire upper HD poster bright & intact.
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Color(0x000A0D13),
                  Color(0x000A0D13),
                  Color(0x6E0A0D13),
                  Color(0xD60A0D13),
                  _cinemaCanvas,
                ],
                stops: [0.0, 0.46, 0.64, 0.84, 1.0],
              ),
            ),
          ),
          // Subtle localized bottom-left radial cushion behind text for legibility
          // without dimming the upper or right portions of the poster.
          if (!compact)
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: Alignment(-0.85, 0.95),
                  radius: 0.95,
                  colors: [
                    Color(0xA60A0D13),
                    Color(0x400A0D13),
                    Color(0x000A0D13),
                  ],
                  stops: [0.0, 0.48, 1.0],
                ),
              ),
            ),
          // When only a portrait 2:3 poster is available (no authentic landscape
          // still exists), showcase the complete uncropped key-art poster in a
          // crisp museum-framed floating card on the right over the ambient blur.
          if (showFramedPortraitCard)
            Positioned(
              right: pad,
              bottom: compact ? 18 : 28,
              width: framedPosterWidth,
              height: framedPosterHeight,
              child: Container(
                key: const ValueKey('windows-detail-framed-poster'),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(16),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x99000000),
                      blurRadius: 38,
                      spreadRadius: 2,
                      offset: Offset(0, 18),
                    ),
                  ],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      PosterImage(
                        url: _effectivePosterUrl,
                        title: _effectiveLookupTitle,
                        year: _effectiveLookupYear,
                        fit: BoxFit.cover,
                        highRes: true,
                        placeholder: const ColoredBox(
                          color: Color(0xFF18202D),
                          child: Center(
                            child: Icon(
                              CupertinoIcons.film,
                              color: Color(0x55FFFFFF),
                              size: 36,
                            ),
                          ),
                        ),
                      ),
                      DecoratedBox(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: const Color(0x3DFFFFFF),
                            width: 1,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          // Editorial metadata & CTA lowered into the bottom content band
          Padding(
            padding: EdgeInsets.fromLTRB(
              pad,
              topInset + 64,
              pad,
              compact ? 14 : 22,
            ),
            child: Align(
              alignment: Alignment.bottomLeft,
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: editorialMaxWidth,
                ),
                child: SingleChildScrollView(
                  physics: const ClampingScrollPhysics(),
                  child: editorialInfo,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _windowsHeroPillAction({
    required String label,
    required IconData icon,
    required VoidCallback onPressed,
    bool active = false,
  }) {
    return TextButton.icon(
      onPressed: onPressed,
      style: TextButton.styleFrom(
        foregroundColor: Colors.white,
        backgroundColor: active
            ? const Color(0x4A4C9AFF)
            : const Color(0x52121722),
        overlayColor: Colors.white.withValues(alpha: .16),
        side: BorderSide(
          color: active
              ? const Color(0x994C9AFF)
              : Colors.white.withValues(alpha: .22),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        shape: const StadiumBorder(),
        minimumSize: const Size(0, 42),
      ),
      icon: Icon(icon, size: 15),
      label: Text(
        label,
        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
      ),
    );
  }

  Widget _windowsCinemaActionPill(
    String label, {
    Key? key,
    IconData? icon,
    bool selected = false,
    VoidCallback? onPressed,
  }) {
    return TextButton(
      key: key,
      onPressed: onPressed,
      style: TextButton.styleFrom(
        foregroundColor: Colors.white,
        backgroundColor: selected
            ? const Color(0xFF2B6EF2)
            : Colors.white.withValues(alpha: .07),
        overlayColor: Colors.white.withValues(alpha: .12),
        side: BorderSide(
          color: selected ? const Color(0x6680B8FF) : _cinemaBorder,
        ),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        shape: const StadiumBorder(),
        minimumSize: const Size(40, 38),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 14.5),
            const SizedBox(width: 6),
          ],
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 13,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _windowsCollapsibleControlsPanel(WatchHistoryEntry? bookmark) {
    final hasLines = !_loading && _video.lines.any((l) => l.episodes.isNotEmpty);
    final unifiedSlots = _unifiedEpisodeSlots();
    final hasMultiOfferPool =
        _hasAggregatedMultiOfferDetails && unifiedSlots.isNotEmpty;
    final useUnifiedEpisodes = hasMultiOfferPool && !_windowsManualLineFilter;
    final hasAnyPlayable = hasLines || hasMultiOfferPool;
    final lineIndex =
        hasLines ? _selectedLine.clamp(0, _video.lines.length - 1) : 0;
    final activeLine = hasLines ? _video.lines[lineIndex] : null;
    final activeIndices =
        activeLine != null ? _activeEpisodeIndicesFor(activeLine) : const <int>[];
    final activeLineSpec = activeLine == null || OhosRuntime.isOhos
        ? ''
        : MediaBadges.formatDotJoined(
            _specBadgesForLineOnly(activeLine),
            maxBadges: 2,
          );
    final lineSummary = activeLine == null
        ? '暂无线路'
        : activeLineSpec.isEmpty
            ? activeLine.name
            : '${activeLine.name} · $activeLineSpec';
    final cleanSynopsis = _cleanWindowsSynopsis(_effectiveSeriesSynopsis());

    return Column(
      key: const ValueKey('windows-detail-controls-bar'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
          Wrap(
            spacing: 10,
            runSpacing: 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (hasAnyPlayable) ...[
                if (hasLines)
                  _windowsDrawerToggleButton(
                    key: const ValueKey('windows-detail-line-toggle'),
                    icon: CupertinoIcons.layers_alt,
                    label: _video.lines.length > 1
                        ? '线路：$lineSummary（共 ${_video.lines.length} 条）'
                        : '线路：$lineSummary',
                    expanded: _windowsLinesExpanded,
                    onPressed: () => _updateWindowsState(() {
                      _windowsLinesExpanded = !_windowsLinesExpanded;
                    }),
                  ),
                _windowsDrawerToggleButton(
                  key: const ValueKey('windows-detail-episode-toggle'),
                  icon: CupertinoIcons.square_grid_2x2,
                  label: useUnifiedEpisodes
                      ? '选集：全部来源（共 ${unifiedSlots.length} 集）'
                      : '选集：${_currentSeasonLabel(activeLine!)}（共 ${activeIndices.length} 集）',
                  expanded: _windowsEpisodesExpanded,
                  onPressed: () => _updateWindowsState(() {
                    _windowsEpisodesExpanded = !_windowsEpisodesExpanded;
                  }),
                ),
                _windowsCinemaActionPill(
                  _descending ? '倒序' : '正序',
                  icon: CupertinoIcons.sort_down,
                  onPressed: () {
                    _updateWindowsState(() {
                      _descending = !_descending;
                      _selectedPage = 0;
                    });
                    widget.storage.setEpisodesDescending(_descending);
                  },
                ),
                if (hasAnyPlayable)
                  _windowsCinemaActionPill(
                    '全部剧集',
                    icon: CupertinoIcons.list_bullet,
                    onPressed: () => _showAllEpisodesGridSheet(bookmark),
                  ),
              ],
              _windowsCinemaActionPill(
                _aggregatedSources.length > 1
                    ? '切换片源 (${_aggregatedSources.length})'
                    : '切换片源',
                key: const ValueKey('windows-detail-switch-source-btn'),
                icon: CupertinoIcons.arrow_2_squarepath,
                onPressed: _showSourcePickerSheet,
              ),
              if (_hydratingAggregatedSources)
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 6),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SizedBox(
                        width: 12,
                        height: 12,
                        child: CircularProgressIndicator(
                          strokeWidth: 1.6,
                          color: Color(0xFF8AB8FF),
                        ),
                      ),
                      SizedBox(width: 6),
                      Text(
                        '正在补齐其他来源…',
                        style: TextStyle(color: _cinemaMuted, fontSize: 12),
                      ),
                    ],
                  ),
                ),
              if (!_activeSite.isEffectivelyPrivate)
                _windowsCinemaActionPill(
                  (_scrapeOverride != null &&
                          (_scrapeOverride!.hasWorkBinding ||
                              _scrapeOverride!.hasEpisodeCalibration))
                      ? '刮削匹配 · 已校准'
                      : '刮削匹配',
                  key: const ValueKey('windows-detail-scrape-btn'),
                  icon: CupertinoIcons.sparkles,
                  selected: _scrapeOverride != null &&
                      (_scrapeOverride!.hasWorkBinding ||
                          _scrapeOverride!.hasEpisodeCalibration),
                  onPressed: () => _openSeriesScrapeSheet(initialTab: 0),
                ),
              if (cleanSynopsis.isNotEmpty)
                _windowsDrawerToggleButton(
                  key: const ValueKey('windows-detail-synopsis-toggle'),
                  icon: CupertinoIcons.doc_text,
                  label: '剧情简介',
                  expanded: _windowsSynopsisExpanded,
                  onPressed: () => _updateWindowsState(() {
                    _windowsSynopsisExpanded = !_windowsSynopsisExpanded;
                  }),
                ),
            ],
          ),
          if (_loading)
            const Padding(
              padding: EdgeInsets.only(top: 14),
              child: LinearProgressIndicator(
                minHeight: 2,
                color: Color(0xFF4C9AFF),
                backgroundColor: Color(0x22FFFFFF),
              ),
            ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 14),
              child: WinPanel(dark: true, child: _buildDetailError()),
            ),
          if (_video.sourceWarnings.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 14),
              child: WinPanel(dark: true, child: _buildSourceWarningsSection()),
            ),
          if (hasAnyPlayable) ...[
            // Collapsible Lines Drawer
            if (hasLines)
              AnimatedSize(
                duration: const Duration(milliseconds: 200),
                curve: Curves.easeOutCubic,
                alignment: Alignment.topCenter,
                child: _windowsLinesExpanded
                    ? Padding(
                        key: const ValueKey('windows-detail-lines-panel'),
                        padding: const EdgeInsets.only(top: 16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Divider(height: 1, color: _cinemaBorder),
                            const SizedBox(height: 14),
                            Text(
                              '选择播放线路（${_activeSite.name}）',
                              style: const TextStyle(
                                color: _cinemaMuted,
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 10),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                if (hasMultiOfferPool)
                                  _windowsCinemaActionPill(
                                    '全部线路',
                                    key: const ValueKey(
                                      'windows-detail-all-lines-pill',
                                    ),
                                    selected: !_windowsManualLineFilter,
                                    onPressed: () => _updateWindowsState(() {
                                      _windowsManualLineFilter = false;
                                      _selectedPage = 0;
                                    }),
                                  ),
                                for (var i = 0; i < _video.lines.length; i++)
                                  Builder(
                                    builder: (_) {
                                      final line = _video.lines[i];
                                      final spec = OhosRuntime.isOhos
                                          ? ''
                                          : MediaBadges.formatDotJoined(
                                              _specBadgesForLineOnly(line),
                                              maxBadges: 3,
                                            );
                                      final label = spec.isEmpty
                                          ? line.name
                                          : '${line.name} · $spec';
                                      return ConstrainedBox(
                                        constraints: const BoxConstraints(
                                          maxWidth: 300,
                                        ),
                                        child: Tooltip(
                                          message: label,
                                          child: _windowsCinemaActionPill(
                                            label,
                                            selected: (hasMultiOfferPool
                                                    ? _windowsManualLineFilter
                                                    : true) &&
                                                i == lineIndex,
                                            onPressed: () =>
                                                _updateWindowsState(() {
                                              _selectedLine = i;
                                              _windowsManualLineFilter = true;
                                              _selectedPage = 0;
                                              _selectedInLineSeason = null;
                                            }),
                                          ),
                                        ),
                                      );
                                    },
                                  ),
                              ],
                            ),
                            if (_aggregatedSources.length > 1) ...[
                              const SizedBox(height: 14),
                              const Text(
                                '其他已聚合来源站点',
                                style: TextStyle(
                                  color: _cinemaMuted,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                children: [
                                  for (final ref in _aggregatedSources)
                                    _windowsCinemaActionPill(
                                      ref.sourceLabel,
                                      selected: ref.siteIdentityKey ==
                                          '${_activeSite.subscriptionId}:${_activeSite.key}',
                                      onPressed: () =>
                                          _switchToAggregatedSource(ref),
                                    ),
                                ],
                              ),
                            ],
                          ],
                        ),
                      )
                    : const SizedBox.shrink(),
              ),
            // Collapsible Episodes Drawer
            AnimatedSize(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOutCubic,
              alignment: Alignment.topCenter,
              child: _windowsEpisodesExpanded
                  ? Padding(
                      key: const ValueKey('windows-detail-episodes-panel'),
                      padding: const EdgeInsets.only(top: 16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Divider(height: 1, color: _cinemaBorder),
                          const SizedBox(height: 14),
                          Wrap(
                            spacing: 10,
                            runSpacing: 8,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              if (!useUnifiedEpisodes && activeLine != null)
                                _windowsCinemaActionPill(
                                  '季数 · ${_currentSeasonLabel(activeLine)}',
                                  icon: CupertinoIcons.chevron_down,
                                  onPressed: _showSeasonPickerSheet,
                                ),
                              if (!_activeSite.isEffectivelyPrivate &&
                                  !useUnifiedEpisodes)
                                _windowsCinemaActionPill(
                                  '集数校准',
                                  key: const ValueKey(
                                    'windows-detail-episode-scrape-btn',
                                  ),
                                  icon: CupertinoIcons.slider_horizontal_3,
                                  selected: _scrapeOverride
                                          ?.hasEpisodeCalibration ??
                                      false,
                                  onPressed: () =>
                                      _openSeriesScrapeSheet(initialTab: 1),
                                ),
                              if (!_activeSite.isEffectivelyPrivate &&
                                  !useUnifiedEpisodes &&
                                  activeLine != null &&
                                  AiLabPasscodeStore.instance.isUnlocked &&
                                  AiService.instance.isConfigured &&
                                  AiService.instance.config.titleCleanupEnabled)
                                _windowsCinemaActionPill(
                                  _windowsAiCleaningEpisodes
                                      ? 'AI 净化中…'
                                      : (_windowsAiCleanedEpisodes.isNotEmpty
                                          ? 'AI 选集已净化'
                                          : 'AI 净化选集'),
                                  key: const ValueKey(
                                    'windows-detail-ai-clean-episodes',
                                  ),
                                  icon: CupertinoIcons.wand_stars,
                                  selected: _windowsAiCleanedEpisodes.isNotEmpty,
                                  onPressed: _windowsAiCleaningEpisodes
                                      ? null
                                      : () =>
                                          _runWindowsAiEpisodeCleanup(activeLine),
                                ),
                              if ((useUnifiedEpisodes
                                      ? unifiedSlots.length
                                      : activeIndices.length) >=
                                  10)
                                SizedBox(
                                  width: 210,
                                  height: 36,
                                  child: TextField(
                                    key: const ValueKey(
                                      'windows-episode-locator-field',
                                    ),
                                    controller: _windowsEpisodeQueryCtrl,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 12.5,
                                    ),
                                    decoration: InputDecoration(
                                      hintText: '输入集数定位，如 180',
                                      hintStyle: const TextStyle(
                                        color: Color(0x70FFFFFF),
                                        fontSize: 12,
                                      ),
                                      prefixIcon: const Icon(
                                        CupertinoIcons.search,
                                        color: Color(0x88FFFFFF),
                                        size: 14,
                                      ),
                                      suffixIcon: _windowsEpisodeQuery.isNotEmpty
                                          ? IconButton(
                                              padding: EdgeInsets.zero,
                                              iconSize: 14,
                                              onPressed: () =>
                                                  _updateWindowsState(() {
                                                _windowsEpisodeQueryCtrl.clear();
                                                _windowsEpisodeQuery = '';
                                                _selectedPage = 0;
                                              }),
                                              icon: const Icon(
                                                CupertinoIcons.xmark_circle_fill,
                                                color: Color(0x88FFFFFF),
                                              ),
                                            )
                                          : null,
                                      filled: true,
                                      fillColor:
                                          Colors.white.withValues(alpha: 0.07),
                                      isDense: true,
                                      contentPadding:
                                          const EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 8,
                                      ),
                                      border: OutlineInputBorder(
                                        borderRadius: BorderRadius.circular(18),
                                        borderSide: const BorderSide(
                                          color: _cinemaBorder,
                                        ),
                                      ),
                                      enabledBorder: OutlineInputBorder(
                                        borderRadius: BorderRadius.circular(18),
                                        borderSide: const BorderSide(
                                          color: _cinemaBorder,
                                        ),
                                      ),
                                    ),
                                    onChanged: (v) => _updateWindowsState(() {
                                      _windowsEpisodeQuery = v;
                                      _selectedPage = 0;
                                    }),
                                  ),
                                ),
                              Text(
                                useUnifiedEpisodes
                                    ? '共 ${unifiedSlots.length} 集 · 点集选择站点线路'
                                    : '共 ${activeIndices.length} 集',
                                style: const TextStyle(
                                  color: _cinemaMuted,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          if (useUnifiedEpisodes)
                            _windowsUnifiedEpisodes(unifiedSlots, bookmark)
                          else
                            _windowsEpisodes(bookmark),
                        ],
                      ),
                    )
                  : const SizedBox.shrink(),
            ),
          ] else if (!_loading) ...[
            const SizedBox(height: 16),
            const Text(
              '这个来源暂未提供可播放剧集',
              style: TextStyle(color: _cinemaMuted),
            ),
            const SizedBox(height: 10),
            _windowsCinemaActionPill(
              '搜索其他来源',
              onPressed: _searchOtherSources,
            ),
          ],
          // Collapsible Full Synopsis Drawer
          AnimatedSize(
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOutCubic,
            alignment: Alignment.topCenter,
            child: _windowsSynopsisExpanded && cleanSynopsis.isNotEmpty
                ? Padding(
                    padding: const EdgeInsets.only(top: 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Divider(height: 1, color: _cinemaBorder),
                        const SizedBox(height: 14),
                        Text(
                          cleanSynopsis,
                          style: const TextStyle(
                            color: _cinemaMuted,
                            height: 1.8,
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
                  )
                : const SizedBox.shrink(),
          ),
        ],
      );
  }

  Widget _windowsDrawerToggleButton({
    Key? key,
    required IconData icon,
    required String label,
    required bool expanded,
    required VoidCallback onPressed,
  }) {
    return TextButton(
      key: key,
      onPressed: onPressed,
      style: TextButton.styleFrom(
        foregroundColor: Colors.white,
        backgroundColor: expanded
            ? const Color(0xFF2B6EF2)
            : Colors.white.withValues(alpha: .08),
        overlayColor: Colors.white.withValues(alpha: .14),
        side: BorderSide(
          color: expanded ? const Color(0x8880B8FF) : _cinemaBorder,
        ),
        padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 10),
        shape: const StadiumBorder(),
        minimumSize: const Size(40, 38),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15),
          const SizedBox(width: 7),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 13,
                fontWeight: expanded ? FontWeight.w600 : FontWeight.w500,
              ),
            ),
          ),
          const SizedBox(width: 6),
          Icon(
            expanded ? CupertinoIcons.chevron_up : CupertinoIcons.chevron_down,
            size: 13,
          ),
        ],
      ),
    );
  }

  Widget _windowsEpisodes(WatchHistoryEntry? bookmark) {
    final lineIndex = _selectedLine.clamp(0, _video.lines.length - 1);
    final line = _video.lines[lineIndex];
    final scrape = _scrapeResultForLine(line);
    final active = _activeEpisodeIndicesFor(line);
    final ordered = _descending ? active.reversed.toList() : active;
    final filterKw = _windowsEpisodeQuery.trim().toLowerCase();
    final indices = filterKw.isEmpty
        ? ordered
        : ordered.where((idx) {
            final ep = line.episodes[idx];
            final info = scrape.byOriginalIndex[idx];
            final numStr = info.resolvedEpisodeNumber?.toString() ?? '';
            return ep.name.toLowerCase().contains(filterKw) ||
                info.displayLabel.toLowerCase().contains(filterKw) ||
                numStr == filterKw;
          }).toList();
    final pageCount = (indices.length / CmsParser.episodePageSize).ceil();
    final page = _selectedPage.clamp(0, pageCount == 0 ? 0 : pageCount - 1);
    final visible = indices
        .skip(page * CmsParser.episodePageSize)
        .take(CmsParser.episodePageSize);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (_lineUnavailableReason(line) case final reason?)
        Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: Text(reason, style: const TextStyle(color: _cinemaMuted)),
        ),
      if (_windowsAiCleanNotice case final aiNote?)
        Padding(
          key: const ValueKey('windows-detail-ai-clean-notice'),
          padding: const EdgeInsets.only(bottom: 10),
          child: Text(
            aiNote,
            style: const TextStyle(color: Color(0xFF8AB8FF), fontSize: 12),
          ),
        ),
      if (indices.isEmpty && filterKw.isNotEmpty)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 16),
          child: Row(
            children: [
              Text(
                '未找到匹配「$_windowsEpisodeQuery」的剧集',
                style: const TextStyle(color: _cinemaMuted, fontSize: 13),
              ),
              const SizedBox(width: 10),
              _windowsCinemaActionPill(
                '清除筛选',
                onPressed: () => _updateWindowsState(() {
                  _windowsEpisodeQueryCtrl.clear();
                  _windowsEpisodeQuery = '';
                  _selectedPage = 0;
                }),
              ),
            ],
          ),
        ),
      ModSeasonEnrichment(
        title: _video.title,
        episodeNames: [for (final e in line.episodes.take(3)) e.name],
        builder: (context, modMatch, modSeason, modSeasonNumber, modArt) =>
            LayoutBuilder(builder: (context, box) {
        final columns = (box.maxWidth / 210).floor().clamp(2, 8);
        return Wrap(spacing: 10, runSpacing: 10, children: [
          for (final index in visible)
            Builder(builder: (_) {
              final ep = line.episodes[index];
              final info = scrape.byOriginalIndex[index];
              final aiCleaned = _windowsAiCleanedEpisodes[ep.name];
              final aiLabel = _formatWindowsAiEpisodeLabel(aiCleaned);
              final primaryLabel =
                  aiLabel.isNotEmpty ? aiLabel : info.displayLabel;
              final showDualLine = (aiLabel.isNotEmpty &&
                      aiLabel != ep.name.trim()) ||
                  (info.resolvedEpisodeNumber != null &&
                      !info.isSpecial &&
                      ep.name.trim() != info.displayLabel &&
                      !ep.name.contains('第${info.resolvedEpisodeNumber}集') &&
                      !ep.name.contains('第 ${info.resolvedEpisodeNumber} 集'));
              final isBookmarked =
                  bookmark?.line == line.name && bookmark?.index == index;
              // Mod: exact-season TMDB episode (never another season).
              final modEpNum = SeasonEpisodeParser.parse(ep.name).episode ??
                  info.resolvedEpisodeNumber ??
                  (index + 1);
              final modEp = modSeason?.episodes
                  .where((e) => e.episodeNumber == modEpNum)
                  .firstOrNull;
              return SizedBox(
                width: (box.maxWidth - (columns - 1) * 10) / columns,
                child: Tooltip(
                  message: [
                    if (showDualLine) primaryLabel,
                    ep.name,
                    if (aiCleaned?.fromAi == true) 'AI 已净化',
                    if (info.isSpecial) '特别篇/预告',
                    if (_episodeUnavailableReason(ep) case final reason?)
                      reason,
                  ].join(' · '),
                  child: Material(
                    color: Colors.transparent,
                    child: InkWell(
                      key: ValueKey('ep_card_${lineIndex}_$index'),
                      onTap: () => _openPlayer(lineIndex, index),
                      borderRadius: BorderRadius.circular(12),
                      child: Container(
                        constraints: const BoxConstraints(minHeight: 48),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 9,
                        ),
                        alignment: Alignment.centerLeft,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(12),
                          color: isBookmarked
                              ? const Color(0x334C9AFF)
                              : Colors.white.withValues(alpha: .06),
                          border: Border.all(
                            color: isBookmarked
                                ? const Color(0xFF4C9AFF)
                                : _cinemaBorder,
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(8),
                              child: AspectRatio(
                                aspectRatio: 16 / 9,
                                child: EpisodeStillThumb(
                                  stillUrl: modEp?.stillUrl ?? '',
                                  label: 'E$modEpNum',
                                ),
                              ),
                            ),
                            const SizedBox(height: 8),
                            if (modEp != null && modEp.hasText) ...[
                              Text(
                                '$modEpNum. ${modEp.name}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              if (modEp.overview.isNotEmpty)
                                Padding(
                                  padding: const EdgeInsets.only(top: 3),
                                  child: Text(
                                    modEp.overview,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: Color(0x99FFFFFF),
                                      fontSize: 11,
                                      height: 1.35,
                                    ),
                                  ),
                                ),
                              const SizedBox(height: 6),
                            ],
                            showDualLine
                            ? Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          primaryLabel,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            color: Colors.white,
                                            fontSize: 13,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ),
                                      if (info.qualityTag.isNotEmpty)
                                        Text(
                                          info.qualityTag,
                                          style: const TextStyle(
                                            color: Color(0xFF8AB8FF),
                                            fontSize: 10,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                    ],
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    ep.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: Color(0x99FFFFFF),
                                      fontSize: 11,
                                    ),
                                  ),
                                ],
                              )
                            : Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      ep.name,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 13,
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                  ),
                                  if (info.isSpecial) ...[
                                    const SizedBox(width: 4),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 5,
                                        vertical: 1.5,
                                      ),
                                      decoration: BoxDecoration(
                                        color: const Color(0x33FF9F0A),
                                        borderRadius: BorderRadius.circular(4),
                                      ),
                                      child: const Text(
                                        '特',
                                        style: TextStyle(
                                          color: Color(0xFFFFD080),
                                          fontSize: 10,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              );
            }),
        ]);
            }),
      ),
      if (pageCount > 1)
        Padding(
          padding: const EdgeInsets.only(top: 16),
          child: Wrap(spacing: 7, runSpacing: 7, children: [
            for (var i = 0; i < pageCount; i++)
              _windowsCinemaActionPill(
                '${i * CmsParser.episodePageSize + 1}–${math.min((i + 1) * CmsParser.episodePageSize, indices.length)}',
                selected: i == page,
                onPressed: () =>
                    _updateWindowsState(() => _selectedPage = i),
              ),
          ]),
        ),
    ]);
  }

  Widget _windowsUnifiedEpisodes(
    List<AggregatedEpisodeSlot> slots,
    WatchHistoryEntry? bookmark,
  ) {
    final ordered = _descending ? slots.reversed.toList() : slots;
    final filterKw = _windowsEpisodeQuery.trim().toLowerCase();
    final filtered = filterKw.isEmpty
        ? ordered
        : ordered.where((slot) {
            final numStr = slot.episodeNumber?.toString() ?? '';
            return slot.label.toLowerCase().contains(filterKw) ||
                numStr == filterKw ||
                slot.offers.any(
                  (o) =>
                      o.episode.name.toLowerCase().contains(filterKw) ||
                      o.siteAndLineLabel.toLowerCase().contains(filterKw),
                );
          }).toList();
    final pageCount = (filtered.length / CmsParser.episodePageSize).ceil();
    final page = _selectedPage.clamp(0, pageCount == 0 ? 0 : pageCount - 1);
    final visible = filtered
        .skip(page * CmsParser.episodePageSize)
        .take(CmsParser.episodePageSize);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (filtered.isEmpty && filterKw.isNotEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: Row(
              children: [
                Text(
                  '未找到匹配「$_windowsEpisodeQuery」的剧集',
                  style: const TextStyle(color: _cinemaMuted, fontSize: 13),
                ),
                const SizedBox(width: 10),
                _windowsCinemaActionPill(
                  '清除筛选',
                  onPressed: () => _updateWindowsState(() {
                    _windowsEpisodeQueryCtrl.clear();
                    _windowsEpisodeQuery = '';
                    _selectedPage = 0;
                  }),
                ),
              ],
            ),
          ),
        LayoutBuilder(builder: (context, box) {
          final columns = (box.maxWidth / 152).floor().clamp(2, 9);
          return Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              for (final slot in visible)
                Builder(builder: (_) {
                  final hasCurrentSite = slot.hasSiteKey(_activeSite.key);
                  final isBookmarked = bookmark != null &&
                      slot.offers.any(
                        (o) =>
                            o.source.site.key == bookmark.site &&
                            (o.lineName == bookmark.line &&
                                    o.episodeIndex == bookmark.index ||
                                o.episode.name == bookmark.episode),
                      );
                  final sourceBadge = slot.distinctSiteCount > 1
                      ? '${slot.distinctSiteCount} 源'
                      : (!hasCurrentSite
                          ? '仅 ${slot.offers.first.source.site.name}'
                          : (slot.offers.length > 1
                              ? '${slot.offers.length} 线'
                              : (slot.offers.first.lineIndex != _selectedLine
                                  ? '仅 ${slot.offers.first.lineName}'
                                  : slot.offers.first.lineName)));
                  return SizedBox(
                    width: (box.maxWidth - (columns - 1) * 10) / columns,
                    child: Tooltip(
                      message:
                          '${slot.label} · ${slot.offers.map((o) => o.siteAndLineLabel).join(' / ')}',
                      child: Material(
                        color: Colors.transparent,
                        child: InkWell(
                          key: ValueKey('unified_ep_card_${slot.slotKey}'),
                          onTap: () => _onUnifiedEpisodeSlotTap(slot, bookmark),
                          borderRadius: BorderRadius.circular(12),
                          child: Container(
                            constraints: const BoxConstraints(minHeight: 50),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 9,
                            ),
                            alignment: Alignment.centerLeft,
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(12),
                              color: isBookmarked
                                  ? const Color(0x334C9AFF)
                                  : Colors.white.withValues(alpha: .06),
                              border: Border.all(
                                color: isBookmarked
                                    ? const Color(0xFF4C9AFF)
                                    : (!hasCurrentSite
                                        ? const Color(0x558AB8FF)
                                        : _cinemaBorder),
                              ),
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    slot.label,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: slot.isSpecial
                                        ? const Color(0x33FF9F0A)
                                        : (slot.distinctSiteCount > 1
                                            ? const Color(0x334C9AFF)
                                            : const Color(0x22FFFFFF)),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    slot.isSpecial ? '特 · $sourceBadge' : sourceBadge,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: slot.isSpecial
                                          ? const Color(0xFFFFD080)
                                          : const Color(0xFFB8D4FF),
                                      fontSize: 10,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  );
                }),
            ],
          );
        }),
        if (pageCount > 1)
          Padding(
            padding: const EdgeInsets.only(top: 16),
            child: Wrap(spacing: 7, runSpacing: 7, children: [
              for (var i = 0; i < pageCount; i++)
                _windowsCinemaActionPill(
                  '${i * CmsParser.episodePageSize + 1}–${math.min((i + 1) * CmsParser.episodePageSize, filtered.length)}',
                  selected: i == page,
                  onPressed: () =>
                      _updateWindowsState(() => _selectedPage = i),
                ),
            ]),
          ),
      ],
    );
  }

  String _formatWindowsAiEpisodeLabel(CleanedMediaTitle? cleaned) {
    if (cleaned == null) return '';
    final badge = cleaned.episodeBadge ?? '';
    final title = cleaned.title.trim();
    if (badge.isNotEmpty && title.isNotEmpty && title != _video.title.trim()) {
      return '$badge · $title';
    }
    if (badge.isNotEmpty) return badge;
    return title;
  }

  Future<void> _runWindowsAiEpisodeCleanup(CmsLine line) async {
    if (_windowsAiCleaningEpisodes ||
        _activeSite.isEffectivelyPrivate ||
        !AiLabPasscodeStore.instance.isUnlocked) {
      return;
    }
    final rawNames = <String>[
      for (final ep in line.episodes) ep.name,
    ];
    if (rawNames.isEmpty) return;
    _updateWindowsState(() {
      _windowsAiCleaningEpisodes = true;
      _windowsAiCleanNotice = '正在调用 AI 轻量模型整理当前线路选集标题…';
    });
    try {
      final cleaned = await AiTitleCleaner.instance.cleanBatch(
        rawNames,
        isPrivateSession: _activeSite.isEffectivelyPrivate,
      );
      if (!mounted) return;
      var aiCount = 0;
      _updateWindowsState(() {
        for (var i = 0; i < rawNames.length && i < cleaned.length; i++) {
          _windowsAiCleanedEpisodes[rawNames[i]] = cleaned[i];
          if (cleaned[i].fromAi) aiCount++;
        }
        _windowsAiCleanNotice = aiCount > 0
            ? 'AI 已净化 $aiCount 条选集标题（保留原始播放地址，不阻塞播放）'
            : '已完成本地规则选集整理（未触发远程改写）';
      });
    } finally {
      if (mounted) {
        _updateWindowsState(() => _windowsAiCleaningEpisodes = false);
      }
    }
  }

  // ---- Mod: phone-style immersive detail (图5/图6 layout) ----
  // Full-bleed backdrop, clearlogo, TMDB/豆瓣 rating, source capsule,
  // big white continue capsule + glass icon group, synopsis block,
  // underline line tabs, number chips + still cards, cast, 猜你喜欢,
  // album. All actions reuse the existing detail wiring.

  WatchHistoryEntry? _immersiveBookmark() {
    final saved = _findBookmark();
    return _video.lines.isNotEmpty &&
            saved?.line ==
                _video
                    .lines[_selectedLine.clamp(0, _video.lines.length - 1)].name
        ? saved
        : null;
  }

  String _bookmarkEpisodeLabel(WatchHistoryEntry bookmark) {
    final ep = SeasonEpisodeParser.parse(bookmark.episode).episode;
    if (ep != null) return '第$ep集';
    if (bookmark.index >= 0 && _video.lines.any((l) => l.episodes.length > 1)) {
      return '第${bookmark.index + 1}集';
    }
    return bookmark.episode;
  }

  Widget _buildImmersiveWindowsDetail(BuildContext context) {
    final bookmark = _immersiveBookmark();
    final hasCastSection =
        _video.actor.trim().isNotEmpty || _publicLookupTitle.trim().isNotEmpty;
    final synopsis = _cleanWindowsSynopsis(_effectiveSeriesSynopsis());
    final episodeNames = <String>[
      if (_video.lines.isNotEmpty)
        for (final ep in _video.lines.first.episodes.take(3)) ep.name,
    ];

    return Scaffold(
      backgroundColor: _cinemaCanvas,
      body: ColoredBox(
        color: _cinemaCanvas,
        child: LayoutBuilder(
          builder: (context, box) {
            final pad =
                box.maxWidth >= 1100 ? 40.0 : (box.maxWidth >= 820 ? 28.0 : 20.0);
            final topInset = MediaQuery.paddingOf(context).top;
            return Stack(
              children: [
                ListView(
                  key: const ValueKey('windows-detail-immersive'),
                  padding: const EdgeInsets.only(bottom: 56),
                  children: [
                    _immersiveHero(
                      context,
                      box: box,
                      pad: pad,
                      topInset: topInset,
                      bookmark: bookmark,
                      episodeNames: episodeNames,
                      synopsis: synopsis,
                    ),
                    Padding(
                      padding: EdgeInsets.fromLTRB(pad, 0, pad, 0),
                      child: Column(
                        key: const ValueKey('windows-detail-controls-bar'),
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (_loading)
                            const Padding(
                              padding: EdgeInsets.only(top: 14),
                              child: LinearProgressIndicator(
                                minHeight: 2,
                                color: Color(0xFF4C9AFF),
                                backgroundColor: Color(0x22FFFFFF),
                              ),
                            ),
                          if (_error != null)
                            Padding(
                              padding: const EdgeInsets.only(top: 14),
                              child:
                                  WinPanel(dark: true, child: _buildDetailError()),
                            ),
                          if (_video.sourceWarnings.isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.only(top: 14),
                              child: WinPanel(
                                  dark: true,
                                  child: _buildSourceWarningsSection()),
                            ),
                          const SizedBox(height: 10),
                          _immersiveEpisodesSection(bookmark),
                          if (hasCastSection)
                            CastAvatarSection(
                              title: _effectiveLookupTitle.isNotEmpty
                                  ? _effectiveLookupTitle
                                  : _video.title,
                              actorRaw: _video.actor,
                              year: _effectiveLookupYear,
                              doubanId: _effectiveDoubanId,
                              wantMotionComic: _effectiveWantMotionComic,
                              forceDark: true,
                              allowExternalLookup:
                                  !_activeSite.isEffectivelyPrivate,
                              padding: EdgeInsets.zero,
                              containerMargin: const EdgeInsets.only(top: 30),
                            ),
                          const SizedBox(height: 30),
                          ModRecommendationsSection(
                            title: _video.title,
                            episodeName: episodeNames.isNotEmpty
                                ? episodeNames.first
                                : '',
                            onTapHit: _openRecommendation,
                          ),
                          const SizedBox(height: 30),
                          ModAlbumSection(
                            title: _video.title,
                            episodeNames: episodeNames,
                            onArtChanged: () {
                              if (mounted) _updateWindowsState(() {});
                            },
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                Positioned(
                  top: topInset + 14,
                  left: pad,
                  child: _windowsFloatingGlassButton(
                    label: '返回',
                    icon: CupertinoIcons.back,
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _immersiveHero(
    BuildContext context, {
    required BoxConstraints box,
    required double pad,
    required double topInset,
    required WatchHistoryEntry? bookmark,
    required List<String> episodeNames,
    String synopsis = '',
  }) {
    final hasLines = !_loading && _video.lines.any((l) => l.episodes.isNotEmpty);
    final unifiedSlots = _unifiedEpisodeSlots();
    final hasAnyPlayable = hasLines || unifiedSlots.isNotEmpty;
    final activeLine = hasLines
        ? _video.lines[_selectedLine.clamp(0, _video.lines.length - 1)]
        : null;
    final douban = _effectiveDoubanScore();
    final quality = activeLine == null || OhosRuntime.isOhos
        ? ''
        : MediaBadges.formatDotJoined(_specBadgesForLineOnly(activeLine),
            maxBadges: 2);
    final isSeries = _video.tag.contains('电影')
        ? false
        : (_video.tag.contains('剧') ||
            _video.lines.any((l) => l.episodes.length > 1));
    final metaParts = <String>[
      isSeries ? '剧集' : '电影',
      if (_effectiveLookupYear.isNotEmpty) _effectiveLookupYear,
      if (_video.area.trim().isNotEmpty) _video.area.trim(),
    ];
    final resumeBookmark =
        (bookmark != null && bookmark.resumePosition > 0) ? bookmark : null;
    final resume = resumeBookmark != null;

    final content = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ModClearLogoTitle(
          title: _video.title,
          episodeName: episodeNames.isNotEmpty ? episodeNames.first : '',
          sourceClearLogo: _video.clearLogo,
          logoHeight: box.maxWidth < 820 ? 64 : 88,
          fontSize: box.maxWidth < 820 ? 30 : 40,
        ),
        const SizedBox(height: 16),
        Wrap(
          spacing: 14,
          runSpacing: 10,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            ModTmdbRating(
              title: _video.title,
              episodeName: episodeNames.isNotEmpty ? episodeNames.first : '',
              fallback: (douban != null && douban >= 2 && douban <= 10)
                  ? Text(
                      '豆瓣 ${douban.toStringAsFixed(1)}',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                        shadows: [
                          Shadow(color: Color(0x99000000), blurRadius: 10)
                        ],
                      ),
                    )
                  : const SizedBox.shrink(),
            ),
            Text(
              metaParts.join(' · '),
              style: const TextStyle(
                color: Color(0xE6FFFFFF),
                fontSize: 15,
                fontWeight: FontWeight.w500,
                shadows: [Shadow(color: Color(0x99000000), blurRadius: 10)],
              ),
            ),
          ],
        ),
        const SizedBox(height: 22),
        Wrap(
          spacing: 16,
          runSpacing: 12,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            // 继续播放大白胶囊（集数 · 进度）。
            InkWell(
              onTap: hasLines
                  ? () => _playPrimaryAction(bookmark)
                  : (unifiedSlots.isNotEmpty
                      ? () => _openPlayerForOffer(
                            unifiedSlots.first.preferredOffer(
                              preferredSiteKey: _activeSite.key,
                            ),
                          )
                      : (_loading ? null : _searchOtherSources)),
              borderRadius: BorderRadius.circular(999),
              child: Container(
                constraints: const BoxConstraints(minHeight: 54), // mod: same height as icon group
                padding:
                    const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.94),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(CupertinoIcons.play_fill,
                        color: Color(0xFF0E131D), size: 20),
                    const SizedBox(width: 12),
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          hasAnyPlayable
                              ? (resume ? '继续播放' : '立即播放')
                              : (_loading ? '加载片源中…' : '搜索其他片源'),
                          style: const TextStyle(
                            color: Color(0xFF0E131D),
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        if (resumeBookmark != null)
                          Text(
                            '${_bookmarkEpisodeLabel(resumeBookmark)} · '
                            '${_formatBookmarkTime(resumeBookmark.resumePosition)}',
                            style: const TextStyle(
                              color: Color(0x990E131D),
                              fontSize: 13,
                            ),
                          )
                        else if (activeLine != null)
                          Text(
                            activeLine.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Color(0x990E131D),
                              fontSize: 13,
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            // 历史 / 下载 / 收藏玻璃图标组。
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.38),
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: Colors.white24),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _immersiveGlassIcon(
                    icon: CupertinoIcons.clock,
                    tooltip: '观看历史',
                    onPressed: _showWatchHistoryDialog,
                  ),
                  _immersiveGlassIcon(
                    icon: CupertinoIcons.arrow_down_to_line,
                    tooltip: '下载',
                    onPressed: _showDownloadSheet,
                  ),
                  _immersiveGlassIcon(
                    icon: _isFavorite
                        ? CupertinoIcons.heart_fill
                        : CupertinoIcons.heart,
                    tooltip: _isFavorite ? '已收藏' : '收藏',
                    active: _isFavorite,
                    onPressed: () async {
                      final value = await widget.storage
                          .toggleFavorite(_activeSite, _video);
                      if (mounted) {
                        _updateWindowsState(() => _isFavorite = value);
                      }
                    },
                  ),
                ],
              ),
            ),
          ],
        ),
        if (resumeBookmark != null) ...[
          const SizedBox(height: 12),
          Text(
            '已观看 [${_bookmarkEpisodeLabel(resumeBookmark)}] 至 '
            '${_formatBookmarkTime(resumeBookmark.resumePosition)}'
            '${resumeBookmark.line.isNotEmpty ? ' · 线路：${resumeBookmark.line}' : ''}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: Color(0xB8FFFFFF), fontSize: 13),
          ),
        ],
        const SizedBox(height: 16),
        // 手动匹配 / 本季头图 / 网盘账号（+刮削匹配）小胶囊行。
        Wrap(
          spacing: 10,
          runSpacing: 8,
          children: [
            _windowsHeroPillAction(
              label: '手动匹配',
              icon: CupertinoIcons.search,
              onPressed: _immersiveManualMatch,
            ),
            _windowsHeroPillAction(
              label: '本季头图',
              icon: CupertinoIcons.photo,
              onPressed: _immersiveSeasonArt,
            ),
            _windowsHeroPillAction(
              label: '网盘账号',
              icon: CupertinoIcons.cloud,
              onPressed: () => showNetdiskAccountSheet(
                context,
                widget.storage,
                onChanged: () {
                  if (mounted) _updateWindowsState(() {});
                },
              ),
            ),
            if (!_activeSite.isEffectivelyPrivate)
              _windowsHeroPillAction(
                label: (_scrapeOverride != null &&
                        (_scrapeOverride!.hasWorkBinding ||
                            _scrapeOverride!.hasEpisodeCalibration))
                    ? '刮削匹配 · 已校准'
                    : '刮削匹配',
                icon: CupertinoIcons.sparkles,
                active: _scrapeOverride != null &&
                    (_scrapeOverride!.hasWorkBinding ||
                        _scrapeOverride!.hasEpisodeCalibration),
                onPressed: () => _openSeriesScrapeSheet(initialTab: 0),
              ),
          ],
        ),
      ],
    );

    return Container(
      constraints: BoxConstraints(
        // mod: backdrop shown complete at natural aspect; the action
        // group sits at the hero bottom, right above the synopsis.
        minHeight: (box.maxWidth * 9 / 16)
            .clamp(430.0, box.maxHeight * 0.82)
            .toDouble(),
      ),
      child: Stack(
        children: [
          Positioned.fill(
            key: _transitionPosterKey,
            child: ModSeasonEnrichment(
              title: _video.title,
              episodeNames: episodeNames,
              builder: (context, match, season, seasonNumber, artUrl) =>
                  LandscapePosterImage(
                key: const ValueKey('windows-detail-poster'),
                url: artUrl.isNotEmpty ? artUrl : _effectivePosterUrl,
                title: _effectiveLookupTitle,
                year: _effectiveLookupYear,
                preferredBackdropUrl: _effectiveBackdropUrl,
                preferredDoubanId: _effectiveDoubanId,
                preferredDoubanIsTv: _effectiveDoubanIsTv,
                wantMotionComic: _effectiveWantMotionComic,
                allowExternalLookup: !_activeSite.isEffectivelyPrivate,
                fit: BoxFit.contain, // mod: complete backdrop, no crop
                alignment: Alignment.topCenter,
                blurPortraitFallback: true,
                onBytesLoaded: (bytes) {
                  if (mounted && !identical(_loadedPosterBytes, bytes)) {
                    _updateWindowsState(() {
                      _loadedPosterBytes = bytes;
                      _loadedPosterIdentity = _currentPosterIdentity;
                    });
                  }
                },
                onLandscapeStatusChanged: (hasLandscape) {
                  if (mounted && _windowsHeroHasLandscape != hasLandscape) {
                    _updateWindowsState(
                      () => _windowsHeroHasLandscape = hasLandscape,
                    );
                  }
                },
                placeholder: const ColoredBox(
                  color: Color(0xFF141923),
                  child: Center(
                    child: Icon(
                      CupertinoIcons.film,
                      color: Color(0x55FFFFFF),
                      size: 56,
                    ),
                  ),
                ),
              ),
            ),
          ),
          const Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Color(0x660A0D13),
                    Color(0x1A0A0D13),
                    Color(0x800A0D13),
                    _cinemaCanvas,
                  ],
                  stops: [0.0, 0.30, 0.72, 1.0],
                ),
              ),
            ),
          ),
          Padding(
            // mod: hero bottom sits tight above the episodes section.
            padding: EdgeInsets.fromLTRB(pad, topInset + 84, pad, 14),
            child: Align(
              alignment: Alignment.bottomLeft,
              child: synopsis.isEmpty || box.maxWidth < 900
                  ? ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 860),
                      child: synopsis.isEmpty
                          ? content
                          : Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                content,
                                const SizedBox(height: 14),
                                ModSynopsisBlock(
                                    text: synopsis, title: _video.title),
                              ],
                            ),
                    )
                  // mod: synopsis on the right, bottom-aligned with the
                  // title/action group (图6), everything else unchanged.
                  : Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Flexible(
                          flex: 6,
                          child: Align(
                            alignment: Alignment.bottomLeft,
                            child: ConstrainedBox(
                              constraints:
                                  const BoxConstraints(maxWidth: 860),
                              child: content,
                            ),
                          ),
                        ),
                        const SizedBox(width: 48),
                        Flexible(
                          flex: 5,
                          child: Padding(
                            padding: const EdgeInsets.only(bottom: 4),
                            child: ModSynopsisBlock(
                                text: synopsis, title: _video.title),
                          ),
                        ),
                      ],
                    ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _immersiveGlassIcon({
    required IconData icon,
    required String tooltip,
    required VoidCallback onPressed,
    bool active = false,
  }) {
    return Tooltip(
      message: tooltip,
      child: IconButton(
        onPressed: onPressed,
        iconSize: 23,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        constraints: const BoxConstraints(),
        icon: Icon(
          icon,
          color: active ? const Color(0xFFFF6B81) : Colors.white,
        ),
      ),
    );
  }

  Future<void> _immersiveManualMatch() async {
    final match = await showManualTmdbMatchDialog(
      context,
      rawTitle: _video.title,
    );
    if (match != null && match.tmdbId < 0) {
      await ManualMatchStore.clearMatch(title: _video.title);
      if (mounted) _updateWindowsState(() {});
    } else if (match != null) {
      await ManualMatchStore.save(match, title: _video.title);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('已匹配 TMDB：${match.title}')),
        );
        _updateWindowsState(() {});
      }
    }
  }

  Future<void> _immersiveSeasonArt() async {
    final match = await ManualMatchStore.lookup(title: _video.title);
    if (!mounted) return;
    if (match == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('先手动匹配 TMDB，再设本季头图')),
      );
      return;
    }
    var season = SeasonEpisodeParser.parse(_video.title).season;
    if (season == null && _video.lines.isNotEmpty) {
      for (final ep in _video.lines.first.episodes) {
        season = SeasonEpisodeParser.parse(ep.name).season;
        if (season != null) break;
      }
    }
    final chosen = await showSeasonArtPicker(
      context,
      match: match,
      season: season ?? 1,
    );
    if (chosen != null) {
      await ManualMatchStore.setSeasonArt(match.tmdbId, season ?? 1, chosen);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('已设为本季头图')),
        );
        _updateWindowsState(() {});
      }
    }
  }

  /// 本剧观看历史（详情页无跳历史页的路由，用真实历史记录弹窗）。
  void _showWatchHistoryDialog() {
    final entries = widget.storage
        .getWatchHistory()
        .where((e) =>
            widget.storage.matchesHistorySite(e, _activeSite) &&
            (e.id == _video.id || e.title == _video.title))
        .toList();
    showDialog<void>(
      context: context,
      builder: (c) => AlertDialog(
        backgroundColor: const Color(0xFF161B26),
        title: const Text('观看历史',
            style: TextStyle(color: Colors.white, fontSize: 17)),
        content: SizedBox(
          width: 460,
          child: entries.isEmpty
              ? const Text('暂无本剧观看记录',
                  style: TextStyle(color: Color(0xB3FFFFFF)))
              : SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (final e in entries)
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: const Icon(CupertinoIcons.clock,
                              color: Colors.white70),
                          title: Text(
                            '${_bookmarkEpisodeLabel(e)}'
                            '${e.line.isNotEmpty ? ' · ${e.line}' : ''}',
                            style: const TextStyle(color: Colors.white),
                          ),
                          subtitle: Text(
                            '已看 ${_formatBookmarkTime(e.position)}'
                            '${e.duration > 0 ? ' / ${_formatBookmarkTime(e.duration)}' : ''}',
                            style:
                                const TextStyle(color: Color(0x99FFFFFF)),
                          ),
                        ),
                    ],
                  ),
                ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(c).pop(),
            child: const Text('关闭'),
          ),
        ],
      ),
    );
  }

  /// 猜你喜欢点击：当前源优先搜索同名条目并直达详情，找不到如实提示。
  Future<void> _openRecommendation(TmdbSearchHit hit) async {
    final messenger = ScaffoldMessenger.of(context);
    messenger.showSnackBar(
      SnackBar(content: Text('正在当前源查找《${hit.title}》…')),
    );
    CmsVideo? found;
    try {
      final listing = await widget.client.fetchSearch(_activeSite, hit.title);
      for (final v in listing.videos) {
        if (v.title.trim() == hit.title.trim()) {
          found = v;
          break;
        }
      }
      found ??= listing.videos.isNotEmpty ? listing.videos.first : null;
    } catch (_) {
      found = null;
    }
    if (!mounted) return;
    if (found == null) {
      messenger.showSnackBar(
        SnackBar(content: Text('当前源「${_activeSite.name}」未找到《${hit.title}》')),
      );
      return;
    }
    await Navigator.of(context).push(buildApplePageRoute<void>(
      builder: (_) => DetailScreen(
        site: _activeSite,
        initialVideo: found!,
        client: widget.client,
        storage: widget.storage,
      ),
    ));
  }

  Widget _immersiveLineTab({
    required String label,
    required bool selected,
    required VoidCallback onPressed,
    Key? key,
  }) {
    return InkWell(
      key: key,
      onTap: onPressed,
      child: Container(
        padding: const EdgeInsets.fromLTRB(4, 8, 4, 10),
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(
              color: selected
                  ? const Color(0xFF2B8CFF)
                  : Colors.transparent,
              width: 3,
            ),
          ),
        ),
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: selected ? Colors.white : const Color(0x99FFFFFF),
            fontSize: 16,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
          ),
        ),
      ),
    );
  }

  Widget _immersiveNumberChip({
    required String label,
    required bool selected,
    required VoidCallback onPressed,
    String? tooltip,
  }) {
    final chip = InkWell(
      onTap: onPressed,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        constraints: const BoxConstraints(minWidth: 56),
        height: 52,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected
              ? const Color(0xFF2B8CFF)
              : Colors.white.withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: selected ? Colors.white : const Color(0xD9FFFFFF),
            fontSize: 16,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
    return tooltip == null ? chip : Tooltip(message: tooltip, child: chip);
  }

  /// 剧照卡：16:9 still + 集名/时长/简介展开。无 TMDB 数据时只显示
  /// 占位剧照 + 原集名，不造假。
  Widget _immersiveEpisodeCard({
    required int epNum,
    required String fallbackName,
    required TmdbEpisode? modEp,
    required bool selected,
    required VoidCallback onPressed,
    String badge = '',
  }) {
    var expanded = false;
    return StatefulBuilder(
      builder: (context, setCardState) {
        final title = (modEp != null && modEp.name.trim().isNotEmpty)
            ? '$epNum. ${modEp.name.trim()}'
            : fallbackName;
        final overview = modEp?.overview.trim() ?? '';
        return InkWell(
          onTap: onPressed,
          borderRadius: BorderRadius.circular(16),
          child: Container(
            width: 300,
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.06),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: selected
                    ? const Color(0xFF2B8CFF)
                    : Colors.white.withValues(alpha: 0.08),
                width: selected ? 2 : 1,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: AspectRatio(
                    aspectRatio: 16 / 9,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        EpisodeStillThumb(
                          stillUrl: modEp?.stillUrl ?? '',
                          label: 'E${epNum.toString().padLeft(2, '0')}',
                        ),
                        Positioned(
                          left: 8,
                          bottom: 8,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: selected
                                  ? const Color(0xFF2B8CFF)
                                  : Colors.black.withValues(alpha: 0.55),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(CupertinoIcons.play_fill,
                                    color: Colors.white, size: 10),
                                const SizedBox(width: 4),
                                Text(
                                  'E${epNum.toString().padLeft(2, '0')}',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        if (badge.isNotEmpty)
                          Positioned(
                            right: 8,
                            bottom: 8,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 7, vertical: 3),
                              decoration: BoxDecoration(
                                color: Colors.black.withValues(alpha: 0.55),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                badge,
                                style: const TextStyle(
                                  color: Color(0xFFB8D4FF),
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: selected
                        ? const Color(0xFF4C9AFF)
                        : Colors.white,
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (modEp != null && modEp.runtimeMinutes > 0) ...[
                  const SizedBox(height: 3),
                  Text(
                    '${modEp.runtimeMinutes}分钟',
                    style: const TextStyle(
                        color: Color(0x99FFFFFF), fontSize: 12.5),
                  ),
                ],
                if (overview.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    overview,
                    maxLines: expanded ? 6 : 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Color(0xB3FFFFFF),
                      fontSize: 12.5,
                      height: 1.45,
                    ),
                  ),
                  InkWell(
                    onTap: () => setCardState(() => expanded = !expanded),
                    child: Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(
                        expanded ? '收起' : '展开',
                        style: const TextStyle(
                          color: Color(0xFF4C9AFF),
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _immersiveEpisodesSection(WatchHistoryEntry? bookmark) {
    final hasLines = !_loading && _video.lines.any((l) => l.episodes.isNotEmpty);
    final unifiedSlots = _unifiedEpisodeSlots();
    final hasMultiOfferPool =
        _hasAggregatedMultiOfferDetails && unifiedSlots.isNotEmpty;
    final useUnified = hasMultiOfferPool && !_windowsManualLineFilter;
    final hasAnyPlayable = hasLines || hasMultiOfferPool;
    final lineIndex =
        hasLines ? _selectedLine.clamp(0, _video.lines.length - 1) : 0;
    final activeLine = hasLines ? _video.lines[lineIndex] : null;
    final activeCount = useUnified
        ? unifiedSlots.length
        : (activeLine == null
            ? 0
            : _activeEpisodeIndicesFor(activeLine).length);

    if (!hasAnyPlayable) {
      if (_loading) return const SizedBox.shrink();
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            '这个来源暂未提供可播放剧集',
            style: TextStyle(color: _cinemaMuted),
          ),
          const SizedBox(height: 10),
          _windowsCinemaActionPill(
            '搜索其他来源',
            onPressed: _searchOtherSources,
          ),
        ],
      );
    }

    return Column(
      key: const ValueKey('windows-detail-episodes-panel'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // 线路标签：下划线样式，选中蓝下划线。
        if (hasLines)
          SingleChildScrollView(
            key: const ValueKey('windows-detail-lines-panel'),
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                if (hasMultiOfferPool) ...[
                  _immersiveLineTab(
                    label: '全部线路',
                    selected: !_windowsManualLineFilter,
                    onPressed: () => _updateWindowsState(() {
                      _windowsManualLineFilter = false;
                      _selectedPage = 0;
                    }),
                  ),
                  const SizedBox(width: 26),
                ],
                for (var i = 0; i < _video.lines.length; i++) ...[
                  Builder(
                    builder: (_) {
                      final line = _video.lines[i];
                      final spec = OhosRuntime.isOhos
                          ? ''
                          : MediaBadges.formatDotJoined(
                              _specBadgesForLineOnly(line),
                              maxBadges: 2,
                            );
                      return _immersiveLineTab(
                        label: spec.isEmpty ? line.name : '${line.name} · $spec',
                        selected: (hasMultiOfferPool
                                ? _windowsManualLineFilter
                                : true) &&
                            i == lineIndex,
                        onPressed: () => _updateWindowsState(() {
                          _selectedLine = i;
                          _windowsManualLineFilter = true;
                          _selectedPage = 0;
                          _selectedInLineSeason = null;
                        }),
                      );
                    },
                  ),
                  const SizedBox(width: 26),
                ],
                if (_aggregatedSources.length > 1)
                  _windowsCinemaActionPill(
                    '切换片源 (${_aggregatedSources.length})',
                    key: const ValueKey('windows-detail-switch-source-btn'),
                    icon: CupertinoIcons.arrow_2_squarepath,
                    onPressed: _showSourcePickerSheet,
                  ),
              ],
            ),
          ),
        const SizedBox(height: 16),
        // 剧集 · N + 正序/季数/全部剧集/定位。
        Wrap(
          spacing: 12,
          runSpacing: 10,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              '剧集 · $activeCount',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 20,
                fontWeight: FontWeight.w700,
              ),
            ),
            _windowsCinemaActionPill(
              _descending ? '倒序' : '正序',
              icon: CupertinoIcons.sort_down,
              onPressed: () {
                _updateWindowsState(() {
                  _descending = !_descending;
                  _selectedPage = 0;
                });
                widget.storage.setEpisodesDescending(_descending);
              },
            ),
            if (!useUnified && activeLine != null)
              _windowsCinemaActionPill(
                '季数 · ${_currentSeasonLabel(activeLine)}',
                icon: CupertinoIcons.chevron_down,
                onPressed: _showSeasonPickerSheet,
              ),
            _windowsCinemaActionPill(
              '全部剧集',
              icon: CupertinoIcons.list_bullet,
              onPressed: () => _showAllEpisodesGridSheet(bookmark),
            ),
            if (!_activeSite.isEffectivelyPrivate && !useUnified)
              _windowsCinemaActionPill(
                '集数校准',
                icon: CupertinoIcons.slider_horizontal_3,
                selected: _scrapeOverride?.hasEpisodeCalibration ?? false,
                onPressed: () => _openSeriesScrapeSheet(initialTab: 1),
              ),
            if (activeCount >= 10)
              SizedBox(
                width: 200,
                height: 36,
                child: TextField(
                  key: const ValueKey('windows-episode-locator-field'),
                  controller: _windowsEpisodeQueryCtrl,
                  style:
                      const TextStyle(color: Colors.white, fontSize: 12.5),
                  decoration: InputDecoration(
                    hintText: '输入集数定位，如 180',
                    hintStyle:
                        const TextStyle(color: Color(0x70FFFFFF), fontSize: 12),
                    prefixIcon: const Icon(CupertinoIcons.search,
                        color: Color(0x88FFFFFF), size: 14),
                    suffixIcon: _windowsEpisodeQuery.isNotEmpty
                        ? IconButton(
                            padding: EdgeInsets.zero,
                            iconSize: 14,
                            onPressed: () => _updateWindowsState(() {
                              _windowsEpisodeQueryCtrl.clear();
                              _windowsEpisodeQuery = '';
                              _selectedPage = 0;
                            }),
                            icon: const Icon(
                                CupertinoIcons.xmark_circle_fill,
                                color: Color(0x88FFFFFF)),
                          )
                        : null,
                    filled: true,
                    fillColor: Colors.white.withValues(alpha: 0.07),
                    isDense: true,
                    contentPadding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(18),
                      borderSide: const BorderSide(color: _cinemaBorder),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(18),
                      borderSide: const BorderSide(color: _cinemaBorder),
                    ),
                  ),
                  onChanged: (v) => _updateWindowsState(() {
                    _windowsEpisodeQuery = v;
                    _selectedPage = 0;
                  }),
                ),
              ),
            if (useUnified)
              const Text(
                '点集选择站点线路',
                style: TextStyle(color: _cinemaMuted, fontSize: 12),
              ),
          ],
        ),
        const SizedBox(height: 16),
        if (useUnified)
          _immersiveUnifiedEpisodes(unifiedSlots, bookmark)
        else if (activeLine != null)
          _immersiveLineEpisodes(activeLine, lineIndex, bookmark),
      ],
    );
  }

  Widget _immersiveLineEpisodes(
    CmsLine line,
    int lineIndex,
    WatchHistoryEntry? bookmark,
  ) {
    final scrape = _scrapeResultForLine(line);
    final active = _activeEpisodeIndicesFor(line);
    final ordered = _descending ? active.reversed.toList() : active;
    final filterKw = _windowsEpisodeQuery.trim().toLowerCase();
    final indices = filterKw.isEmpty
        ? ordered
        : ordered.where((idx) {
            final ep = line.episodes[idx];
            final info = scrape.byOriginalIndex[idx];
            final numStr = info.resolvedEpisodeNumber?.toString() ?? '';
            return ep.name.toLowerCase().contains(filterKw) ||
                info.displayLabel.toLowerCase().contains(filterKw) ||
                numStr == filterKw;
          }).toList();
    final pageCount = (indices.length / CmsParser.episodePageSize).ceil();
    final page = _selectedPage.clamp(0, pageCount == 0 ? 0 : pageCount - 1);
    final visible = indices
        .skip(page * CmsParser.episodePageSize)
        .take(CmsParser.episodePageSize)
        .toList();

    if (indices.isEmpty && filterKw.isNotEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 16),
        child: Row(
          children: [
            Text(
              '未找到匹配「$_windowsEpisodeQuery」的剧集',
              style: const TextStyle(color: _cinemaMuted, fontSize: 13),
            ),
            const SizedBox(width: 10),
            _windowsCinemaActionPill(
              '清除筛选',
              onPressed: () => _updateWindowsState(() {
                _windowsEpisodeQueryCtrl.clear();
                _windowsEpisodeQuery = '';
                _selectedPage = 0;
              }),
            ),
          ],
        ),
      );
    }

    return ModSeasonEnrichment(
      title: _video.title,
      episodeNames: [for (final e in line.episodes.take(3)) e.name],
      builder: (context, modMatch, modSeason, modSeasonNumber, modArt) {
        TmdbEpisode? modEpFor(int index) {
          final info = scrape.byOriginalIndex[index];
          final num = SeasonEpisodeParser.parse(line.episodes[index].name)
                  .episode ??
              info.resolvedEpisodeNumber ??
              (index + 1);
          return modSeason?.episodes
              .where((e) => e.episodeNumber == num)
              .firstOrNull;
        }

        int epNumFor(int index) {
          final info = scrape.byOriginalIndex[index];
          return SeasonEpisodeParser.parse(line.episodes[index].name)
                  .episode ??
              info.resolvedEpisodeNumber ??
              (index + 1);
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (_lineUnavailableReason(line) case final reason?)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child:
                    Text(reason, style: const TextStyle(color: _cinemaMuted)),
              ),
            // 数字格横排。
            SizedBox(
              height: 52,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: visible.length,
                separatorBuilder: (_, __) => const SizedBox(width: 10),
                itemBuilder: (_, i) {
                  final index = visible[i];
                  final info = scrape.byOriginalIndex[index];
                  final isBookmarked =
                      bookmark?.line == line.name && bookmark?.index == index;
                  return _immersiveNumberChip(
                    label: info.isSpecial
                        ? info.displayLabel
                        : '${epNumFor(index)}',
                    selected: isBookmarked,
                    tooltip: line.episodes[index].name,
                    onPressed: () => _openPlayer(lineIndex, index),
                  );
                },
              ),
            ),
            const SizedBox(height: 16),
            // 剧照卡横滚。
            SizedBox(
              height: 322,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: visible.length,
                separatorBuilder: (_, __) => const SizedBox(width: 16),
                itemBuilder: (_, i) {
                  final index = visible[i];
                  final ep = line.episodes[index];
                  final info = scrape.byOriginalIndex[index];
                  final aiLabel =
                      _formatWindowsAiEpisodeLabel(_windowsAiCleanedEpisodes[ep.name]);
                  final isBookmarked =
                      bookmark?.line == line.name && bookmark?.index == index;
                  return _immersiveEpisodeCard(
                    epNum: epNumFor(index),
                    fallbackName: aiLabel.isNotEmpty
                        ? aiLabel
                        : (info.displayLabel.isNotEmpty
                            ? info.displayLabel
                            : ep.name),
                    modEp: modEpFor(index),
                    selected: isBookmarked,
                    badge: info.qualityTag,
                    onPressed: () => _openPlayer(lineIndex, index),
                  );
                },
              ),
            ),
            if (pageCount > 1)
              Padding(
                padding: const EdgeInsets.only(top: 16),
                child: Wrap(spacing: 7, runSpacing: 7, children: [
                  for (var i = 0; i < pageCount; i++)
                    _windowsCinemaActionPill(
                      '${i * CmsParser.episodePageSize + 1}–${math.min((i + 1) * CmsParser.episodePageSize, indices.length)}',
                      selected: i == page,
                      onPressed: () =>
                          _updateWindowsState(() => _selectedPage = i),
                    ),
                ]),
              ),
          ],
        );
      },
    );
  }

  Widget _immersiveUnifiedEpisodes(
    List<AggregatedEpisodeSlot> slots,
    WatchHistoryEntry? bookmark,
  ) {
    final ordered = _descending ? slots.reversed.toList() : slots;
    final filterKw = _windowsEpisodeQuery.trim().toLowerCase();
    final filtered = filterKw.isEmpty
        ? ordered
        : ordered.where((slot) {
            final numStr = slot.episodeNumber?.toString() ?? '';
            return slot.label.toLowerCase().contains(filterKw) ||
                numStr == filterKw ||
                slot.offers.any(
                  (o) =>
                      o.episode.name.toLowerCase().contains(filterKw) ||
                      o.siteAndLineLabel.toLowerCase().contains(filterKw),
                );
          }).toList();
    final pageCount = (filtered.length / CmsParser.episodePageSize).ceil();
    final page = _selectedPage.clamp(0, pageCount == 0 ? 0 : pageCount - 1);
    final visible = filtered
        .skip(page * CmsParser.episodePageSize)
        .take(CmsParser.episodePageSize)
        .toList();

    if (filtered.isEmpty && filterKw.isNotEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 16),
        child: Row(
          children: [
            Text(
              '未找到匹配「$_windowsEpisodeQuery」的剧集',
              style: const TextStyle(color: _cinemaMuted, fontSize: 13),
            ),
            const SizedBox(width: 10),
            _windowsCinemaActionPill(
              '清除筛选',
              onPressed: () => _updateWindowsState(() {
                _windowsEpisodeQueryCtrl.clear();
                _windowsEpisodeQuery = '';
                _selectedPage = 0;
              }),
            ),
          ],
        ),
      );
    }

    final episodeNames = <String>[
      if (_video.lines.isNotEmpty)
        for (final ep in _video.lines.first.episodes.take(3)) ep.name,
    ];
    return ModSeasonEnrichment(
      title: _video.title,
      episodeNames: episodeNames,
      builder: (context, modMatch, modSeason, modSeasonNumber, modArt) {
        bool slotBookmarked(AggregatedEpisodeSlot slot) =>
            bookmark != null &&
            slot.offers.any(
              (o) =>
                  o.source.site.key == bookmark.site &&
                  (o.lineName == bookmark.line &&
                          o.episodeIndex == bookmark.index ||
                      o.episode.name == bookmark.episode),
            );
        String sourceBadge(AggregatedEpisodeSlot slot) =>
            slot.distinctSiteCount > 1
                ? '${slot.distinctSiteCount} 源'
                : (slot.offers.length > 1
                    ? '${slot.offers.length} 线'
                    : slot.offers.first.lineName);

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              height: 52,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: visible.length,
                separatorBuilder: (_, __) => const SizedBox(width: 10),
                itemBuilder: (_, i) {
                  final slot = visible[i];
                  return _immersiveNumberChip(
                    label: slot.isSpecial
                        ? slot.label
                        : '${slot.episodeNumber ?? slot.label}',
                    selected: slotBookmarked(slot),
                    tooltip:
                        '${slot.label} · ${slot.offers.map((o) => o.siteAndLineLabel).join(' / ')}',
                    onPressed: () => _onUnifiedEpisodeSlotTap(slot, bookmark),
                  );
                },
              ),
            ),
            const SizedBox(height: 16),
            SizedBox(
              height: 322,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: visible.length,
                separatorBuilder: (_, __) => const SizedBox(width: 16),
                itemBuilder: (_, i) {
                  final slot = visible[i];
                  final epNum = slot.episodeNumber ?? (i + 1);
                  final modEp = slot.episodeNumber == null
                      ? null
                      : modSeason?.episodes
                          .where((e) => e.episodeNumber == slot.episodeNumber)
                          .firstOrNull;
                  return _immersiveEpisodeCard(
                    epNum: epNum,
                    fallbackName: slot.label,
                    modEp: modEp,
                    selected: slotBookmarked(slot),
                    badge: slot.isSpecial
                        ? '特 · ${sourceBadge(slot)}'
                        : sourceBadge(slot),
                    onPressed: () => _onUnifiedEpisodeSlotTap(slot, bookmark),
                  );
                },
              ),
            ),
            if (pageCount > 1)
              Padding(
                padding: const EdgeInsets.only(top: 16),
                child: Wrap(spacing: 7, runSpacing: 7, children: [
                  for (var i = 0; i < pageCount; i++)
                    _windowsCinemaActionPill(
                      '${i * CmsParser.episodePageSize + 1}–${math.min((i + 1) * CmsParser.episodePageSize, filtered.length)}',
                      selected: i == page,
                      onPressed: () =>
                          _updateWindowsState(() => _selectedPage = i),
                    ),
                ]),
              ),
          ],
        );
      },
    );
  }

}
