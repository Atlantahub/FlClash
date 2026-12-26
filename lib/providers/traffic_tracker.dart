import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:collection/collection.dart';
import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/action.dart';
import 'package:fl_clash/providers/app.dart';
import 'package:fl_clash/providers/database.dart';
import 'package:fl_clash/providers/state.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

const _storageFileName = 'traffic_tracker_v1.json';
const _maxHourlyBuckets = 24 * 31;
const _maxFiveMinBuckets = 28;
const _maxEntitiesPerDimension = 800;

int _epochFiveMin(DateTime time) => time.millisecondsSinceEpoch ~/ 300000;

int _epochHour(DateTime time) => time.millisecondsSinceEpoch ~/ 3600000;

class _TrackedConnection {
  _TrackedConnection({
    required this.host,
    required this.subtitle,
    required this.app,
    required this.rule,
    required this.routeKind,
    required this.upload,
    required this.download,
  });

  String host;
  String subtitle;
  String app;
  String rule;
  TrafficRouteKind routeKind;
  int upload;
  int download;
}

class _EntityAccumulator {
  _EntityAccumulator({required this.displayName, this.subtitle = ''});

  factory _EntityAccumulator.fromJson(Map<String, Object?> json) {
    final acc = _EntityAccumulator(
      displayName: (json['n'] as String?) ?? '',
      subtitle: (json['sub'] as String?) ?? '',
    );
    if (json['h'] case final Map<Object?, Object?> hourlyMap) {
      hourlyMap.forEach((k, v) {
        final bucket = int.tryParse(k.toString());
        if (bucket != null && v is Map) {
          acc.hourly[bucket] = TrafficSlice.fromJson(
            Map<String, Object?>.from(v),
          );
        }
      });
    }
    if (json['m'] case final Map<Object?, Object?> fiveMinMap) {
      fiveMinMap.forEach((k, v) {
        final bucket = int.tryParse(k.toString());
        if (bucket != null && v is Map) {
          acc.fiveMinutes[bucket] = TrafficSlice.fromJson(
            Map<String, Object?>.from(v),
          );
        }
      });
    }
    return acc;
  }

  String displayName;
  String subtitle;
  final Map<int, TrafficSlice> hourly = {};
  final Map<int, TrafficSlice> fiveMinutes = {};

  int get totalHistoricalBytes {
    var sum = 0;
    for (final slice in hourly.values) {
      sum += slice.totalBytes;
    }
    return sum;
  }

  void record({
    required int hourKey,
    required int fiveMinKey,
    required int proxyUp,
    required int proxyDown,
    required int directUp,
    required int directDown,
  }) {
    hourly[hourKey] = (hourly[hourKey] ?? const TrafficSlice()).add(
      proxyUp: proxyUp,
      proxyDown: proxyDown,
      directUp: directUp,
      directDown: directDown,
      sampleCount: 1,
    );
    fiveMinutes[fiveMinKey] = (fiveMinutes[fiveMinKey] ?? const TrafficSlice())
        .add(
          proxyUp: proxyUp,
          proxyDown: proxyDown,
          directUp: directUp,
          directDown: directDown,
          sampleCount: 1,
        );
  }

  TrafficSlice sumRange({
    required TrafficTimeRange range,
    required DateTime now,
  }) {
    if (range == TrafficTimeRange.hour1) {
      final minKey = _epochFiveMin(now.subtract(const Duration(minutes: 55)));
      var acc = const TrafficSlice();
      fiveMinutes.forEach((key, value) {
        if (key >= minKey) {
          acc = acc + value;
        }
      });
      return acc;
    }
    final minHour = _epochHour(
      now.subtract(range.span - const Duration(hours: 1)),
    );
    var acc = const TrafficSlice();
    hourly.forEach((key, value) {
      if (key >= minHour) {
        acc = acc + value;
      }
    });
    return acc;
  }

  int sumDirectSinceHour(int sinceHour) {
    var bytes = 0;
    hourly.forEach((key, value) {
      if (key >= sinceHour) {
        bytes += value.directTotal;
      }
    });
    return bytes;
  }

  void prune({required int minHour, required int minFiveMin}) {
    hourly.removeWhere((key, _) => key < minHour);
    fiveMinutes.removeWhere((key, _) => key < minFiveMin);
  }

