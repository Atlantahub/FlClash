import 'dart:async';

import 'package:fl_clash/common/chain_proxy_loader.dart';
import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/database/database.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/features/form/form.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/views/dashboard/layout.dart';
import 'package:fl_clash/views/dashboard/style.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'card.dart';

String directProxyLabel(BuildContext context) {
  final code = Localizations.localeOf(context).languageCode.toLowerCase();
  return code.startsWith('zh') ? '直连代理' : 'Direct proxy';
}

Future<void> showChainProxySheet(BuildContext context) {
  return showNestedSheet<void>(
    context,
    builder: (_) => const _CustomProxySheet(kind: _CustomProxyKind.chain),
  );
}

Future<void> showDirectProxySheet(BuildContext context) {
  return showNestedSheet<void>(
    context,
    builder: (_) => const _CustomProxySheet(kind: _CustomProxyKind.direct),
  );
}

class CustomProxySection extends StatelessWidget {
  const CustomProxySection({
    super.key,
    this.gap = 8.0,
    this.allowStack = false,
  });

  static const height = 48.0;
  static const _stackBreakpoint = 290.0;
  static const _padding = EdgeInsetsDirectional.fromSTEB(10, 0, 12, 0);
  static const _iconSize = 32.0;

  final double gap;
  final bool allowStack;

  @override
  Widget build(BuildContext context) {
    final scale = DashboardDensityScope.scaleOf(context);
    final appLocalizations = context.appLocalizations;
    final titles = [appLocalizations.proxyChains, directProxyLabel(context)];
    return LayoutBuilder(
      builder: (context, constraints) {
        if (allowStack && constraints.maxWidth < _stackBreakpoint * scale) {
          final showIcon = DashboardSwitchRow.iconFits(
            context,
            width: constraints.maxWidth,
            iconSize: _iconSize,
            padding: _padding,
            titles: titles,
          );
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 6,
            children: [
              ChainProxySection(showIcon: showIcon),
              DirectProxySection(showIcon: showIcon),
            ],
          );
        }
        final itemWidth = (constraints.maxWidth - gap) / 2;
        final showIcon = DashboardSwitchRow.iconFits(
          context,
          width: itemWidth,
          iconSize: _iconSize,
          padding: _padding,
          titles: titles,
        );
        return SizedBox(
          height: height * scale,
          child: Row(
            spacing: gap,
            children: [
              Expanded(child: ChainProxySection(showIcon: showIcon)),
              Expanded(child: DirectProxySection(showIcon: showIcon)),
            ],
          ),
        );
      },
    );
  }
}

class ChainProxySection extends ConsumerWidget {
  const ChainProxySection({super.key, this.showIcon});

  static const height = 48.0;

  final bool? showIcon;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final appLocalizations = context.appLocalizations;
    final chain = ref.watch(chainProxyProvider);
    final enabled = chain.isConfigured && chain.enabled;
    final global = ref.watch(
      patchClashConfigProvider.select((state) => state.mode == Mode.global),
    );
    final status = !enabled
        ? appLocalizations.disabled
        : global
        ? appLocalizations.enabled
        : '${appLocalizations.actionMode} → ${appLocalizations.global}';
    final scale = DashboardDensityScope.scaleOf(context);
    const padding = EdgeInsetsDirectional.fromSTEB(10, 0, 12, 0);
    const iconSize = 32.0;
    void configure() => unawaited(showChainProxySheet(context));

    return SizedBox(
      height: height * scale,
      child: LayoutBuilder(
        builder: (context, constraints) => DashboardSwitchRow(
          glyph: AppGlyphs.link,
          title: appLocalizations.proxyChains,
          subtitle: chain.isConfigured
              ? '$status · ${chain.displayTitle}'
              : appLocalizations.addCustomProxy,
          value: enabled,
          iconSize: iconSize,
          padding: padding,
          radius: DashboardCorner.block,
          showIcon:
              showIcon ??
              DashboardSwitchRow.iconFits(
                context,
                width: constraints.maxWidth,
                iconSize: iconSize,
                padding: padding,
                titles: [appLocalizations.proxyChains],
              ),
          onTap: configure,
          onChanged: (next) {
            if (!chain.isConfigured) {
              configure();
              return;
            }
            unawaited(ref.read(chainProxyProvider.notifier).setEnabled(next));
          },
        ),
      ),
    );
  }
}

