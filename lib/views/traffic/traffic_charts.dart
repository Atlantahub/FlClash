import 'dart:math' as math;

import 'package:fl_clash/models/traffic_tracker.dart';
import 'package:fl_clash/ui/ui.dart';
import 'package:flutter/widgets.dart';
import 'package:intl/intl.dart' show NumberFormat;

@immutable
class TrackerPalette {
  const TrackerPalette({
    required this.canvas,
    required this.whiteCard,
    required this.stoneCard,
    required this.pillWell,
    required this.headerPillBar,
    required this.emeraldPill,
    required this.onEmeraldPill,
    required this.inkPill,
    required this.onInkPill,
    required this.barTrack,
    required this.barProxy,
    required this.barDirect,
    required this.donutProxy,
    required this.donutDirect,
    required this.progressTrack,
    required this.badgeFill,
    required this.badgeText,
    required this.subtleBorder,
    required this.divider,
    required this.textPrimary,
    required this.textSecondary,
    required this.cardShadows,
  });

  factory TrackerPalette.of(BuildContext context) {
    final scheme = context.colorScheme;
    final dark = scheme.brightness == Brightness.dark;
    return TrackerPalette(
      canvas: dark ? const Color(0xFF111210) : const Color(0xFFF2F2EE),
      whiteCard: dark ? const Color(0xFF1B1D1A) : const Color(0xFFFFFFFF),
      stoneCard: dark ? const Color(0xFF232622) : const Color(0xFFE7E7E2),
      pillWell: dark ? const Color(0xFF252824) : const Color(0xFFF0F0EC),
      headerPillBar: dark ? const Color(0xFF1B1D1A) : const Color(0xFFFFFFFF),
      emeraldPill: const Color(0xFF65CF74),
      onEmeraldPill: const Color(0xFF102413),
      inkPill: dark ? const Color(0xFFF2F3F0) : const Color(0xFF18181B),
      onInkPill: dark ? const Color(0xFF141514) : const Color(0xFFFFFFFF),
      barTrack: dark ? const Color(0xFF262925) : const Color(0xFFECECE7),
      barProxy: dark ? const Color(0xFFF2F3F0) : const Color(0xFF141514),
      barDirect: dark ? const Color(0xFF6E726C) : const Color(0xFFA3A5A0),
      donutProxy: const Color(0xFF5CC96E),
      donutDirect: dark ? const Color(0xFF5E625D) : const Color(0xFF8B8E93),
      progressTrack: dark ? const Color(0xFF2A2D28) : const Color(0xFFECECE7),
      badgeFill: dark ? const Color(0xFF2A2D29) : const Color(0xFFECECE7),
      badgeText: dark ? const Color(0xFFB5B9B2) : const Color(0xFF666863),
      subtleBorder: scheme.onSurface.withValues(alpha: dark ? 0.18 : 0.14),
      divider: scheme.onSurface.withValues(alpha: dark ? 0.08 : 0.06),
      textPrimary: scheme.onSurface,
      textSecondary: scheme.onSurfaceVariant,
      cardShadows: dark
          ? const [
              BoxShadow(
                color: Color(0x55000000),
                offset: Offset(0, 6),
                blurRadius: 18,
                spreadRadius: -4,
              ),
            ]
          : const [
              BoxShadow(
                color: Color(0x08000000),
                offset: Offset(0, 2),
                blurRadius: 10,
              ),
              BoxShadow(
                color: Color(0x0A000000),
                offset: Offset(0, 10),
                blurRadius: 24,
                spreadRadius: -6,
              ),
            ],
    );
  }

  final Color canvas;
  final Color whiteCard;
  final Color stoneCard;
  final Color pillWell;
  final Color headerPillBar;
  final Color emeraldPill;
  final Color onEmeraldPill;
  final Color inkPill;
  final Color onInkPill;
  final Color barTrack;
  final Color barProxy;
  final Color barDirect;
  final Color donutProxy;
  final Color donutDirect;
  final Color progressTrack;
  final Color badgeFill;
  final Color badgeText;
  final Color subtleBorder;
  final Color divider;
  final Color textPrimary;
  final Color textSecondary;
  final List<BoxShadow> cardShadows;
}

