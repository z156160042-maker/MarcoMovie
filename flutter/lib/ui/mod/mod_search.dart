// SPDX-License-Identifier: GPL-3.0-only
// Mod port (Windows) search: phone-style fuzzy/exact matching, source
// picker （勾选片源）, and a collapsed notice summary. Only sites the
// Windows build can actually run are ever searched; unsupported lines
// are counted as skipped instead of being silently queued.
import 'dart:math' as math;

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../../core/csp_bridge.dart';
import '../../core/models.dart';
import '../../core/work_aggregation.dart';
import '../windows_appearance.dart';

/// Identity key for a site inside search state (`subscriptionId:siteKey`,
/// same convention as the shell's search filter).
String modSearchSiteKey(CmsSite site) => '${site.subscriptionId}:${site.key}';

/// Mirrors the runnable filter inside `CmsClient.searchAcrossSites`:
/// supported + searchable, minus the special sites that have no real
/// keyword search （豆瓣/我的网盘/虎牙/斗鱼）. The Windows search runs its
/// own concurrent loop (for per-source progress counting), so it needs
/// the same predicate up front to count skipped lines honestly.
bool modIsSearchRunnable(CmsSite site) {
  if (!site.supported || !site.searchable) return false;
  if (CspBridge.isDoubanSite(site) ||
      CspBridge.isMyDriveSite(site) ||
      CspBridge.isHuyaSite(site) ||
      CspBridge.isDouyuSite(site)) {
    return false;
  }
  return true;
}

/// Fuzzy = normalized title contains the normalized keyword.
/// Exact = normalized *raw* title equals the normalized keyword, so
/// 「云初令 第01集」/「云初令历史解读」drop out in exact mode (phone rule:
/// 仅保留原始完整片名完全一致的结果）.
List<(CmsSite, CmsVideo)> modFilterSearchResults(
  List<(CmsSite, CmsVideo)> results,
  String keyword, {
  required bool exact,
}) {
  final query = WorkAggregation.normalizeTextKey(keyword);
  if (query.isEmpty) return List.of(results);
  return [
    for (final row in results)
      if (exact
          ? WorkAggregation.normalizeTextKey(row.$2.title) == query
          : WorkAggregation.normalizeTextKey(row.$2.title).contains(query))
        row,
  ];
}

/// Exact mode shows one card per source (no cross-source aggregation),
/// like the phone search: source badge + remarks （更新至x集） per card.
List<AggregatedWorkGroup> modExactSearchGroups(
  List<(CmsSite, CmsVideo)> results, {
  required String Function(CmsSite site) sourceLabelOf,
}) {
  return [
    for (var i = 0; i < results.length; i++)
      () {
        final (site, video) = results[i];
        final label = sourceLabelOf(site).trim();
        return AggregatedWorkGroup(
          groupKey: 'mod-exact-${modSearchSiteKey(site)}-${video.id}-$i',
          cardKeySuffix:
              'mod-exact-${site.subscriptionId}-${site.key}-${video.id}-$i',
          identity: WorkAggregation.extractIdentity(video, site: site),
          displayTitle: video.title.trim(),
          poster: video.poster,
          year: video.year,
          area: video.area,
          remarks: video.remarks,
          actor: video.actor,
          tag: video.tag,
          doubanScore: video.doubanScore,
          rtScore: video.rtScore,
          sources: [
            WorkSourceRef(
              subscriptionId: site.subscriptionId,
              site: site,
              videoId: video.id,
              video: video,
              sourceLabel: label.isNotEmpty ? label : site.name,
            ),
          ],
        );
      }(),
  ];
}

/// Phone-style 多仓与多源同步搜索 picker. Returns the checked site keys;
/// an empty set means "all usable lines" (the default). Null = cancelled.
class ModSearchSourcePickerDialog extends StatefulWidget {
  /// Runnable sites only (already filtered by [modIsSearchRunnable]).
  final List<CmsSite> sites;