  Map<String, Object?> toJson() => {
    'n': displayName,
    if (subtitle.isNotEmpty) 'sub': subtitle,
    if (hourly.isNotEmpty)
      'h': {
        for (final entry in hourly.entries)
          if (!entry.value.isEmpty) '${entry.key}': entry.value.toJson(),
      },
    if (fiveMinutes.isNotEmpty)
      'm': {
        for (final entry in fiveMinutes.entries)
          if (!entry.value.isEmpty) '${entry.key}': entry.value.toJson(),
      },
  };
}

@immutable
class TrafficTrackerUiState {
  const TrafficTrackerUiState({
    this.subTab = TrafficSubTab.overview,
    this.timeRange = TrafficTimeRange.hours24,
    this.dimension = TrafficDimension.domain,
    this.sortColumn = TrafficSortColumn.total,
    this.sortAscending = false,
    this.searchQuery = '',
    this.revision = 0,
  });

  final TrafficSubTab subTab;
  final TrafficTimeRange timeRange;
  final TrafficDimension dimension;
  final TrafficSortColumn sortColumn;
  final bool sortAscending;
  final String searchQuery;
  final int revision;

  TrafficTrackerUiState copyWith({
    TrafficSubTab? subTab,
    TrafficTimeRange? timeRange,
    TrafficDimension? dimension,
    TrafficSortColumn? sortColumn,
    bool? sortAscending,
    String? searchQuery,
    int? revision,
  }) {
    return TrafficTrackerUiState(
      subTab: subTab ?? this.subTab,
      timeRange: timeRange ?? this.timeRange,
      dimension: dimension ?? this.dimension,
      sortColumn: sortColumn ?? this.sortColumn,
      sortAscending: sortAscending ?? this.sortAscending,
      searchQuery: searchQuery ?? this.searchQuery,
      revision: revision ?? this.revision,
    );
  }
}

class TrafficTrackerController extends Notifier<TrafficTrackerUiState> {
  final Map<String, _TrackedConnection> _connections = {};
  final Map<int, TrafficSlice> _hourlyBuckets = {};
  final Map<int, TrafficSlice> _fiveMinBuckets = {};
  final Map<TrafficDimension, Map<String, _EntityAccumulator>> _entities = {
    TrafficDimension.domain: {},
    TrafficDimension.app: {},
    TrafficDimension.rule: {},
  };
  final Map<String, int> _directRuleAddedHour = {};

  Timer? _persistTimer;
  Timer? _publishTimer;
  bool _dirty = false;
  bool _loaded = false;
  int _seedId = 0;

  @override
  TrafficTrackerUiState build() {
    ref.onDispose(() {
      _persistTimer?.cancel();
      _publishTimer?.cancel();
    });
    ref.listen(initProvider, (prev, next) {
      if (next && !_loaded) {
        _loaded = true;
        unawaited(_loadFromDisk());
      }
    });
    if (!_loaded && ref.read(initProvider)) {
      _loaded = true;
      unawaited(_loadFromDisk());
    }
    return const TrafficTrackerUiState();
  }

  void setSubTab(TrafficSubTab tab) {
    if (state.subTab != tab) {
      state = state.copyWith(subTab: tab);
    }
  }

  void setTimeRange(TrafficTimeRange range) {
    if (state.timeRange != range) {
      state = state.copyWith(timeRange: range);
    }
  }

  void setDimension(TrafficDimension dimension) {
    if (state.dimension != dimension) {
      state = state.copyWith(dimension: dimension);
    }
  }

  void setSearchQuery(String query) {
    if (state.searchQuery != query) {
      state = state.copyWith(searchQuery: query);
    }
  }

  void toggleSort(TrafficSortColumn column) {
    if (state.sortColumn == column) {
      state = state.copyWith(sortAscending: !state.sortAscending);
    } else {
      state = state.copyWith(sortColumn: column, sortAscending: false);
    }
  }

