import 'dart:math' as math;

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/views/dashboard/layout.dart';
import 'package:fl_clash/views/dashboard/style.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/widgets.dart';

import 'card.dart';

const _minSpeedScale = 8 * 1024.0;

const _chartBleed = 3.0;

enum TrafficDirection {
  upload,
  download;

  num of(Traffic traffic) => this == upload ? traffic.up : traffic.down;

  Glyph get glyph => this == upload ? AppGlyphs.arrowUp : AppGlyphs.arrowDown;

  Color colorOf(BuildContext context) => this == upload
      ? DashboardColors.of(context).series2
      : context.colorScheme.primary;

  Color glyphColorOf(BuildContext context) => this == upload
      ? context.colorScheme.onSurfaceVariant
      : context.colorScheme.primary;

  String labelOf(BuildContext context) => this == upload
      ? context.appLocalizations.upload
      : context.appLocalizations.download;
}

String _speedUnit(TrafficShow show) => '${show.unit}/s';

class _Figure extends StatelessWidget {
  const _Figure({
    required this.show,
    required this.unit,
    required this.style,
    required this.unitStyle,
  });

  final TrafficShow show;
  final String unit;
  final AppTextStyle style;
  final AppTextStyle unitStyle;

  @override
  Widget build(BuildContext context) {
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(
            text: show.value,
            style: DashboardText.figure(context, style),
          ),
          TextSpan(
            text: ' $unit',
            style: DashboardText.unit(context, unitStyle),
          ),
        ],
      ),
      maxLines: 1,
      overflow: TextOverflow.clip,
    );
  }
}

/// The zero line is the chart's bottom: a card lets the chart bleed past its
/// edge so idle traffic, or none sampled yet, leaves no line.
class _SpeedChart extends StatelessWidget {
  const _SpeedChart({required this.direction, required this.traffics});

  final TrafficDirection direction;
  final FixedList<Traffic> traffics;

  @override
  Widget build(BuildContext context) {
    return LineChart(
      values: [
        for (final traffic in traffics.list) direction.of(traffic).toDouble(),
      ],
      revision: traffics.revision,
      capacity: traffics.maxLength,
      minScale: _minSpeedScale,
      baselineRatio: 1,
      color: direction.colorOf(context),
    );
  }
}

/// Unified desktop throughput card: places download and upload side-by-side
/// with clean peak/cumulative figures above an inset dual-series pulse chart,
/// and links directly to the dedicated Traffic Tracker page.
class UnifiedThroughputCard extends ConsumerWidget {
  const UnifiedThroughputCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final density = DashboardDensityScope.of(context);
    final compact = density.isCompact;
    final colors = DashboardColors.of(context);
    final scheme = context.colorScheme;
    final l10n = context.appLocalizations;

    final traffics = ref.watch(trafficsProvider);
    final total = ref.watch(totalTrafficProvider);
    final latest = traffics.list.safeLast(const Traffic());

    final downPeak = traffics.list.fold<num>(
      0,
      (peak, item) => math.max(peak, item.down),
    );
    final upPeak = traffics.list.fold<num>(
      0,
      (peak, item) => math.max(peak, item.up),
    );

    final hasTrafficPage = ref.watch(
      currentNavigationItemsStateProvider.select(
        (state) => state.value.any((item) => item.label == PageLabel.traffic),
      ),
    );

