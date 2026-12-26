import 'package:collection/collection.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/clash_config.dart';
import 'package:fl_clash/models/common.dart';
import 'package:flutter/foundation.dart';

enum TrafficSubTab { overview, candidates, savings }

enum TrafficTimeRange {
  hour1,
  hours24,
  days3,
  days7,
  days30;

  Duration get span => switch (this) {
    hour1 => const Duration(hours: 1),
    hours24 => const Duration(hours: 24),
    days3 => const Duration(days: 3),
    days7 => const Duration(days: 7),
    days30 => const Duration(days: 30),
  };

  int get barCount => switch (this) {
    hour1 => 12,
    hours24 => 24,
    days3 => 18,
    days7 => 14,
    days30 => 30,
  };

  Duration get barStep => switch (this) {
    hour1 => const Duration(minutes: 5),
    hours24 => const Duration(hours: 1),
    days3 => const Duration(hours: 4),
    days7 => const Duration(hours: 12),
    days30 => const Duration(days: 1),
  };
}

enum TrafficDimension { domain, app, rule }

enum TrafficSortColumn { total, download, upload, proxyShare }

enum TrafficRouteKind { proxy, direct, reject }

TrafficRouteKind classifyTrafficChain(List<String> chains) {
  final exit = chains.firstOrNull?.toUpperCase() ?? '';
  if (exit.isEmpty || exit == 'DIRECT' || exit == 'PASS') {
    return TrafficRouteKind.direct;
  }
  if (exit == 'REJECT' || exit == 'REJECT-DROP') {
    return TrafficRouteKind.reject;
  }
  return TrafficRouteKind.proxy;
}

final _ipv4Pattern = RegExp(r'^(?:\d{1,3}\.){3}\d{1,3}$');

const _compoundPublicSuffixes = {
  'co.uk',
  'org.uk',
  'ac.uk',
  'com.cn',
  'net.cn',
  'org.cn',
  'gov.cn',
  'edu.cn',
  'com.hk',
  'com.tw',
  'co.jp',
  'ne.jp',
  'or.jp',
  'co.kr',
  'com.au',
  'com.sg',
};

String normalizeTrafficHost(String raw) {
  var value = raw.trim();
  if (value.startsWith('[') && value.endsWith(']')) {
    value = value.substring(1, value.length - 1);
  }
  return value.toLowerCase();
}

bool isIpv4Literal(String host) => _ipv4Pattern.hasMatch(host.trim());

bool isIpv6Literal(String host) {
  final cleaned = normalizeTrafficHost(host);
  return cleaned.contains(':');
}

bool isIpLiteral(String host) => isIpv4Literal(host) || isIpv6Literal(host);

String extractRegistrableDomain(String host) {
  final normalized = normalizeTrafficHost(host);
  if (normalized.isEmpty || isIpLiteral(normalized)) {
    return normalized;
  }
  final labels = normalized
      .split('.')
      .where((part) => part.isNotEmpty)
      .toList();
  if (labels.length <= 2) {
    return normalized;
  }
  final tailTwo = '${labels[labels.length - 2]}.${labels.last}';
  if (_compoundPublicSuffixes.contains(tailTwo) && labels.length >= 3) {
    return '${labels[labels.length - 3]}.$tailTwo';
  }
  return tailTwo;
}

@immutable
class TrafficSlice {
  const TrafficSlice({
    this.proxyUpload = 0,
    this.proxyDownload = 0,
    this.directUpload = 0,
    this.directDownload = 0,
    this.samples = 0,
  });

  factory TrafficSlice.fromJson(Map<String, Object?> json) {
    return TrafficSlice(
      proxyUpload: (json['pu'] as num?)?.toInt() ?? 0,
      proxyDownload: (json['pd'] as num?)?.toInt() ?? 0,
      directUpload: (json['du'] as num?)?.toInt() ?? 0,
      directDownload: (json['dd'] as num?)?.toInt() ?? 0,
      samples: (json['s'] as num?)?.toInt() ?? 0,
    );
  }