final _sampleNumberFormat = NumberFormat.decimalPattern('en');

String formatSampleCount(int count) => _sampleNumberFormat.format(count);

({String value, String unit}) formatBinaryBytesParts(
  num bytes, {
  int decimals = 2,
}) {
  final safe = math.max<num>(0, bytes).toDouble();
  if (safe < 1024) {
    return (value: safe.round().toString(), unit: 'B');
  }
  const units = ['KiB', 'MiB', 'GiB', 'TiB'];
  var value = safe / 1024.0;
  var unitIndex = 0;
  while (value >= 1024.0 && unitIndex < units.length - 1) {
    value /= 1024.0;
    unitIndex++;
  }
  return (value: value.toStringAsFixed(decimals), unit: units[unitIndex]);
}

String formatBinaryBytes(num bytes, {int decimals = 2}) {
  final parts = formatBinaryBytesParts(bytes, decimals: decimals);
  return '${parts.value} ${parts.unit}';
}

String formatAxisBinaryBytes(double bytes) {
  if (bytes <= 0) {
    return '0 B';
  }
  final parts = formatBinaryBytesParts(bytes, decimals: 0);
  return '${parts.value} ${parts.unit}';
}

String _pad2(int n) => n.toString().padLeft(2, '0');

String formatMonthDayTime(DateTime dt) =>
    '${_pad2(dt.month)}-${_pad2(dt.day)} ${_pad2(dt.hour)}:${_pad2(dt.minute)}';

String formatHourMinute(DateTime dt) => '${_pad2(dt.hour)}:${_pad2(dt.minute)}';

String formatMonthDay(DateTime dt) => '${_pad2(dt.month)}-${_pad2(dt.day)}';

String formatWindowSpanLabel(DateTime start, DateTime end) {
  return '${formatMonthDayTime(start)} – ${formatMonthDayTime(end)}';
}

double _niceAxisCeiling(int maxBytes) {
  if (maxBytes <= 0) {
    return 4 * 1024 * 1024.0;
  }
  const mib = 1024.0 * 1024.0;
  const gib = 1024.0 * mib;
  if (maxBytes < mib) {
    final kib = (maxBytes / 1024.0 / 4.0).ceil();
    final stepKib = math.max(1, ((kib + 9) ~/ 10) * 10);
    return stepKib * 4.0 * 1024.0;
  }
  if (maxBytes < 4 * gib) {
    final rawStepMib = (maxBytes / mib / 4.0).ceil();
    final stepMib = rawStepMib <= 10
        ? math.max(1, ((rawStepMib + 1) ~/ 2) * 2)
        : ((rawStepMib + 9) ~/ 10) * 10;
    return stepMib * 4.0 * mib;
  }
  final rawStepMib = (maxBytes / mib / 4.0).ceil();
  final stepMib = ((rawStepMib + 63) ~/ 64) * 64;
  return stepMib * 4.0 * mib;
}

class TrafficSlotBarChart extends StatefulWidget {
  const TrafficSlotBarChart({
    super.key,
    required this.bars,
    required this.range,
    this.onHoverSlot,
  });

  final List<TrafficBarSlot> bars;
  final TrafficTimeRange range;
  final ValueChanged<TrafficBarSlot?>? onHoverSlot;

  @override
  State<TrafficSlotBarChart> createState() => _TrafficSlotBarChartState();
}

class _TrafficSlotBarChartState extends State<TrafficSlotBarChart> {
  int? _hoveredIndex;

  void _updateHover(Offset localPosition, double plotLeft, double plotWidth) {
    final count = widget.bars.length;
    if (count == 0 || plotWidth <= 0) {
      return;
    }
    final dx = localPosition.dx - plotLeft;
    if (dx < 0 || dx > plotWidth) {
      _clearHover();
      return;
    }
    final index = ((dx / plotWidth) * count).floor().clamp(0, count - 1);
    if (_hoveredIndex != index) {
      setState(() => _hoveredIndex = index);
      widget.onHoverSlot?.call(widget.bars[index]);
    }
  }