  /// subscriptionId -> subscription name, for the card subtitle.
  final Map<String, String> subscriptionNames;
  final Set<String> initialSelected;
  const ModSearchSourcePickerDialog({
    super.key,
    required this.sites,
    required this.subscriptionNames,
    required this.initialSelected,
  });

  @override
  State<ModSearchSourcePickerDialog> createState() =>
      _ModSearchSourcePickerDialogState();
}

class _ModSearchSourcePickerDialogState
    extends State<ModSearchSourcePickerDialog> {
  static const int _pageSize = 12;
  late final Set<String> _selected = {...widget.initialSelected};
  int _page = 0;

  int get _pageCount =>
      math.max(1, (widget.sites.length + _pageSize - 1) ~/ _pageSize);

  List<CmsSite> get _pageSites {
    final start = _page * _pageSize;
    if (start >= widget.sites.length) return const [];
    return widget.sites.sublist(
        start, math.min(start + _pageSize, widget.sites.length));
  }

  String _subtitle(CmsSite site) {
    final sub = widget.subscriptionNames[site.subscriptionId]?.trim() ?? '';
    final group = site.group.trim();
    if (sub.isNotEmpty && group.isNotEmpty && group != '默认分组') {
      return '$sub · $group';
    }
    if (sub.isNotEmpty) return sub;
    return group.isEmpty ? '默认分组' : group;
  }

  @override
  Widget build(BuildContext context) {
    final pageSites = _pageSites;
    return Dialog(
      backgroundColor: const Color(0xFF141A26),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 860, maxHeight: 760),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(28, 24, 28, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                const Expanded(
                  child: Text('多仓与多源同步搜索',
                      style: TextStyle(
                          color: Colors.white,
                          fontSize: 22,
                          fontWeight: FontWeight.w700)),
                ),
                IconButton(
                  tooltip: '关闭',
                  icon: const Icon(CupertinoIcons.xmark,
                      color: Color(0xB3FFFFFF)),
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ]),
              const SizedBox(height: 6),
              Text(
                '勾选需要并发检索的仓库或线路，未勾选时默认检索当前全部可用线路'
                '（共 ${widget.sites.length} 个）',
                style:
                    const TextStyle(color: Color(0x99FFFFFF), fontSize: 13.5),
              ),
              const SizedBox(height: 16),
              Row(children: [
                TextButton(
                  onPressed: _page <= 0
                      ? null
                      : () => setState(() => _page--),
                  child: const Text('上一页'),
                ),
                Expanded(
                  child: Center(
                    child: Text('${_page + 1} / $_pageCount',
                        style: const TextStyle(
                            color: Colors.white,
                            fontSize: 15,
                            fontWeight: FontWeight.w600)),
                  ),
                ),
                TextButton(
                  onPressed: _page >= _pageCount - 1
                      ? null
                      : () => setState(() => _page++),
                  child: const Text('下一页'),
                ),
              ]),
              const SizedBox(height: 8),
              Flexible(
                child: widget.sites.isEmpty
                    ? const Padding(
                        padding: EdgeInsets.symmetric(vertical: 40),
                        child: Center(
                          child: Text('当前没有电脑版可用的搜索线路',
                              style: TextStyle(color: Color(0x99FFFFFF))),
                        ),
                      )
                    : GridView.builder(
                        shrinkWrap: true,
                        gridDelegate:
                            const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 2,
                          mainAxisExtent: 78,
                          crossAxisSpacing: 12,
                          mainAxisSpacing: 12,
                        ),
                        itemCount: pageSites.length,
                        itemBuilder: (context, i) {
                          final site = pageSites[i];
                          final key = modSearchSiteKey(site);
                          final checked = _selected.contains(key);
                          return Material(
                            color: const Color(0xFF232936),
                            borderRadius: BorderRadius.circular(16),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(16),
                              onTap: () => setState(() {
                                if (checked) {
                                  _selected.remove(key);
                                } else {
                                  _selected.add(key);
                                }
                              }),
                              child: Container(
                                padding: const EdgeInsets.all(14),
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(16),
                                  border: Border.all(
                                    color: checked
                                        ? const Color(0xFF2E7CF6)
                                        : Colors.white.withValues(alpha: .06),
                                    width: checked ? 1.6 : 1,
                                  ),
                                ),
                                child: Row(children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      children: [
                                        Text(site.name,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                                color: Colors.white,
                                                fontSize: 15,
                                                fontWeight: FontWeight.w600)),
                                        const SizedBox(height: 4),
                                        Text(_subtitle(site),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                                color: Color(0x99FFFFFF),
                                                fontSize: 12)),
                                      ],
                                    ),
                                  ),
                                  Icon(
                                    CupertinoIcons.checkmark_alt,
                                    color: checked
                                        ? const Color(0xFF4C9AFF)
                                        : Colors.white.withValues(alpha: .18),
                                    size: 20,
                                  ),
                                ]),
                              ),
                            ),
                          );
                        },
                      ),
              ),
              const SizedBox(height: 18),
              Row(children: [
                Expanded(
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.white,
                      side: BorderSide(
                          color: Colors.white.withValues(alpha: .18)),
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(999)),
                    ),
                    onPressed: () => setState(_selected.clear),
                    child: const Text('恢复全部默认'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.white,
                      side: BorderSide(
                          color: Colors.white.withValues(alpha: .18)),
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(999)),
                    ),
                    // 全选当前页（与手机端分页一致）。
                    onPressed: () => setState(() {
                      for (final site in pageSites) {
                        _selected.add(modSearchSiteKey(site));
                      }
                    }),
                    child: const Text('全选当前'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFF2E7CF6),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(999)),
                    ),
                    onPressed: () =>
                        Navigator.of(context).pop({..._selected}),
                    child: Text(_selected.isEmpty
                        ? '完成并搜索（全部）'
                        : '完成并搜索（${_selected.length} 个）'),
                  ),
                ),
              ]),
            ],
          ),
        ),
      ),
    );
  }
}

