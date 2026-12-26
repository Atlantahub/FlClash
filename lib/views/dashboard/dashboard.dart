import 'dart:math' as math;

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/ui/ui.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'edit.dart';
import 'layout.dart';
import 'style.dart';
import 'widget_registry.dart';
import 'widgets/widgets.dart';

const _servicePairColumnMin = 245.0;
const _maxDesktopContentWidth = 1480.0;

class DashboardView extends ConsumerStatefulWidget {
  const DashboardView({super.key, this.platform});

  /// The host's platform when null.
  final SupportPlatform? platform;

  @override
  ConsumerState<DashboardView> createState() => _DashboardViewState();
}

class _DashboardViewState extends ConsumerState<DashboardView> {
  var _editing = false;
  final _cardKeys = <DashboardWidget, GlobalKey>{};
  late final ScrollController _controller;

  @override
  void initState() {
    super.initState();
    _controller = sheetScrollController(context);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _setEditing(bool editing) {
    setState(() => _editing = editing);
  }

  GlobalKey _cardKeyOf(DashboardWidget widget) =>
      _cardKeys.putIfAbsent(widget, GlobalKey.new);

  @override
  Widget build(BuildContext context) {
    final platform = widget.platform ?? SupportPlatform.currentPlatform;
    final viewSize = ref.watch(viewSizeProvider);
    final sideWidth = ref.watch(sideWidthProvider);
    final scale = math.max(1.0, MediaQuery.textScalerOf(context).scale(1));
    final size = Size(viewSize.width - sideWidth, viewSize.height) / scale;
    final isDesktopEstimate = DashboardDensity.of(size).isDesktop;
    if (isDesktopEstimate) {
      _editing = false;
    }
    final editing = _editing;
    final gap = cardSpacingOf(context, ref.watch(viewModeProvider));
    final colors = DashboardColors.of(context);
    final appLocalizations = context.appLocalizations;

    return LayoutBuilder(
      builder: (context, constraints) {
        final room = constraints.biggest / scale;
        final layout = DashboardDensity.of(room);
        if (layout.isDesktop) {
          return ColoredBox(
            color: colors.page,
            child: SafeArea(
              bottom: false,
              child: DashboardDensityScope(
                density: layout,
                scale: scale,
                child: _DesktopDashboard(
                  platform: platform,
                  columns: dashboardColumnsOf(room.width),
                  gap: gap,
                ),
              ),
            ),
          );
        }

        return Scaffold(
          backgroundColor: colors.page,
          title: editing
              ? appLocalizations.editDashboard
              : appLocalizations.dashboard,
          titleWidget: editing
              ? null
              : Text(
                  ref.watch(safeModeProvider)
                      ? appLocalizations.safeModeAppTitle(appDisplayName)
                      : appDisplayName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
          actions: [
            if (!editing) const LiveStatusButton(),
            if (!editing)
              AppBarActionButton(
                data: IconButtonData(
                  glyph: AppGlyphs.edit,
                  tooltip: appLocalizations.editDashboard,
                  onPressed: () => _setEditing(true),
                ),
              ),
          ],
          confirmationAction: editing
              ? IconButtonData(
                  glyph: AppGlyphs.check,
                  tooltip: appLocalizations.done,
                  onPressed: () => _setEditing(false),
                )
              : null,
          body: DashboardDensityScope(
            density: layout,
            scale: scale,
            child: _MobileDashboard(
              controller: _controller,
              platform: platform,
              gap: gap,
              editing: editing,
              cardKeyOf: _cardKeyOf,
              onDone: () => _setEditing(false),
            ),
          ),
        );
      },
    );
  }
}

class _DesktopConsoleHeader extends ConsumerWidget {
  const _DesktopConsoleHeader({required this.compactLayout});

  final bool compactLayout;

  void _toggleThemeBrightness(WidgetRef ref) {
    final current = ref.read(currentBrightnessProvider);
    final nextMode = current == Brightness.dark
        ? ThemeMode.light
        : ThemeMode.dark;
    ref
        .read(themeSettingProvider.notifier)
        .update((state) => state.copyWith(themeMode: nextMode));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = DashboardColors.of(context);
    final scheme = context.colorScheme;
    final appLocalizations = context.appLocalizations;
    final safeMode = ref.watch(safeModeProvider);
    final isDark = ref.watch(currentBrightnessProvider) == Brightness.dark;
    final title = safeMode
        ? appLocalizations.safeModeAppTitle(appDisplayName)
        : appDisplayName;

    final brand = Text(
      title,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: AppTextStyle.title3
          .of(context, emphasized: true)
          .copyWith(letterSpacing: -0.3),
    );

    final tools = Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 10,
      children: [
        const MemoryHeaderPill(),
        const LiveStatusButton(),
        PressRegion(
          onTap: () => _toggleThemeBrightness(ref),
          shape: AppShape.full,
          child: Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: colors.card,
              shape: BoxShape.circle,
              border: Border.all(color: colors.subtleBorder),
            ),
            child: Center(
              child: GlyphIcon(
                isDark ? AppGlyphs.sun : AppGlyphs.pureBlack,
                size: 16,
                color: scheme.onSurfaceVariant,
              ),
            ),
          ),
        ),
      ],
    );