  void _clearHover() {
    if (_hoveredIndex != null) {
      setState(() => _hoveredIndex = null);
      widget.onHoverSlot?.call(null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = TrackerPalette.of(context);
    final labelStyle = AppTextStyle.caption2
        .of(context)
        .toTabular
        .copyWith(color: palette.textSecondary);
    var maxBarBytes = 0;
    for (final slot in widget.bars) {
      if (slot.slice.totalBytes > maxBarBytes) {
        maxBarBytes = slot.slice.totalBytes;
      }
    }
    final ceiling = _niceAxisCeiling(maxBarBytes);

    return LayoutBuilder(
      builder: (context, constraints) {
        const yAxisWidth = 58.0;
        const xAxisHeight = 24.0;
        const topPad = 6.0;
        const plotLeft = yAxisWidth + 10.0;
        final plotWidth = math.max(0.0, constraints.maxWidth - plotLeft);
        return MouseRegion(
          onHover: (event) =>
              _updateHover(event.localPosition, plotLeft, plotWidth),
          onExit: (_) => _clearHover(),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapDown: (details) =>
                _updateHover(details.localPosition, plotLeft, plotWidth),
            child: CustomPaint(
              size: Size(constraints.maxWidth, constraints.maxHeight),
              painter: _SlotBarChartPainter(
                bars: widget.bars,
                range: widget.range,
                ceiling: ceiling,
                hoveredIndex: _hoveredIndex,
                palette: palette,
                labelStyle: labelStyle,
                yAxisWidth: yAxisWidth,
                plotLeft: plotLeft,
                xAxisHeight: xAxisHeight,
                topPad: topPad,
              ),
            ),
          ),
        );
      },
    );
  }
}

class _SlotBarChartPainter extends CustomPainter {
  const _SlotBarChartPainter({
    required this.bars,
    required this.range,
    required this.ceiling,
    required this.hoveredIndex,
    required this.palette,
    required this.labelStyle,
    required this.yAxisWidth,
    required this.plotLeft,
    required this.xAxisHeight,
    required this.topPad,
  });

  final List<TrafficBarSlot> bars;
  final TrafficTimeRange range;
  final double ceiling;
  final int? hoveredIndex;
  final TrackerPalette palette;
  final TextStyle labelStyle;
  final double yAxisWidth;
  final double plotLeft;
  final double xAxisHeight;
  final double topPad;

  String _formatXLabel(DateTime time) {
    return switch (range) {
      TrafficTimeRange.hour1 ||
      TrafficTimeRange.hours24 => formatHourMinute(time),
      TrafficTimeRange.days3 ||
      TrafficTimeRange.days7 ||
      TrafficTimeRange.days30 => formatMonthDay(time),
    };
  }