    return DashboardCard(
      padding: dashboardCardPadding(density),
      semanticLabel: l10n.networkSpeed,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            spacing: 8,
            children: [
              GlyphIcon(
                AppGlyphs.speed,
                size: 18,
                color: scheme.onSurfaceVariant,
              ),
              Expanded(
                child: Text(
                  l10n.networkSpeed,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: DashboardText.cardTitle(context),
                ),
              ),
              if (hasTrafficPage)
                PressRegion(
                  onTap: () => ref
                      .read(currentPageLabelProvider.notifier)
                      .toPage(PageLabel.traffic),
                  shape: AppShape.full,
                  child: Container(
                    height: 26,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    decoration: BoxDecoration(
                      color: colors.tone,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: colors.subtleBorder),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      spacing: 5,
                      children: [
                        GlyphIcon(
                          AppGlyphs.trafficTracker,
                          size: 13.5,
                          color: scheme.primary,
                        ),
                        Text(
                          PageLabel.traffic.label,
                          maxLines: 1,
                          style: AppTextStyle.caption1
                              .of(context, emphasized: true)
                              .copyWith(color: scheme.onSurface),
                        ),
                        GlyphIcon(
                          AppGlyphs.chevronForward,
                          size: 13,
                          color: scheme.onSurfaceVariant,
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
          SizedBox(height: compact ? 8 : 12),
          IntrinsicHeight(
            child: Row(
              children: [
                Expanded(
                  child: _ThroughputChannelColumn(
                    direction: TrafficDirection.download,
                    currentBytes: latest.down,
                    peakBytes: downPeak,
                    totalBytes: total.down,
                    compact: compact,
                  ),
                ),
                Container(
                  width: 1,
                  margin: const EdgeInsets.symmetric(horizontal: 14),
                  color: colors.divider,
                ),
                Expanded(
                  child: _ThroughputChannelColumn(
                    direction: TrafficDirection.upload,
                    currentBytes: latest.up,
                    peakBytes: upPeak,
                    totalBytes: total.up,
                    compact: compact,
                  ),
                ),
              ],
            ),
          ),
          SizedBox(height: compact ? 8 : 12),
          Expanded(
            child: Container(
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                color: colors.tone,
                borderRadius: BorderRadius.circular(13),
                border: Border.all(color: colors.subtleBorder),
              ),
              padding: const EdgeInsets.fromLTRB(2, 8, 2, 0),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  RepaintBoundary(
                    child: _SpeedChart(
                      direction: TrafficDirection.upload,
                      traffics: traffics,
                    ),
                  ),
                  RepaintBoundary(
                    child: _SpeedChart(
                      direction: TrafficDirection.download,
                      traffics: traffics,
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
}

class _ThroughputChannelColumn extends StatelessWidget {
  const _ThroughputChannelColumn({
    required this.direction,
    required this.currentBytes,
    required this.peakBytes,
    required this.totalBytes,
    required this.compact,
  });

  final TrafficDirection direction;
  final num currentBytes;
  final num peakBytes;
  final num totalBytes;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final l10n = context.appLocalizations;
    final colors = DashboardColors.of(context);
    final isDown = direction == TrafficDirection.download;
    final dotColor = isDown ? colors.emeraldPill : colors.series2;
    final show = currentBytes.traffic;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          spacing: 5,
          children: [
            Container(
              width: 7,
              height: 7,
              decoration: BoxDecoration(
                color: dotColor,
                shape: BoxShape.circle,
              ),
            ),
            Text(
              direction.labelOf(context),
              maxLines: 1,
              style: AppTextStyle.caption1
                  .of(context, emphasized: true)
                  .copyWith(color: context.colorScheme.onSurfaceVariant),
            ),
            const Spacer(),
            Flexible(
              child: Text(
                l10n.trafficPeak('${dashboardTraffic(peakBytes)}/s'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: DashboardText.label(context),
              ),
            ),
          ],
        ),
        SizedBox(height: compact ? 3 : 5),
        _Figure(
          show: show,
          unit: _speedUnit(show),
          style: compact ? AppTextStyle.title2 : AppTextStyle.title1,
          unitStyle: AppTextStyle.footnote,
        ),
        const SizedBox(height: 2),
        Text(
          l10n.trafficTotal(dashboardTraffic(totalBytes)),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: DashboardText.label(context),
        ),
      ],
    );
  }
}

/// The upload or the download on its own desktop card.
class SpeedCard extends ConsumerWidget {
  const SpeedCard({super.key, required this.direction});

  final TrafficDirection direction;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final density = DashboardDensityScope.of(context);
    final compact = density.isCompact;
    final scale = DashboardDensityScope.scaleOf(context);
    final padding = dashboardCardPadding(density);
    final appLocalizations = context.appLocalizations;
    final traffics = ref.watch(trafficsProvider);
    final total = ref.watch(
      totalTrafficProvider.select((state) => direction.of(state)),
    );
    final current = direction.of(traffics.list.safeLast(const Traffic()));
    final peak = traffics.list.fold<num>(
      0,
      (peak, traffic) => math.max(peak, direction.of(traffic)),
    );
    final speed = current.traffic;
    return DashboardCard(
      padding: EdgeInsets.zero,
      semanticLabel: direction.labelOf(context),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          Positioned(
            left: -_chartBleed,
            right: -_chartBleed,
            bottom: -_chartBleed,
            height: compact ? 62 : 88,
            child: RepaintBoundary(
              child: _SpeedChart(direction: direction, traffics: traffics),
            ),
          ),
          Padding(
            padding: padding,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  height: 24 * scale,
                  child: Row(
                    spacing: 8,
                    children: [
                      GlyphIcon(
                        direction.glyph,
                        size: 18,
                        color: direction.glyphColorOf(context),
                      ),
                      Text(
                        direction.labelOf(context),
                        maxLines: 1,
                        style: DashboardText.cardTitle(context),
                      ),
                      Expanded(
                        child: Text(
                          appLocalizations.trafficPeak(
                            '${dashboardTraffic(peak)}/s',
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.end,
                          style: DashboardText.label(context),
                        ),
                      ),
                    ],
                  ),
                ),
                SizedBox(height: compact ? 6 : 10),
                _Figure(
                  show: speed,
                  unit: _speedUnit(speed),
                  style: compact
                      ? AppTextStyle.largeTitle
                      : AppTextStyle.display,
                  unitStyle: AppTextStyle.subheadline,
                ),
                const SizedBox(height: 2),
                Text(
                  appLocalizations.trafficTotal(dashboardTraffic(total)),
                  maxLines: 1,
                  style: DashboardText.label(context),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The phone's single card: both directions side by side.
class NetworkSpeedCard extends ConsumerWidget {
  const NetworkSpeedCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final traffics = ref.watch(trafficsProvider);
    final total = ref.watch(totalTrafficProvider);
    final latest = traffics.list.safeLast(const Traffic());
    return DashboardCard(
      semanticLabel: context.appLocalizations.networkSpeed,
      child: Column(
        children: [
          DashboardCardHeader(
            glyph: AppGlyphs.speed,
            title: context.appLocalizations.networkSpeed,
          ),
          const SizedBox(height: 12),
          Row(
            spacing: 10,
            children: [
              for (final direction in TrafficDirection.values)
                Expanded(
                  child: _SpeedTile(
                    direction: direction,
                    speed: direction.of(latest),
                    total: direction.of(total),
                    traffics: traffics,
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// The chart has its own strip below the numbers, even at large text scales.
class _SpeedTile extends StatelessWidget {
  const _SpeedTile({
    required this.direction,
    required this.speed,
    required this.total,
    required this.traffics,
  });

  final TrafficDirection direction;
  final num speed;
  final num total;
  final FixedList<Traffic> traffics;

  static const _aspectRatio = 1.45;
  static const _titleGap = 4.0;
  static const _bleed = 2.0;

  @override
  Widget build(BuildContext context) {
    final color = direction.glyphColorOf(context);
    final show = speed.traffic;
    return LayoutBuilder(
      builder: (context, constraints) {
        final chartHeight = math.max(28.0, constraints.maxWidth * 0.17);
        return Container(
          constraints: BoxConstraints(
            minHeight: constraints.maxWidth / _aspectRatio,
          ),
          clipBehavior: Clip.antiAlias,
          decoration: ShapeDecoration(
            color: DashboardColors.of(context).tone,
            shape: AppShape.all(DashboardCorner.mobileBlock),
          ),
          child: Stack(
            children: [
              Positioned(
                left: -_bleed,
                right: -_bleed,
                height: chartHeight + _bleed,
                bottom: -_bleed,
                child: RepaintBoundary(
                  child: _SpeedChart(direction: direction, traffics: traffics),
                ),
              ),
              Padding(
                padding: EdgeInsets.fromLTRB(16, 14, 16, chartHeight + 4),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      spacing: 4,
                      children: [
                        GlyphIcon(direction.glyph, size: 16, color: color),
                        Flexible(
                          child: Text(
                            direction.labelOf(context),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTextStyle.footnote
                                .of(context, emphasized: true)
                                .copyWith(
                                  color: context.colorScheme.onSurfaceVariant,
                                ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: _titleGap),
                    _Figure(
                      show: show,
                      unit: _speedUnit(show),
                      style: AppTextStyle.title1,
                      unitStyle: AppTextStyle.footnote,
                    ),
                    Text(
                      context.appLocalizations.trafficTotal(
                        dashboardTraffic(total),
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: DashboardText.label(context),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
