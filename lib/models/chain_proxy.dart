import 'dart:convert';

import 'package:collection/collection.dart';

const String chainLandingProxyName = '链式落地';
const String directProxyName = '直连代理';

enum ChainProxySource { manual, subscription }

enum ChainProxyProtocol { socks5, http }

class ChainProxyCandidate {
  final String name;
  final String type;
  final String server;
  final int? port;
  final Map<String, dynamic> definition;

  const ChainProxyCandidate({
    required this.name,
    required this.type,
    required this.server,
    this.port,
    required this.definition,
  });

  String get subtitle {
    if (server.isEmpty) {
      return type;
    }
    return port != null ? '$type · $server:$port' : '$type · $server';
  }
}

class ChainProxyConfig {
  final bool enabled;
  final ChainProxySource source;
  final ChainProxyProtocol protocol;
  final String name;
  final String server;
  final int? port;
  final String username;
  final String password;
  final bool udp;
  final int? sourceProfileId;
  final String? sourceProfileLabel;
  final String? sourceProxyName;
  final Map<String, dynamic>? sourceProxyDefinition;
  final String? frontProxy;

  const ChainProxyConfig({
    this.enabled = false,
    this.source = ChainProxySource.manual,
    this.protocol = ChainProxyProtocol.socks5,
    this.name = '',
    this.server = '',
    this.port,
    this.username = '',
    this.password = '',
    this.udp = true,
    this.sourceProfileId,
    this.sourceProfileLabel,
    this.sourceProxyName,
    this.sourceProxyDefinition,
    this.frontProxy,
  });

  bool get isConfigured => switch (source) {
    ChainProxySource.manual =>
      server.trim().isNotEmpty && port != null && port! > 0 && port! <= 65535,
    ChainProxySource.subscription =>
      sourceProxyDefinition != null && sourceProxyDefinition!.isNotEmpty,
  };

  String get displayTitle => displayTitleFor();

  String get directDisplayTitle => displayTitleFor(
    unconfiguredLabel: '未配置直连代理',
    fallbackName: directProxyName,
  );

  String displayTitleFor({
    String unconfiguredLabel = '未配置落地节点',
    String fallbackName = chainLandingProxyName,
  }) {
    if (!isConfigured) {
      return unconfiguredLabel;
    }
    if (source == ChainProxySource.manual) {
      final trimmedName = name.trim();
      if (trimmedName.isNotEmpty) {
        return trimmedName;
      }
      return '${server.trim()}:${port ?? 0}';
    }
    final trimmedName = name.trim();
    if (trimmedName.isNotEmpty) {
      return trimmedName;
    }
    final rawName = sourceProxyName?.trim();
    if (rawName != null && rawName.isNotEmpty) {
      return rawName;
    }
    return fallbackName;
  }

  String get displaySubtitle {
    if (!isConfigured) {
      return '点击设置 IP/端口/账密 或选择其他订阅节点';
    }
    if (source == ChainProxySource.manual) {
      final userPart = username.trim().isNotEmpty ? ' · ${username.trim()}' : '';
      return '${protocol.name.toUpperCase()} · ${server.trim()}:${port ?? 0}$userPart';
    }
    final def = sourceProxyDefinition ?? const <String, dynamic>{};
    final type = def['type']?.toString() ?? 'proxy';
    final srv = def['server']?.toString() ?? '';
    final prt = def['port']?.toString() ?? '';
    final profilePart =
        sourceProfileLabel != null && sourceProfileLabel!.trim().isNotEmpty
        ? ' · ${sourceProfileLabel!.trim()}'
        : '';
    final endpointPart = srv.isNotEmpty
        ? ' ($srv${prt.isNotEmpty ? ':$prt' : ''})'
        : '';
    return '$type$profilePart$endpointPart';
  }

  static const _sentinel = Object();

  ChainProxyConfig copyWith({
    bool? enabled,
    ChainProxySource? source,
    ChainProxyProtocol? protocol,
    String? name,
    String? server,
    Object? port = _sentinel,
    String? username,
    String? password,
    bool? udp,
    Object? sourceProfileId = _sentinel,
    Object? sourceProfileLabel = _sentinel,
    Object? sourceProxyName = _sentinel,
    Object? sourceProxyDefinition = _sentinel,
    Object? frontProxy = _sentinel,
  }) {
    return ChainProxyConfig(
      enabled: enabled ?? this.enabled,
      source: source ?? this.source,
      protocol: protocol ?? this.protocol,
      name: name ?? this.name,
      server: server ?? this.server,
      port: identical(port, _sentinel) ? this.port : port as int?,
      username: username ?? this.username,
      password: password ?? this.password,
      udp: udp ?? this.udp,
      sourceProfileId: identical(sourceProfileId, _sentinel)
          ? this.sourceProfileId
          : sourceProfileId as int?,
      sourceProfileLabel: identical(sourceProfileLabel, _sentinel)
          ? this.sourceProfileLabel
          : sourceProfileLabel as String?,
      sourceProxyName: identical(sourceProxyName, _sentinel)
          ? this.sourceProxyName
          : sourceProxyName as String?,
      sourceProxyDefinition: identical(sourceProxyDefinition, _sentinel)
          ? this.sourceProxyDefinition
          : sourceProxyDefinition as Map<String, dynamic>?,
      frontProxy: identical(frontProxy, _sentinel)
          ? this.frontProxy
          : frontProxy as String?,
    );
  }