/// Collapsed one-line summary for per-source search failures, expandable
/// to the full list (with verification buttons supplied by the shell).
class ModSearchNoticeSummary extends StatefulWidget {
  final Map<String, String> notices;
  final Widget? Function(String key) trailingBuilder;
  const ModSearchNoticeSummary({
    super.key,
    required this.notices,
    required this.trailingBuilder,
  });

  @override
  State<ModSearchNoticeSummary> createState() =>
      _ModSearchNoticeSummaryState();
}

class _ModSearchNoticeSummaryState extends State<ModSearchNoticeSummary> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final count = widget.notices.length;
    if (count == 0) return const SizedBox.shrink();
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: () => setState(() => _expanded = !_expanded),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
          child: Row(children: [
            Icon(CupertinoIcons.exclamationmark_triangle,
                color: winMuted(context), size: 15),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                '$count 个片源暂时无法读取，请稍后重试或更换片源',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: winMuted(context), fontSize: 13),
              ),
            ),
            Text(_expanded ? '收起' : '展开',
                style: TextStyle(
                    color: winAccent(context),
                    fontSize: 13,
                    fontWeight: FontWeight.w600)),
            Icon(
              _expanded
                  ? CupertinoIcons.chevron_up
                  : CupertinoIcons.chevron_down,
              color: winAccent(context),
              size: 14,
            ),
          ]),
        ),
      ),
      if (_expanded)
        ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 168),
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final entry in widget.notices.entries)
                  Padding(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                    child: Row(children: [
                      Expanded(
                        child: Text(entry.value,
                            style: TextStyle(
                                color: winMuted(context), fontSize: 13)),
                      ),
                      if (widget.trailingBuilder(entry.key) case final w?) w,
                    ]),
                  ),
              ],
            ),
          ),
        ),
    ]);
  }
}
