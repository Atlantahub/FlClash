import 'dart:io';

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/core/controller.dart';
import 'package:fl_clash/database/database.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';
import 'package:path/path.dart';

Future<List<ChainProxyCandidate>> loadProfileProxyCandidates(
  Profile profile, {
  CoreController? core,
  Database? db,
}) async {
  final activeCore = core ?? coreController;
  final activeDb = db ?? database;

  if (profile.type == ProfileType.custom) {
    final customProxies = await activeDb.customProxiesDao.query().get();
    final candidates = <ChainProxyCandidate>[];
    for (final proxy in customProxies) {
      final def = Map<String, dynamic>.from(proxy.definition);
      final name = def['name']?.toString() ?? proxy.name;
      if (name.trim().isEmpty) continue;
      candidates.add(
        ChainProxyCandidate(
          name: name,
          type: def['type']?.toString() ?? proxy.type,
          server: def['server']?.toString() ?? '',
          port: _parsePort(def['port']),
          definition: def,
        ),
      );
    }
    return candidates;
  }

  Map<String, dynamic> rawConfig = {};
  try {
    rawConfig = await activeCore.readConfig(profile.id);
  } catch (_) {
    final path = await appPath.getProfilePath(profile.id.toString());
    final file = File(path);
    if (await file.exists()) {
      final decoded = loadPlainYaml(await file.readAsString());
      if (decoded is Map) {
        rawConfig = decoded.map((k, v) => MapEntry(k.toString(), v));
      }
    }
  }

  final seenNames = <String>{};
  final candidates = <ChainProxyCandidate>[];

  void collectFromList(Object? rawList) {
    if (rawList is! List) return;
    for (final item in rawList) {
      if (item is! Map) continue;
      final def = item.map((k, v) => MapEntry(k.toString(), v));
      final name = def['name']?.toString().trim() ?? '';
      final type = def['type']?.toString().trim() ?? '';
      if (name.isEmpty || type.isEmpty || !seenNames.add(name)) {
        continue;
      }
      candidates.add(
        ChainProxyCandidate(
          name: name,
          type: type,
          server: def['server']?.toString() ?? '',
          port: _parsePort(def['port']),
          definition: def,
        ),
      );
    }
  }

  collectFromList(rawConfig['proxies']);

  final providers = rawConfig['proxy-providers'];
  if (providers is Map) {
    final providersDir = await appPath.getProviderDirPath(
      profile.id,
      proxiesProviderDirectoryName,
    );
    for (final entry in providers.entries) {
      final key = entry.key.toString();
      final value = entry.value;
      if (value is! Map) continue;
      final type = value['type']?.toString();
      if (type == 'inline') {
        collectFromList(value['payload']);
        continue;
      }
      String? filePath;
      if (type == 'file' && value['path'] is String) {
        final rawPath = value['path'] as String;
        filePath = isAbsolute(rawPath)
            ? rawPath
            : join(await appPath.profilesPath, rawPath);
      } else if (value['url'] is String &&
          (value['url'] as String).isNotEmpty) {
        final url = value['url'] as String;
        final candidateA = join(providersDir, '$key@$url'.toMd5());
        final candidateB = join(providersDir, url.toMd5());
        if (File(candidateA).existsSync()) {
          filePath = candidateA;
        } else if (File(candidateB).existsSync()) {
          filePath = candidateB;
        }
      }
      if (filePath != null && File(filePath).existsSync()) {
        try {
          final parsed = loadPlainYaml(await File(filePath).readAsString());
          if (parsed is Map) {
            collectFromList(parsed['proxies']);
          }
        } catch (_) {}
      }
    }
  }

  return candidates;
}

int? _parsePort(Object? raw) => switch (raw) {
  int() => raw,
  num() => raw.toInt(),
  String() => int.tryParse(raw),
  _ => null,
};