class DirectProxySection extends ConsumerWidget {
  const DirectProxySection({super.key, this.showIcon});

  static const height = 48.0;

  final bool? showIcon;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final appLocalizations = context.appLocalizations;
    final direct = ref.watch(directProxyProvider);
    final enabled = direct.isConfigured && direct.enabled;
    final global = ref.watch(
      patchClashConfigProvider.select((state) => state.mode == Mode.global),
    );
    final status = !enabled
        ? appLocalizations.disabled
        : global
        ? appLocalizations.enabled
        : '${appLocalizations.actionMode} → ${appLocalizations.global}';
    final scale = DashboardDensityScope.scaleOf(context);
    const padding = EdgeInsetsDirectional.fromSTEB(10, 0, 12, 0);
    const iconSize = 32.0;
    final title = directProxyLabel(context);
    void configure() => unawaited(showDirectProxySheet(context));

    return SizedBox(
      height: height * scale,
      child: LayoutBuilder(
        builder: (context, constraints) => DashboardSwitchRow(
          glyph: AppGlyphs.send,
          title: title,
          subtitle: direct.isConfigured
              ? '$status · ${direct.directDisplayTitle}'
              : appLocalizations.addCustomProxy,
          value: enabled,
          iconSize: iconSize,
          padding: padding,
          radius: DashboardCorner.block,
          showIcon:
              showIcon ??
              DashboardSwitchRow.iconFits(
                context,
                width: constraints.maxWidth,
                iconSize: iconSize,
                padding: padding,
                titles: [title],
              ),
          onTap: configure,
          onChanged: (next) {
            if (!direct.isConfigured) {
              configure();
              return;
            }
            unawaited(ref.read(directProxyProvider.notifier).setEnabled(next));
          },
        ),
      ),
    );
  }
}

enum _CustomProxyKind { chain, direct }

class _CustomProxySheet extends ConsumerStatefulWidget {
  const _CustomProxySheet({required this.kind});

  final _CustomProxyKind kind;

  @override
  ConsumerState<_CustomProxySheet> createState() => _CustomProxySheetState();
}

class _CustomProxySheetState extends ConsumerState<_CustomProxySheet> {
  late ChainProxySource _source;
  late ChainProxyProtocol _protocol;
  late bool _enabled;
  late bool _udp;
  String? _frontProxy;

  late final TextEditingController _quickController;
  late final TextEditingController _nameController;
  late final TextEditingController _serverController;
  late final TextEditingController _portController;
  late final TextEditingController _usernameController;
  late final TextEditingController _passwordController;
  late final TextEditingController _subRemarkController;

  int? _selectedProfileId;
  String? _selectedProfileLabel;
  String? _selectedProxyName;
  Map<String, dynamic>? _selectedProxyDefinition;
  List<ChainProxyCandidate> _candidates = const [];
  bool _loadingCandidates = false;
  int _candidateRequest = 0;
  String? _error;

  bool get _isChain => widget.kind == _CustomProxyKind.chain;

  ChainProxyConfig _readConfig() =>
      _isChain ? ref.read(chainProxyProvider) : ref.read(directProxyProvider);

  ChainProxyConfig _watchConfig() =>
      _isChain ? ref.watch(chainProxyProvider) : ref.watch(directProxyProvider);

  @override
  void initState() {
    super.initState();
    final initial = _readConfig();
    _source = initial.source;
    _protocol = initial.protocol;
    _enabled = initial.isConfigured ? initial.enabled : true;
    _udp = initial.udp;
    _frontProxy = _isChain ? initial.frontProxy : null;

    _quickController = TextEditingController();
    _nameController = TextEditingController(
      text: initial.source == ChainProxySource.manual ? initial.name : '',
    );
    _serverController = TextEditingController(text: initial.server);
    _portController = TextEditingController(
      text: initial.port?.toString() ?? '',
    );
    _usernameController = TextEditingController(text: initial.username);
    _passwordController = TextEditingController(text: initial.password);
    _subRemarkController = TextEditingController(
      text: initial.source == ChainProxySource.subscription ? initial.name : '',
    );

    _selectedProfileId = initial.sourceProfileId;
    _selectedProfileLabel = initial.sourceProfileLabel;
    _selectedProxyName = initial.sourceProxyName;
    _selectedProxyDefinition = initial.sourceProxyDefinition;

    if (_source == ChainProxySource.subscription &&
        _selectedProfileId != null) {
      final profile = ref.read(profileProvider(_selectedProfileId));
      if (profile != null) {
        unawaited(_loadCandidates(profile, openPickerAfterLoad: false));
      }
    }
  }