  final int proxyUpload;
  final int proxyDownload;
  final int directUpload;
  final int directDownload;
  final int samples;

  int get proxyTotal => proxyUpload + proxyDownload;

  int get directTotal => directUpload + directDownload;

  int get totalUpload => proxyUpload + directUpload;

  int get totalDownload => proxyDownload + directDownload;

  int get totalBytes => proxyTotal + directTotal;

  bool get isEmpty => totalBytes == 0 && samples == 0;

  TrafficSlice add({
    int proxyUp = 0,
    int proxyDown = 0,
    int directUp = 0,
    int directDown = 0,
    int sampleCount = 0,
  }) {
    return TrafficSlice(
      proxyUpload: proxyUpload + proxyUp,
      proxyDownload: proxyDownload + proxyDown,
      directUpload: directUpload + directUp,
      directDownload: directDownload + directDown,
      samples: samples + sampleCount,
    );
  }

  TrafficSlice operator +(TrafficSlice other) {
    return TrafficSlice(
      proxyUpload: proxyUpload + other.proxyUpload,
      proxyDownload: proxyDownload + other.proxyDownload,
      directUpload: directUpload + other.directUpload,
      directDownload: directDownload + other.directDownload,
      samples: samples + other.samples,
    );
  }

  Map<String, Object?> toJson() => {
    if (proxyUpload != 0) 'pu': proxyUpload,
    if (proxyDownload != 0) 'pd': proxyDownload,
    if (directUpload != 0) 'du': directUpload,
    if (directDownload != 0) 'dd': directDownload,
    if (samples != 0) 's': samples,
  };
}

@immutable
class TrafficBarSlot {
  const TrafficBarSlot({
    required this.start,
    required this.end,
    required this.slice,
  });

  final DateTime start;
  final DateTime end;
  final TrafficSlice slice;
}

@immutable
class MatchedQuickRule {
  const MatchedQuickRule({required this.rules, required this.primaryTarget});

  final List<Rule> rules;
  final String primaryTarget;

  bool get isDirect => primaryTarget.toUpperCase() == RuleTarget.DIRECT.value;
}

MatchedQuickRule? matchEntityQuickRule({
  required String key,
  required TrafficDimension dimension,
  required List<Rule> rules,
}) {
  if (rules.isEmpty || key.isEmpty) {
    return null;
  }
  final normalized = normalizeTrafficHost(key);
  final matched = <Rule>[];

  for (final rule in rules) {
    final content = (rule.content ?? '').trim().toLowerCase();
    if (content.isEmpty) {
      continue;
    }
    switch (dimension) {
      case TrafficDimension.domain:
        if (isIpLiteral(normalized)) {
          if (rule.ruleAction == RuleAction.IP_CIDR ||
              rule.ruleAction == RuleAction.IP_CIDR6) {
            final bareIp = content.split('/').first;
            if (bareIp == normalized) {
              matched.add(rule);
            }
          }
        } else {
          if (rule.ruleAction == RuleAction.DOMAIN && content == normalized) {
            matched.add(rule);
          } else if (rule.ruleAction == RuleAction.DOMAIN_SUFFIX) {
            final cleanSuffix = content.startsWith('.')
                ? content.substring(1)
                : content;
            if (normalized == cleanSuffix ||
                normalized.endsWith('.$cleanSuffix')) {
              matched.add(rule);
            }
          } else if (rule.ruleAction == RuleAction.DOMAIN_KEYWORD &&
              normalized.contains(content)) {
            matched.add(rule);
          }
        }
      case TrafficDimension.app:
        if (rule.ruleAction == RuleAction.PROCESS_NAME &&
            content == normalized) {
          matched.add(rule);
        }
      case TrafficDimension.rule:
        break;
    }
  }

  if (matched.isEmpty) {
    return null;
  }
  final target = matched.first.ruleTarget ?? RuleTarget.DIRECT.value;
  return MatchedQuickRule(rules: matched, primaryTarget: target);
}

