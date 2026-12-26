import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/state.dart';
import 'package:fl_clash/ui/kuro_mark.dart';
import 'package:fl_clash/views/dashboard/dashboard.dart';
import 'package:fl_clash/views/dashboard/layout.dart';
import 'package:fl_clash/views/dashboard/widgets/widgets.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/test_app.dart';
import '../../helpers/test_profiles.dart';

void main() {
  test('the window picks the density', () {
    DashboardDensity of(double width, double height) =>
        DashboardDensity.of(Size(width, height));

    expect(of(1220, 900), DashboardDensity.standard);
    expect(of(1220, 824), DashboardDensity.standard);
    expect(of(1220, 823), DashboardDensity.compact);
    expect(of(1220, 500), DashboardDensity.compact);
    expect(of(1039, 900), DashboardDensity.compact);
    expect(of(860, 900), DashboardDensity.compact);
    expect(of(859, 900), DashboardDensity.standard);
    expect(of(640, 900), DashboardDensity.standard);
    expect(of(640, 823), DashboardDensity.compact);
    expect(of(639, 900), DashboardDensity.mobile);
    expect(dashboardColumnsOf(860), 4);
    expect(dashboardColumnsOf(859), 2);
  });

  late ProviderContainer container;

  setUp(() {
    container = ProviderContainer(
      overrides: [profilesProvider.overrideWith(TestProfiles.new)],
    );
    globalState.container = container;
    container.listen(groupsProvider, (_, _) {});
  });

  void seedGroups(int count) {
    container.read(groupsProvider.notifier).value = [
      for (var index = 0; index < count; index++)
        Group(
          type: GroupType.Selector,
          name: 'G$index',
          hidden: false,
          all: [Proxy(name: 'N$index', type: 'ss')],
        ),
    ];
  }

  tearDown(() => container.dispose());

  Future<void> pumpDashboard(
    WidgetTester tester,
    Size size, {
    SupportPlatform platform = SupportPlatform.MacOS,
    double textScale = 1,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    container.read(viewSizeProvider.notifier).value = size;
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: TestApp(child: DashboardView(platform: platform)),
      ),
    );
    await tester.pump();
  }

  Future<void> teardown(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 5));
  }

  Rect rectOf(WidgetTester tester, Type type) =>
      tester.getRect(find.byType(type).first);

  double scrollExtentOf(WidgetTester tester) => tester
      .state<ScrollableState>(find.byType(Scrollable).first)
      .position
      .maxScrollExtent;

  testWidgets('desktop aligns the symmetric 15-column Bento console and '
      'full-width connections table without scrolling', (tester) async {
    seedGroups(4);
    await pumpDashboard(tester, const Size(1220, 824));

    expect(find.byType(KuroMark), findsNothing);
    expect(find.text('Kuroclash'), findsOneWidget);
    expect(find.byType(OutboundModeHeaderPills), findsOneWidget);
    expect(find.byType(MemoryHeaderPill), findsOneWidget);

    final console = rectOf(tester, ModernOutboundConsoleCard);
    final throughput = rectOf(tester, UnifiedThroughputCard);
    final profile = rectOf(tester, ProfilesCard);
    final service = rectOf(tester, ServiceStatusCard);
    final groups = rectOf(tester, ProxyGroupsCard);
    final table = rectOf(tester, ConnectionsTableCard);

    expect(console.height, 224);
    expect(throughput.top, console.top);
    expect(throughput.height, console.height);

    // Left 8/15 axis matches Profile + Service span; Right 7/15 axis matches Throughput & Groups.
    expect(profile.left, closeTo(console.left, 0.01));
    expect(service.right, closeTo(console.right, 0.01));
    expect(groups.left, closeTo(throughput.left, 0.01));
    expect(groups.right, closeTo(throughput.right, 0.01));

    // Full-width bottom table spans the entire Bento width.
    expect(table.left, closeTo(console.left, 0.01));
    expect(table.right, closeTo(throughput.right, 0.01));
    expect(scrollExtentOf(tester), 0);
    expect(tester.takeException(), isNull);

    await teardown(tester);
  });

  testWidgets('a wide window pairs two service columns and centers content '
      'at ultra-wide resolutions', (tester) async {
    await pumpDashboard(tester, const Size(1440, 900));
    expect(
      tester.widget<ServiceStatusCard>(find.byType(ServiceStatusCard)).columns,
      2,
    );
    expect(tester.takeException(), isNull);

    await pumpDashboard(tester, const Size(2560, 1440));
    final console = rectOf(tester, ModernOutboundConsoleCard);
    final throughput = rectOf(tester, UnifiedThroughputCard);
    expect(console.left, closeTo(2560 - throughput.right, 0.01));
    expect(tester.takeException(), isNull);

    await teardown(tester);
  });

  testWidgets('a short window switches to compact row heights cleanly', (
    tester,
  ) async {
    await pumpDashboard(tester, const Size(1220, 740));

    expect(rectOf(tester, ModernOutboundConsoleCard).height, 204);
    expect(rectOf(tester, ProfilesCard).height, 168);
    expect(scrollExtentOf(tester), 0);
    expect(tester.takeException(), isNull);

    await teardown(tester);
  });

  testWidgets('a resize swaps cleanly between desktop Bento, mid-width stack, '
      'and mobile editable card list', (tester) async {
    await pumpDashboard(tester, const Size(1440, 900));

    tester.view.physicalSize = const Size(600, 800);
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(find.byType(OutboundModeCard), findsOneWidget);
    expect(find.byType(ModernOutboundConsoleCard), findsNothing);

    tester.view.physicalSize = const Size(800, 900);
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(find.byType(ModernOutboundConsoleCard), findsOneWidget);
    expect(find.byType(OutboundModeHeaderPills), findsOneWidget);

    tester.view.physicalSize = const Size(1440, 900);
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(find.byType(ConnectionsTableCard), findsOneWidget);

    await teardown(tester);
  });

  testWidgets('larger text scales cleanly without clipping lines', (
    tester,
  ) async {
    container.listen(localIpProvider, (_, _) {});
    container.read(localIpProvider.notifier).value = '192.168.100.200';
    List<String> clipped() => [
      for (final paragraph in tester.renderObjectList<RenderParagraph>(
        find.byType(RichText),
      ))
        if (paragraph.getMaxIntrinsicHeight(paragraph.size.width) >
            paragraph.size.height + 0.5)
          paragraph.text.toPlainText(),
    ];
    for (final (size, platform) in const [
      (Size(1440, 900), SupportPlatform.MacOS),
      (Size(1000, 1000), SupportPlatform.MacOS),
      (Size(412, 915), SupportPlatform.Android),
    ]) {
      for (final textScale in const [1.2, 1.4]) {
        await pumpDashboard(
          tester,
          size,
          platform: platform,
          textScale: textScale,
        );
        expect(clipped(), isEmpty, reason: '$size x$textScale');
        expect(tester.takeException(), isNull);
      }
    }

    await teardown(tester);
  });

  testWidgets('a phone shows the saved cards edge to edge', (tester) async {
    await pumpDashboard(
      tester,
      const Size(400, 900),
      platform: SupportPlatform.Android,
    );

    final card = rectOf(tester, CurrentOutboundCard);
    expect(card.left, 16);
    expect(card.right, 400 - 16);
    expect(find.byType(VpnCard), findsOneWidget);
    expect(find.byType(NetworkTakeoverCard), findsNothing);

    await teardown(tester);
  });

  testWidgets('Android tablet desktop layout shows VPN dock inside console', (
    tester,
  ) async {
    await pumpDashboard(
      tester,
      const Size(1280, 800),
      platform: SupportPlatform.Android,
    );

    expect(find.byType(ModernOutboundConsoleCard), findsOneWidget);
    expect(find.text('VPN'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await teardown(tester);
  });
}
