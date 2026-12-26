import 'dart:async';

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/l10n/l10n.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/ui/ui.dart';
import 'package:fl_clash/views/connection/connection_poller.dart';
import 'package:fl_clash/views/traffic/traffic_charts.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class TrafficTrackerView extends ConsumerStatefulWidget {
  const TrafficTrackerView({super.key});

  @override
  ConsumerState<TrafficTrackerView> createState() => _TrafficTrackerViewState();
}

class _TrafficTrackerViewState extends ConsumerState<TrafficTrackerView> {
  final _poller = ConnectionPoller();
  final _searchController = TextEditingController();
  Timer? _livePollTimer;
  TrafficBarSlot? _hoveredSlot;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _syncExistingConnections();
      _startPollingIfActive();
    });
  }

  @override
  void dispose() {
    _livePollTimer?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  void _syncExistingConnections() {
    final existing = ref.read(requestsProvider).list;
    if (existing.isNotEmpty) {
      ref
          .read(trafficTrackerProvider.notifier)
          .syncConnectionsSnapshot(existing);
    }
  }

  void _startPollingIfActive() {
    _livePollTimer?.cancel();
    _livePollTimer = Timer.periodic(const Duration(seconds: 1), (_) async {
      if (!mounted) return;
      final shown = ref.read(shownPageLabelProvider);
      if (shown != PageLabel.traffic) {
        return;
      }
      if (ref.read(coreStatusProvider) == CoreStatus.connected) {
        await _poller.read(ref, reader: null, mounted: () => mounted);
        if (!mounted) return;
        ref
            .read(trafficTrackerProvider.notifier)
            .syncConnectionsSnapshot(ref.read(requestsProvider).list);
      }
    });
  }

  void _toggleThemeBrightness() {
    final current = ref.read(currentBrightnessProvider);
    final nextMode = current == Brightness.dark
        ? ThemeMode.light
        : ThemeMode.dark;
    ref
        .read(themeSettingProvider.notifier)
        .update((state) => state.copyWith(themeMode: nextMode));
  }

  Future<void> _showGuideDialog() async {
    final l10n = context.appLocalizations;
    await dialogs.showAlert(
      title: l10n.trafficTrackerBrand,
      message: TextSpan(text: l10n.trafficTrackerGuideDesc),
    );
  }

  Future<void> _handleExport(TrafficWindowSnapshot snapshot) async {
    final ok = await ref
        .read(trafficTrackerProvider.notifier)
        .exportReport(snapshot);
    if (!mounted || !ok) return;
    dialogs.showBanner(
      context.appLocalizations.exportSuccess,
      level: BannerLevel.info,
    );
  }

  void _handleQuickAddDirect(TrafficEntityRow row) {
    final rule = ref
        .read(trafficTrackerProvider.notifier)
        .addQuickRule(
          entityKey: row.displayName,
          dimension: row.dimension,
          target: RuleTarget.DIRECT.value,
        );
    final desc =
        '${rule.ruleAction.value},${rule.content ?? ''},${rule.ruleTarget ?? ''}';
    dialogs.showBanner(
      context.appLocalizations.quickRuleAppliedTip(desc),
      level: BannerLevel.info,
    );
  }

  void _handleCustomQuickRule({
    required TrafficEntityRow row,
    required String target,
    RuleAction? action,
    String? content,
  }) {
    final rule = ref
        .read(trafficTrackerProvider.notifier)
        .addQuickRule(
          entityKey: row.displayName,
          dimension: row.dimension,
          target: target,
          overrideAction: action,
          overrideContent: content,
        );
    final desc =
        '${rule.ruleAction.value},${rule.content ?? ''},${rule.ruleTarget ?? ''}';
    dialogs.showBanner(
      context.appLocalizations.quickRuleAppliedTip(desc),
      level: BannerLevel.info,
    );
  }

  void _handleRemoveQuickRule(TrafficEntityRow row) {
    final matched = row.matchedRule;
    if (matched == null) return;
    ref.read(trafficTrackerProvider.notifier).removeMatchedQuickRules(matched);
    dialogs.showBanner(
      context.appLocalizations.quickRuleRemovedTip(row.displayName),
      level: BannerLevel.info,
    );
  }

  void _handleBatchAddCandidates(List<TrafficEntityRow> candidates) {
    final added = ref
        .read(trafficTrackerProvider.notifier)
        .addBatchDirectRules(candidates);
    if (added > 0) {
      dialogs.showBanner(
        context.appLocalizations.quickRuleAppliedTip('DIRECT × $added'),
        level: BannerLevel.info,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = TrackerPalette.of(context);
    final uiState = ref.watch(trafficTrackerProvider);
    final snapshot = ref.watch(trafficWindowSnapshotProvider);
    final isCollecting =
        ref.watch(coreStatusProvider) == CoreStatus.connected ||
        ref.watch(isStartProvider);
    final brightness = ref.watch(currentBrightnessProvider);

    return ColoredBox(
      color: palette.canvas,
      child: SafeArea(
        bottom: false,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final isWide = constraints.maxWidth >= 920;
            final isCompact = constraints.maxWidth < 660;
            final horizontalPad = isCompact ? 16.0 : 28.0;
            final bottomPad = 28.0 + context.bottomInset;

            return SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(
                horizontalPad,
                16,
                horizontalPad,
                bottomPad,
              ),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1320),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _TopTrackerBar(
                        palette: palette,
                        subTab: uiState.subTab,
                        candidateCount: snapshot.candidates.length,
                        isCollecting: isCollecting,
                        isDark: brightness == Brightness.dark,
                        isCompact: !isWide,
                        onSelectSubTab: (tab) => ref
                            .read(trafficTrackerProvider.notifier)
                            .setSubTab(tab),
                        onOpenGuide: _showGuideDialog,
                        onToggleTheme: _toggleThemeBrightness,
                      ),
                      const SizedBox(height: 20),
                      _RangeAndExportToolbar(
                        palette: palette,
                        snapshot: snapshot,
                        selectedRange: uiState.timeRange,
                        isCompact: isCompact,
                        onSelectRange: (range) => ref
                            .read(trafficTrackerProvider.notifier)
                            .setTimeRange(range),
                        onExport: () => _handleExport(snapshot),
                      ),
                      const SizedBox(height: 18),
                      switch (uiState.subTab) {
                        TrafficSubTab.overview => _buildOverviewContent(
                          context: context,
                          palette: palette,
                          uiState: uiState,
                          snapshot: snapshot,
                          isWide: isWide,
                          isCompact: isCompact,
                        ),
                        TrafficSubTab.candidates => _CandidatesSection(
                          palette: palette,
                          snapshot: snapshot,
                          isCompact: isCompact,
                          onAddDirect: _handleQuickAddDirect,
                          onAddCustom: _handleCustomQuickRule,
                          onRemoveRule: _handleRemoveQuickRule,
                          onAddTopBatch: () =>
                              _handleBatchAddCandidates(snapshot.candidates),
                        ),
                        TrafficSubTab.savings => _SavingsSection(
                          palette: palette,
                          snapshot: snapshot,
                          isWide: isWide,
                          isCompact: isCompact,
                          onRemoveRule: _handleRemoveQuickRule,
                        ),
                      },
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildOverviewContent({
    required BuildContext context,
    required TrackerPalette palette,
    required TrafficTrackerUiState uiState,
    required TrafficWindowSnapshot snapshot,
    required bool isWide,
    required bool isCompact,
  }) {
    final leftChartCard = _ProxyTrafficTimelineCard(
      palette: palette,
      snapshot: snapshot,
      hoveredSlot: _hoveredSlot,
      onHoverSlot: (slot) {
        if (_hoveredSlot != slot) {
          setState(() => _hoveredSlot = slot);
        }
      },
    );
    final rightDistributionCard = _TrafficDistributionCard(
      palette: palette,
      snapshot: snapshot,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (isWide)
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 18,
              children: [
                Expanded(flex: 19, child: leftChartCard),
                Expanded(flex: 10, child: rightDistributionCard),
              ],
            ),
          )
        else ...[
          leftChartCard,
          const SizedBox(height: 16),
          rightDistributionCard,
        ],
        const SizedBox(height: 18),
        _TrafficBreakdownTableCard(
          palette: palette,
          uiState: uiState,
          rows: snapshot.rows,
          isCompact: isCompact,
          searchController: _searchController,
          onSelectDimension: (dim) {
            _searchController.clear();
            ref.read(trafficTrackerProvider.notifier)
              ..setSearchQuery('')
              ..setDimension(dim);
          },
          onSearchChanged: (query) =>
              ref.read(trafficTrackerProvider.notifier).setSearchQuery(query),
          onToggleSort: (col) =>
              ref.read(trafficTrackerProvider.notifier).toggleSort(col),
          onAddDirect: _handleQuickAddDirect,
          onAddCustom: _handleCustomQuickRule,
          onRemoveRule: _handleRemoveQuickRule,
        ),
      ],
    );
  }
}

class _BentoSurface extends StatelessWidget {
  const _BentoSurface({
    required this.color,
    required this.shadows,
    this.padding = const EdgeInsets.all(24),
    required this.child,
  });

  final Color color;
  final List<BoxShadow> shadows;
  final EdgeInsetsGeometry padding;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: ShapeDecoration(
        color: color,
        shape: AppShape.xl,
        shadows: shadows,
      ),
      child: Padding(padding: padding, child: child),
    );
  }
}