    if (compactLayout) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          Row(
            children: [
              Expanded(child: brand),
              tools,
            ],
          ),
          const Align(
            alignment: AlignmentDirectional.centerStart,
            child: OutboundModeHeaderPills(),
          ),
        ],
      );
    }

    return SizedBox(
      height: 42,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Row(
            children: [
              Expanded(child: brand),
              tools,
            ],
          ),
          const OutboundModeHeaderPills(),
        ],
      ),
    );
  }
}

/// Modern ergonomic 15-column symmetric Bento grid:
/// - Header: Brand + centered Outbound Mode emerald pill bar + Memory/Status/Theme tools
/// - Row 1 (8 : 7): Unified Outbound & Takeover Console | Dual-Channel Throughput Card
/// - Row 2 (4 : 4 : 7): Subscription Profile | Service Latency Grid | Wide Proxy Groups Matrix
/// - Row 3 (15 full-width): Unclipped Live Connections / Requests / DNS Table
class _DesktopDashboard extends StatelessWidget {
  const _DesktopDashboard({
    required this.platform,
    required this.columns,
    required this.gap,
  });

  final SupportPlatform platform;
  final int columns;
  final double gap;

  @override
  Widget build(BuildContext context) {
    final density = DashboardDensityScope.of(context);
    final compact = density.isCompact;
    final scale = DashboardDensityScope.scaleOf(context);
    final horizontalPad = compact ? 20.0 : 26.0;
    final topPad = compact ? 10.0 : 14.0;
    final bottomPad = (compact ? 18.0 : 22.0) + MediaQuery.paddingOf(context).bottom;

    final heroHeight = (compact ? 204.0 : 224.0) * scale;
    final workspaceHeight = (compact ? 168.0 : 186.0) * scale;
    final minTableHeight = math.max(
      210.0 * scale,
      connectionsTableMinHeight(density, scale),
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final contentWidth = math.min(
          constraints.maxWidth - horizontalPad * 2,
          _maxDesktopContentWidth * scale,
        );
        final extraSide = math.max(
          0.0,
          (constraints.maxWidth - horizontalPad * 2 - contentWidth) / 2,
        );
        final padding = EdgeInsetsDirectional.fromSTEB(
          horizontalPad + extraSide,
          topPad,
          horizontalPad + extraSide,
          bottomPad,
        );

        if (columns == 2) {
          return SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: padding,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: gap,
              children: [
                const _DesktopConsoleHeader(compactLayout: true),
                SizedBox(
                  height: 224 * scale,
                  child: RepaintBoundary(
                    child: ModernOutboundConsoleCard(platform: platform),
                  ),
                ),
                SizedBox(
                  height: 196 * scale,
                  child: const RepaintBoundary(child: UnifiedThroughputCard()),
                ),
                SizedBox(
                  height: 180 * scale,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: gap,
                    children: const [
                      Expanded(child: RepaintBoundary(child: ProfilesCard())),
                      Expanded(
                        child: RepaintBoundary(
                          child: ServiceStatusCard(columns: 1),
                        ),
                      ),
                    ],
                  ),
                ),
                SizedBox(
                  height: 210 * scale,
                  child: const RepaintBoundary(child: ProxyGroupsCard()),
                ),
                SizedBox(
                  height: 280 * scale,
                  child: const RepaintBoundary(child: ConnectionsTableCard()),
                ),
              ],
            ),
          );
        }

        final leftSpanWidth = (contentWidth - gap) * (8 / 15);
        final singleLeftCardWidth = (leftSpanWidth - gap) / 2;
        final serviceColumns =
            singleLeftCardWidth >= _servicePairColumnMin * scale ? 2 : 1;

        const headerHeight = 42.0;
        final fixedStackHeight =
            padding.vertical +
            headerHeight +
            heroHeight +
            workspaceHeight +
            gap * 3;
        final tableFitsViewport =
            constraints.maxHeight >= fixedStackHeight + minTableHeight;

        return SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          child: SizedBox(
            height: tableFitsViewport ? constraints.maxHeight : null,
            child: Padding(
              padding: padding,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: gap,
                children: [
                  const _DesktopConsoleHeader(compactLayout: false),
                  SizedBox(
                    height: heroHeight,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: gap,
                      children: [
                        Expanded(
                          flex: 8,
                          child: RepaintBoundary(
                            child: ModernOutboundConsoleCard(
                              platform: platform,
                            ),
                          ),
                        ),
                        const Expanded(
                          flex: 7,
                          child: RepaintBoundary(
                            child: UnifiedThroughputCard(),
                          ),
                        ),
                      ],
                    ),
                  ),
                  SizedBox(
                    height: workspaceHeight,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: gap,
                      children: [
                        Expanded(
                          flex: 8,
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            spacing: gap,
                            children: [
                              const Expanded(
                                child: RepaintBoundary(child: ProfilesCard()),
                              ),
                              Expanded(
                                child: RepaintBoundary(
                                  child: ServiceStatusCard(
                                    columns: serviceColumns,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const Expanded(
                          flex: 7,
                          child: RepaintBoundary(child: ProxyGroupsCard()),
                        ),
                      ],
                    ),
                  ),
                  if (tableFitsViewport)
                    const Expanded(
                      child: RepaintBoundary(child: ConnectionsTableCard()),
                    )
                  else
                    SizedBox(
                      height: 270 * scale,
                      child: const RepaintBoundary(
                        child: ConnectionsTableCard(),
                      ),
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _MobileDashboard extends ConsumerWidget {
  const _MobileDashboard({
    required this.controller,
    required this.platform,
    required this.gap,
    required this.editing,
    required this.cardKeyOf,
    required this.onDone,
  });

  final ScrollController controller;
  final SupportPlatform platform;
  final double gap;
  final bool editing;
  final GlobalKey Function(DashboardWidget widget) cardKeyOf;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final saved = ref.watch(
      dashboardStateProvider.select((state) => state.dashboardWidgets),
    );
    final top = context.contentTopPadding;
    final bottom = 16 + context.bottomInset;
    return CustomScrollView(
      controller: controller,
      scrollCacheExtent: editing
          ? ScrollCacheExtent.viewport(DashboardWidget.values.length.toDouble())
          : null,
      slivers: [
        SliverLayoutBuilder(
          builder: (context, constraints) {
            final side = dashboardMobileSideOf(constraints.crossAxisExtent);
            final widgets = [
              for (final widget in saved)
                if (widget.platforms.contains(platform)) widget,
            ];
            if (editing) {
              return DashboardEditor(
                platform: platform,
                widgets: widgets,
                cardKeyOf: cardKeyOf,
                padding: EdgeInsets.fromLTRB(side, top, side, bottom),
                gap: gap,
                onDone: onDone,
              );
            }
            return SliverPadding(
              padding: EdgeInsets.fromLTRB(side, top, side, bottom),
              sliver: SliverToBoxAdapter(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: gap,
                  children: [
                    for (final widget in widgets)
                      _OnScreen(
                        child: RepaintBoundary(
                          key: cardKeyOf(widget),
                          child: widget.card,
                        ),
                      ),
                  ],
                ),
              ),
            );
          },
        ),
      ],
    );
  }
}

class _OnScreen extends StatefulWidget {
  const _OnScreen({required this.child});

  final Widget child;

  @override
  State<_OnScreen> createState() => _OnScreenState();
}

class _OnScreenState extends State<_OnScreen> {
  ScrollPosition? _position;
  var _shown = true;
  var _checkPending = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final position = Scrollable.maybeOf(context)?.position;
    if (position != _position) {
      _position?.removeListener(_checkAfterLayout);
      _position = position?..addListener(_checkAfterLayout);
    }
  }

  @override
  void dispose() {
    _position?.removeListener(_checkAfterLayout);
    super.dispose();
  }

  void _checkAfterLayout() {
    if (_checkPending) {
      return;
    }
    _checkPending = true;
    SchedulerBinding.instance.addPostFrameCallback((_) {
      _checkPending = false;
      _check();
    });
  }

  void _check() {
    final box = mounted ? context.findRenderObject() : null;
    if (box is! RenderBox || !box.hasSize || !box.attached) {
      return;
    }
    final RenderObject? viewport = RenderAbstractViewport.maybeOf(box);
    if (viewport is! RenderBox) {
      return;
    }
    final rect = MatrixUtils.transformRect(
      box.getTransformTo(viewport),
      Offset.zero & box.size,
    );
    final shown = rect.overlaps(Offset.zero & viewport.size);
    if (shown != _shown) {
      setState(() => _shown = shown);
    }
  }

  @override
  Widget build(BuildContext context) {
    _checkAfterLayout();
    return TickerMode(enabled: _shown, child: widget.child);
  }
}