  void onConnectionOpened(TrackerInfo info, {DateTime? now}) {
    final host = resolveTrackerHost(info);
    final subtitle = resolveTrackerSubtitle(info);
    final appName = info.metadata.process.trim().isNotEmpty
        ? info.metadata.process.trim()
        : (info.metadata.uid != 0 ? 'UID ${info.metadata.uid}' : 'System');
    final ruleName = info.ruleText.trim().isNotEmpty
        ? info.ruleText.trim()
        : 'MATCH';
    final routeKind = classifyTrafficChain(info.chains);

    final existing = _connections[info.id];
    if (existing == null) {
      _connections[info.id] = _TrackedConnection(
        host: host,
        subtitle: subtitle,
        app: appName,
        rule: ruleName,
        routeKind: routeKind,
        upload: 0,
        download: 0,
      );
      if (info.upload > 0 || info.download > 0) {
        _applyDelta(
          _connections[info.id]!,
          nextUpload: info.upload,
          nextDownload: info.download,
          at: now ?? DateTime.now(),
        );
      }
    } else {
      existing
        ..host = host.isNotEmpty ? host : existing.host
        ..subtitle = subtitle.isNotEmpty ? subtitle : existing.subtitle
        ..app = appName
        ..rule = ruleName
        ..routeKind = routeKind;
      _applyDelta(
        existing,
        nextUpload: info.upload,
        nextDownload: info.download,
        at: now ?? DateTime.now(),
      );
    }
  }

  void onTrafficUpdated(Map<String, RequestTraffic> traffic, {DateTime? now}) {
    if (traffic.isEmpty) {
      return;
    }
    final timestamp = now ?? DateTime.now();
    final log = ref.read(requestsProvider);
    traffic.forEach((id, sample) {
      var tracked = _connections[id];
      if (tracked == null) {
        final fromLog = log[id];
        if (fromLog == null) {
          return;
        }
        onConnectionOpened(fromLog, now: timestamp);
        tracked = _connections[id];
      }
      if (tracked != null) {
        _applyDelta(
          tracked,
          nextUpload: sample.upload,
          nextDownload: sample.download,
          at: timestamp,
        );
      }
    });
  }

  void syncConnectionsSnapshot(Iterable<TrackerInfo> infos, {DateTime? now}) {
    final timestamp = now ?? DateTime.now();
    for (final info in infos) {
      onConnectionOpened(info, now: timestamp);
    }
  }

  void onConnectionsClosed(Iterable<String> ids) {
    for (final id in ids) {
      _connections.remove(id);
    }
  }

  void recordSyntheticSample({
    required String host,
    String subtitle = '',
    String appName = '',
    String ruleName = 'MATCH',
    required TrafficRouteKind routeKind,
    required int uploadBytes,
    required int downloadBytes,
    DateTime? at,
  }) {
    final conn = _TrackedConnection(
      host: normalizeTrafficHost(host),
      subtitle: subtitle,
      app: appName.isEmpty ? 'System' : appName,
      rule: ruleName,
      routeKind: routeKind,
      upload: 0,
      download: 0,
    );
    _applyDelta(
      conn,
      nextUpload: uploadBytes,
      nextDownload: downloadBytes,
      at: at ?? DateTime.now(),
    );
    state = state.copyWith(revision: state.revision + 1);
  }

  void _applyDelta(
    _TrackedConnection conn, {
    required int nextUpload,
    required int nextDownload,
    required DateTime at,
  }) {
    final deltaUp = math.max(0, nextUpload - conn.upload);
    final deltaDown = math.max(0, nextDownload - conn.download);
    if (nextUpload > conn.upload) {
      conn.upload = nextUpload;
    }
    if (nextDownload > conn.download) {
      conn.download = nextDownload;
    }
    if (deltaUp == 0 && deltaDown == 0) {
      return;
    }
    if (conn.routeKind == TrafficRouteKind.reject) {
      return;
    }

    final isProxy = conn.routeKind == TrafficRouteKind.proxy;
    final proxyUp = isProxy ? deltaUp : 0;
    final proxyDown = isProxy ? deltaDown : 0;
    final directUp = isProxy ? 0 : deltaUp;
    final directDown = isProxy ? 0 : deltaDown;

    final hourKey = _epochHour(at);
    final fiveMinKey = _epochFiveMin(at);

    _hourlyBuckets[hourKey] = (_hourlyBuckets[hourKey] ?? const TrafficSlice())
        .add(
          proxyUp: proxyUp,
          proxyDown: proxyDown,
          directUp: directUp,
          directDown: directDown,
          sampleCount: 1,
        );
    _fiveMinBuckets[fiveMinKey] =
        (_fiveMinBuckets[fiveMinKey] ?? const TrafficSlice()).add(
          proxyUp: proxyUp,
          proxyDown: proxyDown,
          directUp: directUp,
          directDown: directDown,
          sampleCount: 1,
        );

    if (conn.host.isNotEmpty) {
      _putEntityDelta(
        dimension: TrafficDimension.domain,
        key: conn.host,
        displayName: conn.host,
        subtitle: conn.subtitle,
        hourKey: hourKey,
        fiveMinKey: fiveMinKey,
        proxyUp: proxyUp,
        proxyDown: proxyDown,
        directUp: directUp,
        directDown: directDown,
      );
    }
    if (conn.app.isNotEmpty) {
      _putEntityDelta(
        dimension: TrafficDimension.app,
        key: conn.app.toLowerCase(),
        displayName: conn.app,
        subtitle: '',
        hourKey: hourKey,
        fiveMinKey: fiveMinKey,
        proxyUp: proxyUp,
        proxyDown: proxyDown,
        directUp: directUp,
        directDown: directDown,
      );
    }
    if (conn.rule.isNotEmpty) {
      _putEntityDelta(
        dimension: TrafficDimension.rule,
        key: conn.rule.toLowerCase(),
        displayName: conn.rule,
        subtitle: '',
        hourKey: hourKey,
        fiveMinKey: fiveMinKey,
        proxyUp: proxyUp,
        proxyDown: proxyDown,
        directUp: directUp,
        directDown: directDown,
      );
    }

    _dirty = true;
    _schedulePublish();
    _schedulePersist();
  }