  @override
  void dispose() {
    _quickController.dispose();
    _nameController.dispose();
    _serverController.dispose();
    _portController.dispose();
    _usernameController.dispose();
    _passwordController.dispose();
    _subRemarkController.dispose();
    super.dispose();
  }

  void _parseQuickInput() {
    final parsed = ChainProxyConfig.tryParseQuickInput(_quickController.text);
    if (parsed == null) {
      setState(() {
        _error =
            '无法识别格式，支持 ip:port:user:pass、ip:port、socks5://user:pass@ip:port 或 http://user:pass@ip:port';
      });
      return;
    }
    setState(() {
      _error = null;
      _protocol = parsed.protocol;
      _serverController.text = parsed.server;
      _portController.text = parsed.port?.toString() ?? '';
      _usernameController.text = parsed.username;
      _passwordController.text = parsed.password;
      if (parsed.name.isNotEmpty) {
        _nameController.text = parsed.name;
      }
    });
  }

  Future<void> _loadCandidates(
    Profile profile, {
    required bool openPickerAfterLoad,
  }) async {
    final request = ++_candidateRequest;
    setState(() {
      _loadingCandidates = true;
      _error = null;
    });
    try {
      final list = await loadProfileProxyCandidates(
        profile,
        core: ref.read(coreHandlerProvider),
        db: database,
      );
      if (!mounted || request != _candidateRequest) return;
      setState(() {
        _loadingCandidates = false;
        _candidates = list;
      });
      if (openPickerAfterLoad && _source == ChainProxySource.subscription) {
        if (list.isEmpty) {
          setState(() {
            _error = '「${profile.realLabel}」未解析到可用节点（若使用远程订阅缓存，请先切换并更新该配置一次）';
          });
          return;
        }
        await _pickCandidateNode();
      }
    } catch (e) {
      if (!mounted || request != _candidateRequest) return;
      setState(() {
        _loadingCandidates = false;
        if (_source == ChainProxySource.subscription) {
          _error = '读取配置节点失败: $e';
        }
      });
    }
  }

  Future<void> _pickSourceProfile() async {
    final profiles = ref.read(profilesProvider);
    if (profiles.isEmpty) {
      setState(() {
        _error = '暂无本地配置或订阅，请先导入配置';
      });
      return;
    }
    final currentId = ref.read(currentProfileIdProvider);
    final ordered = [
      for (final p in profiles)
        if (p.id != currentId) p,
      for (final p in profiles)
        if (p.id == currentId) p,
    ];
    final picked = await Navigator.of(context).push<Profile>(
      PagedSheetRoute(
        builder: (context) => SelectionSheet<Profile>(
          title: '选择来源配置 / 订阅',
          sections: [
            SelectionSection(
              items: ordered,
              subtitleBuilder: (_, item) => item.id == currentId
                  ? '当前使用中 · ${item.type.name}'
                  : item.type.name,
            ),
          ],
          labelBuilder: (item) => item.realLabel,
          selectedOf: (_) =>
              ordered.where((p) => p.id == _selectedProfileId).firstOrNull,
          onSelected: (item) => Navigator.of(context).pop(item),
        ),
      ),
    );
    if (picked == null || !mounted) {
      return;
    }
    setState(() {
      _selectedProfileId = picked.id;
      _selectedProfileLabel = picked.realLabel;
      _selectedProxyName = null;
      _selectedProxyDefinition = null;
      _candidates = const [];
    });
    await _loadCandidates(picked, openPickerAfterLoad: true);
  }

