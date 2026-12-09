import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/action.dart';
import 'package:fl_clash/providers/app.dart';
import 'package:fl_clash/providers/config.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class ChainProxyNotifier extends Notifier<ChainProxyConfig> {
  @override
  ChainProxyConfig build() => const ChainProxyConfig();

  Future<void> hydrate() async {
    final map = await preferences.getChainProxyConfig();
    if (map == null || !ref.mounted) {
      return;
    }
    state = ChainProxyConfig.fromJson(map);
  }

  Future<void> setConfig(ChainProxyConfig next) async {
    final prev = state;
    if (prev == next) {
      return;
    }
    state = next;
    await preferences.saveChainProxyConfig(next.toJson());
    _applyIfNeeded(prev, next);
  }

  Future<void> setEnabled(bool enabled) async {
    await setConfig(state.copyWith(enabled: enabled));
  }

  Future<void> clear() async {
    final prev = state;
    const next = ChainProxyConfig();
    state = next;
    await preferences.saveChainProxyConfig(null);
    _applyIfNeeded(prev, next);
  }

  void _applyIfNeeded(ChainProxyConfig prev, ChainProxyConfig next) {
    if (!ref.mounted || !ref.read(initProvider)) {
      return;
    }
    final mode = ref.read(patchClashConfigProvider).mode;
    if (mode != Mode.global) {
      return;
    }
    final prevActive = prev.enabled && prev.isConfigured;
    final nextActive = next.enabled && next.isConfigured;
    if (prevActive || nextActive) {
      ref
          .read(setupActionProvider.notifier)
          .applyProfileDebounce(silence: true, force: true);
    }
  }
}

final chainProxyProvider =
    NotifierProvider<ChainProxyNotifier, ChainProxyConfig>(
      ChainProxyNotifier.new,
    );