@immutable
class TrafficEntityRow {
  const TrafficEntityRow({
    required this.key,
    required this.displayName,
    required this.subtitle,
    required this.dimension,
    required this.slice,
    required this.proxyShareOfTotalProxy,
    required this.isIp,
    this.matchedRule,
    this.savedDirectBytes = 0,
  });

  final String key;
  final String displayName;
  final String subtitle;
  final TrafficDimension dimension;
  final TrafficSlice slice;
  final double proxyShareOfTotalProxy;
  final bool isIp;
  final MatchedQuickRule? matchedRule;
  final int savedDirectBytes;

  bool get canCreateRule =>
      dimension == TrafficDimension.domain || dimension == TrafficDimension.app;
}

@immutable
class TrafficWindowSnapshot {
  const TrafficWindowSnapshot({
    required this.range,
    required this.windowStart,
    required this.windowEnd,
    required this.totals,
    required this.bars,
    required this.rows,
    required this.candidates,
    required this.savingsRows,
    required this.totalSavedBytes,
    required this.activeDirectRuleCount,
  });

  final TrafficTimeRange range;
  final DateTime windowStart;
  final DateTime windowEnd;
  final TrafficSlice totals;
  final List<TrafficBarSlot> bars;
  final List<TrafficEntityRow> rows;
  final List<TrafficEntityRow> candidates;
  final List<TrafficEntityRow> savingsRows;
  final int totalSavedBytes;
  final int activeDirectRuleCount;

  double get proxyRatio {
    final all = totals.totalBytes;
    if (all <= 0) {
      return 0;
    }
    return (totals.proxyTotal / all).clamp(0.0, 1.0);
  }

  double get directRatio {
    final all = totals.totalBytes;
    if (all <= 0) {
      return 0;
    }
    return (totals.directTotal / all).clamp(0.0, 1.0);
  }
}

Rule buildQuickRuleForEntity({
  required String key,
  required TrafficDimension dimension,
  required String target,
  RuleAction? overrideAction,
  String? overrideContent,
}) {
  final cleaned = key.trim();
  if (dimension == TrafficDimension.app) {
    return Rule(
      id: DateTime.now().microsecondsSinceEpoch,
      ruleAction: overrideAction ?? RuleAction.PROCESS_NAME,
      content: overrideContent ?? cleaned,
      ruleTarget: target,
    );
  }
  final normalized = normalizeTrafficHost(cleaned);
  if (isIpv4Literal(normalized)) {
    return Rule(
      id: DateTime.now().microsecondsSinceEpoch,
      ruleAction: overrideAction ?? RuleAction.IP_CIDR,
      content: overrideContent ?? '$normalized/32',
      ruleTarget: target,
      noResolve: true,
    );
  }
  if (isIpv6Literal(normalized)) {
    return Rule(
      id: DateTime.now().microsecondsSinceEpoch,
      ruleAction: overrideAction ?? RuleAction.IP_CIDR6,
      content: overrideContent ?? '$normalized/128',
      ruleTarget: target,
      noResolve: true,
    );
  }
  return Rule(
    id: DateTime.now().microsecondsSinceEpoch,
    ruleAction: overrideAction ?? RuleAction.DOMAIN_SUFFIX,
    content: overrideContent ?? normalized,
    ruleTarget: target,
  );
}

String resolveTrackerHost(TrackerInfo info) {
  final host = info.metadata.host.trim();
  if (host.isNotEmpty) {
    return normalizeTrafficHost(host);
  }
  return normalizeTrafficHost(info.metadata.destinationIP);
}

String resolveTrackerSubtitle(TrackerInfo info) {
  final process = info.metadata.process.trim();
  if (process.isNotEmpty) {
    return process;
  }
  final asn = info.metadata.destinationIPASN.trim();
  if (asn.isNotEmpty) {
    return asn;
  }
  return '';
}