  Future<void> _pickCandidateNode() async {
    if (_candidates.isEmpty) {
      final profile = _selectedProfileId != null
          ? ref.read(profileProvider(_selectedProfileId))
          : null;
      if (profile != null) {
        await _loadCandidates(profile, openPickerAfterLoad: true);
      } else {
        await _pickSourceProfile();
      }
      return;
    }
    final picked = await Navigator.of(context).push<ChainProxyCandidate>(
      PagedSheetRoute(
        builder: (context) => SelectionSheet<ChainProxyCandidate>(
          title: _isChain ? '选择落地节点' : '选择直连代理节点',
          sections: [
            SelectionSection(
              label: _selectedProfileLabel,
              items: _candidates,
              subtitleBuilder: (_, item) => item.subtitle,
            ),
          ],
          labelBuilder: (item) => item.name,
          selectedOf: (_) => _candidates
              .where((c) => c.name == _selectedProxyName)
              .firstOrNull,
          onSelected: (item) => Navigator.of(context).pop(item),
        ),
      ),
    );
    if (picked == null || !mounted) {
      return;
    }
    setState(() {
      _error = null;
      _selectedProxyName = picked.name;
      _selectedProxyDefinition = picked.definition;
    });
  }

  Future<void> _pickFrontProxy() async {
    const reserved = {
      'DIRECT',
      'REJECT',
      'REJECT-DROP',
      'PASS',
      'GLOBAL',
      chainLandingProxyName,
      directProxyName,
    };
    final groups = ref.read(groupsProvider);
    final groupNames = <String>[];
    final nodeNames = <String>[];
    final seenNodes = <String>{};

    for (final group in groups) {
      if (group.name == GroupName.GLOBAL.name) {
        for (final proxy in group.all) {
          final isGroup = groups.any((g) => g.name == proxy.name);
          if (!isGroup &&
              !reserved.contains(proxy.name) &&
              seenNodes.add(proxy.name)) {
            nodeNames.add(proxy.name);
          }
        }
        continue;
      }
      if (!reserved.contains(group.name)) {
        groupNames.add(group.name);
      }
      for (final proxy in group.all) {
        final isGroup = groups.any((g) => g.name == proxy.name);
        if (!isGroup &&
            !reserved.contains(proxy.name) &&
            seenNodes.add(proxy.name)) {
          nodeNames.add(proxy.name);
        }
      }
    }

    final picked = await Navigator.of(context).push<String>(
      PagedSheetRoute(
        builder: (context) => SelectionSheet<String>(
          title: '前置中转节点',
          sections: [
            const SelectionSection(items: ['']),
            if (groupNames.isNotEmpty)
              SelectionSection(label: '策略组', items: groupNames),
            if (nodeNames.isNotEmpty)
              SelectionSection(label: '节点', items: nodeNames),
          ],
          labelBuilder: (item) => item.isEmpty ? '自动（跟随当前全局选中节点/策略组）' : item,
          selectedOf: (_) => _frontProxy ?? '',
          onSelected: (item) => Navigator.of(context).pop(item),
        ),
      ),
    );
    if (picked == null || !mounted) {
      return;
    }
    setState(() {
      _frontProxy = picked.isEmpty ? null : picked;
    });
  }

  Future<void> _handleClear() async {
    if (_isChain) {
      await ref.read(chainProxyProvider.notifier).clear();
    } else {
      await ref.read(directProxyProvider.notifier).clear();
    }
    if (!mounted) return;
    context.safeNestedPop();
  }