  void _putEntityDelta({
    required TrafficDimension dimension,
    required String key,
    required String displayName,
    required String subtitle,
    required int hourKey,
    required int fiveMinKey,
    required int proxyUp,
    required int proxyDown,
    required int directUp,
    required int directDown,
  }) {
    final map = _entities[dimension]!;
    final acc = map.putIfAbsent(
      key,
      () => _EntityAccumulator(displayName: displayName, subtitle: subtitle),
    );
    if (acc.subtitle.isEmpty && subtitle.isNotEmpty) {
      acc.subtitle = subtitle;
    }
    acc.record(
      hourKey: hourKey,
      fiveMinKey: fiveMinKey,
      proxyUp: proxyUp,
      proxyDown: proxyDown,
      directUp: directUp,
      directDown: directDown,
    );
  }

  void _schedulePublish() {
    if (_publishTimer?.isActive == true) {
      return;
    }
    _publishTimer = Timer(const Duration(milliseconds: 600), () {
      if (ref.mounted) {
        state = state.copyWith(revision: state.revision + 1);
      }
    });
  }

  void _schedulePersist() {
    if (!ref.mounted || !ref.read(initProvider)) {
      return;
    }
    if (_persistTimer?.isActive == true) {
      return;
    }
    _persistTimer = Timer(const Duration(seconds: 12), () {
      unawaited(flushToDisk());
    });
  }

