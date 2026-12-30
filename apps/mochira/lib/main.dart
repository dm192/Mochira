import 'animation_service.dart';
import 'community.dart';
import 'links.dart';
import 'marketplace.dart' show pack;
import 'package:http/http.dart' as http;
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'preview.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'platform.dart';

const accent = Color(0xffff66aa);
const languages = {
  'en': 'English',
  'zh-CN': '简体中文',
  'zh-TW': '繁體中文',
  'ja': '日本語',
  'ko': '한국어',
};
final platformProvider = Provider<MochiraPlatform>((ref) => LocalPlatform());

Future<void> main(List<String> args) async {
  WidgetsFlutterBinding.ensureInitialized();
  final catalog = jsonDecode(
    await rootBundle.loadString('assets/catalog.json'),
  );
  Values prefs = {};
  try {
    prefs = jsonDecode(await configFile.readAsString());
  } on FileSystemException {
    // Fresh installs have no settings until the first explicit change.
  } on FormatException {
    prefs = {};
  }
  runApp(
    ProviderScope(
      child: Mochira(
        catalog,
        prefs,
        initial: args.length == 1 ? args.first : null,
      ),
    ),
  );
}

String systemLanguage(Locale locale) {
  if (locale.languageCode == 'zh') {
    return locale.scriptCode == 'Hant' ||
            ['TW', 'HK', 'MO'].contains(locale.countryCode)
        ? 'zh-TW'
        : 'zh-CN';
  }
  return languages.containsKey(locale.languageCode)
      ? locale.languageCode
      : 'en';
}

class Mochira extends ConsumerStatefulWidget {
  const Mochira(this.catalog, this.prefs, {this.initial, super.key});
  final Values catalog, prefs;
  final String? initial;
  @override
  ConsumerState<Mochira> createState() => _MochiraState();
}

class _MochiraState extends ConsumerState<Mochira> {
  late final api = ref.read(platformProvider);
  late final AnimationService animations = DesktopAnimationService(api);
  ServiceStatus? feedbackStatus;
  late final prefs = widget.prefs;
  static const channel = MethodChannel('mochira/links');
  final nav = GlobalKey<NavigatorState>();
  String? imported;
  int libraryRevision = 0;
  bool processing = false;
  List<String> get trusted =>
      (prefs['trustedStores'] as List? ?? []).cast<String>();
  BuildContext get dialogContext => nav.currentState!.overlay!.context;