class _TopTrackerBar extends StatelessWidget {
  const _TopTrackerBar({
    required this.palette,
    required this.subTab,
    required this.candidateCount,
    required this.isCollecting,
    required this.isDark,
    required this.isCompact,
    required this.onSelectSubTab,
    required this.onOpenGuide,
    required this.onToggleTheme,
  });

  final TrackerPalette palette;
  final TrafficSubTab subTab;
  final int candidateCount;
  final bool isCollecting;
  final bool isDark;
  final bool isCompact;
  final ValueChanged<TrafficSubTab> onSelectSubTab;
  final VoidCallback onOpenGuide;
  final VoidCallback onToggleTheme;

  @override
  Widget build(BuildContext context) {
    final l10n = context.appLocalizations;

    final brand = Text(
      l10n.trafficTrackerBrand,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: AppTextStyle.headline
          .of(context, emphasized: true)
          .copyWith(color: palette.textPrimary),
    );

    final centerNav = DecoratedBox(
      decoration: ShapeDecoration(
        color: palette.headerPillBar,
        shape: AppShape.full,
        shadows: palette.cardShadows,
      ),
      child: Padding(
        padding: const EdgeInsets.all(4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 4,
          children: [
            _HeaderSubTabPill(
              glyph: AppGlyphs.trafficTracker,
              label: l10n.trafficOverview,
              selected: subTab == TrafficSubTab.overview,
              palette: palette,
              onTap: () => onSelectSubTab(TrafficSubTab.overview),
            ),
            _HeaderSubTabPill(
              glyph: AppGlyphs.directCandidate,
              label: candidateCount > 0
                  ? '${l10n.directCandidates} ($candidateCount)'
                  : l10n.directCandidates,
              selected: subTab == TrafficSubTab.candidates,
              palette: palette,
              onTap: () => onSelectSubTab(TrafficSubTab.candidates),
            ),
            _HeaderSubTabPill(
              glyph: AppGlyphs.savingsChart,
              label: l10n.savingsTracker,
              selected: subTab == TrafficSubTab.savings,
              palette: palette,
              onTap: () => onSelectSubTab(TrafficSubTab.savings),
            ),
          ],
        ),
      ),
    );

    final statusAndActions = Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 14,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 7,
          children: [
            SizedBox(
              width: 8,
              height: 8,
              child: DecoratedBox(
                decoration: ShapeDecoration(
                  color: isCollecting
                      ? palette.donutProxy
                      : palette.textSecondary,
                  shape: AppShape.full,
                ),
              ),
            ),
            Text(
              isCollecting ? l10n.collectingTraffic : l10n.standbyTraffic,
              style: AppTextStyle.footnote
                  .of(context, emphasized: true)
                  .copyWith(
                    color: isCollecting
                        ? palette.textPrimary
                        : palette.textSecondary,
                  ),
            ),
          ],
        ),
        PressSurface(
          fill: Colors.transparent,
          shape: AppShape.full,
          onPressed: onOpenGuide,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              spacing: 5,
              children: [
                GlyphIcon(
                  AppGlyphs.helpCircle,
                  size: 16,
                  color: palette.textSecondary,
                ),
                Text(
                  l10n.howToUse,
                  style: AppTextStyle.footnote
                      .of(context)
                      .copyWith(color: palette.textSecondary),
                ),
              ],
            ),
          ),
        ),
        Tooltip(
          message: l10n.themeMode,
          child: PressSurface(
            fill: palette.headerPillBar,
            shape: AppShape.full,
            onPressed: onToggleTheme,
            child: SizedBox(
              width: 36,
              height: 36,
              child: Center(
                child: GlyphIcon(
                  isDark ? AppGlyphs.sun : AppGlyphs.pureBlack,
                  size: 17,
                  color: palette.textPrimary,
                ),
              ),
            ),
          ),
        ),
      ],
    );

    if (isCompact) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          Row(
            children: [
              Expanded(child: brand),
              statusAndActions,
            ],
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: centerNav,
          ),
        ],
      );
    }

    return Row(
      children: [
        Expanded(
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            child: brand,
          ),
        ),
        centerNav,
        Expanded(
          child: Align(
            alignment: AlignmentDirectional.centerEnd,
            child: statusAndActions,
          ),
        ),
      ],
    );
  }
}