  Future<void> _handleSave() async {
    final current = _readConfig();
    late final ChainProxyConfig next;

    if (_source == ChainProxySource.manual) {
      final server = _serverController.text.trim();
      final port = int.tryParse(_portController.text.trim());
      if (server.isEmpty) {
        setState(() {
          _error = _isChain ? '请填写落地服务器 IP 或域名' : '请填写代理服务器 IP 或域名';
        });
        return;
      }
      if (port == null || port <= 0 || port > 65535) {
        setState(() {
          _error = '请填写有效端口 (1 - 65535)';
        });
        return;
      }
      next = current.copyWith(
        enabled: _enabled,
        source: ChainProxySource.manual,
        protocol: _protocol,
        name: _nameController.text.trim(),
        server: server,
        port: port,
        username: _usernameController.text.trim(),
        password: _passwordController.text,
        udp: _udp,
        frontProxy: _isChain ? _frontProxy : null,
      );
    } else {
      if (_selectedProxyDefinition == null ||
          _selectedProxyDefinition!.isEmpty) {
        setState(() {
          _error = _isChain
              ? '请选择一个其他配置/订阅中的节点作为落地节点'
              : '请选择一个其他配置/订阅中的节点作为直连代理';
        });
        return;
      }
      next = current.copyWith(
        enabled: _enabled,
        source: ChainProxySource.subscription,
        name: _subRemarkController.text.trim(),
        sourceProfileId: _selectedProfileId,
        sourceProfileLabel: _selectedProfileLabel,
        sourceProxyName: _selectedProxyName,
        sourceProxyDefinition: _selectedProxyDefinition,
        frontProxy: _isChain ? _frontProxy : null,
      );
    }

    if (_isChain) {
      await ref.read(chainProxyProvider.notifier).setConfig(next);
    } else {
      await ref.read(directProxyProvider.notifier).setConfig(next);
    }
    if (!mounted) return;
    dialogs.showBanner(
      _isChain ? '链式代理已保存' : '直连代理已保存',
      level: BannerLevel.success,
    );
    context.safeNestedPop();
  }