  Map<String, dynamic> buildClashProxyMap(String dialerProxy) {
    if (source == ChainProxySource.manual) {
      return {
        'name': chainLandingProxyName,
        'type': protocol.name,
        'server': server.trim(),
        'port': port!,
        if (username.trim().isNotEmpty) 'username': username.trim(),
        if (password.isNotEmpty) 'password': password,
        if (protocol == ChainProxyProtocol.socks5) 'udp': udp,
        'dialer-proxy': dialerProxy,
      };
    }
    final cloned =
        json.decode(json.encode(sourceProxyDefinition!)) as Map<String, dynamic>;
    cloned['name'] = chainLandingProxyName;
    cloned['dialer-proxy'] = dialerProxy;
    return cloned;
  }

  /// Builds a standalone Clash proxy entry without any `dialer-proxy` hop.
  Map<String, dynamic> buildDirectClashProxyMap() {
    if (source == ChainProxySource.manual) {
      return {
        'name': directProxyName,
        'type': protocol.name,
        'server': server.trim(),
        'port': port!,
        if (username.trim().isNotEmpty) 'username': username.trim(),
        if (password.isNotEmpty) 'password': password,
        if (protocol == ChainProxyProtocol.socks5) 'udp': udp,
      };
    }
    final cloned =
        json.decode(json.encode(sourceProxyDefinition!)) as Map<String, dynamic>;
    cloned['name'] = directProxyName;
    cloned.remove('dialer-proxy');
    return cloned;
  }

  Map<String, Object?> toJson() {
    return {
      'enabled': enabled,
      'source': source.name,
      'protocol': protocol.name,
      'name': name,
      'server': server,
      'port': port,
      'username': username,
      'password': password,
      'udp': udp,
      'sourceProfileId': sourceProfileId,
      'sourceProfileLabel': sourceProfileLabel,
      'sourceProxyName': sourceProxyName,
      'sourceProxyDefinition': sourceProxyDefinition,
      'frontProxy': frontProxy,
    };
  }

  factory ChainProxyConfig.fromJson(Map<String, Object?> json) {
    final sourceName = json['source']?.toString();
    final protocolName = json['protocol']?.toString();
    final rawDef = json['sourceProxyDefinition'];
    Map<String, dynamic>? def;
    if (rawDef is Map) {
      def = rawDef.map((key, value) => MapEntry(key.toString(), value));
    }
    final rawPort = json['port'];
    final parsedPort = switch (rawPort) {
      int() => rawPort,
      num() => rawPort.toInt(),
      String() => int.tryParse(rawPort),
      _ => null,
    };
    final rawProfileId = json['sourceProfileId'];
    final parsedProfileId = switch (rawProfileId) {
      int() => rawProfileId,
      num() => rawProfileId.toInt(),
      String() => int.tryParse(rawProfileId),
      _ => null,
    };
    return ChainProxyConfig(
      enabled: json['enabled'] == true,
      source: ChainProxySource.values.firstWhere(
        (item) => item.name == sourceName,
        orElse: () => ChainProxySource.manual,
      ),
      protocol: ChainProxyProtocol.values.firstWhere(
        (item) => item.name == protocolName,
        orElse: () => ChainProxyProtocol.socks5,
      ),
      name: json['name']?.toString() ?? '',
      server: json['server']?.toString() ?? '',
      port: parsedPort,
      username: json['username']?.toString() ?? '',
      password: json['password']?.toString() ?? '',
      udp: json['udp'] is bool ? json['udp'] as bool : true,
      sourceProfileId: parsedProfileId,
      sourceProfileLabel: json['sourceProfileLabel']?.toString(),
      sourceProxyName: json['sourceProxyName']?.toString(),
      sourceProxyDefinition: def,
      frontProxy: json['frontProxy']?.toString(),
    );
  }

