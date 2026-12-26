import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/state.dart';
import 'package:fl_clash/views/traffic/traffic_charts.dart';
import 'package:fl_clash/views/traffic/traffic_tracker_view.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/test_app.dart';
import '../helpers/test_database_providers.dart';
import '../helpers/test_profiles.dart';

class _InMemoryGlobalRules extends TestGlobalRules {
  _InMemoryGlobalRules([super.initial]);

  @override
  Future<void> persistRule(Rule rule) async {}

  @override
  void delAll(Iterable<int> ruleIds) {
    final ids = ruleIds.toSet();
    state = AsyncData(value.where((item) => !ids.contains(item.id)).toList());
  }
}

TrackerInfo _buildTrackerInfo({
  required String id,
  required String host,
  String ip = '104.18.2.10',
  String process = 'chrome.exe',
  String rule = 'MATCH',
  String rulePayload = '',
  List<String> chains = const ['HK-Node-01', 'Proxy'],
  int upload = 0,
  int download = 0,
}) {
  return TrackerInfo(
    id: id,
    upload: upload,
    download: download,
    start: DateTime.now(),
    metadata: Metadata(host: host, destinationIP: ip, process: process),
    chains: chains,
    rule: rule,
    rulePayload: rulePayload,
  );
}

void main() {
  group('traffic tracker domain and rule helpers', () {
    test('classifies proxy, direct, and rejected outbound chains', () {
      expect(
        classifyTrafficChain(const ['HK-01', 'Auto', 'Proxy']),
        TrafficRouteKind.proxy,
      );
      expect(
        classifyTrafficChain(const ['DIRECT', 'Proxy']),
        TrafficRouteKind.direct,
      );
      expect(classifyTrafficChain(const ['REJECT']), TrafficRouteKind.reject);
    });

    test('extracts registrable root domains and detects IP literals', () {
      expect(
        extractRegistrableDomain('challenges.cloudflare.com'),
        'cloudflare.com',
      );
      expect(extractRegistrableDomain('api.service.co.uk'), 'service.co.uk');
      expect(extractRegistrableDomain('chatgpt.com'), 'chatgpt.com');
      expect(isIpLiteral('103.147.22.131'), isTrue);
      expect(isIpLiteral('2001:4860:4860::8888'), isTrue);
      expect(isIpLiteral('dns.google'), isFalse);
    });

    test('formats binary IEC traffic units accurately', () {
      expect(formatBinaryBytes(0), '0 B');
      expect(formatBinaryBytes(512), '512 B');
      expect(formatBinaryBytes(385 * 1024), '385.00 KiB');
      expect(formatBinaryBytes(223 * 1024 * 1024), '223.00 MiB');
      expect(formatBinaryBytes(2 * 1024 * 1024 * 1024), '2.00 GiB');
    });

    test('accumulates connection deltas without double counting', () {
      final container = ProviderContainer(
        overrides: [
          profilesProvider.overrideWith(TestProfiles.new),
          globalRulesProvider.overrideWith(_InMemoryGlobalRules.new),
        ],
      );
      addTearDown(container.dispose);

      final controller = container.read(trafficTrackerProvider.notifier);
      final now = DateTime.now();

      final conn = _buildTrackerInfo(
        id: 'c1',
        host: 'chatgpt.com',
        process: 'Chrome',
        chains: const ['US-GPT', 'AI'],
        upload: 1024,
        download: 4096,
      );
      controller.onConnectionOpened(conn, now: now);
      container.read(requestsProvider.notifier).addRequest(conn);

      controller.onTrafficUpdated({
        'c1': (upload: 3072, download: 10240),
      }, now: now);
      controller.onTrafficUpdated({
        'c1': (upload: 3072, download: 10240),
      }, now: now);

      final snap = controller.buildSnapshot(
        activeRules: const [],
        referenceNow: now,
      );
      expect(snap.totals.proxyUpload, 3072);
      expect(snap.totals.proxyDownload, 10240);
      expect(snap.totals.directTotal, 0);
      expect(snap.rows.single.displayName, 'chatgpt.com');
      expect(snap.rows.single.slice.totalBytes, 13312);
    });
  });

  group('TrafficTrackerView UI and quick rule workflow', () {
    late ProviderContainer container;

    setUp(() {
      container = ProviderContainer(
        overrides: [
          profilesProvider.overrideWith(TestProfiles.new),
          globalRulesProvider.overrideWith(_InMemoryGlobalRules.new),
        ],
      );
      globalState.container = container;
      container.listen(globalRulesProvider, (_, _) {});
      container.listen(trafficTrackerProvider, (_, _) {});
    });

    tearDown(() => container.dispose());

    Future<void> pumpTrackerView(
      WidgetTester tester, {
      Size size = const Size(1280, 900),
      Locale locale = const Locale('zh'),
    }) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      container.read(viewSizeProvider.notifier).value = size;

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: TestApp(locale: locale, child: const TrafficTrackerView()),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets(
      'renders traffic overview, switches dimensions, and adds/removes quick domain rules',
      (tester) async {
        final controller = container.read(trafficTrackerProvider.notifier);
        controller
          ..recordSyntheticSample(
            host: 'challenges.cloudflare.com',
            subtitle: 'Chrome',
            appName: 'chrome.exe',
            ruleName: 'GEOSITE(cloudflare)',
            routeKind: TrafficRouteKind.proxy,
            uploadBytes: 20 * 1024 * 1024,
            downloadBytes: 357 * 1024 * 1024,
          )
          ..recordSyntheticSample(
            host: 'chatgpt.com',
            subtitle: 'ChatGPT',
            appName: 'chatgpt.exe',
            ruleName: 'DOMAIN-SUFFIX(chatgpt.com)',
            routeKind: TrafficRouteKind.proxy,
            uploadBytes: 165 * 1024 * 1024,
            downloadBytes: 39 * 1024 * 1024,
          )
          ..recordSyntheticSample(
            host: '103.147.22.131',
            subtitle: 'Parallels',
            appName: 'prl_vm_app',
            ruleName: 'MATCH',
            routeKind: TrafficRouteKind.direct,
            uploadBytes: 10 * 1024 * 1024,
            downloadBytes: 200 * 1024 * 1024,
          );

        await pumpTrackerView(tester);

        expect(find.text('Proxy Traffic Tracker'), findsOneWidget);
        expect(find.text('流量概览'), findsOneWidget);
        expect(find.text('直连候选 (2)'), findsOneWidget);
        expect(find.text('节省量追踪'), findsOneWidget);

        expect(find.text('challenges.cloudflare.com'), findsOneWidget);
        expect(find.text('chatgpt.com'), findsOneWidget);
        expect(find.text('103.147.22.131'), findsOneWidget);
        expect(find.byType(TrafficSlotBarChart), findsOneWidget);
        expect(find.byType(TrafficDistributionDonut), findsOneWidget);

        final addButtons = find.text('加入推荐');
        expect(addButtons, findsNWidgets(3));

        await tester.tap(addButtons.first);
        await tester.pumpAndSettle();

        final rulesAfterAdd = container.read(globalRulesProvider).value ?? [];
        expect(rulesAfterAdd, hasLength(1));
        expect(rulesAfterAdd.single.ruleAction, RuleAction.DOMAIN_SUFFIX);
        expect(rulesAfterAdd.single.content, 'challenges.cloudflare.com');
        expect(rulesAfterAdd.single.ruleTarget, 'DIRECT');

        expect(find.text('已添加'), findsOneWidget);
        expect(find.text('取消推荐'), findsOneWidget);

        await tester.tap(find.text('取消推荐'));
        await tester.pumpAndSettle();

        expect(container.read(globalRulesProvider).value, isEmpty);
        expect(find.text('已添加'), findsNothing);

        await tester.tap(find.text('应用'));
        await tester.pumpAndSettle();
        expect(find.text('chrome.exe'), findsOneWidget);
        expect(find.text('chatgpt.exe'), findsOneWidget);

        await tester.tap(find.text('规则'));
        await tester.pumpAndSettle();
        expect(find.text('GEOSITE(cloudflare)'), findsOneWidget);

        await tester.pump(const Duration(seconds: 5));
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );

    testWidgets(
      'supports batch candidate direct rule creation and savings tracking',
      (tester) async {
        final controller = container.read(trafficTrackerProvider.notifier);
        controller
          ..recordSyntheticSample(
            host: 'cdn.jsdelivr.net',
            appName: 'chrome.exe',
            routeKind: TrafficRouteKind.proxy,
            uploadBytes: 1024 * 1024,
            downloadBytes: 80 * 1024 * 1024,
          )
          ..recordSyntheticSample(
            host: 'github.githubassets.com',
            appName: 'chrome.exe',
            routeKind: TrafficRouteKind.proxy,
            uploadBytes: 512 * 1024,
            downloadBytes: 25 * 1024 * 1024,
          );

        await pumpTrackerView(tester);

        await tester.tap(find.text('直连候选 (2)'));
        await tester.pumpAndSettle();

        expect(find.text('一键加入前 5 项直连'), findsOneWidget);
        await tester.tap(find.text('一键加入前 5 项直连'));
        await tester.pumpAndSettle();
        await tester.pump(const Duration(seconds: 5));
        await tester.pumpAndSettle();

        expect(container.read(globalRulesProvider).value, hasLength(2));

        controller.recordSyntheticSample(
          host: 'cdn.jsdelivr.net',
          appName: 'chrome.exe',
          routeKind: TrafficRouteKind.direct,
          uploadBytes: 1024 * 1024,
          downloadBytes: 49 * 1024 * 1024,
        );

        await tester.tap(find.text('节省量追踪'));
        await tester.pumpAndSettle();

        expect(find.text('已节省代理流量'), findsOneWidget);
        expect(find.text('2 条快捷直连规则生效中'), findsOneWidget);
        expect(find.text('cdn.jsdelivr.net'), findsOneWidget);

        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  });
}