  TrafficWindowSnapshot buildSnapshot({
    required List<Rule> activeRules,
    DateTime? referenceNow,
  }) {
    final now = referenceNow ?? DateTime.now();
    final range = state.timeRange;
    final bars = _buildBars(range, now);

    var totals = const TrafficSlice();
    for (final bar in bars) {
      totals = totals + bar.slice;
    }

    final windowStart = bars.firstOrNull?.start ?? now.subtract(range.span);
    final windowEnd = now;

    final currentMap = _entities[state.dimension]!;
    final query = state.searchQuery.trim().toLowerCase();
    final totalProxy = totals.proxyTotal;

    final rows = <TrafficEntityRow>[];
    currentMap.forEach((key, acc) {
      final slice = acc.sumRange(range: range, now: now);
      if (slice.totalBytes <= 0) {
        return;
      }
      if (query.isNotEmpty &&
          !acc.displayName.toLowerCase().contains(query) &&
          !acc.subtitle.toLowerCase().contains(query)) {
        return;
      }
      final matched = matchEntityQuickRule(
        key: acc.displayName,
        dimension: state.dimension,
        rules: activeRules,
      );
      final share = totalProxy > 0
          ? (slice.proxyTotal / totalProxy).clamp(0.0, 1.0)
          : 0.0;
      rows.add(
        TrafficEntityRow(
          key: key,
          displayName: acc.displayName,
          subtitle: acc.subtitle,
          dimension: state.dimension,
          slice: slice,
          proxyShareOfTotalProxy: share,
          isIp:
              state.dimension == TrafficDimension.domain &&
              isIpLiteral(acc.displayName),
          matchedRule: matched,
        ),
      );
    });

    _sortRows(rows, state.sortColumn, state.sortAscending);

    final domainMap = _entities[TrafficDimension.domain]!;
    final domainTotalProxy = math.max(1, totals.proxyTotal);
    final candidates = <TrafficEntityRow>[];
    final savingsRows = <TrafficEntityRow>[];
    var totalSaved = 0;

    final directRules = activeRules
        .where(
          (rule) =>
              (rule.ruleTarget ?? '').toUpperCase() ==
                  RuleTarget.DIRECT.value &&
              (rule.ruleAction == RuleAction.DOMAIN ||
                  rule.ruleAction == RuleAction.DOMAIN_SUFFIX ||
                  rule.ruleAction == RuleAction.IP_CIDR ||
                  rule.ruleAction == RuleAction.IP_CIDR6),
        )
        .toList();

    domainMap.forEach((key, acc) {
      final slice = acc.sumRange(range: range, now: now);
      final matched = matchEntityQuickRule(
        key: acc.displayName,
        dimension: TrafficDimension.domain,
        rules: activeRules,
      );
      final share = (slice.proxyTotal / domainTotalProxy).clamp(0.0, 1.0);
      final isIp = isIpLiteral(acc.displayName);

      if (matched == null && slice.proxyTotal > 0 && !isIp) {
        if (query.isEmpty ||
            acc.displayName.toLowerCase().contains(query) ||
            acc.subtitle.toLowerCase().contains(query)) {
          candidates.add(
            TrafficEntityRow(
              key: key,
              displayName: acc.displayName,
              subtitle: acc.subtitle,
              dimension: TrafficDimension.domain,
              slice: slice,
              proxyShareOfTotalProxy: share,
              isIp: false,
            ),
          );
        }
      }

      if (matched != null && matched.isDirect) {
        final addedHour = _directRuleAddedHour[normalizeTrafficHost(key)];
        final savedBytes = addedHour != null
            ? acc.sumDirectSinceHour(addedHour)
            : slice.directTotal;
        totalSaved += savedBytes;
        if (query.isEmpty ||
            acc.displayName.toLowerCase().contains(query) ||
            acc.subtitle.toLowerCase().contains(query)) {
          savingsRows.add(
            TrafficEntityRow(
              key: key,
              displayName: acc.displayName,
              subtitle: acc.subtitle,
              dimension: TrafficDimension.domain,
              slice: slice,
              proxyShareOfTotalProxy: share,
              isIp: isIp,
              matchedRule: matched,
              savedDirectBytes: savedBytes,
            ),
          );
        }
      }
    });

    candidates.sort((a, b) => b.slice.proxyTotal.compareTo(a.slice.proxyTotal));
    savingsRows.sort(
      (a, b) => b.savedDirectBytes != a.savedDirectBytes
          ? b.savedDirectBytes.compareTo(a.savedDirectBytes)
          : b.slice.totalBytes.compareTo(a.slice.totalBytes),
    );

    return TrafficWindowSnapshot(
      range: range,
      windowStart: windowStart,
      windowEnd: windowEnd,
      totals: totals,
      bars: bars,
      rows: rows,
      candidates: candidates,
      savingsRows: savingsRows,
      totalSavedBytes: totalSaved,
      activeDirectRuleCount: directRules.length,
    );
  }

  void _sortRows(
    List<TrafficEntityRow> rows,
    TrafficSortColumn column,
    bool ascending,
  ) {
    int compare(TrafficEntityRow a, TrafficEntityRow b) {
      final order = switch (column) {
        TrafficSortColumn.total => a.slice.totalBytes.compareTo(
          b.slice.totalBytes,
        ),
        TrafficSortColumn.download => a.slice.totalDownload.compareTo(
          b.slice.totalDownload,
        ),
        TrafficSortColumn.upload => a.slice.totalUpload.compareTo(
          b.slice.totalUpload,
        ),
        TrafficSortColumn.proxyShare => a.slice.proxyTotal.compareTo(
          b.slice.proxyTotal,
        ),
      };
      if (order != 0) {
        return ascending ? order : -order;
      }
      return a.displayName.compareTo(b.displayName);
    }

    rows.sort(compare);
  }