  /// Parses common manual proxy formats:
  /// - `socks5://user:pass@host:port` / `socks://...` / `http://user:pass@host:port`
  /// - `user:pass@host:port`
  /// - `host:port:user:pass` / `[ipv6]:port:user:pass`
  /// - `host:port` / `[ipv6]:port`
  static ChainProxyConfig? tryParseQuickInput(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) {
      return null;
    }
    if (trimmed.contains('://')) {
      final uri = Uri.tryParse(trimmed);
      if (uri == null || uri.host.isEmpty || uri.port <= 0 || uri.port > 65535) {
        return null;
      }
      final scheme = uri.scheme.toLowerCase();
      final protocol = scheme.startsWith('http')
          ? ChainProxyProtocol.http
          : ChainProxyProtocol.socks5;
      var username = '';
      var password = '';
      if (uri.userInfo.isNotEmpty) {
        final colon = uri.userInfo.indexOf(':');
        if (colon == -1) {
          username = Uri.decodeComponent(uri.userInfo);
        } else {
          username = Uri.decodeComponent(uri.userInfo.substring(0, colon));
          password = Uri.decodeComponent(uri.userInfo.substring(colon + 1));
        }
      }
      final remark = uri.fragment.isNotEmpty
          ? Uri.decodeComponent(uri.fragment)
          : '';
      return ChainProxyConfig(
        source: ChainProxySource.manual,
        protocol: protocol,
        name: remark,
        server: uri.host,
        port: uri.port,
        username: username,
        password: password,
      );
    }

    if (trimmed.contains('@')) {
      final at = trimmed.lastIndexOf('@');
      final authPart = trimmed.substring(0, at);
      final hostPortPart = trimmed.substring(at + 1);
      final parsedHostPort = _splitHostPort(hostPortPart);
      if (parsedHostPort == null) {
        return null;
      }
      final colon = authPart.indexOf(':');
      final username = colon == -1 ? authPart : authPart.substring(0, colon);
      final password = colon == -1 ? '' : authPart.substring(colon + 1);
      return ChainProxyConfig(
        source: ChainProxySource.manual,
        protocol: ChainProxyProtocol.socks5,
        server: parsedHostPort.$1,
        port: parsedHostPort.$2,
        username: username,
        password: password,
      );
    }

    if (trimmed.startsWith('[')) {
      final closeBracket = trimmed.indexOf(']');
      if (closeBracket <= 1) {
        return null;
      }
      final host = trimmed.substring(1, closeBracket);
      final rest = trimmed.substring(closeBracket + 1);
      if (!rest.startsWith(':')) {
        return null;
      }
      final parts = rest.substring(1).split(':');
      final port = int.tryParse(parts[0]);
      if (port == null || port <= 0 || port > 65535) {
        return null;
      }
      final username = parts.length >= 2 ? parts[1] : '';
      final password = parts.length >= 3 ? parts.sublist(2).join(':') : '';
      return ChainProxyConfig(
        source: ChainProxySource.manual,
        protocol: ChainProxyProtocol.socks5,
        server: host,
        port: port,
        username: username,
        password: password,
      );
    }

    final parts = trimmed.split(':');
    if (parts.length < 2) {
      return null;
    }
    final host = parts[0].trim();
    final port = int.tryParse(parts[1].trim());
    if (host.isEmpty || port == null || port <= 0 || port > 65535) {
      return null;
    }
    final username = parts.length >= 3 ? parts[2].trim() : '';
    final password = parts.length >= 4 ? parts.sublist(3).join(':') : '';
    return ChainProxyConfig(
      source: ChainProxySource.manual,
      protocol: ChainProxyProtocol.socks5,
      server: host,
      port: port,
      username: username,
      password: password,
    );
  }

  static (String, int)? _splitHostPort(String value) {
    final trimmed = value.trim();
    if (trimmed.startsWith('[')) {
      final close = trimmed.indexOf(']');
      if (close <= 1) return null;
      final host = trimmed.substring(1, close);
      final rest = trimmed.substring(close + 1);
      if (!rest.startsWith(':')) return null;
      final port = int.tryParse(rest.substring(1));
      if (port == null || port <= 0 || port > 65535) return null;
      return (host, port);
    }
    final colon = trimmed.lastIndexOf(':');
    if (colon <= 0) return null;
    final host = trimmed.substring(0, colon).trim();
    final port = int.tryParse(trimmed.substring(colon + 1).trim());
    if (host.isEmpty || port == null || port <= 0 || port > 65535) {
      return null;
    }
    return (host, port);
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is ChainProxyConfig &&
        other.enabled == enabled &&
        other.source == source &&
        other.protocol == protocol &&
        other.name == name &&
        other.server == server &&
        other.port == port &&
        other.username == username &&
        other.password == password &&
        other.udp == udp &&
        other.sourceProfileId == sourceProfileId &&
        other.sourceProfileLabel == sourceProfileLabel &&
        other.sourceProxyName == sourceProxyName &&
        const DeepCollectionEquality().equals(
          other.sourceProxyDefinition,
          sourceProxyDefinition,
        ) &&
        other.frontProxy == frontProxy;
  }

  @override
  int get hashCode => Object.hash(
    enabled,
    source,
    protocol,
    name,
    server,
    port,
    username,
    password,
    udp,
    sourceProfileId,
    sourceProfileLabel,
    sourceProxyName,
    const DeepCollectionEquality().hash(sourceProxyDefinition),
    frontProxy,
  );
}
