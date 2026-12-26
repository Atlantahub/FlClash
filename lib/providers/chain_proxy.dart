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
    var counterpartDisabled = false;
    if (next.enabled && next.isConfigured && ref.mounted) {
      counterpartDisabled = await ref
          .read(directProxyProvider.notifier)
          .disableSilently();
    }
    _applyIfNeeded(prev, next, counterpartDisabled: counterpartDisabled);
  }

  Future<void> setEnabled(bool enabled) async {
    await setConfig(state.copyWith(enabled: enabled));
  }

  Future<bool> disableSilently() async {
    if (!state.enabled) {
      return false;
    }
    final wasActive = state.isConfigured;
    final next = state.copyWith(enabled: false);
    state = next;
    await preferences.saveChainProxyConfig(next.toJson());
    return wasActive;
  }

  Future<void> clear() async {
    final prev = state;
    const next = ChainProxyConfig();
    state = next;
    await preferences.saveChainProxyConfig(null);
    _applyIfNeeded(prev, next);
  }

  void _applyIfNeeded(
    ChainProxyConfig prev,
    ChainProxyConfig next, {
    bool counterpartDisabled = false,
  }) {
    if (!ref.mounted || !ref.read(initProvider)) {
      return;
    }
    final mode = ref.read(patchClashConfigProvider).mode;
    if (mode != Mode.global) {
      return;
    }
    final prevActive = prev.enabled && prev.isConfigured;
    final nextActive = next.enabled && next.isConfigured;
    if (prevActive || nextActive || counterpartDisabled) {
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

class DirectProxyNotifier extends Notifier<ChainProxyConfig> {
  @override
  ChainProxyConfig build() => const ChainProxyConfig();

  Future<void> hydrate() async {
    final map = await preferences.getDirectProxyConfig();
    if (map == null || !ref.mounted) {
      return;
    }
    final hydrated = ChainProxyConfig.fromJson(map).copyWith(frontProxy: null);
    state = hydrated;
    if (hydrated.enabled && hydrated.isConfigured && ref.mounted) {
      final chain = ref.read(chainProxyProvider);
      if (chain.enabled) {
        await ref.read(chainProxyProvider.notifier).disableSilently();
      }
    }
  }

  Future<void> setConfig(ChainProxyConfig next) async {
    final normalized = next.copyWith(frontProxy: null);
    final prev = state;
    if (prev == normalized) {
      return;
    }
    state = normalized;
    await preferences.saveDirectProxyConfig(normalized.toJson());
    var counterpartDisabled = false;
    if (normalized.enabled && normalized.isConfigured && ref.mounted) {
      counterpartDisabled = await ref
          .read(chainProxyProvider.notifier)
          .disableSilently();
    }
    _applyIfNeeded(prev, normalized, counterpartDisabled: counterpartDisabled);
  }

  Future<void> setEnabled(bool enabled) async {
    await setConfig(state.copyWith(enabled: enabled));
  }

  Future<bool> disableSilently() async {
    if (!state.enabled) {
      return false;
    }
    final wasActive = state.isConfigured;
    final next = state.copyWith(enabled: false);
    state = next;
    await preferences.saveDirectProxyConfig(next.toJson());
    return wasActive;
  }

  Future<void> clear() async {
    final prev = state;
    const next = ChainProxyConfig();
    state = next;
    await preferences.saveDirectProxyConfig(null);
    _applyIfNeeded(prev, next);
  }

  void _applyIfNeeded(
    ChainProxyConfig prev,
    ChainProxyConfig next, {
    bool counterpartDisabled = false,
  }) {
    if (!ref.mounted || !ref.read(initProvider)) {
      return;
    }
    final mode = ref.read(patchClashConfigProvider).mode;
    if (mode != Mode.global) {
      return;
    }
    final prevActive = prev.enabled && prev.isConfigured;
    final nextActive = next.enabled && next.isConfigured;
    if (prevActive || nextActive || counterpartDisabled) {
      ref
          .read(setupActionProvider.notifier)
          .applyProfileDebounce(silence: true, force: true);
    }
  }
}

final directProxyProvider =
    NotifierProvider<DirectProxyNotifier, ChainProxyConfig>(
      DirectProxyNotifier.new,
    );