  List<TrafficBarSlot> _buildBars(TrafficTimeRange range, DateTime now) {
    final count = range.barCount;
    if (range == TrafficTimeRange.hour1) {
      final currentSlot = _epochFiveMin(now);
      return [
        for (var i = count - 1; i >= 0; i--)
          () {
            final key = currentSlot - i;
            final start = DateTime.fromMillisecondsSinceEpoch(key * 300000);
            return TrafficBarSlot(
              start: start,
              end: start.add(const Duration(minutes: 5)),
              slice: _fiveMinBuckets[key] ?? const TrafficSlice(),
            );
          }(),
      ];
    }

    final hoursPerBar = range.barStep.inHours;
    final currentHour = _epochHour(now);
    final alignedCurrent = (currentHour ~/ hoursPerBar) * hoursPerBar;

    return [
      for (var i = count - 1; i >= 0; i--)
        () {
          final startHour = alignedCurrent - i * hoursPerBar;
          var sum = const TrafficSlice();
          for (var h = 0; h < hoursPerBar; h++) {
            if (_hourlyBuckets[startHour + h] case final bucket?) {
              sum = sum + bucket;
            }
          }
          final start = DateTime.fromMillisecondsSinceEpoch(
            startHour * 3600000,
          );
          return TrafficBarSlot(
            start: start,
            end: start.add(Duration(hours: hoursPerBar)),
            slice: sum,
          );
        }(),
    ];
  }

  Rule addQuickRule({
    required String entityKey,
    required TrafficDimension dimension,
    String target = 'DIRECT',
    RuleAction? overrideAction,
    String? overrideContent,
  }) {
    final baseRule = buildQuickRuleForEntity(
      key: entityKey,
      dimension: dimension,
      target: target,
      overrideAction: overrideAction,
      overrideContent: overrideContent,
    );
    final rule = baseRule.copyWith(id: baseRule.id + (++_seedId));

    final currentProfile = ref.read(currentProfileProvider);
    if (currentProfile != null && currentProfile.type == ProfileType.custom) {
      ref.read(profileRulesProvider(currentProfile.id).notifier).put(rule);
      ref
          .read(setupActionProvider.notifier)
          .applyProfileDebounce(silence: true);
    } else {
      ref.read(globalRulesProvider.notifier).put(rule);
    }

    if (target.toUpperCase() == RuleTarget.DIRECT.value &&
        dimension == TrafficDimension.domain) {
      final content = normalizeTrafficHost(overrideContent ?? entityKey);
      _directRuleAddedHour[content] = _epochHour(DateTime.now());
      _dirty = true;
      _schedulePersist();
    }

    state = state.copyWith(revision: state.revision + 1);
    return rule;
  }

  int addBatchDirectRules(
    Iterable<TrafficEntityRow> candidates, {
    int max = 5,
  }) {
    final picked = candidates.take(max).toList();
    if (picked.isEmpty) {
      return 0;
    }
    final nowHour = _epochHour(DateTime.now());
    final rules = <Rule>[];
    for (final item in picked) {
      final base = buildQuickRuleForEntity(
        key: item.displayName,
        dimension: TrafficDimension.domain,
        target: RuleTarget.DIRECT.value,
      );
      rules.add(base.copyWith(id: base.id + (++_seedId)));
      _directRuleAddedHour[normalizeTrafficHost(item.displayName)] = nowHour;
    }

    final currentProfile = ref.read(currentProfileProvider);
    if (currentProfile != null && currentProfile.type == ProfileType.custom) {
      ref.read(profileRulesProvider(currentProfile.id).notifier).putAll(rules);
      ref
          .read(setupActionProvider.notifier)
          .applyProfileDebounce(silence: true);
    } else {
      ref.read(globalRulesProvider.notifier).putAll(rules);
    }

    _dirty = true;
    _schedulePersist();
    state = state.copyWith(revision: state.revision + 1);
    return rules.length;
  }