class _HeaderSubTabPill extends StatelessWidget {
  const _HeaderSubTabPill({
    required this.glyph,
    required this.label,
    required this.selected,
    required this.palette,
    required this.onTap,
  });

  final Glyph glyph;
  final String label;
  final bool selected;
  final TrackerPalette palette;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final fg = selected ? palette.onEmeraldPill : palette.textSecondary;
    return PressSurface(
      fill: selected ? palette.emeraldPill : Colors.transparent,
      shape: AppShape.full,
      onPressed: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 7,
          children: [
            GlyphIcon(glyph, size: 16, color: fg),
            Text(
              label,
              style: AppTextStyle.footnote
                  .of(context, emphasized: selected)
                  .copyWith(color: fg),
            ),
          ],
        ),
      ),
    );
  }
}

class _RangeAndExportToolbar extends StatelessWidget {
  const _RangeAndExportToolbar({
    required this.palette,
    required this.snapshot,
    required this.selectedRange,
    required this.isCompact,
    required this.onSelectRange,
    required this.onExport,
  });

  final TrackerPalette palette;
  final TrafficWindowSnapshot snapshot;
  final TrafficTimeRange selectedRange;
  final bool isCompact;
  final ValueChanged<TrafficTimeRange> onSelectRange;
  final VoidCallback onExport;

  String _rangeLabel(AppLocalizations l10n, TrafficTimeRange item) {
    return switch (item) {
      TrafficTimeRange.hour1 => l10n.trafficRangeHour,
      TrafficTimeRange.hours24 => l10n.trafficRange24h,
      TrafficTimeRange.days3 => l10n.trafficRange3d,
      TrafficTimeRange.days7 => l10n.trafficRange7d,
      TrafficTimeRange.days30 => l10n.trafficRange30d,
    };
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.appLocalizations;
    final rangeStr = formatWindowSpanLabel(
      snapshot.windowStart,
      snapshot.windowEnd,
    );
    final summaryText = l10n.sampleSummary(
      rangeStr,
      formatSampleCount(snapshot.totals.samples),
    );

    final summaryWidget = Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 8,
      children: [
        GlyphIcon(AppGlyphs.calendar, size: 16, color: palette.textSecondary),
        Flexible(
          child: Text(
            summaryText,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTextStyle.footnote
                .of(context)
                .toTabular
                .copyWith(color: palette.textSecondary),
          ),
        ),
      ],
    );

    final controls = SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 10,
        children: [
          DecoratedBox(
            decoration: ShapeDecoration(
              color: palette.whiteCard,
              shape: AppShape.full,
              shadows: palette.cardShadows,
            ),
            child: Padding(
              padding: const EdgeInsets.all(3),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                spacing: 2,
                children: [
                  for (final item in TrafficTimeRange.values)
                    _InkSegmentedPill(
                      label: _rangeLabel(l10n, item),
                      selected: item == selectedRange,
                      palette: palette,
                      onTap: () => onSelectRange(item),
                    ),
                ],
              ),
            ),
          ),
          PressSurface(
            fill: palette.inkPill,
            shape: AppShape.full,
            onPressed: onExport,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                spacing: 6,
                children: [
                  GlyphIcon(
                    AppGlyphs.export,
                    size: 15,
                    color: palette.onInkPill,
                  ),
                  Text(
                    l10n.exportReport,
                    style: AppTextStyle.footnote
                        .of(context, emphasized: true)
                        .copyWith(color: palette.onInkPill),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );

    if (isCompact) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 10,
        children: [summaryWidget, controls],
      );
    }

    return Row(
      children: [
        Expanded(child: summaryWidget),
        controls,
      ],
    );
  }
}

class _InkSegmentedPill extends StatelessWidget {
  const _InkSegmentedPill({
    this.glyph,
    required this.label,
    required this.selected,
    required this.palette,
    required this.onTap,
  });

  final Glyph? glyph;
  final String label;
  final bool selected;
  final TrackerPalette palette;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final fg = selected ? palette.onInkPill : palette.textSecondary;
    return PressSurface(
      fill: selected ? palette.inkPill : Colors.transparent,
      shape: AppShape.full,
      onPressed: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 6,
          children: [
            if (glyph != null) GlyphIcon(glyph!, size: 15, color: fg),
            Text(
              label,
              style: AppTextStyle.footnote
                  .of(context, emphasized: selected)
                  .copyWith(color: fg),
            ),
          ],
        ),
      ),
    );
  }
}

class _ProxyTrafficTimelineCard extends StatelessWidget {
  const _ProxyTrafficTimelineCard({
    required this.palette,
    required this.snapshot,
    required this.hoveredSlot,
    required this.onHoverSlot,
  });