  int _labelStride(int count) {
    if (count <= 8) return 1;
    if (count <= 14) return 2;
    if (count <= 24) return 2;
    return 5;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final plotHeight = math.max(1.0, size.height - topPad - xAxisHeight);
    final plotBottom = topPad + plotHeight;
    final plotWidth = math.max(0.0, size.width - plotLeft);

    for (var step = 0; step <= 4; step++) {
      final ratio = step / 4.0;
      final value = ceiling * (1.0 - ratio);
      final y = topPad + plotHeight * ratio;
      final tp = TextPainter(
        text: TextSpan(text: formatAxisBinaryBytes(value), style: labelStyle),
        textDirection: TextDirection.ltr,
        maxLines: 1,
      )..layout(maxWidth: yAxisWidth);
      tp.paint(canvas, Offset(yAxisWidth - tp.width, y - tp.height / 2));
    }

    final count = bars.length;
    if (count == 0 || plotWidth <= 0) {
      return;
    }

    final slotStride = plotWidth / count;
    final barWidth = (slotStride * 0.62).clamp(6.0, 22.0);
    final radius = Radius.circular(barWidth * 0.38);

    final trackPaint = Paint()..color = palette.barTrack;
    final hoverTrackPaint = Paint()
      ..color = Color.alphaBlend(
        palette.emeraldPill.withValues(alpha: 0.22),
        palette.barTrack,
      );
    final proxyPaint = Paint()..color = palette.barProxy;
    final directPaint = Paint()..color = palette.barDirect;

    final stride = _labelStride(count);

    for (var i = 0; i < count; i++) {
      final slot = bars[i];
      final centerX = plotLeft + slotStride * (i + 0.5);
      final left = centerX - barWidth / 2;
      final trackRect = Rect.fromLTWH(left, topPad, barWidth, plotHeight);
      final trackShape = RSuperellipse.fromRectAndRadius(trackRect, radius);

      canvas.drawRSuperellipse(
        trackShape,
        hoveredIndex == i ? hoverTrackPaint : trackPaint,
      );

      final proxyBytes = slot.slice.proxyTotal;
      final directBytes = slot.slice.directTotal;
      if (proxyBytes > 0 || directBytes > 0) {
        final proxyHeight = proxyBytes > 0
            ? math.max(3.5, (proxyBytes / ceiling).clamp(0.0, 1.0) * plotHeight)
            : 0.0;
        final remainingHeight = math.max(0.0, plotHeight - proxyHeight);
        final directHeight = directBytes > 0 && remainingHeight > 2.0
            ? math.max(
                3.0,
                math.min(
                  remainingHeight,
                  (directBytes / ceiling).clamp(0.0, 1.0) * plotHeight,
                ),
              )
            : 0.0;

        canvas.save();
        canvas.clipRSuperellipse(trackShape);

        if (proxyHeight > 0) {
          final proxyRect = Rect.fromLTWH(
            left,
            plotBottom - proxyHeight,
            barWidth,
            proxyHeight,
          );
          canvas.drawRSuperellipse(
            RSuperellipse.fromRectAndRadius(proxyRect, radius),
            proxyPaint,
          );
        }

        if (directHeight > 0) {
          final gap = proxyHeight > 0 ? 1.5 : 0.0;
          final directBottom = plotBottom - proxyHeight - gap;
          final actualDirectHeight = math.min(
            directHeight,
            directBottom - topPad,
          );
          if (actualDirectHeight > 1.0) {
            final directRect = Rect.fromLTWH(
              left,
              directBottom - actualDirectHeight,
              barWidth,
              actualDirectHeight,
            );
            canvas.drawRSuperellipse(
              RSuperellipse.fromRectAndRadius(directRect, radius),
              directPaint,
            );
          }
        }

        canvas.restore();
      }

      if (i % stride == 0) {
        final xText = _formatXLabel(slot.start);
        final tp = TextPainter(
          text: TextSpan(text: xText, style: labelStyle),
          textDirection: TextDirection.ltr,
          maxLines: 1,
        )..layout();
        final dx = (centerX - tp.width / 2)
            .clamp(plotLeft, math.max(plotLeft, size.width - tp.width))
            .toDouble();
        tp.paint(canvas, Offset(dx, plotBottom + 8));
      }
    }
  }

  @override
  bool shouldRepaint(covariant _SlotBarChartPainter oldDelegate) {
    return oldDelegate.bars != bars ||
        oldDelegate.range != range ||
        oldDelegate.ceiling != ceiling ||
        oldDelegate.hoveredIndex != hoveredIndex ||
        oldDelegate.palette != palette;
  }
}

class TrafficDistributionDonut extends StatelessWidget {
  const TrafficDistributionDonut({
    super.key,
    required this.proxyRatio,
    required this.hasTraffic,
    required this.centerLabel,
    required this.diameter,
  });

  final double proxyRatio;
  final bool hasTraffic;
  final String centerLabel;
  final double diameter;

