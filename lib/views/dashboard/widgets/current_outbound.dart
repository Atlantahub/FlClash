import 'dart:math' as math;

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/common/service_probe.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/features/features.dart';
import 'package:fl_clash/features/ip_quality/labels.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/ip_quality.dart';
import 'package:fl_clash/providers/outbound_ip.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/providers/routed_probe.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/views/dashboard/layout.dart';
import 'package:fl_clash/views/dashboard/style.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:prism_ui/shapes/shapes.dart';

import 'card.dart';
import 'intranet_ip.dart' show copyToClipboard;

const _builtinOutbounds = {'DIRECT', 'REJECT', 'REJECT-DROP', 'PASS'};

bool isBuiltinOutbound(String name) => _builtinOutbounds.contains(name);

const _ipMask = '*****';

/// Desktop integrated console card: combines outbound exit telemetry, modern
/// power action pill, and the three network takeover switches (System Proxy,
/// Virtual NIC / TUN, and LAN Proxy with copyable intranet IP) into one
/// cohesive ergonomic control surface.
class ModernOutboundConsoleCard extends ConsumerStatefulWidget {
  const ModernOutboundConsoleCard({super.key, required this.platform});

  final SupportPlatform platform;

  @override
  ConsumerState<ModernOutboundConsoleCard> createState() =>
      _ModernOutboundConsoleCardState();
}