  final TrackerPalette palette;
  final TrafficWindowSnapshot snapshot;
  final TrafficBarSlot? hoveredSlot;
  final ValueChanged<TrafficBarSlot?> onHoverSlot;

  @override
  Widget build(BuildContext context) {
    final l10n = context.appLocalizations;
    final activeSlice = hoveredSlot?.slice ?? snapshot.totals;
    final mainParts = formatBinaryBytesParts(activeSlice.proxyTotal);
    final downText = formatBinaryBytes(activeSlice.proxyDownload);
    final upText = formatBinaryBytes(activeSlice.proxyUpload);

    final slotTitle = hoveredSlot == null
        ? l10n.proxyTraffic
        : '${l10n.proxyTraffic} (${formatMonthDayTime(hoveredSlot!.start)})';

    return _BentoSurface(
      color: palette.whiteCard,
      shadows: palette.cardShadows,
      padding: const EdgeInsets.fromLTRB(26, 24, 26, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.end,
            spacing: 20,
            runSpacing: 12,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 6,
                children: [
                  Text(
                    slotTitle,
                    style: AppTextStyle.subheadline
                        .of(context, emphasized: true)
                        .copyWith(color: palette.textPrimary),
                  ),
                  Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: mainParts.value,
                          style: AppTextStyle.display
                              .of(context, emphasized: true)
                              .toTabular
                              .copyWith(color: palette.textPrimary),
                        ),
                        TextSpan(
                          text: ' ${mainParts.unit}',
                          style: AppTextStyle.title3
                              .of(context)
                              .copyWith(color: palette.textSecondary),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                spacing: 28,
                children: [
                  _DirectionMetric(
                    glyph: AppGlyphs.arrowDown,
                    label: l10n.download,
                    value: downText,
                    palette: palette,
                  ),
                  _DirectionMetric(
                    glyph: AppGlyphs.arrowUp,
                    label: l10n.upload,
                    value: upText,
                    palette: palette,
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 22),
          SizedBox(
            height: 224,
            child: TrafficSlotBarChart(
              bars: snapshot.bars,
              range: snapshot.range,
              onHoverSlot: onHoverSlot,
            ),
          ),
        ],
      ),
    );
  }
}

class _DirectionMetric extends StatelessWidget {
  const _DirectionMetric({
    required this.glyph,
    required this.label,
    required this.value,
    required this.palette,
  });

  final Glyph glyph;
  final String label;
  final String value;
  final TrackerPalette palette;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 4,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 4,
          children: [
            GlyphIcon(glyph, size: 13, color: palette.textSecondary),
            Text(
              label,
              style: AppTextStyle.footnote
                  .of(context)
                  .copyWith(color: palette.textSecondary),
            ),
          ],
        ),
        Text(
          value,
          style: AppTextStyle.headline
              .of(context, emphasized: true)
              .toTabular
              .copyWith(color: palette.textPrimary),
        ),
      ],
    );
  }
}

class _TrafficDistributionCard extends StatelessWidget {
  const _TrafficDistributionCard({
    required this.palette,
    required this.snapshot,
  });

  final TrackerPalette palette;
  final TrafficWindowSnapshot snapshot;