  Future<void> handleLink(String raw) async {
    if (processing || raw.isEmpty || !mounted) return;
    processing = true;
    final client = http.Client();
    try {
      final link = InstallLink.parse(raw);
      if (!trusted.contains(link.store)) {
        if (!await linkPrompt(
          dialogContext,
          t('trustStore'),
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [SelectableText(link.store), Text(t('trustHint'))],
          ),
          t('confirm'),
          t,
        )) {
          return;
        }
        await save('trustedStores', [...trusted, link.store]);
      }
      if (!mounted) return;
      setState(() => fetching = true);
      await link.preview(client, (data, file, hash) async {
        if (!mounted) return;
        setState(() => fetching = false);
        if (!await linkPrompt(
          dialogContext,
          t('importPack'),
          packagePreview(data, link.store, hash, t),
          t('importPack'),
          t,
        )) {
          return;
        }
        final result = await pack(['import', file.path, '--sha256', hash]);
        if (!mounted) return;
        final apply = await showDialog<bool>(
          context: dialogContext,
          builder: (ctx) => AlertDialog(
            title: Text(t('installed')),
            content: Text(t('libraryOnly')),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: Text(t('library')),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: Text(t('chooseApply')),
              ),
            ],
          ),
        );
        if (mounted && apply != null) {
          setState(() {
            page = 7;
            libraryRevision++;
            imported = apply ? result['path'] : null;
          });
        }
      });
    } catch (e) {
      if (mounted) {
        await linkPrompt(
          dialogContext,
          t('linkError'),
          Text(
            e is HttpException
                ? 'HTTP ${e.message}'
                : e.toString().contains('Version already occupied')
                ? t('occupied')
                : e.toString().contains('Upgrade Mochira')
                ? t('upgrade')
                : t('linkHint'),
          ),
          null,
          t,
        );
      }
    } finally {
      client.close();
      processing = false;
      if (mounted) setState(() => fetching = false);
    }
  }

  bool fetching = false;
  Future<void> portable(bool enable) async {
    try {
      await registerPortable(enable);
      if (mounted) {
        await linkPrompt(
          dialogContext,
          'Mochira',
          Text(t(enable ? 'linkOn' : 'linkOff')),
          null,
          t,
        );
      }
    } catch (_) {
      if (mounted) {
        await linkPrompt(
          dialogContext,
          t('linkError'),
          Text(t('linkHint')),
          null,
          t,
        );
      }
    }
  }

  int page = 0;
  int? size;
  String role = 'default';
  Values state = {};
  bool busy = false, reading = false;
  String? error;
  Timer? timer;
  int revision = 0;
  String get language => languages.containsKey(prefs['language'])
      ? prefs['language']
      : systemLanguage(WidgetsBinding.instance.platformDispatcher.locale);
  String t(String key) => widget.catalog['languages'][language][key] ?? key;
  bool yes(String name) => state[name] == true;
  static const pages = [
    'home',
    'themes',
    'feedback',
    'service',
    'settings',
    'about',
    'store',
    'library',
    'studio',
  ];
  static const icons = [
    Icons.space_dashboard_outlined,
    Icons.near_me_outlined,
    Icons.touch_app_outlined,
    Icons.memory_rounded,
    Icons.tune_rounded,
    Icons.info_outline_rounded,
    Icons.storefront_outlined,
    Icons.inventory_2_outlined,
    Icons.draw_outlined,
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      channel.setMethodCallHandler((call) async {
        if (call.method == 'open' && call.arguments is String) {
          unawaited(handleLink(call.arguments));
        }
      });
      try {
        final pending = await channel.invokeMethod<String>('ready');
        final raw = pending != null && pending.isNotEmpty
            ? pending
            : widget.initial;
        if (raw != null) await handleLink(raw);
      } on MissingPluginException {
        /* Widget test without a host runner. */
      }
    });
    refresh();
    timer = Timer.periodic(const Duration(seconds: 4), (_) {
      if (!busy && !reading) {
        refresh();
      }
    });
  }

  @override
  void dispose() {
    channel.setMethodCallHandler(null);
    timer?.cancel();
    super.dispose();
  }

  Future<void> refresh() async {
    final request = ++revision;
    reading = true;
    try {
      final status = await animations.getStatus();
      final result = status.raw;
      if (mounted && request == revision) {
        setState(() {
          feedbackStatus = status;
          state = {...result, if (!Platform.isMacOS) "enabled": status.enabled};
        });
      }
    } catch (e) {
      if (mounted && request == revision) {
        setState(() {
          error = '$e';
          state = {};
        });
      }
    } finally {
      if (request == revision) {
        reading = false;
      }
    }
  }

  Future<void> perform(Future<void> Function() job) async {
    if (busy) {
      return;
    }
    setState(() {
      busy = true;
      error = null;
      revision++;
    });
    try {
      await job();
    } catch (e) {
      error = '$e';
    }
    await refresh();
    if (mounted) {
      setState(() {
        busy = false;
      });
    }
  }

  Future<void> save(String key, Object value) async {
    setState(() {
      prefs[key] = value;
    });
    await configFile.parent.create(recursive: true);
    await configFile.writeAsString(jsonEncode(prefs), flush: true);
  }

  @override
  Widget build(BuildContext context) {
    ThemeData theme(Brightness brightness) {
      final dark = brightness == Brightness.dark;
      final palette =
          ColorScheme.fromSeed(
            seedColor: accent,
            brightness: brightness,
          ).copyWith(
            primary: dark ? const Color(0xffff94c0) : const Color(0xffad245f),
            surface: dark ? const Color(0xff251f2b) : Colors.white,
          );
      return ThemeData(
        useMaterial3: true,
        colorScheme: palette,
        scaffoldBackgroundColor: dark
            ? const Color(0xff1a161f)
            : const Color(0xfff8f6fa),
        dividerColor: palette.outlineVariant.withValues(alpha: .42),
      );
    }

    final parts = language.split('-');
    return MaterialApp(
      navigatorKey: nav,
      builder: (ctx, child) => Stack(
        children: [
          child!,
          if (fetching)
            const Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: LinearProgressIndicator(),
            ),
        ],
      ),
      title: 'Mochira',
      debugShowCheckedModeBanner: false,
      theme: theme(Brightness.light),
      darkTheme: theme(Brightness.dark),
      themeMode: switch (prefs['appearance']) {
        'dark' => ThemeMode.dark,
        'light' => ThemeMode.light,
        _ => ThemeMode.system,
      },
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      supportedLocales: const [
        Locale('en'),
        Locale('ja'),
        Locale('ko'),
        Locale('zh', 'CN'),
        Locale('zh', 'TW'),
      ],
      locale: Locale(parts.first, parts.length > 1 ? parts.last : null),
      home: Builder(builder: shell),
    );
  }

  Widget shell(BuildContext context) {
    navigatorContext = context;
    final wide = MediaQuery.sizeOf(context).width >= 860;
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      body: SafeArea(
        child: Row(
          children: [
            ColoredBox(
              color: colors.surface,
              child: SizedBox(
                width: wide ? 214 : 74,
                child: ListView(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 24,
                  ),
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(left: 6, bottom: 32),
                      child: Row(
                        children: [
                          Image.asset(
                            'assets/brand.png',
                            width: 38,
                            height: 38,
                          ),
                          if (wide)
                            const Flexible(
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  '  Mochira',
                                  style: TextStyle(
                                    fontWeight: FontWeight.w800,
                                    fontSize: 21,
                                    letterSpacing: -.6,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    for (final (i, key) in pages.indexed) ...[
                      if (i == 4) const Divider(height: 40),
                      Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: Tooltip(
                          message: t(key),
                          child: Material(
                            borderRadius: BorderRadius.circular(14),
                            color: i == page
                                ? accent.withValues(alpha: .16)
                                : Colors.transparent,
                            child: InkWell(
                              borderRadius: BorderRadius.circular(14),
                              onTap: () => setState(() {
                                page = i;
                                imported = null;
                              }),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 14,
                                  horizontal: 13,
                                ),
                                child: Row(
                                  children: [
                                    Icon(
                                      icons[i],
                                      size: 22,
                                      color: i == page
                                          ? colors.primary
                                          : colors.onSurfaceVariant,
                                    ),
                                    if (wide) ...[
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Text(
                                          t(key),
                                          style: TextStyle(
                                            color: i == page
                                                ? colors.primary
                                                : colors.onSurfaceVariant,
                                            fontWeight: i == page
                                                ? FontWeight.bold
                                                : FontWeight.w500,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            Expanded(
              child: Align(
                alignment: Alignment.topCenter,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1060),
                  child: ListView(
                    key: ValueKey(page),
                    padding: EdgeInsets.all(wide ? 36 : 18),
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              t(pages[page]),
                              style: const TextStyle(
                                fontSize: 29,
                                letterSpacing: -.9,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          if (busy)
                            const SizedBox.square(
                              dimension: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            ),
                          IconButton(
                            tooltip: t('refresh'),
                            onPressed: busy
                                ? null
                                : () {
                                    error = null;
                                    refresh();
                                  },
                            icon: const Icon(Icons.refresh_rounded),
                          ),
                        ],
                      ),
                      const SizedBox(height: 22),
                      if (error != null)
                        panel([
                          Text(
                            t('error'),
                            style: TextStyle(color: colors.error),
                          ),
                          SelectableText(error!),
                          IconButton(
                            onPressed: () => setState(() {
                              error = null;
                            }),
                            icon: const Icon(Icons.close),
                          ),
                        ]),
                      ...body(context),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget panel(List<Widget> items) => Card(
    elevation: 0,
    margin: const EdgeInsets.only(bottom: 16),
    color: Theme.of(navigatorContext).colorScheme.surface,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
    child: Padding(
      padding: const EdgeInsets.all(22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: items,
      ),
    ),
  );
  late BuildContext navigatorContext;
  Widget pair(String label, Widget trailing) => Row(
    children: [
      Expanded(
        child: Text(
          t(label),
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
      ),
      const SizedBox(width: 8),
      Flexible(child: trailing),
    ],
  );
  Widget action(
    String key,
    Future<void> Function()? handler, {
    bool primary = false,
  }) {
    final onTap = busy || handler == null ? null : () => perform(handler);
    return primary
        ? FilledButton(onPressed: onTap, child: Text(t(key)))
        : OutlinedButton(onPressed: onTap, child: Text(t(key)));
  }

  Widget toggle(
    String label,
    String field,
    Future<void> Function(bool)? handler,
  ) => pair(
    label,
    Switch(
      value: yes(field),
      onChanged: busy || handler == null
          ? null
          : (v) => perform(() => handler(v)),
    ),
  );
  Widget select(
    String label,
    String value,
    Map<String, String> items,
    Future<void> Function(String) handler,
  ) => pair(
    label,
    DropdownButton<String>(
      isExpanded: true,
      value: items.containsKey(value) ? value : null,
      items: items.entries
          .map(
            (e) => DropdownMenuItem(
              value: e.key,
              child: Text(e.value, overflow: TextOverflow.ellipsis),
            ),
          )
          .toList(),
      onChanged: busy ? null : (v) => perform(() => handler(v!)),
    ),
  );
  Future<void> confirm(
    String message,
    Future<void> Function() operation,
  ) async {
    final accepted = await showDialog<bool>(
      context: navigatorContext,
      builder: (ctx) => AlertDialog(
        title: const Text('Mochira'),
        content: Text(t(message)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(t('cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(t('confirm')),
          ),
        ],
      ),
    );
    if (accepted == true) {
      await operation();
    }
  }

  Widget guide() =>
      action('guide', () => showAsset('guide-$language.md', 'guide'));
  Future<void> showAsset(String name, String title) async {
    final text = await rootBundle.loadString('assets/$name');
    if (!mounted) {
      return;
    }
    await showDialog<void>(
      context: navigatorContext,
      builder: (ctx) => AlertDialog(
        title: Text(t(title)),
        content: SizedBox(
          width: 650,
          child: SingleChildScrollView(child: SelectableText(text)),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  List<Widget> body(BuildContext ctx) {
    if (page >= 6) {
      return [
        CommunityPage(
          page,
          t,
          (widget.catalog["roles"] as Values).keys.toList(),
          animations: animations,
          initialPath: page == 7 ? imported : null,
          key: ValueKey((page, libraryRevision)),
        ),
      ];
    }
    final colors = Theme.of(ctx).colorScheme;
    final roles = widget.catalog['roles'] as Values;
    final sizes = (state['sizes'] as List? ?? []).cast<int>();
    final px = size ?? state['size'] ?? 24;
    final running = yes('running');
    final canChange =
        running &&
        (!Platform.isLinux ||
            (yes('loaded') && (yes('compatible') || yes('enabled'))));
    final available = state.isNotEmpty && (!Platform.isMacOS || running);
    Widget badge(String key, bool good) => Chip(
      side: BorderSide.none,
      avatar: Icon(
        Icons.circle,
        size: 10,
        color: good ? const Color(0xff21a882) : colors.outline,
      ),
      label: Text(t(key)),
      backgroundColor: colors.surfaceContainerLow,
    );
    final effect = toggle(
      'feedback',
      'enabled',
      canChange ? animations.setEnabled : null,
    );
    final preview = CursorPreview(
      role: role,
      frames: roles[role],
      hint: t('tryHere'),
      size: px.toDouble(),
      speed: (state['speed'] ?? 1).toDouble(),
      rgb: state['rgb'] ?? 0xff66aa,
      intensity: (state['intensity'] ?? 1).toDouble(),
    );
    final controls = Wrap(
      spacing: 10,
      runSpacing: 8,
      children: [
        if (!yes('installed'))
          action('install', available ? api.installTheme : null, primary: true)
        else ...[
          action(
            'useTheme',
            available && yes('canApply') ? () => api.applyTheme(px) : null,
            primary: true,
          ),
          action(
            'restore',
            available && yes('canRestore') ? api.restoreTheme : null,
          ),
          if (page == 1)
            action(
              'uninstall',
              available && yes('managed') && !yes('active')
                  ? () => confirm('uninstall', api.uninstallTheme)
                  : null,
            ),
        ],
      ],
    );
    if (page == 0 || page == 1) {
      return [
        preview,
        const SizedBox(height: 16),
        panel([
          pair(
            'Mochira',
            badge(
              yes('active')
                  ? 'active'
                  : yes('installed')
                  ? 'installed'
                  : 'absent',
              yes('active'),
            ),
          ),
          if (state['current'] != null) pair('themes', Text(state['current'])),
          if (sizes.isNotEmpty && page == 1)
            select(
              Platform.isMacOS ? 'size' : 'sizePx',
              '$px',
              {for (var n in sizes) '$n': '$n'},
              (v) async {
                size = int.parse(v);
              },
            ),
          if (Platform.isMacOS) Text(t('macThemeHint')),
          if (Platform.isMacOS && !running) Text(t('requiresService')),
          if (yes('installed') && !yes('canApply') && !Platform.isMacOS)
            Text(t('unsupported')),
          controls,
          if (page == 1 && yes('active')) Text(t('managedOnly')),
        ]),
        if (page == 0)
          panel([
            pair('service', badge(running ? 'running' : 'stopped', running)),
            effect,
            if (!running)
              Align(
                alignment: Alignment.centerLeft,
                child: action('run', animations.start),
              ),
          ])
        else
          panel([
            pair('preview', Text('${roles.length}  /  $role')),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final name in roles.keys)
                  Tooltip(
                    message: name,
                    child: InkWell(
                      onTap: () => setState(() {
                        role = name;
                      }),
                      child: Container(
                        width: 66,
                        height: 64,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: role == name
                              ? const Color(0xff713958)
                              : const Color(0xff302939),
                          borderRadius: BorderRadius.circular(12),
                          border: role == name
                              ? Border.all(color: accent, width: 2)
                              : null,
                        ),
                        child: Image.asset('assets/$name-0.png', width: 36),
                      ),
                    ),
                  ),
              ],
            ),
          ]),
      ];
    }
    if (page == 2) {
      return [
        preview,
        const SizedBox(height: 16),
        panel([
          effect,
          if (!running) Text(t('requiresService')),
          if (!Platform.isMacOS && feedbackStatus != null) ...[
            pair('backend', Text(feedbackStatus!.capabilities.backend)),
            pair(
              'animationActive',
              badge(
                feedbackStatus!.effective ? 'running' : 'animationOff',
                feedbackStatus!.effective,
              ),
            ),
            Text(feedbackStatus!.capabilities.formats.join(' · ')),
            Text(
              t(
                feedbackStatus!.capabilities.layers
                    ? 'overlayLayers'
                    : 'linuxLayers',
              ),
            ),
            if (feedbackStatus!.profile != null) ...[
              Text(File(feedbackStatus!.profile!.path).uri.pathSegments.last),
              Wrap(
                children: [
                  action(
                    'restore',
                    running
                        ? () => confirm('restore', animations.resetProfile)
                        : null,
                  ),
                  action('library', () async {
                    setState(() {
                      page = 7;
                      imported = feedbackStatus!.profile!.path;
                      libraryRevision++;
                    });
                  }),
                ],
              ),
            ],
            if (!running) action('run', animations.start),
          ],
          if (Platform.isLinux && !canChange) ...[
            Text(t('patchHint')),
            guide(),
          ],
          if (Platform.isMacOS && running) ...[
            select(
              'animationMode',
              state['mode'] ?? 'automatic',
              {
                for (var v in ['automatic', 'native', 'image', 'highlight'])
                  v: t(v),
              },
              (v) => api.setFeedbackOptions({'mode': v}),
            ),
            Text(t(state['effective'] ?? 'animationUnverified')),
            for (final key in ['intensity', 'speed'])
              pair(
                key,
                Slider(
                  min: key == 'speed' ? 0.5 : 0,
                  max: key == 'speed' ? 2 : 1,
                  value: (state[key] ?? 1).toDouble(),
                  onChanged: busy
                      ? null
                      : (v) => setState(() {
                          state[key] = v;
                        }),
                  onChangeEnd: (v) =>
                      perform(() => api.setFeedbackOptions({key: v})),
                ),
              ),
            pair(
              'color',
              Wrap(
                children: [
                  for (var rgb in [0xff66aa, 0x8359ff, 0x27baa0, 0xf2ab32])
                    IconButton(
                      onPressed: busy
                          ? null
                          : () => perform(
                              () => api.setFeedbackOptions({'rgb': rgb}),
                            ),
                      icon: Icon(
                        state['rgb'] == rgb ? Icons.check_circle : Icons.circle,
                        color: Color(0xff000000 | rgb),
                      ),
                    ),
                ],
              ),
            ),
            Text(t('macThemeHint')),
          ],
        ]),
      ];
    }
    if (page == 3) {
      Future<void> stop(bool restart) async {
        Future<void> work() async {
          if (restart) {
            await animations.restart();
          } else {
            await animations.stop();
          }
        }

        if (Platform.isMacOS && yes('active')) {
          await confirm('macStop', work);
        } else {
          await work();
        }
      }

      return [
        panel([
          pair('service', badge(running ? 'running' : 'stopped', running)),
          Wrap(
            spacing: 10,
            children: [
              action('run', running ? null : animations.start, primary: true),
              action('stop', running ? () => stop(false) : null),
              action('restart', running ? () => stop(true) : null),
            ],
          ),
          toggle('start', 'auto', available ? animations.setAutoStart : null),
          if (Platform.isMacOS) Text(t('macStop')),
          if (state['controlError'] != null) Text(state['controlError']),
        ]),
        if (Platform.isLinux)
          panel([
            pair('patch', Text(state['backend'] ?? '—')),
            pair(
              'version',
              badge(
                yes('compatible') ? 'compatible' : 'unsupported',
                yes('compatible'),
              ),
            ),
            pair(
              'installed',
              badge(
                yes('installedPatch') ? 'installed' : 'absent',
                yes('installedPatch'),
              ),
            ),
            pair(
              'active',
              badge(yes('loaded') ? 'running' : 'stopped', yes('loaded')),
            ),
            if (state['backend'] == 'xorg') Text(t('macExperimental')),
            Text(t('patchHint')),
            guide(),
          ]),
      ];
    }
    if (page == 4) {
      return [
        panel([
          Text(t('trustedStores')),
          for (final origin in trusted)
            ListTile(
              title: Text(origin),
              trailing: IconButton(
                tooltip: t('uninstall'),
                icon: const Icon(Icons.delete_outline),
                onPressed: () => save(
                  'trustedStores',
                  trusted.where((s) => s != origin).toList(),
                ),
              ),
            ),
          if (!Platform.isMacOS)
            Wrap(
              children: [
                TextButton(
                  onPressed: () => portable(true),
                  child: Text(t('registerLink')),
                ),
                TextButton(
                  onPressed: () => portable(false),
                  child: Text(t('removeLink')),
                ),
              ],
            ),
        ]),
        panel([
          select('language', prefs['language'] ?? 'auto', {
            'auto': t('auto'),
            ...languages,
          }, (v) => save('language', v)),
          select('appearance', prefs['appearance'] ?? 'auto', {
            for (var key in ['auto', 'light', 'dark']) key: t(key),
          }, (v) => save('appearance', v)),
        ]),
      ];
    }
    return [
      panel([
        Center(child: Image.asset('assets/brand.png', width: 90)),
        Text(
          'Mochira  ${widget.catalog['version']}',
          textAlign: TextAlign.center,
          style: Theme.of(ctx).textTheme.headlineSmall,
        ),
        Text(t('author'), textAlign: TextAlign.center),
        Text(t('notice')),
        const SelectableText('https://github.com/dm192/Mochira'),
        Wrap(
          spacing: 8,
          children: [
            guide(),
            action(
              'license',
              () => showAsset('license-$language.md', 'license'),
            ),
            action('credits', () => showAsset('NOTICE', 'credits')),
          ],
        ),
      ]),
    ];
  }
}