class _ModernOutboundConsoleCardState
    extends ConsumerState<ModernOutboundConsoleCard> {
  late final OutboundIpProbe _probe;

  @override
  void initState() {
    super.initState();
    _probe = ref.read(outboundIpProbeProvider.notifier)..watch(routedOutbound);
  }

  @override
  void dispose() {
    _probe.unwatch(routedOutbound);
    super.dispose();
  }

  void _refresh(String? ip) {
    _probe.refresh(const [routedOutbound]);
    if (ip != null && ref.read(ipQualityProvider(ip)).hasError) {
      ref.invalidate(ipQualityProvider(ip));
    }
  }

  void _toggleHideIp() {
    ref
        .read(appSettingProvider.notifier)
        .update((state) => state.copyWith(hideIp: !state.hideIp));
  }

  @override
  Widget build(BuildContext context) {
    final density = DashboardDensityScope.of(context);
    final compact = density.isCompact;
    final colors = DashboardColors.of(context);
    final colorScheme = context.colorScheme;
    final appLocalizations = context.appLocalizations;

    final hasProfile = ref.watch(
      profilesProvider.select((state) => state.isNotEmpty),
    );
    final isStart = ref.watch(isStartProvider);
    final suspended = isStart && ref.watch(suspendProvider);
    final hideIp = ref.watch(
      appSettingProvider.select((state) => state.hideIp),
    );
    final rootAccess =
        rsFeature && (ref.watch(rootAccessProvider).value ?? false);

    final entry = ref.watch(
      outboundIpProbeProvider.select((state) => state.entryOf(routedOutbound)),
    );
    final ipInfo = entry.value;
    final phase = entry.phase;
    final failed = phase == ProbePhase.failed && ipInfo == null;
    final qualityState = ipInfo == null
        ? null
        : ref.watch(ipQualityProvider(ipInfo.ip));
    final quality = qualityState?.value;
    final qualityLoading =
        qualityState != null && quality == null && qualityState.isLoading;
    final loading = ipInfo == null ? !failed : qualityLoading;

    final (chipLabel, chipTone) = suspended
        ? (appLocalizations.suspended, DashboardChipTone.warn)
        : isStart
        ? (appLocalizations.running, DashboardChipTone.ok)
        : (appLocalizations.notRunning, DashboardChipTone.idle);

    final organization = switch (quality) {
      IpQuality(organization: final name?) when name.isNotEmpty => name,
      IpQuality(asn: final asn?) => 'AS$asn',
      _ => null,
    };

    final supportsDesktopTakeover = DashboardWidget.networkTakeover.platforms
        .contains(widget.platform);

    final toggleSize = compact ? 54.0 : 62.0;

    return DashboardCard(
      padding: EdgeInsets.zero,
      semanticLabel: rootAccess
          ? '${appLocalizations.status} ${appLocalizations.root}'
          : appLocalizations.status,
      side: rootAccess
          ? BorderSide(
              color: colors.emeraldPill.withValues(alpha: 0.65),
              width: 1.2,
            )
          : BorderSide.none,
      child: Stack(
        children: [
          Positioned.fill(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(dashboardCardRadius(density)),
              child: IgnorePointer(
                child: Align(
                  alignment: const AlignmentDirectional(0.92, -0.58),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 360),
                    curve: Curves.easeOutCubic,
                    width: compact ? 156 : 186,
                    height: compact ? 156 : 186,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: RadialGradient(
                        colors: [
                          isStart
                              ? colorScheme.primary.withValues(alpha: 0.13)
                              : colors.tone.withValues(alpha: 0.55),
                          colors.card.withValues(alpha: 0),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          Padding(
            padding: dashboardCardPadding(density),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  spacing: 16,
                  children: [
                    Expanded(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Align(
                            alignment: AlignmentDirectional.centerStart,
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: AlignmentDirectional.centerStart,
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                spacing: 8,
                                children: [
                                  GlyphIcon(
                                    AppGlyphs.status,
                                    size: 18,
                                    color: colorScheme.onSurfaceVariant,
                                  ),
                                  Text(
                                    appLocalizations.status,
                                    maxLines: 1,
                                    style: DashboardText.cardTitle(context),
                                  ),
                                  DashboardChip(
                                    label: chipLabel,
                                    tone: chipTone,
                                    dot: isStart,
                                  ),
                                  if (isStart && !suspended)
                                    Container(
                                      height: 24,
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                      ),
                                      decoration: BoxDecoration(
                                        color: colors.tone,
                                        borderRadius: BorderRadius.circular(
                                          999,
                                        ),
                                      ),
                                      alignment: Alignment.center,
                                      child: const _CompactRunTimeText(),
                                    ),
                                  DashboardIconButton(
                                    glyph: hideIp
                                        ? AppGlyphs.eyeOff
                                        : AppGlyphs.eye,
                                    tooltip: appLocalizations.outboundIp,
                                    onPressed: _toggleHideIp,
                                  ),
                                ],
                              ),
                            ),
                          ),
                          SizedBox(height: compact ? 6 : 10),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.center,
                            spacing: 14,
                            children: [
                              _CountryBadge(
                                countryCode: ipInfo?.countryCode,
                                size: compact ? 42 : 46,
                                active: isStart,
                                checking:
                                    phase == ProbePhase.probing ||
                                    qualityLoading,
                                onRefresh: () => _refresh(ipInfo?.ip),
                              ),
                              Expanded(
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    _OutboundIpHeadline(
                                      info: ipInfo,
                                      failed: failed,
                                      active: isStart,
                                      compact: compact,
                                    ),
                                    const SizedBox(height: 5),
                                    _ExitMetaStrip(
                                      quality: quality,
                                      organization: organization,
                                      loading: loading,
                                      failed: failed,
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    Padding(
                      padding: EdgeInsetsDirectional.only(
                        end: compact ? 2 : 6,
                      ),
                      child: _StartToggle(
                        size: toggleSize,
                        enabled: hasProfile,
                        running: isStart,
                        suspended: suspended,
                      ),
                    ),
                  ],
                ),
                const Spacer(),
                if (supportsDesktopTakeover)
                  _DesktopTakeoverDock(compact: compact)
                else
                  _MobileVpnDock(compact: compact),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CompactRunTimeText extends ConsumerWidget {
  const _CompactRunTimeText();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Text(
      getTimeText(ref.watch(runTimeProvider)),
      maxLines: 1,
      style: AppTextStyle.caption1
          .of(context, emphasized: true)
          .toTabular
          .copyWith(color: context.colorScheme.onSurfaceVariant),
    );
  }
}

class _OutboundIpHeadline extends StatelessWidget {
  const _OutboundIpHeadline({
    required this.info,
    required this.failed,
    required this.active,
    required this.compact,
  });

  final IpInfo? info;
  final bool failed;
  final bool active;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.colorScheme;
    final appLocalizations = context.appLocalizations;
    final textRole = compact ? AppTextStyle.title2 : AppTextStyle.title1;
    final style = DashboardText.figure(
      context,
      textRole,
      color: active ? colorScheme.onSurface : colorScheme.onSurfaceVariant,
    ).copyWith(letterSpacing: -0.3);

    final current = info;
    if (current != null) {
      return Tooltip(
        message: appLocalizations.details(appLocalizations.outboundIp),
        child: FocusRing(
          shape: AppShape.xs,
          standsOff: true,
          child: PressRegion(
            onTap: () => showIpQualitySheet(context, ip: current.ip),
            shape: AppShape.xs,
            overlay: PressRegion.focusOverlay,
            child: _IpText(ip: current.ip, style: style),
          ),
        ),
      );
    }
    if (failed) {
      return Text(
        appLocalizations.serviceFailed,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: style.copyWith(color: colorScheme.error),
      );
    }
    return SkeletonText(width: 156, style: style);
  }
}

class _ExitMetaStrip extends StatelessWidget {
  const _ExitMetaStrip({
    required this.quality,
    required this.organization,
    required this.loading,
    required this.failed,
  });

  final IpQuality? quality;
  final String? organization;
  final bool loading;
  final bool failed;

  @override
  Widget build(BuildContext context) {
    final appLocalizations = context.appLocalizations;
    final colors = DashboardColors.of(context);
    if (failed) {
      return Text(
        appLocalizations.tapIconToRetry,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: DashboardText.label(context),
      );
    }
    final currentQuality = quality;
    if (currentQuality == null && loading) {
      return const Row(
        spacing: 6,
        children: [
          SkeletonPill(width: 48, height: 22),
          SkeletonPill(width: 72, height: 22),
          SkeletonPill(width: 120, height: 22),
        ],
      );
    }
    return Row(
      spacing: 6,
      children: [
        if (currentQuality != null) ...[
          DashboardChip(label: currentQuality.type.label(context)),
          DashboardChip(
            label:
                '${appLocalizations.ipQualityShort} ${currentQuality.level.label(context)}',
            tone: switch (currentQuality.level) {
              IpQualityLevel.good => DashboardChipTone.ok,
              IpQualityLevel.normal => DashboardChipTone.idle,
              IpQualityLevel.risky => DashboardChipTone.warn,
            },
          ),
        ] else
          DashboardChip(label: appLocalizations.ipTypeUnknown),
        if (organization case final org? when org.isNotEmpty)
          Flexible(
            child: Container(
              height: 24,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              decoration: BoxDecoration(
                color: colors.tone,
                borderRadius: BorderRadius.circular(999),
              ),
              alignment: AlignmentDirectional.centerStart,
              child: Text(
                org,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyle.caption1
                    .of(context, emphasized: true)
                    .copyWith(color: context.colorScheme.onSurfaceVariant),
              ),
            ),
          ),
      ],
    );
  }
}


class _DesktopTakeoverDock extends ConsumerWidget {
  const _DesktopTakeoverDock({required this.compact});

  final bool compact;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.appLocalizations;
    final systemProxy = ref.watch(
      networkSettingProvider.select((state) => state.systemProxy),
    );
    final tunEnable = ref.watch(
      patchClashConfigProvider.select((state) => state.tun.enable),
    );
    final allowLan = ref.watch(
      patchClashConfigProvider.select((state) => state.allowLan),
    );
    final port = ref.watch(
      patchClashConfigProvider.select((state) => state.mixedPort),
    );
    final localIp = ref.watch(localIpProvider);
    final lanAddress = localIp == null || localIp.isEmpty
        ? null
        : allowLan
        ? '$localIp:$port'
        : localIp;

    void setSystemProxy(bool next) => ref
        .read(networkSettingProvider.notifier)
        .update((state) => state.copyWith(systemProxy: next));

    void setTun(bool next) => ref
        .read(patchClashConfigProvider.notifier)
        .update((state) => state.copyWith.tun(enable: next));

    void setLan(bool next) => ref
        .read(patchClashConfigProvider.notifier)
        .update((state) => state.copyWith(allowLan: next));

    return Row(
      spacing: 10,
      children: [
        Expanded(
          child: _TakeoverCapsuleCell(
            glyph: AppGlyphs.shuffle,
            title: l10n.systemProxy,
            subtitle: systemProxy ? l10n.portValue(port) : l10n.disabled,
            value: systemProxy,
            compact: compact,
            onChanged: setSystemProxy,
          ),
        ),
        Expanded(
          child: _TakeoverCapsuleCell(
            glyph: AppGlyphs.vpn,
            title: l10n.tun,
            subtitle: tunEnable ? l10n.enabled : l10n.disabled,
            value: tunEnable,
            compact: compact,
            onChanged: setTun,
          ),
        ),
        Expanded(
          child: _TakeoverCapsuleCell(
            glyph: AppGlyphs.devices,
            title: l10n.allowLan,
            subtitle: lanAddress ?? (allowLan ? l10n.portValue(port) : l10n.disabled),
            value: allowLan,
            compact: compact,
            onChanged: setLan,
            trailingAction: lanAddress == null
                ? null
                : Tooltip(
                    message: '${l10n.copy} $lanAddress',
                    child: PressRegion(
                      onTap: () => copyToClipboard(context, lanAddress),
                      shape: AppShape.full,
                      child: Padding(
                        padding: const EdgeInsets.all(3),
                        child: GlyphIcon(
                          AppGlyphs.copy,
                          size: 13,
                          color: context.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ),
          ),
        ),
      ],
    );
  }
}

class _MobileVpnDock extends ConsumerWidget {
  const _MobileVpnDock({required this.compact});

  final bool compact;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.appLocalizations;
    final enable = ref.watch(vpnSettingProvider.select((state) => state.enable));
    void setVpn(bool next) => ref
        .read(vpnSettingProvider.notifier)
        .update((state) => state.copyWith(enable: next));
    return _TakeoverCapsuleCell(
      glyph: AppGlyphs.vpn,
      title: 'VPN',
      subtitle: enable ? l10n.enabled : l10n.disabled,
      value: enable,
      compact: compact,
      onChanged: setVpn,
    );
  }
}

class _TakeoverCapsuleCell extends StatelessWidget {
  const _TakeoverCapsuleCell({
    required this.glyph,
    required this.title,
    required this.subtitle,
    required this.value,
    required this.compact,
    required this.onChanged,
    this.trailingAction,
  });

  final Glyph glyph;
  final String title;
  final String subtitle;
  final bool value;
  final bool compact;
  final ValueChanged<bool> onChanged;
  final Widget? trailingAction;

  @override
  Widget build(BuildContext context) {
    final colors = DashboardColors.of(context);
    final scheme = context.colorScheme;
    final activeFill = Color.alphaBlend(
      colors.emeraldPill.withValues(alpha: 0.11),
      colors.tone,
    );
    final borderColor = value
        ? colors.emeraldPill.withValues(alpha: 0.42)
        : colors.subtleBorder;

    return Semantics(
      label: title,
      toggled: value,
      child: PressSurface(
        fill: value ? activeFill : colors.tone,
        shape: AppShape.all(14).copyWith(
          side: BorderSide(color: borderColor, width: 1),
        ),
        onPressed: () => onChanged(!value),
        childFills: true,
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: compact ? 10 : 12,
            vertical: compact ? 6 : 8,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                height: 24 * DashboardDensityScope.scaleOf(context),
                child: Row(
                  spacing: 6,
                  children: [
                    Container(
                      width: 22,
                      height: 22,
                      decoration: BoxDecoration(
                        color: value
                            ? colors.emeraldPill.withValues(alpha: 0.24)
                            : colors.card,
                        borderRadius: BorderRadius.circular(7),
                      ),
                      child: Center(
                        child: GlyphIcon(
                          glyph,
                          size: 13,
                          color: value
                              ? scheme.primary
                              : scheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                    Expanded(
                      child: Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyle.footnote.of(
                          context,
                          emphasized: true,
                        ),
                      ),
                    ),
                    Transform.scale(
                      scale: 0.78,
                      alignment: AlignmentDirectional.centerEnd,
                      child: DashboardSwitch(
                        value: value,
                        onChanged: onChanged,
                        semanticLabel: title,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 3),
              Row(
                spacing: 4,
                children: [
                  Expanded(
                    child: Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyle.caption1
                          .of(context)
                          .toTabular
                          .copyWith(color: scheme.onSurfaceVariant),
                    ),
                  ),
                  ?trailingAction,
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Standalone outbound status card (used on mobile / customizable card list),
/// updated to the clean modern rounded-square aesthetic without jagged cookies.
class CurrentOutboundCard extends ConsumerStatefulWidget {
  const CurrentOutboundCard({super.key});

  @override
  ConsumerState<CurrentOutboundCard> createState() =>
      _CurrentOutboundCardState();
}

class _CurrentOutboundCardState extends ConsumerState<CurrentOutboundCard> {
  late final OutboundIpProbe _probe;

  @override
  void initState() {
    super.initState();
    _probe = ref.read(outboundIpProbeProvider.notifier)..watch(routedOutbound);
  }

  @override
  void dispose() {
    _probe.unwatch(routedOutbound);
    super.dispose();
  }

  void _refresh(String? ip) {
    _probe.refresh(const [routedOutbound]);
    if (ip != null && ref.read(ipQualityProvider(ip)).hasError) {
      ref.invalidate(ipQualityProvider(ip));
    }
  }

  @override
  Widget build(BuildContext context) {
    final density = DashboardDensityScope.of(context);
    final hasProfile = ref.watch(
      profilesProvider.select((state) => state.isNotEmpty),
    );
    final isStart = ref.watch(isStartProvider);
    final suspended = isStart && ref.watch(suspendProvider);
    final rootAccess =
        rsFeature && (ref.watch(rootAccessProvider).value ?? false);
    final entry = ref.watch(
      outboundIpProbeProvider.select((state) => state.entryOf(routedOutbound)),
    );
    final ipInfo = entry.value;
    final phase = entry.phase;
    final failed = phase == ProbePhase.failed && ipInfo == null;
    final qualityState = ipInfo == null
        ? null
        : ref.watch(ipQualityProvider(ipInfo.ip));
    final quality = qualityState?.value;
    final qualityLoading =
        qualityState != null && quality == null && qualityState.isLoading;
    final loading = ipInfo == null ? !failed : qualityLoading;
    final metrics = _OutboundMetrics.of(density);
    final appLocalizations = context.appLocalizations;
    final (chipLabel, chipTone) = suspended
        ? (appLocalizations.suspended, DashboardChipTone.warn)
        : isStart
        ? (appLocalizations.running, DashboardChipTone.ok)
        : (appLocalizations.notRunning, DashboardChipTone.idle);

    return TweenAnimationBuilder<double>(
      tween: Tween(end: rootAccess ? 1 : 0),
      duration: context.motionDuration(commonDuration),
      builder: (context, root, child) => DashboardCard(
        padding: metrics.padding,
        semanticLabel: rootAccess
            ? '${appLocalizations.status} ${appLocalizations.root}'
            : appLocalizations.status,
        side: root == 0
            ? BorderSide.none
            : BorderSide(
                color: context.colorScheme.primary.withValues(alpha: root),
                width: 1.5,
              ),
        child: child!,
      ),
      child: Row(
        spacing: metrics.gap,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                DashboardCardHeader(
                  glyph: AppGlyphs.status,
                  title: appLocalizations.status,
                  leading: [
                    DashboardChip(
                      label: chipLabel,
                      tone: chipTone,
                      dot: isStart,
                    ),
                  ],
                ),
                SizedBox(height: metrics.ipTop),
                _ExitRow(
                  info: ipInfo,
                  failed: failed,
                  loading: loading,
                  checking: phase == ProbePhase.probing || qualityLoading,
                  onRefresh: () => _refresh(ipInfo?.ip),
                  quality: quality,
                  active: isStart,
                  metrics: metrics,
                  large: !density.isDesktop,
                ),
                if (density.isDesktop)
                  const Spacer()
                else
                  const SizedBox(height: 16),
                _Cells(
                  quality: quality,
                  loading: loading,
                  active: isStart && !suspended,
                  gap: metrics.cellGap,
                ),
              ],
            ),
          ),
          SizedBox(
            width: metrics.buttonSlot,
            child: Center(
              child: _StartToggle(
                size: metrics.buttonSize,
                enabled: hasProfile,
                running: isStart,
                suspended: suspended,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _OutboundMetrics {
  const _OutboundMetrics({
    required this.padding,
    required this.gap,
    required this.ipTop,
    required this.cellGap,
    required this.badgeSize,
    required this.ip,
    required this.buttonSize,
    required this.buttonSlot,
  });

  factory _OutboundMetrics.of(DashboardDensity density) => switch (density) {
    DashboardDensity.standard => _OutboundMetrics(
      padding: dashboardCardPadding(density),
      gap: 16,
      ipTop: 10,
      cellGap: 24,
      badgeSize: 46,
      ip: AppTextStyle.title1,
      buttonSize: 64,
      buttonSlot: 76,
    ),
    DashboardDensity.compact => _OutboundMetrics(
      padding: dashboardCardPadding(density),
      gap: 14,
      ipTop: 8,
      cellGap: 20,
      badgeSize: 40,
      ip: AppTextStyle.title2,
      buttonSize: 56,
      buttonSlot: 68,
    ),
    DashboardDensity.mobile => const _OutboundMetrics(
      padding: EdgeInsetsDirectional.fromSTEB(18, 16, 16, 16),
      gap: 12,
      ipTop: 12,
      cellGap: 22,
      badgeSize: 46,
      ip: AppTextStyle.title2,
      buttonSize: 62,
      buttonSlot: 68,
    ),
  };

  final EdgeInsetsGeometry padding;
  final double gap;
  final double ipTop;
  final double cellGap;
  final double badgeSize;
  final AppTextStyle ip;
  final double buttonSize;
  final double buttonSlot;
}

class _ExitRow extends StatelessWidget {
  const _ExitRow({
    required this.info,
    required this.failed,
    required this.loading,
    required this.checking,
    required this.onRefresh,
    required this.quality,
    required this.active,
    required this.metrics,
    required this.large,
  });

  final IpInfo? info;
  final bool failed;
  final bool loading;
  final bool checking;
  final VoidCallback onRefresh;
  final IpQuality? quality;
  final bool active;
  final _OutboundMetrics metrics;
  final bool large;

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.colorScheme;
    final style = DashboardText.figure(
      context,
      metrics.ip,
      color: active ? colorScheme.onSurface : colorScheme.onSurfaceVariant,
    ).copyWith(letterSpacing: 0);
    final info = this.info;
    final appLocalizations = context.appLocalizations;
    final Widget ip = info != null
        ? Tooltip(
            message: appLocalizations.details(appLocalizations.outboundIp),
            child: FocusRing(
              shape: AppShape.xs,
              standsOff: true,
              child: PressRegion(
                onTap: () => showIpQualitySheet(context, ip: info.ip),
                shape: AppShape.xs,
                overlay: PressRegion.focusOverlay,
                child: _IpText(ip: info.ip, style: style),
              ),
            ),
          )
        : failed
        ? Text(
            appLocalizations.serviceFailed,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: style.copyWith(color: colorScheme.error),
          )
        : SkeletonText(width: 140, style: style);
    return Row(
      spacing: 12,
      children: [
        _CountryBadge(
          countryCode: info?.countryCode,
          size: metrics.badgeSize,
          active: active,
          checking: checking,
          onRefresh: onRefresh,
        ),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                height:
                    metrics.ip.leading * DashboardDensityScope.scaleOf(context),
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: ip,
                ),
              ),
              const SizedBox(height: 4),
              if (failed)
                SizedBox(
                  height: _chipHeight(large),
                  child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: Text(
                      appLocalizations.tapIconToRetry,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: DashboardText.label(context),
                    ),
                  ),
                )
              else
                _IpChips(quality: quality, loading: loading, large: large),
            ],
          ),
        ),
      ],
    );
  }
}

class _IpText extends ConsumerWidget {
  const _IpText({required this.ip, required this.style});

  final String ip;
  final TextStyle style;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hideIp = ref.watch(
      appSettingProvider.select((state) => state.hideIp),
    );
    return DashboardFitText(hideIp ? _ipMask : ip, style: style);
  }
}

double _chipHeight(bool large) => large ? 28 : 24;

const _chipSkeletonWidths = [48.0, 72.0];

class _IpChips extends StatelessWidget {
  const _IpChips({
    required this.quality,
    required this.loading,
    required this.large,
  });

  final IpQuality? quality;
  final bool loading;
  final bool large;

  @override
  Widget build(BuildContext context) {
    final quality = this.quality;
    final height = _chipHeight(large);
    return SizedBox(
      height: height,
      child: ClipRect(
        child: Wrap(
          spacing: 6,
          runSpacing: height,
          children: switch (quality) {
            final quality? => [
              DashboardChip(label: quality.type.label(context), large: large),
              DashboardChip(
                label:
                    '${context.appLocalizations.ipQualityShort} ${quality.level.label(context)}',
                tone: switch (quality.level) {
                  IpQualityLevel.good => DashboardChipTone.ok,
                  IpQualityLevel.normal => DashboardChipTone.idle,
                  IpQualityLevel.risky => DashboardChipTone.warn,
                },
                large: large,
              ),
            ],
            null when loading => [
              for (final width in _chipSkeletonWidths)
                SkeletonPill(width: width, height: height),
            ],
            null => [
              DashboardChip(
                label: context.appLocalizations.ipTypeUnknown,
                large: large,
              ),
            ],
          },
        ),
      ),
    );
  }
}

const _spinPeriod = Duration(milliseconds: 1200);

/// Clean rounded-square country badge (replaces the jagged 4-leaf clover).
class _CountryBadge extends StatefulWidget {
  const _CountryBadge({
    required this.countryCode,
    required this.size,
    required this.active,
    required this.checking,
    required this.onRefresh,
  });

  final String? countryCode;
  final double size;
  final bool active;
  final bool checking;
  final VoidCallback onRefresh;

  @override
  State<_CountryBadge> createState() => _CountryBadgeState();
}

class _CountryBadgeState extends State<_CountryBadge>
    with SingleTickerProviderStateMixin {
  late final AnimationController _turns = AnimationController(
    vsync: this,
    duration: _spinPeriod,
  );
  var _hovered = false;
  var _focused = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _spin();
  }

  @override
  void didUpdateWidget(_CountryBadge oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.checking != widget.checking) {
      _spin();
    }
  }

  @override
  void dispose() {
    _turns.dispose();
    super.dispose();
  }

  void _spin() {
    if (context.disableAnimations) {
      _turns.value = 0;
    } else if (widget.checking) {
      _turns.repeat();
    } else {
      _turns.stop();
      _turns.value = 0;
    }
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.colorScheme;
    final colors = DashboardColors.of(context);
    final foreground = widget.active
        ? colorScheme.onSurface
        : colorScheme.onSurfaceVariant;
    final enabled = !widget.checking;
    final size = widget.size;
    final code = widget.countryCode;
    final tooltip = context.appLocalizations.retry;
    final fill = Color.alphaBlend(
      foreground.withValues(alpha: enabled && _hovered ? 0.06 : 0),
      colors.tone,
    );

    return Tooltip(
      message: tooltip,
      child: Semantics(
        button: true,
        enabled: enabled,
        label: tooltip,
        child: PressRegion(
          onTap: enabled ? widget.onRefresh : null,
          onHover: (value) => setState(() => _hovered = value),
          onFocusChange: (value) => setState(() => _focused = value),
          child: ElasticPress(
            enabled: enabled,
            child: Container(
              width: size,
              height: size,
              decoration: BoxDecoration(
                color: fill,
                borderRadius: BorderRadius.circular(13),
                border: Border.all(
                  color: _focused
                      ? colorScheme.primary
                      : widget.active
                      ? colors.emeraldPill.withValues(alpha: 0.45)
                      : colors.subtleBorder,
                  width: _focused ? 1.8 : 1,
                ),
              ),
              child: Center(
                child: widget.checking
                    ? AnimatedBuilder(
                        animation: _turns,
                        builder: (_, child) => Transform.rotate(
                          angle: _turns.value * 2 * math.pi,
                          child: child,
                        ),
                        child: GlyphIcon(
                          AppGlyphs.refresh,
                          size: size * 0.4,
                          color: colorScheme.primary,
                        ),
                      )
                    : code == null || code.isEmpty
                    ? GlyphIcon(
                        AppGlyphs.proxies,
                        size: size * 0.42,
                        color: foreground,
                      )
                    : Text(
                        code.toUpperCase(),
                        maxLines: 1,
                        style: AppTextStyle.footnote
                            .of(context, emphasized: true)
                            .copyWith(
                              color: foreground,
                              letterSpacing: 0.5,
                            ),
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Cells extends StatelessWidget {
  const _Cells({
    required this.quality,
    required this.loading,
    required this.active,
    required this.gap,
  });

  final IpQuality? quality;
  final bool loading;
  final bool active;
  final double gap;

  @override
  Widget build(BuildContext context) {
    final appLocalizations = context.appLocalizations;
    final organization = switch (quality) {
      IpQuality(organization: final name?) when name.isNotEmpty => name,
      IpQuality(asn: final asn?) => 'AS$asn',
      _ => null,
    };
    return Row(
      spacing: gap,
      children: [
        _Cell(
          label: appLocalizations.runTime,
          value: active ? const _RunTimeValue() : const _Placeholder(),
        ),
        Flexible(
          child: _Cell(
            label: appLocalizations.ipOrganization,
            value: organization != null
                ? _CellText(organization)
                : loading
                ? SkeletonText(width: 96, style: _cellStyle(context))
                : const _Placeholder(),
          ),
        ),
      ],
    );
  }
}

class _Cell extends StatelessWidget {
  const _Cell({required this.label, required this.value});

  final String label;
  final Widget value;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: DashboardText.label(context),
        ),
        const SizedBox(height: 2),
        value,
      ],
    );
  }
}

TextStyle _cellStyle(BuildContext context) =>
    AppTextStyle.subheadline.of(context, emphasized: true).toTabular;

class _CellText extends StatelessWidget {
  const _CellText(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: _cellStyle(context),
    );
  }
}

class _Placeholder extends StatelessWidget {
  const _Placeholder();

  @override
  Widget build(BuildContext context) {
    return Text('—', maxLines: 1, style: _cellStyle(context));
  }
}

class _RunTimeValue extends ConsumerWidget {
  const _RunTimeValue();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return _CellText(getTimeText(ref.watch(runTimeProvider)));
  }
}

const _morphDuration = Duration(milliseconds: 450);
const _stateDuration = Duration(milliseconds: 150);

final _startMorph = Morph(MaterialShapes.circle, MaterialShapes.cookie9Sided);

Path _morphPath(double progress) => _startMorph.toPath(progress: progress);

double _morphTurn(double progress) => progress * 2 * math.pi / 9;

/// A circle with a play glyph while stopped that grows the cookie-9 of a
/// running tunnel, the way the M3 Expressive loader morphs between shapes.
class _StartToggle extends ConsumerStatefulWidget {
  const _StartToggle({
    required this.size,
    required this.enabled,
    required this.running,
    required this.suspended,
  });

  final double size;
  final bool enabled;
  final bool running;
  final bool suspended;

  @override
  ConsumerState<_StartToggle> createState() => _StartToggleState();
}

class _StartToggleState extends ConsumerState<_StartToggle>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: _morphDuration,
    value: widget.running ? 1 : 0,
  );
  late final CurvedAnimation _progress = CurvedAnimation(
    parent: _controller,
    curve: Curves.easeOutBack,
    reverseCurve: Curves.easeInCubic,
  );
  var _hovered = false;
  var _pressed = false;
  var _focused = false;

  double get _overlay => !widget.enabled
      ? 0
      : _focused
      ? 0.1
      : _hovered
      ? 0.08
      : 0;

  @override
  void didUpdateWidget(_StartToggle oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.running != widget.running) {
      widget.running ? _controller.forward() : _controller.reverse();
    }
  }

  @override
  void dispose() {
    _progress.dispose();
    _controller.dispose();
    super.dispose();
  }

  void _toggle() {
    ref.read(commonActionProvider.notifier).toggleRunning();
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.colorScheme;
    final appLocalizations = context.appLocalizations;
    final glass = LiquidGlassScope.of(context);
    final size = widget.size;
    final enabled = widget.enabled;
    final fill = enabled
        ? colorScheme.primary
        : DashboardColors.of(context).tone2;
    final ink = enabled ? colorScheme.onPrimary : colorScheme.onSurfaceVariant;
    final tooltip = widget.suspended
        ? appLocalizations.suspended
        : widget.running
        ? appLocalizations.stop
        : appLocalizations.start;
    final stateDuration = context.motionDuration(_stateDuration);
    return Tooltip(
      message: tooltip,
      child: Semantics(
        button: true,
        enabled: enabled,
        label: tooltip,
        child: PressRegion(
          onTap: enabled ? _toggle : null,
          onHover: (value) => setState(() => _hovered = value),
          onPressedChanged: (value) => setState(() => _pressed = value),
          onFocusChange: (value) => setState(() => _focused = value),
          child: ElasticPress(
            enabled: enabled,
            child: RepaintBoundary(
              child: TweenAnimationBuilder<double>(
              tween: Tween(end: _overlay),
              duration: stateDuration,
              builder: (_, overlay, child) => AnimatedBuilder(
                animation: _progress,
                builder: (_, child) {
                  final progress = _progress.value;
                  final color = Color.alphaBlend(
                    ink.withValues(alpha: overlay),
                    fill,
                  );
                  return CustomPaint(
                    painter: _MorphPainter(
                      progress: progress,
                      color: glass ? null : color,
                      shadow: enabled
                          ? colorScheme.primary.withValues(alpha: 0.3)
                          : Colors.transparent,
                      ring: _focused
                          ? focusRingSide(colorScheme, standsOff: true)
                          : null,
                    ),
                    child: glass
                        ? LiquidGlass(
                            style: LiquidGlassStyle.tinted(colorScheme, color),
                            clipper: _MorphClipper(progress),
                            pressed: _pressed,
                            child: child,
                          )
                        : child,
                  );
                },
                child: child,
              ),
              child: SizedBox.square(
                dimension: size,
                child: Center(
                  child: widget.suspended
                      ? GlyphIcon(
                          AppGlyphs.wifiOff,
                          size: size * 0.34,
                          color: ink,
                          fill: 1,
                        )
                      : TweenAnimationBuilder<double>(
                          tween: Tween(end: widget.running ? 1 : 0),
                          duration: _morphDuration,
                          curve: Curves.easeOutBack,
                          builder: (_, progress, _) => GlyphIcon(
                            AppGlyphs.playPause(progress),
                            size: size * 0.34,
                            color: ink,
                            fill: 1,
                          ),
                        ),
                ),
              ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _MorphPainter extends CustomPainter {
  const _MorphPainter({
    required this.progress,
    required this.color,
    required this.shadow,
    required this.ring,
  });

  static const _shadowOffset = Offset(0, 6);
  static const _shadowBlur = 14.0;

  final double progress;
  final Color? color;
  final Color shadow;
  final BorderSide? ring;

  @override
  void paint(Canvas canvas, Size size) {
    final path = _morphPath(progress);
    final color = this.color;
    canvas
      ..save()
      ..translate(size.width / 2, size.height / 2)
      ..rotate(_morphTurn(progress))
      ..scale(size.width, size.height)
      ..translate(-0.5, -0.5);
    if (shadow.a > 0) {
      canvas.save();
      if (color == null) {
        canvas.clipPath(
          Path()
            ..fillType = PathFillType.evenOdd
            ..addRect(const Rect.fromLTRB(-1, -1, 2, 2))
            ..addPath(path, Offset.zero),
        );
      }
      canvas
        ..translate(
          _shadowOffset.dx / size.width,
          _shadowOffset.dy / size.height,
        )
        ..drawPath(
          path,
          Paint()
            ..color = shadow
            ..maskFilter = MaskFilter.blur(
              BlurStyle.normal,
              _shadowBlur / 2 / size.width,
            ),
        )
        ..restore();
    }
    if (color != null) {
      canvas.drawPath(path, Paint()..color = color);
    }
    if (ring case final ring?) {
      strokeUnitShape(canvas, path, size.width, ring);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_MorphPainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.color != color ||
      oldDelegate.shadow != shadow ||
      oldDelegate.ring != ring;
}

class _MorphClipper extends CustomClipper<Path> {
  const _MorphClipper(this.progress);

  final double progress;

  @override
  Path getClip(Size size) {
    final transform =
        Matrix4.translationValues(size.width / 2, size.height / 2, 0)
          ..rotateZ(_morphTurn(progress))
          ..scaleByDouble(size.width, size.height, 1, 1)
          ..translateByDouble(-0.5, -0.5, 0, 1);
    return _morphPath(progress).transform(transform.storage);
  }

  @override
  bool shouldReclip(_MorphClipper oldClipper) =>
      oldClipper.progress != progress;
}