  @override
  Widget build(BuildContext context) {
    final l10n = context.appLocalizations;
    final hasTraffic = snapshot.totals.totalBytes > 0;
    final proxyRatio = snapshot.proxyRatio;
    final directRatio = snapshot.directRatio;

    return _BentoSurface(
      color: palette.stoneCard,
      shadows: const [],
      padding: const EdgeInsets.fromLTRB(26, 24, 26, 22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            l10n.trafficDistribution,
            style: AppTextStyle.subheadline
                .of(context, emphasized: true)
                .copyWith(color: palette.textPrimary),
          ),
          const SizedBox(height: 18),
          Center(
            child: TrafficDistributionDonut(
              proxyRatio: proxyRatio,
              hasTraffic: hasTraffic,
              centerLabel: l10n.proxyShare,
              diameter: 174,
            ),
          ),
          const SizedBox(height: 20),
          Column(
            spacing: 10,
            children: [
              _DistributionLegendRow(
                dotColor: palette.donutProxy,
                label: l10n.proxyTraffic,
                bytesText: formatBinaryBytes(snapshot.totals.proxyTotal),
                percentText: '${(proxyRatio * 100).toStringAsFixed(1)}%',
                palette: palette,
              ),
              _DistributionLegendRow(
                dotColor: palette.donutDirect,
                label: l10n.directTraffic,
                bytesText: formatBinaryBytes(snapshot.totals.directTotal),
                percentText: '${(directRatio * 100).toStringAsFixed(1)}%',
                palette: palette,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _DistributionLegendRow extends StatelessWidget {
  const _DistributionLegendRow({
    required this.dotColor,
    required this.label,
    required this.bytesText,
    required this.percentText,
    required this.palette,
  });

  final Color dotColor;
  final String label;
  final String bytesText;
  final String percentText;
  final TrackerPalette palette;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        SizedBox(
          width: 8,
          height: 8,
          child: DecoratedBox(
            decoration: ShapeDecoration(color: dotColor, shape: AppShape.full),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTextStyle.footnote
                .of(context)
                .copyWith(color: palette.textSecondary),
          ),
        ),
        Text(
          bytesText,
          style: AppTextStyle.footnote
              .of(context, emphasized: true)
              .toTabular
              .copyWith(color: palette.textPrimary),
        ),
        const SizedBox(width: 14),
        SizedBox(
          width: 46,
          child: Text(
            percentText,
            textAlign: TextAlign.end,
            style: AppTextStyle.footnote
                .of(context)
                .toTabular
                .copyWith(color: palette.textSecondary),
          ),
        ),
      ],
    );
  }
}

class _TrafficBreakdownTableCard extends StatelessWidget {
  const _TrafficBreakdownTableCard({
    required this.palette,
    required this.uiState,
    required this.rows,
    required this.isCompact,
    required this.searchController,
    required this.onSelectDimension,
    required this.onSearchChanged,
    required this.onToggleSort,
    required this.onAddDirect,
    required this.onAddCustom,
    required this.onRemoveRule,
  });

  final TrackerPalette palette;
  final TrafficTrackerUiState uiState;
  final List<TrafficEntityRow> rows;
  final bool isCompact;
  final TextEditingController searchController;
  final ValueChanged<TrafficDimension> onSelectDimension;
  final ValueChanged<String> onSearchChanged;
  final ValueChanged<TrafficSortColumn> onToggleSort;
  final ValueChanged<TrafficEntityRow> onAddDirect;
  final void Function({
    required TrafficEntityRow row,
    required String target,
    RuleAction? action,
    String? content,
  })
  onAddCustom;
  final ValueChanged<TrafficEntityRow> onRemoveRule;

  @override
  Widget build(BuildContext context) {
    final l10n = context.appLocalizations;
    final dimensionPlaceholder = switch (uiState.dimension) {
      TrafficDimension.domain => l10n.searchDomain,
      TrafficDimension.app => l10n.searchApp,
      TrafficDimension.rule => l10n.searchRule,
    };
    final entityColumnTitle = switch (uiState.dimension) {
      TrafficDimension.domain => l10n.domain,
      TrafficDimension.app => l10n.app,
      TrafficDimension.rule => l10n.rules,
    };

    final dimensionSwitch = DecoratedBox(
      decoration: ShapeDecoration(
        color: palette.pillWell,
        shape: AppShape.full,
      ),
      child: Padding(
        padding: const EdgeInsets.all(3),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 2,
          children: [
            _InkSegmentedPill(
              glyph: AppGlyphs.proxies,
              label: l10n.domain,
              selected: uiState.dimension == TrafficDimension.domain,
              palette: palette,
              onTap: () => onSelectDimension(TrafficDimension.domain),
            ),
            _InkSegmentedPill(
              glyph: AppGlyphs.dashboard,
              label: l10n.app,
              selected: uiState.dimension == TrafficDimension.app,
              palette: palette,
              onTap: () => onSelectDimension(TrafficDimension.app),
            ),
            _InkSegmentedPill(
              glyph: AppGlyphs.sliders,
              label: l10n.rules,
              selected: uiState.dimension == TrafficDimension.rule,
              palette: palette,
              onTap: () => onSelectDimension(TrafficDimension.rule),
            ),
          ],
        ),
      ),
    );

    return _BentoSurface(
      color: palette.whiteCard,
      shadows: palette.cardShadows,
      padding: const EdgeInsets.fromLTRB(24, 20, 24, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (isCompact)
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 12,
              children: [
                dimensionSwitch,
                _TrackerSearchField(
                  controller: searchController,
                  placeholder: dimensionPlaceholder,
                  hasQuery: uiState.searchQuery.isNotEmpty,
                  palette: palette,
                  width: double.infinity,
                  onChanged: onSearchChanged,
                ),
              ],
            )
          else
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                dimensionSwitch,
                _TrackerSearchField(
                  controller: searchController,
                  placeholder: dimensionPlaceholder,
                  hasQuery: uiState.searchQuery.isNotEmpty,
                  palette: palette,
                  width: 264,
                  onChanged: onSearchChanged,
                ),
              ],
            ),
          const SizedBox(height: 18),
          _EntityTableHeader(
            entityTitle: entityColumnTitle,
            sortColumn: uiState.sortColumn,
            sortAscending: uiState.sortAscending,
            showActionColumn: uiState.dimension != TrafficDimension.rule,
            isCompact: isCompact,
            palette: palette,
            onToggleSort: onToggleSort,
          ),
          SizedBox(height: 1, child: ColoredBox(color: palette.divider)),
          if (rows.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 48),
              child: Center(
                child: Text(
                  l10n.noTrafficRecords,
                  style: AppTextStyle.subheadline
                      .of(context)
                      .copyWith(color: palette.textSecondary),
                ),
              ),
            )
          else
            for (var i = 0; i < rows.length && i < 150; i++) ...[
              _EntityTableRowWidget(
                rank: i + 1,
                row: rows[i],
                isCompact: isCompact,
                showActionColumn: uiState.dimension != TrafficDimension.rule,
                palette: palette,
                onAddDirect: () => onAddDirect(rows[i]),
                onAddCustom:
                    ({
                      required String target,
                      RuleAction? action,
                      String? content,
                    }) => onAddCustom(
                      row: rows[i],
                      target: target,
                      action: action,
                      content: content,
                    ),
                onRemoveRule: () => onRemoveRule(rows[i]),
              ),
              if (i < rows.length - 1 && i < 149)
                SizedBox(height: 1, child: ColoredBox(color: palette.divider)),
            ],
        ],
      ),
    );
  }
}

class _TrackerSearchField extends StatefulWidget {
  const _TrackerSearchField({
    required this.controller,
    required this.placeholder,
    required this.hasQuery,
    required this.palette,
    required this.width,
    required this.onChanged,
  });

  final TextEditingController controller;
  final String placeholder;
  final bool hasQuery;
  final TrackerPalette palette;
  final double width;
  final ValueChanged<String> onChanged;

  @override
  State<_TrackerSearchField> createState() => _TrackerSearchFieldState();
}

class _TrackerSearchFieldState extends State<_TrackerSearchField> {
  late final FocusNode _focusNode = FocusNode();