  void removeMatchedQuickRules(MatchedQuickRule matched) {
    final ids = matched.rules.map((item) => item.id).toSet();
    if (ids.isEmpty) {
      return;
    }
    for (final rule in matched.rules) {
      if (rule.content case final content?) {
        _directRuleAddedHour.remove(normalizeTrafficHost(content));
      }
    }
    final currentProfile = ref.read(currentProfileProvider);
    if (currentProfile != null && currentProfile.type == ProfileType.custom) {
      ref.read(profileRulesProvider(currentProfile.id).notifier).delAll(ids);
      ref
          .read(setupActionProvider.notifier)
          .applyProfileDebounce(silence: true);
    } else {
      ref.read(globalRulesProvider.notifier).delAll(ids);
    }
    _dirty = true;
    _schedulePersist();
    state = state.copyWith(revision: state.revision + 1);
  }

  Future<bool> exportReport(TrafficWindowSnapshot snapshot) async {
    final report = {
      'exportedAt': DateTime.now().toIso8601String(),
      'range': snapshot.range.name,
      'windowStart': snapshot.windowStart.toIso8601String(),
      'windowEnd': snapshot.windowEnd.toIso8601String(),
      'summary': {
        'proxyUploadBytes': snapshot.totals.proxyUpload,
        'proxyDownloadBytes': snapshot.totals.proxyDownload,
        'proxyTotalBytes': snapshot.totals.proxyTotal,
        'directUploadBytes': snapshot.totals.directUpload,
        'directDownloadBytes': snapshot.totals.directDownload,
        'directTotalBytes': snapshot.totals.directTotal,
        'proxyRatio': snapshot.proxyRatio,
        'samples': snapshot.totals.samples,
        'savedProxyBytes': snapshot.totalSavedBytes,
      },
      'timeline': [
        for (final slot in snapshot.bars)
          {
            'start': slot.start.toIso8601String(),
            'end': slot.end.toIso8601String(),
            'proxyBytes': slot.slice.proxyTotal,
            'directBytes': slot.slice.directTotal,
            'samples': slot.slice.samples,
          },
      ],
      'items': [
        for (final row in snapshot.rows)
          {
            'name': row.displayName,
            if (row.subtitle.isNotEmpty) 'processOrOrg': row.subtitle,
            'proxyShare': row.proxyShareOfTotalProxy,
            'downloadBytes': row.slice.totalDownload,
            'uploadBytes': row.slice.totalUpload,
            'totalBytes': row.slice.totalBytes,
            'proxyBytes': row.slice.proxyTotal,
            'directBytes': row.slice.directTotal,
            if (row.matchedRule != null)
              'ruleTarget': row.matchedRule!.primaryTarget,
          },
      ],
    };
    final formatted = const JsonEncoder.withIndent('  ').convert(report);
    final tempPath = await appPath.tempFilePath;
    final tempFile = File(tempPath);
    await tempFile.safeWriteAsString(formatted);
    final stamp = DateTime.now()
        .toIso8601String()
        .replaceAll(':', '-')
        .split('.')
        .first;
    final saved = await picker.saveFileWithPath(
      'proxy-traffic-$stamp.json',
      tempPath,
    );
    return saved != null;
  }

  Future<File?> _resolveStorageFile() async {
    if (!ref.mounted || !ref.read(initProvider)) {
      return null;
    }
    try {
      final dir = await appPath.homeDirPath;
      return File(p.join(dir, _storageFileName));
    } on MissingPluginException {
      return null;
    } catch (_) {
      return null;
    }
  }

  void _pruneOldBuckets() {
    final now = DateTime.now();
    final minHour = _epochHour(now) - _maxHourlyBuckets;
    final minFiveMin = _epochFiveMin(now) - _maxFiveMinBuckets;

    _hourlyBuckets.removeWhere((key, _) => key < minHour);
    _fiveMinBuckets.removeWhere((key, _) => key < minFiveMin);

    for (final map in _entities.values) {
      map.removeWhere((_, acc) {
        acc.prune(minHour: minHour, minFiveMin: minFiveMin);
        return acc.hourly.isEmpty && acc.fiveMinutes.isEmpty;
      });
      if (map.length > _maxEntitiesPerDimension) {
        final entries = map.entries.toList()
          ..sort(
            (a, b) => b.value.totalHistoricalBytes.compareTo(
              a.value.totalHistoricalBytes,
            ),
          );
        map
          ..clear()
          ..addEntries(entries.take(_maxEntitiesPerDimension));
      }
    }
  }