  @override
  Widget build(BuildContext context) {
    final palette = TrackerPalette.of(context);
    final percentText = '${(proxyRatio * 100).toStringAsFixed(1)}%';
    return SizedBox(
      width: diameter,
      height: diameter,
      child: Stack(
        alignment: Alignment.center,
        children: [
          CustomPaint(
            size: Size.square(diameter),
            painter: _DonutPainter(
              proxyRatio: proxyRatio,
              hasTraffic: hasTraffic,
              proxyColor: palette.donutProxy,
              directColor: palette.donutDirect,
              emptyTrackColor: palette.barTrack,
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  percentText,
                  maxLines: 1,
                  style: AppTextStyle.title1
                      .of(context, emphasized: true)
                      .toTabular
                      .copyWith(color: palette.textPrimary),
                ),
                const SizedBox(height: 2),
                Text(
                  centerLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyle.footnote
                      .of(context)
                      .copyWith(color: palette.textSecondary),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _DonutPainter extends CustomPainter {
  const _DonutPainter({
    required this.proxyRatio,
    required this.hasTraffic,
    required this.proxyColor,
    required this.directColor,
    required this.emptyTrackColor,
  });

  final double proxyRatio;
  final bool hasTraffic;
  final Color proxyColor;
  final Color directColor;
  final Color emptyTrackColor;

  @override
  void paint(Canvas canvas, Size size) {
    const strokeWidth = 15.0;
    final center = size.center(Offset.zero);
    final radius = (size.shortestSide - strokeWidth) / 2;
    final rect = Rect.fromCircle(center: center, radius: radius);

    if (!hasTraffic) {
      final trackPaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth
        ..color = emptyTrackColor;
      canvas.drawCircle(center, radius, trackPaint);
      return;
    }

    final clamped = proxyRatio.clamp(0.0, 1.0);
    if (clamped >= 0.999) {
      final paint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth
        ..color = proxyColor;
      canvas.drawCircle(center, radius, paint);
      return;
    }
    if (clamped <= 0.001) {
      final paint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth
        ..color = directColor;
      canvas.drawCircle(center, radius, paint);
      return;
    }

    const gapRadians = 0.038;
    const startAngle = -math.pi * 0.36;
    final proxySweep = math.max(0.02, 2 * math.pi * clamped - gapRadians);
    final directSweep = math.max(
      0.02,
      2 * math.pi * (1.0 - clamped) - gapRadians,
    );

    final proxyPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.butt
      ..color = proxyColor;
    final directPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.butt
      ..color = directColor;

    canvas.drawArc(rect, startAngle, proxySweep, false, proxyPaint);
    canvas.drawArc(
      rect,
      startAngle + proxySweep + gapRadians,
      directSweep,
      false,
      directPaint,
    );
  }

  @override
  bool shouldRepaint(covariant _DonutPainter oldDelegate) {
    return oldDelegate.proxyRatio != proxyRatio ||
        oldDelegate.hasTraffic != hasTraffic ||
        oldDelegate.proxyColor != proxyColor ||
        oldDelegate.directColor != directColor;
  }
}

class ProxyShareProgressBar extends StatelessWidget {
  const ProxyShareProgressBar({
    super.key,
    required this.ratio,
    required this.palette,
  });

  final double ratio;
  final TrackerPalette palette;

  @override
  Widget build(BuildContext context) {
    final clamped = ratio.clamp(0.0, 1.0);
    return SizedBox(
      height: 8,
      child: DecoratedBox(
        decoration: ShapeDecoration(
          color: palette.progressTrack,
          shape: AppShape.full,
        ),
        child: LayoutBuilder(
          builder: (_, constraints) {
            final fillWidth = clamped <= 0
                ? 0.0
                : math.max(4.0, constraints.maxWidth * clamped);
            return Align(
              alignment: AlignmentDirectional.centerStart,
              child: SizedBox(
                width: fillWidth,
                height: 8,
                child: DecoratedBox(
                  decoration: ShapeDecoration(
                    color: palette.donutProxy,
                    shape: AppShape.full,
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