  @override
  void dispose() {
    _focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = widget.palette;
    return SizedBox(
      width: widget.width,
      height: 38,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _focusNode.requestFocus,
        child: DecoratedBox(
          decoration: ShapeDecoration(
            color: palette.pillWell,
            shape: AppShape.full,
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Row(
              spacing: 8,
              children: [
                GlyphIcon(
                  AppGlyphs.search,
                  size: 16,
                  color: palette.textSecondary,
                ),
                Expanded(
                  child: Stack(
                    alignment: AlignmentDirectional.centerStart,
                    children: [
                      if (!widget.hasQuery)
                        IgnorePointer(
                          child: Text(
                            widget.placeholder,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTextStyle.footnote
                                .of(context)
                                .copyWith(color: palette.textSecondary),
                          ),
                        ),
                      EditableText(
                        controller: widget.controller,
                        focusNode: _focusNode,
                        style: AppTextStyle.footnote
                            .of(context)
                            .copyWith(color: palette.textPrimary),
                        cursorColor: context.colorScheme.primary,
                        backgroundCursorColor: palette.textSecondary,
                        autocorrect: false,
                        onChanged: widget.onChanged,
                      ),
                    ],
                  ),
                ),
                if (widget.hasQuery)
                  PressSurface(
                    fill: Colors.transparent,
                    shape: AppShape.full,
                    onPressed: () {
                      widget.controller.clear();
                      widget.onChanged('');
                    },
                    child: Padding(
                      padding: const EdgeInsets.all(2),
                      child: GlyphIcon(
                        AppGlyphs.close,
                        size: 14,
                        color: palette.textSecondary,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _EntityTableHeader extends StatelessWidget {
  const _EntityTableHeader({
    required this.entityTitle,
    required this.sortColumn,
    required this.sortAscending,
    required this.showActionColumn,
    required this.isCompact,
    required this.palette,
    required this.onToggleSort,
  });

  final String entityTitle;
  final TrafficSortColumn sortColumn;
  final bool sortAscending;
  final bool showActionColumn;
  final bool isCompact;
  final TrackerPalette palette;
  final ValueChanged<TrafficSortColumn> onToggleSort;

  Widget _sortableHeader(
    BuildContext context, {
    required String label,
    required TrafficSortColumn column,
    TextAlign align = TextAlign.end,
  }) {
    final active = sortColumn == column;
    final arrow = active ? (sortAscending ? ' ↑' : ' ↓') : '';
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => onToggleSort(column),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Text(
          '$label$arrow',
          textAlign: align,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppTextStyle.caption1
              .of(context, emphasized: active)
              .copyWith(
                color: active ? palette.textPrimary : palette.textSecondary,
              ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.appLocalizations;
    final headerStyle = AppTextStyle.caption1
        .of(context)
        .copyWith(color: palette.textSecondary);

    return Row(
      children: [
        SizedBox(width: 36, child: Text('#', style: headerStyle)),
        Expanded(
          flex: 5,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Text(entityTitle, style: headerStyle),
          ),
        ),
        if (!isCompact)
          Expanded(
            flex: 4,
            child: _sortableHeader(
              context,
              label: l10n.proxyTrafficShare,
              column: TrafficSortColumn.proxyShare,
              align: TextAlign.start,
            ),
          ),
        if (!isCompact)
          SizedBox(
            width: 108,
            child: _sortableHeader(
              context,
              label: l10n.download,
              column: TrafficSortColumn.download,
            ),
          ),
        if (!isCompact)
          SizedBox(
            width: 108,
            child: _sortableHeader(
              context,
              label: l10n.upload,
              column: TrafficSortColumn.upload,
            ),
          ),
        SizedBox(
          width: isCompact ? 96 : 116,
          child: _sortableHeader(
            context,
            label: l10n.total,
            column: TrafficSortColumn.total,
          ),
        ),
        if (showActionColumn)
          SizedBox(
            width: isCompact ? 112 : 142,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Text(
                l10n.actionsColumn,
                textAlign: TextAlign.end,
                style: headerStyle,
              ),
            ),
          ),
      ],
    );
  }
}

class _EntityTableRowWidget extends ConsumerWidget {
  const _EntityTableRowWidget({
    required this.rank,
    required this.row,
    required this.isCompact,
    required this.showActionColumn,
    required this.palette,
    required this.onAddDirect,
    required this.onAddCustom,
    required this.onRemoveRule,
    this.highlightSavedBytes = false,
  });

  final int rank;
  final TrafficEntityRow row;
  final bool isCompact;
  final bool showActionColumn;
  final TrackerPalette palette;
  final VoidCallback onAddDirect;
  final void Function({
    required String target,
    RuleAction? action,
    String? content,
  })
  onAddCustom;
  final VoidCallback onRemoveRule;
  final bool highlightSavedBytes;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.appLocalizations;
    final matched = row.matchedRule;
    final badgeLabel = matched == null
        ? null
        : matched.isDirect
        ? l10n.ruleAddedBadge
        : l10n.ruleAddedWithTarget(matched.primaryTarget);
    final sharePercent =
        '${(row.proxyShareOfTotalProxy * 100).toStringAsFixed(1)}%';

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 13),
      child: Row(
        children: [
          SizedBox(
            width: 36,
            child: Text(
              '$rank',
              style: AppTextStyle.footnote
                  .of(context)
                  .toTabular
                  .copyWith(color: palette.textSecondary),
            ),
          ),
          Expanded(
            flex: 5,
            child: Padding(
              padding: const EdgeInsetsDirectional.only(end: 12),
              child: Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 4,
                children: [
                  Text(
                    row.displayName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyle.subheadline
                        .of(context, emphasized: true)
                        .copyWith(color: palette.textPrimary),
                  ),
                  if (row.subtitle.isNotEmpty)
                    Text(
                      row.subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyle.footnote
                          .of(context)
                          .copyWith(color: palette.textSecondary),
                    ),
                  if (badgeLabel != null)
                    DecoratedBox(
                      decoration: ShapeDecoration(
                        color: palette.badgeFill,
                        shape: AppShape.sm,
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2,
                        ),
                        child: Text(
                          badgeLabel,
                          style: AppTextStyle.caption2
                              .of(context, emphasized: true)
                              .copyWith(color: palette.badgeText),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          if (!isCompact)
            Expanded(
              flex: 4,
              child: Padding(
                padding: const EdgeInsetsDirectional.only(end: 16),
                child: Row(
                  spacing: 10,
                  children: [
                    SizedBox(
                      width: 46,
                      child: Text(
                        sharePercent,
                        textAlign: TextAlign.end,
                        style: AppTextStyle.footnote
                            .of(context, emphasized: true)
                            .toTabular
                            .copyWith(color: palette.textPrimary),
                      ),
                    ),
                    Expanded(
                      child: ProxyShareProgressBar(
                        ratio: row.proxyShareOfTotalProxy,
                        palette: palette,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          if (!isCompact)
            SizedBox(
              width: 108,
              child: Text(
                formatBinaryBytes(row.slice.totalDownload),
                textAlign: TextAlign.end,
                style: AppTextStyle.footnote
                    .of(context)
                    .toTabular
                    .copyWith(color: palette.textSecondary),
              ),
            ),
          if (!isCompact)
            SizedBox(
              width: 108,
              child: Text(
                formatBinaryBytes(row.slice.totalUpload),
                textAlign: TextAlign.end,
                style: AppTextStyle.footnote
                    .of(context)
                    .toTabular
                    .copyWith(color: palette.textSecondary),
              ),
            ),
          SizedBox(
            width: isCompact ? 96 : 116,
            child: Text(
              formatBinaryBytes(
                highlightSavedBytes
                    ? row.savedDirectBytes
                    : row.slice.totalBytes,
              ),
              textAlign: TextAlign.end,
              style: AppTextStyle.subheadline
                  .of(context, emphasized: true)
                  .toTabular
                  .copyWith(
                    color: highlightSavedBytes
                        ? palette.donutProxy
                        : palette.textPrimary,
                  ),
            ),
          ),
          if (showActionColumn)
            SizedBox(
              width: isCompact ? 112 : 142,
              child: Align(
                alignment: AlignmentDirectional.centerEnd,
                child: _QuickRuleActionControl(
                  row: row,
                  palette: palette,
                  onAddDirect: onAddDirect,
                  onAddCustom: onAddCustom,
                  onRemoveRule: onRemoveRule,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _QuickRuleActionControl extends ConsumerWidget {
  const _QuickRuleActionControl({
    required this.row,
    required this.palette,
    required this.onAddDirect,
    required this.onAddCustom,
    required this.onRemoveRule,
  });

  final TrafficEntityRow row;
  final TrackerPalette palette;
  final VoidCallback onAddDirect;
  final void Function({
    required String target,
    RuleAction? action,
    String? content,
  })
  onAddCustom;
  final VoidCallback onRemoveRule;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.appLocalizations;
    if (!row.canCreateRule) {
      return Text(
        '—',
        style: AppTextStyle.footnote
            .of(context)
            .copyWith(color: palette.textSecondary),
      );
    }

    if (row.matchedRule != null) {
      return PressSurface(
        fill: Colors.transparent,
        shape: AppShape.full.copyWith(
          side: BorderSide(color: palette.subtleBorder),
        ),
        onPressed: onRemoveRule,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 4,
            children: [
              GlyphIcon(
                AppGlyphs.remove,
                size: 13,
                color: palette.textSecondary,
              ),
              Flexible(
                child: Text(
                  l10n.removeQuickRule,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyle.caption1
                      .of(context, emphasized: true)
                      .copyWith(color: palette.textSecondary),
                ),
              ),
            ],
          ),
        ),
      );
    }

    final targets = ref.watch(availableRuleTargetsProvider);
    final host = normalizeTrafficHost(row.displayName);
    final rootDomain = row.dimension == TrafficDimension.domain && !row.isIp
        ? extractRegistrableDomain(host)
        : host;

    final menuItems = <PopupMenuItem>[
      PopupMenuItem(
        glyph: AppGlyphs.target,
        label: l10n.quickRuleDirect,
        onPressed: onAddDirect,
      ),
      if (row.dimension == TrafficDimension.domain &&
          !row.isIp &&
          rootDomain.isNotEmpty &&
          rootDomain != host)
        PopupMenuItem(
          glyph: AppGlyphs.rules,
          label: '${l10n.quickRuleSuffix(rootDomain)} → DIRECT',
          onPressed: () => onAddCustom(
            target: RuleTarget.DIRECT.value,
            action: RuleAction.DOMAIN_SUFFIX,
            content: rootDomain,
          ),
        ),
      if (row.dimension == TrafficDimension.domain && !row.isIp)
        PopupMenuItem(
          glyph: AppGlyphs.locate,
          label: '${l10n.quickRuleExact(host)} → DIRECT',
          onPressed: () => onAddCustom(
            target: RuleTarget.DIRECT.value,
            action: RuleAction.DOMAIN,
            content: host,
          ),
        ),
      PopupMenuItem(
        glyph: AppGlyphs.block,
        label: l10n.quickRuleReject,
        onPressed: () => onAddCustom(target: RuleTarget.REJECT.value),
      ),
      for (final (idx, groupTarget)
          in targets
              .where(
                (t) =>
                    t != RuleTarget.DIRECT.value &&
                    t != RuleTarget.REJECT.value,
              )
              .take(8)
              .indexed)
        PopupMenuItem(
          section: idx == 0 ? const PopupMenuSection() : null,
          glyph: AppGlyphs.proxies,
          label: l10n.quickRuleTarget(groupTarget),
          onPressed: () => onAddCustom(target: groupTarget),
        ),
    ];

    return Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 4,
      children: [
        Flexible(
          child: PressSurface(
            fill: Colors.transparent,
            shape: AppShape.full.copyWith(
              side: BorderSide(color: palette.subtleBorder),
            ),
            onPressed: onAddDirect,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                spacing: 4,
                children: [
                  GlyphIcon(
                    AppGlyphs.add,
                    size: 13,
                    color: palette.textPrimary,
                  ),
                  Flexible(
                    child: Text(
                      l10n.addDirectRule,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyle.caption1
                          .of(context, emphasized: true)
                          .copyWith(color: palette.textPrimary),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        PopupAnchor(
          targetBuilder: (open) => Tooltip(
            message: l10n.addRule,
            child: PressSurface(
              fill: Colors.transparent,
              shape: AppShape.full.copyWith(
                side: BorderSide(color: palette.subtleBorder),
              ),
              onPressed: open,
              child: SizedBox(
                width: 26,
                height: 26,
                child: Center(
                  child: GlyphIcon(
                    AppGlyphs.caretDown,
                    size: 12,
                    color: palette.textSecondary,
                  ),
                ),
              ),
            ),
          ),
          popupBuilder: (_) => PopupMenu(items: menuItems),
        ),
      ],
    );
  }
}

class _CandidatesSection extends StatelessWidget {
  const _CandidatesSection({
    required this.palette,
    required this.snapshot,
    required this.isCompact,
    required this.onAddDirect,
    required this.onAddCustom,
    required this.onRemoveRule,
    required this.onAddTopBatch,
  });

  final TrackerPalette palette;
  final TrafficWindowSnapshot snapshot;
  final bool isCompact;
  final ValueChanged<TrafficEntityRow> onAddDirect;
  final void Function({
    required TrafficEntityRow row,
    required String target,
    RuleAction? action,
    String? content,
  })
  onAddCustom;
  final ValueChanged<TrafficEntityRow> onRemoveRule;
  final VoidCallback onAddTopBatch;

  @override
  Widget build(BuildContext context) {
    final l10n = context.appLocalizations;
    final candidates = snapshot.candidates;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 16,
      children: [
        _BentoSurface(
          color: palette.stoneCard,
          shadows: const [],
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 18),
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 16,
            runSpacing: 12,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                spacing: 10,
                children: [
                  GlyphIcon(
                    AppGlyphs.directCandidate,
                    size: 20,
                    color: palette.textPrimary,
                  ),
                  Flexible(
                    child: Text(
                      l10n.directCandidateHint,
                      style: AppTextStyle.subheadline
                          .of(context, emphasized: true)
                          .copyWith(color: palette.textPrimary),
                    ),
                  ),
                ],
              ),
              if (candidates.isNotEmpty)
                PressSurface(
                  fill: palette.inkPill,
                  shape: AppShape.full,
                  onPressed: onAddTopBatch,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 8,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      spacing: 6,
                      children: [
                        GlyphIcon(
                          AppGlyphs.add,
                          size: 14,
                          color: palette.onInkPill,
                        ),
                        Text(
                          l10n.addTopDirectRules,
                          style: AppTextStyle.footnote
                              .of(context, emphasized: true)
                              .copyWith(color: palette.onInkPill),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
        _BentoSurface(
          color: palette.whiteCard,
          shadows: palette.cardShadows,
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 16),
          child: candidates.isEmpty
              ? Padding(
                  padding: const EdgeInsets.symmetric(vertical: 48),
                  child: Center(
                    child: Text(
                      l10n.noTrafficRecords,
                      style: AppTextStyle.subheadline
                          .of(context)
                          .copyWith(color: palette.textSecondary),
                    ),
                  ),
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var i = 0; i < candidates.length && i < 100; i++) ...[
                      _EntityTableRowWidget(
                        rank: i + 1,
                        row: candidates[i],
                        isCompact: isCompact,
                        showActionColumn: true,
                        palette: palette,
                        onAddDirect: () => onAddDirect(candidates[i]),
                        onAddCustom:
                            ({
                              required String target,
                              RuleAction? action,
                              String? content,
                            }) => onAddCustom(
                              row: candidates[i],
                              target: target,
                              action: action,
                              content: content,
                            ),
                        onRemoveRule: () => onRemoveRule(candidates[i]),
                      ),
                      if (i < candidates.length - 1 && i < 99)
                        SizedBox(
                          height: 1,
                          child: ColoredBox(color: palette.divider),
                        ),
                    ],
                  ],
                ),
        ),
      ],
    );
  }
}

class _SavingsSection extends StatelessWidget {
  const _SavingsSection({
    required this.palette,
    required this.snapshot,
    required this.isWide,
    required this.isCompact,
    required this.onRemoveRule,
  });

  final TrackerPalette palette;
  final TrafficWindowSnapshot snapshot;
  final bool isWide;
  final bool isCompact;
  final ValueChanged<TrafficEntityRow> onRemoveRule;

  @override
  Widget build(BuildContext context) {
    final l10n = context.appLocalizations;
    final savedParts = formatBinaryBytesParts(snapshot.totalSavedBytes);
    final savingsRows = snapshot.savingsRows;

    final summaryCard = _BentoSurface(
      color: palette.whiteCard,
      shadows: palette.cardShadows,
      padding: const EdgeInsets.all(26),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        spacing: 10,
        children: [
          Text(
            l10n.savedProxyTraffic,
            style: AppTextStyle.subheadline
                .of(context, emphasized: true)
                .copyWith(color: palette.textPrimary),
          ),
          Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: savedParts.value,
                  style: AppTextStyle.display
                      .of(context, emphasized: true)
                      .toTabular
                      .copyWith(color: palette.donutProxy),
                ),
                TextSpan(
                  text: ' ${savedParts.unit}',
                  style: AppTextStyle.title3
                      .of(context)
                      .copyWith(color: palette.textSecondary),
                ),
              ],
            ),
          ),
          Text(
            l10n.activeDirectRulesCount('${snapshot.activeDirectRuleCount}'),
            style: AppTextStyle.footnote
                .of(context)
                .copyWith(color: palette.textSecondary),
          ),
        ],
      ),
    );

    final distCard = _TrafficDistributionCard(
      palette: palette,
      snapshot: snapshot,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 18,
      children: [
        if (isWide)
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 18,
              children: [
                Expanded(flex: 19, child: summaryCard),
                Expanded(flex: 10, child: distCard),
              ],
            ),
          )
        else ...[
          summaryCard,
          distCard,
        ],
        _BentoSurface(
          color: palette.whiteCard,
          shadows: palette.cardShadows,
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 16),
          child: savingsRows.isEmpty
              ? Padding(
                  padding: const EdgeInsets.symmetric(vertical: 48),
                  child: Center(
                    child: Text(
                      l10n.noTrafficRecords,
                      style: AppTextStyle.subheadline
                          .of(context)
                          .copyWith(color: palette.textSecondary),
                    ),
                  ),
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var i = 0; i < savingsRows.length; i++) ...[
                      _EntityTableRowWidget(
                        rank: i + 1,
                        row: savingsRows[i],
                        isCompact: isCompact,
                        showActionColumn: true,
                        palette: palette,
                        highlightSavedBytes: true,
                        onAddDirect: () {},
                        onAddCustom:
                            ({
                              required String target,
                              RuleAction? action,
                              String? content,
                            }) {},
                        onRemoveRule: () => onRemoveRule(savingsRows[i]),
                      ),
                      if (i < savingsRows.length - 1)
                        SizedBox(
                          height: 1,
                          child: ColoredBox(color: palette.divider),
                        ),
                    ],
                  ],
                ),
        ),
      ],
    );
  }
}
