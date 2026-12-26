import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/preferences.dart';

void main() {
  group('ChainProxyConfig direct proxy mapping', () {
    test('manual SOCKS5 omits dialer-proxy and preserves auth and udp', () {
      const config = ChainProxyConfig(
        enabled: true,
        source: ChainProxySource.manual,
        protocol: ChainProxyProtocol.socks5,
        name: 'US-Direct',
        server: '203.0.113.10',
        port: 1080,
        username: 'alice',
        password: 'secret',
        udp: true,
        frontProxy: 'HK-01',
      );

      final map = config.buildDirectClashProxyMap();
      expect(map['name'], directProxyName);
      expect(map['type'], 'socks5');
      expect(map['server'], '203.0.113.10');
      expect(map['port'], 1080);
      expect(map['username'], 'alice');
      expect(map['password'], 'secret');
      expect(map['udp'], isTrue);
      expect(map.containsKey('dialer-proxy'), isFalse);
      expect(config.directDisplayTitle, 'US-Direct');
    });

    test('manual HTTP omits udp and dialer-proxy', () {
      const config = ChainProxyConfig(
        enabled: true,
        source: ChainProxySource.manual,
        protocol: ChainProxyProtocol.http,
        server: '198.51.100.2',
        port: 8080,
      );

      final map = config.buildDirectClashProxyMap();
      expect(map['name'], directProxyName);
      expect(map['type'], 'http');
      expect(map['server'], '198.51.100.2');
      expect(map['port'], 8080);
      expect(map.containsKey('udp'), isFalse);
      expect(map.containsKey('dialer-proxy'), isFalse);
      expect(config.directDisplayTitle, '198.51.100.2:8080');
    });

    test('subscription clone strips existing dialer-proxy without mutating source', () {
      final sourceDef = <String, dynamic>{
        'name': 'Origin-JP',
        'type': 'vless',
        'server': 'jp.example.com',
        'port': 443,
        'uuid': '11111111-1111-1111-1111-111111111111',
        'dialer-proxy': 'OldFront',
      };
      final config = ChainProxyConfig(
        enabled: true,
        source: ChainProxySource.subscription,
        sourceProxyName: 'Origin-JP',
        sourceProxyDefinition: sourceDef,
      );

      final directMap = config.buildDirectClashProxyMap();
      expect(directMap['name'], directProxyName);
      expect(directMap['type'], 'vless');
      expect(directMap['server'], 'jp.example.com');
      expect(directMap.containsKey('dialer-proxy'), isFalse);
      expect(sourceDef['dialer-proxy'], 'OldFront');

      final chainMap = config.buildClashProxyMap('Front-Node');
      expect(chainMap['name'], chainLandingProxyName);
      expect(chainMap['dialer-proxy'], 'Front-Node');
    });
  });

  group('ChainProxyNotifier and DirectProxyNotifier mutual exclusion', () {
    const sampleChain = ChainProxyConfig(
      enabled: true,
      server: '192.0.2.1',
      port: 1080,
      name: 'ChainNode',
      frontProxy: 'HK-01',
    );
    const sampleDirect = ChainProxyConfig(
      enabled: true,
      server: '192.0.2.2',
      port: 2080,
      name: 'DirectNode',
      frontProxy: 'ShouldBeCleared',
    );

    setUp(() async {
      await mockPreferences();
    });

    test('enabling direct proxy disables chain proxy and strips frontProxy', () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      await container.read(chainProxyProvider.notifier).setConfig(sampleChain);
      expect(container.read(chainProxyProvider).enabled, isTrue);

      await container.read(directProxyProvider.notifier).setConfig(sampleDirect);
      expect(container.read(directProxyProvider).enabled, isTrue);
      expect(container.read(directProxyProvider).frontProxy, isNull);
      expect(container.read(chainProxyProvider).enabled, isFalse);

      final persistedChain = await preferences.getChainProxyConfig();
      final persistedDirect = await preferences.getDirectProxyConfig();
      expect(persistedChain?['enabled'], isFalse);
      expect(persistedDirect?['enabled'], isTrue);
      expect(persistedDirect?['frontProxy'], isNull);
    });

    test('enabling chain proxy disables direct proxy', () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      await container.read(directProxyProvider.notifier).setConfig(sampleDirect);
      expect(container.read(directProxyProvider).enabled, isTrue);

      await container.read(chainProxyProvider.notifier).setConfig(sampleChain);
      expect(container.read(chainProxyProvider).enabled, isTrue);
      expect(container.read(directProxyProvider).enabled, isFalse);
    });

    test('saving disabled direct config does not disable active chain proxy', () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      await container.read(chainProxyProvider.notifier).setConfig(sampleChain);
      await container
          .read(directProxyProvider.notifier)
          .setConfig(sampleDirect.copyWith(enabled: false));

      expect(container.read(chainProxyProvider).enabled, isTrue);
      expect(container.read(directProxyProvider).enabled, isFalse);
    });

    test('hydrate resolves stale dual-enabled persisted state cleanly', () async {
      await preferences.saveChainProxyConfig(sampleChain.toJson());
      await preferences.saveDirectProxyConfig(sampleDirect.toJson());

      final container = ProviderContainer();
      addTearDown(container.dispose);

      await container.read(chainProxyProvider.notifier).hydrate();
      await container.read(directProxyProvider.notifier).hydrate();

      expect(container.read(directProxyProvider).enabled, isTrue);
      expect(container.read(directProxyProvider).frontProxy, isNull);
      expect(container.read(chainProxyProvider).enabled, isFalse);
    });
  });
}