  Future<void> _loadFromDisk() async {
    final file = await _resolveStorageFile();
    if (file == null || !await file.exists()) {
      return;
    }
    try {
      final raw = await file.readAsString();
      final decoded = jsonDecode(raw);
      if (decoded is! Map) {
        return;
      }
      if (decoded['hourly'] case final Map<Object?, Object?> hourlyMap) {
        hourlyMap.forEach((k, v) {
          final key = int.tryParse(k.toString());
          if (key != null && v is Map) {
            _hourlyBuckets[key] = TrafficSlice.fromJson(
              Map<String, Object?>.from(v),
            );
          }
        });
      }
      if (decoded['fiveMin'] case final Map<Object?, Object?> fiveMap) {
        fiveMap.forEach((k, v) {
          final key = int.tryParse(k.toString());
          if (key != null && v is Map) {
            _fiveMinBuckets[key] = TrafficSlice.fromJson(
              Map<String, Object?>.from(v),
            );
          }
        });
      }
      if (decoded['entities'] case final Map<Object?, Object?> dimsMap) {
        for (final dim in TrafficDimension.values) {
          if (dimsMap[dim.name] case final Map<Object?, Object?> items) {
            final target = _entities[dim]!;
            items.forEach((k, v) {
              if (v is Map) {
                target[k.toString()] = _EntityAccumulator.fromJson(
                  Map<String, Object?>.from(v),
                );
              }
            });
          }
        }
      }
      if (decoded['directAdded'] case final Map<Object?, Object?> addedMap) {
        addedMap.forEach((k, v) {
          if (v is num) {
            _directRuleAddedHour[k.toString()] = v.toInt();
          }
        });
      }
      _pruneOldBuckets();
      if (ref.mounted) {
        state = state.copyWith(revision: state.revision + 1);
      }
    } catch (e) {
      commonPrint.log(
        'traffic_tracker load error: $e',
        logLevel: LogLevel.warning,
      );
    }
  }

  Future<void> flushToDisk() async {
    if (!_dirty) {
      return;
    }
    _dirty = false;
    _pruneOldBuckets();
    final file = await _resolveStorageFile();
    if (file == null) {
      return;
    }
    try {
      final payload = jsonEncode({
        'version': 1,
        'hourly': {
          for (final entry in _hourlyBuckets.entries)
            if (!entry.value.isEmpty) '${entry.key}': entry.value.toJson(),
        },
        'fiveMin': {
          for (final entry in _fiveMinBuckets.entries)
            if (!entry.value.isEmpty) '${entry.key}': entry.value.toJson(),
        },
        'entities': {
          for (final dim in TrafficDimension.values)
            dim.name: {
              for (final entry in _entities[dim]!.entries)
                entry.key: entry.value.toJson(),
            },
        },
        'directAdded': _directRuleAddedHour,
      });
      await file.safeWriteAsString(payload);
    } catch (e) {
      commonPrint.log(
        'traffic_tracker save error: $e',
        logLevel: LogLevel.warning,
      );
    }
  }
}

final trafficTrackerProvider =
    NotifierProvider<TrafficTrackerController, TrafficTrackerUiState>(
      TrafficTrackerController.new,
    );

final activeQuickRulesListProvider = Provider<List<Rule>>((ref) {
  final currentProfile = ref.watch(currentProfileProvider);
  if (currentProfile != null && currentProfile.type == ProfileType.custom) {
    return ref.watch(profileRulesProvider(currentProfile.id)).value ?? const [];
  }
  return ref.watch(globalRulesProvider).value ?? const [];
});

final availableRuleTargetsProvider = Provider<List<String>>((ref) {
  final groups = ref.watch(groupsProvider);
  final seen = <String>{RuleTarget.DIRECT.value, RuleTarget.REJECT.value};
  final ordered = <String>[RuleTarget.DIRECT.value, RuleTarget.REJECT.value];
  for (final group in groups) {
    if (group.name.isNotEmpty && seen.add(group.name)) {
      ordered.add(group.name);
    }
  }
  if (seen.add(GroupName.GLOBAL.name)) {
    ordered.add(GroupName.GLOBAL.name);
  }
  return ordered;
});

final trafficWindowSnapshotProvider = Provider<TrafficWindowSnapshot>((ref) {
  ref.watch(trafficTrackerProvider);
  final rules = ref.watch(activeQuickRulesListProvider);
  return ref
      .read(trafficTrackerProvider.notifier)
      .buildSnapshot(activeRules: rules);
});