  @override
  Widget build(BuildContext context) {
    final appLocalizations = context.appLocalizations;
    final current = _watchConfig();
    final hasSavedConfig = current.isConfigured;

    return Scaffold(
      title: _isChain ? '链式代理落地节点' : '直连代理节点',
      iconActions: [
        if (hasSavedConfig)
          IconButtonData(
            glyph: AppGlyphs.delete,
            tooltip: '清除配置',
            onPressed: _handleClear,
          ),
      ],
      confirmationAction: IconButtonData(
        glyph: AppGlyphs.check,
        tooltip: appLocalizations.save,
        onPressed: _handleSave,
      ),
      body: ListView(
        padding: context.listInsets.page().copyWith(
          top: context.sectionsTopPadding,
          bottom: 24 + context.bottomInset,
        ),
        children: [
          ErrorBanner(message: _error),
          SegmentedControl<ChainProxySource>(
            size: TonalButtonSize.section,
            stretches: true,
            segments: const [
              (ChainProxySource.manual, '手动添加'),
              (ChainProxySource.subscription, '其他订阅节点'),
            ],
            value: _source,
            onChanged: (value) {
              setState(() {
                _source = value;
                _error = null;
              });
            },
          ),
          if (_source == ChainProxySource.manual) ...[
            generateSection(
              title: '快捷粘贴解析',
              footer:
                  '支持 ip:port:user:pass、ip:port、socks5://user:pass@ip:port 或 http://...',
              items: [
                FormRow(
                  title: '节点文本',
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    spacing: 6,
                    children: [
                      Flexible(
                        child: FormRowTextField(
                          controller: _quickController,
                          hintText: '粘贴代理串',
                          autocorrect: false,
                          enableSuggestions: false,
                        ),
                      ),
                      TonalButton(
                        size: TonalButtonSize.compact,
                        label: '解析',
                        onPressed: _parseQuickInput,
                      ),
                    ],
                  ),
                ),
              ],
            ),
            generateSection(
              title: '节点连接参数',
              items: [
                ListItem<ChainProxyProtocol>.options(
                  title: const Text('代理协议'),
                  options: ChainProxyProtocol.values,
                  value: _protocol,
                  textBuilder: (item) => item.name.toUpperCase(),
                  onChanged: (value) {
                    setState(() {
                      _protocol = value;
                    });
                  },
                ),
                FormRow(
                  title: '备注名称',
                  trailing: FormRowTextField(
                    controller: _nameController,
                    hintText: '可选',
                    inputFormatters: TextInputLimits.limit(
                      TextInputLimits.proxyName,
                    ),
                  ),
                ),
                FormRow(
                  title: '服务器 IP / 域名',
                  trailing: FormRowTextField(
                    controller: _serverController,
                    hintText: '必填',
                    autocorrect: false,
                    enableSuggestions: false,
                    inputFormatters: TextInputLimits.limit(
                      TextInputLimits.domain,
                    ),
                  ),
                ),
                FormRow(
                  title: '端口',
                  trailing: FormRowTextField(
                    controller: _portController,
                    hintText: '1 - 65535',
                    keyboardType: TextInputType.number,
                    inputFormatters: TextInputLimits.digitsOnly(
                      TextInputLimits.port,
                    ),
                  ),
                ),
                FormRow(
                  title: '用户名',
                  trailing: FormRowTextField(
                    controller: _usernameController,
                    hintText: appLocalizations.optional,
                    autocorrect: false,
                    enableSuggestions: false,
                    inputFormatters: TextInputLimits.limit(
                      TextInputLimits.userName,
                    ),
                  ),
                ),
                FormRow(
                  title: '密码',
                  trailing: FormRowSecretTextField(
                    controller: _passwordController,
                    hintText: appLocalizations.optional,
                    inputFormatters: TextInputLimits.limit(
                      TextInputLimits.password,
                    ),
                  ),
                ),
                if (_protocol == ChainProxyProtocol.socks5)
                  FormRow(
                    title: 'UDP 转发',
                    onPressed: () => setState(() => _udp = !_udp),
                    trailing: Switch(
                      value: _udp,
                      onChanged: (value) => setState(() => _udp = value),
                    ),
                  ),
              ],
            ),
          ] else
            generateSection(
              title: '从其他订阅 / 配置选取',
              footer: _selectedProxyDefinition == null
                  ? (_isChain
                        ? '将完整克隆所选节点的协议参数，并自动附加前置中转 (dialer-proxy)'
                        : '将完整克隆所选节点的协议参数并移除前置中转，直接使用该节点出站')
                  : '已选节点: ${_selectedProxyDefinition!['type']} · ${_selectedProxyDefinition!['server'] ?? ''}:${_selectedProxyDefinition!['port'] ?? ''}',
              items: [
                FormRow(
                  title: '来源配置',
                  onPressed: _pickSourceProfile,
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    spacing: 4,
                    children: [
                      Flexible(
                        child: Text(
                          _selectedProfileLabel ?? '点击选择订阅或配置',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: context.listTitleStyle.copyWith(
                            color: context.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                      const GlyphIcon(AppGlyphs.chevronForward),
                    ],
                  ),
                ),
                FormRow(
                  title: _isChain ? '落地节点' : '代理节点',
                  onPressed: _loadingCandidates ? null : _pickCandidateNode,
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    spacing: 4,
                    children: [
                      Flexible(
                        child: Text(
                          _loadingCandidates
                              ? '加载节点中...'
                              : (_selectedProxyName ?? '点击选择节点'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: context.listTitleStyle.copyWith(
                            color: context.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                      const GlyphIcon(AppGlyphs.chevronForward),
                    ],
                  ),
                ),
                FormRow(
                  title: '备注名称',
                  trailing: FormRowTextField(
                    controller: _subRemarkController,
                    hintText: '可选，默认显示原节点名',
                    inputFormatters: TextInputLimits.limit(
                      TextInputLimits.proxyName,
                    ),
                  ),
                ),
              ],
            ),
          generateSection(
            title: _isChain ? '生效与中转规则' : '生效规则',
            footer: _isChain
                ? '规则模式与直连模式不使用落地节点；仅在「全局」模式下开启链式代理时生效（本机 → 前置中转 → 落地节点 → 目标）。开启后将自动关闭直连代理。'
                : '规则模式与直连模式不使用直连代理；仅在「全局」模式下开启直连代理时生效（本机 → 直连代理 → 目标），无需前置中转。开启后将自动关闭链式代理。',
            items: [
              if (_isChain)
                FormRow(
                  title: '前置中转节点',
                  onPressed: _pickFrontProxy,
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    spacing: 4,
                    children: [
                      Flexible(
                        child: Text(
                          _frontProxy == null || _frontProxy!.isEmpty
                              ? '自动（当前全局选择）'
                              : _frontProxy!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: context.listTitleStyle.copyWith(
                            color: context.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                      const GlyphIcon(AppGlyphs.chevronForward),
                    ],
                  ),
                ),
              FormRow(
                title: _isChain ? '启用链式代理' : '启用直连代理',
                onPressed: () => setState(() => _enabled = !_enabled),
                trailing: Switch(
                  value: _enabled,
                  onChanged: (value) => setState(() => _enabled = value),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: _handleSave,
            child: Text(appLocalizations.save),
          ),
        ],
      ),
    );
  }
}
