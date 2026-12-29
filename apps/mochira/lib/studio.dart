import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'marketplace.dart';
import 'motion_preview.dart';
import 'platform.dart';

class Studio extends StatefulWidget {
  final String Function(String) t;
  final List<String> roles;
  final Directory? draftsDirectory;
  final Future<dynamic> Function(List<String>) runTool;
  const Studio(
    this.t,
    this.roles, {
    super.key,
    this.draftsDirectory,
    this.runTool = pack,
  });
  @override
  State<Studio> createState() => _StudioState();
}

class _StudioState extends State<Studio> {
  late final root =
      widget.draftsDirectory ??
      Directory(p.join(configFile.parent.path, 'drafts'));
  late Directory project;
  final source = TextEditingController();
  final undo = <String>[], redo = <String>[];
  final api = Marketplace();
  Values manifest = {}, doc = {};
  Values? preview;
  int selected = 0, revision = 0;
  bool busy = false;
  String phase = 'press',
      branch = '*',
      prop = 'scale',
      role = 'default',
      message = '';
  Timer? pending;
  String t(String k) => widget.t(k);
  File file(String name) => File(p.join(project.path, name));
  static const encoder = JsonEncoder.withIndent('  ');
  String get snapshot => encoder.convert({'manifest': manifest, 'motion': doc});
  @override
  void initState() {
    super.initState();
    run(() async {
      root.createSync(recursive: true);
      final dirs = drafts;
      if (dirs.isEmpty) {
        await create('ripple');
      } else {
        await open(dirs.first);
      }
    });
  }

  List<Directory> get drafts =>
      root
          .listSync(followLinks: false)
          .whereType<Directory>()
          .where((d) => File(p.join(d.path, 'manifest.json')).existsSync())
          .toList()
        ..sort((a, b) => b.path.compareTo(a.path));
  @override
  void dispose() {
    pending?.cancel();
    source.dispose();
    super.dispose();
  }

  Future<void> run(Future<void> Function() op) async {
    if (busy) return;
    setState(() {
      busy = true;
      message = '';
    });
    try {
      await op();
    } catch (e) {
      message = e.toString();
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> create(String template) async {
    final dir = Directory(
      p.join(root.path, '${DateTime.now().millisecondsSinceEpoch}-$template'),
    );
    await widget.runTool(['init', dir.path, '--template', template]);
    await open(dir);
  }

  Future<void> importProject() async {
    final input = await openFile(
      acceptedTypeGroups: [
        const XTypeGroup(label: 'Mochira', extensions: ['mochira']),
      ],
    );
    if (input == null) return;
    final dir = Directory(
      p.join(root.path, '${DateTime.now().millisecondsSinceEpoch}-import'),
    );
    await widget.runTool(['edit', input.path, dir.path]);
    if (mounted) await open(dir);
  }

  Future<void> open(Directory dir) async {
    project = dir;
    selected = 0;
    undo.clear();
    redo.clear();
    manifest = jsonDecode(file('manifest.json').readAsStringSync());
    doc = jsonDecode(file('motions/default.json').readAsStringSync());
    source.text = snapshot;
    preview = null;
    await refresh(++revision);
  }

  Future<void> refresh(int id) async {
    try {
      final data = await widget.runTool(['preview', project.path]);
      if (mounted && id == revision) {
        setState(() {
          preview = data;
          message = '';
        });
      }
    } catch (e) {
      if (mounted && id == revision) setState(() => message = e.toString());
    }
  }

  void edit(void Function() fn, {bool remember = true}) {
    if (remember) {
      undo.add(snapshot);
      if (undo.length > 60) undo.removeAt(0);
      redo.clear();
    }
    fn();
    source.text = snapshot;
    file('manifest.json').writeAsStringSync(encoder.convert(manifest));
    file('motions/default.json').writeAsStringSync(encoder.convert(doc));
    final id = ++revision;
    pending?.cancel();
    pending = Timer(const Duration(milliseconds: 300), () => refresh(id));
    setState(() {});
  }

  // Validate edited source against a throwaway copy before replacing a
  // working draft. The two editable JSON files have fixed local paths.
  Future<void> validateSource() async {
    final text = source.text;
    final candidate = jsonDecode(text);
    final temp = await Directory.systemTemp.createTemp('mochira-source');
    try {
      for (final entry
          in project
              .listSync(recursive: true, followLinks: false)
              .whereType<File>()) {
        final dest = File(
          p.join(temp.path, p.relative(entry.path, from: project.path)),
        );
        await dest.parent.create(recursive: true);
        await entry.copy(dest.path);
      }
      final m = candidate['manifest'];
      if (m['motion'] != null && m['motion'] != 'motions/default.json') {
        throw const FormatException('motions/default.json');
      }
      await File(
        p.join(temp.path, 'manifest.json'),
      ).writeAsString(encoder.convert(m));
      final path = p.join(temp.path, 'motions/default.json');
      await File(path).writeAsString(encoder.convert(candidate['motion']));
      await widget.runTool(['compile', path]);
      await widget.runTool(['validate', temp.path]);
      if (mounted) restore(text);
    } finally {
      await temp.delete(recursive: true);
    }
  }

  void restore(String text, {bool remember = true}) {
    final data = jsonDecode(text);
    final m = data['manifest'] as Values, d = data['motion'] as Values;
    if (d['states'] is! Values || m['type'] is! String) {
      throw const FormatException('manifest / motion');
    }
    edit(() {
      manifest = m;
      doc = d;
      selected = 0;
    }, remember: remember);
  }

  Values get states =>
      branch == '*' ? doc['states'] : doc['branches']?[branch] ?? {};
  Values get state => states[phase] ?? {};
  List get keys => state['tracks']?[prop] ?? [];
  int get duration => state['duration'] ?? 500;
  void change(void Function(Values) fn) {
    edit(() {
      final group = branch == '*'
          ? doc['states']
          : ((doc['branches'] ??= <String, dynamic>{})[branch] ??=
                <String, dynamic>{});
      final target = group[phase] ??= <String, dynamic>{};
      target.remove('inherit');
      target['duration'] ??= 500;
      fn(target);
    });
  }

  void keyValue(String k, dynamic value) {
    change((s) {
      final key = keys[selected];
      key[k] = value;
      keys.sort((a, b) => (a['time'] as int).compareTo(b['time'] as int));
      selected = keys.indexOf(key);
    });
  }

  void add() {
    int time = duration ~/ 2;
    while (time <= duration && keys.any((k) => k['time'] == time)) {
      time++;
    }
    if (time > duration) return;
    final key = <String, dynamic>{
      'time': time,
      'value': prop == 'scale' ? 1.0 : 0.0,
      'easing': 'linear',
    };
    change((s) {
      final frames = (s['tracks'] ??= <String, dynamic>{})[prop] ??= [];
      frames.add(key);
      frames.sort((a, b) => (a['time'] as int).compareTo(b['time'] as int));
      selected = frames.indexOf(key);
    });
  }

  Future<void> asset(bool sprite) async {
    final input = await openFile(
      acceptedTypeGroups: [
        const XTypeGroup(label: 'PNG / SVG', extensions: ['png', 'svg']),
      ],
    );
    if (input == null) return;
    final path =
        '${sprite ? "textures" : "cursors"}/${DateTime.now().microsecondsSinceEpoch}.png';
    await widget.runTool(['raster', input.path, file(path).path]);
    if (!mounted) return;
    edit(() {
      if (sprite) {
        final effects = doc['effects'] ??= [];
        final fx = effects.firstWhere(
          (e) => e['type'] == 'sprite',
          orElse: () => null,
        );
        if (fx == null) {
          effects.add({
            'type': 'sprite',
            'textures': [path],
          });
        } else {
          fx['textures'].add(path);
        }
      } else {
        manifest['type'] = 'bundle';
        manifest['motion'] = 'motions/default.json';
        manifest['inherit'] = 'Mochira';
        final item = (manifest['cursor'] ??= <String, dynamic>{})[role] ??=
            <String, dynamic>{
              'frames': [],
              'hotspot': [0, 0],
              'period': 80,
            };
        if (item.containsKey('image')) item['frames'] = [item.remove('image')];
        item['frames'].add(path);
      }
    });
  }

  Future<void> buildPack(String operation) async {
    final temp = await Directory.systemTemp.createTemp('mochira');
    try {
      final output = File(p.join(temp.path, 'work.mochira'));
      final m = await widget.runTool(['build', project.path, output.path]);
      if (operation == 'exportPack') {
        final dest = await getSaveLocation(suggestedName: "${m['id']}.mochira");
        if (dest != null) await output.copy(dest.path);
      } else if (operation == 'publish') {
        if (!mounted) return;
        final permission = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Text(t('consent')),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: Text(t('cancel')),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: Text(t('publish')),
              ),
            ],
          ),
        );
        if (permission != true) return;
        await api.restore();
        if (Marketplace.token == null) await api.login();
        await api.publish(output, m);
      } else {
        await widget.runTool(['import', output.path]);
      }
      message = '✓ ${t(operation)}';
    } finally {
      await temp.delete(recursive: true);
    }
  }

  Widget button(String label, Future<void> Function() task) => OutlinedButton(
    onPressed: busy ? null : () => run(task),
    child: Text(label),
  );
  Widget menu(
    String current,
    List<String> choices,
    void Function(String) choose,
  ) => DropdownButton<String>(
    value: choices.contains(current) ? current : null,
    items: [
      for (final x in choices) DropdownMenuItem(value: x, child: Text(x)),
    ],
    onChanged: (v) => setState(() {
      selected = 0;
      choose(v!);
    }),
  );
  Widget number(
    String label,
    num value,
    num lo,
    num hi,
    void Function(double) update,
  ) => Row(
    children: [
      SizedBox(width: 122, child: Text('$label  ${value.toStringAsFixed(2)}')),
      Expanded(
        child: Slider(
          value: value.clamp(lo, hi).toDouble(),
          min: lo.toDouble(),
          max: hi.toDouble(),
          onChanged: update,
        ),
      ),
    ],
  );
  Widget timeline() {
    selected = min(selected, max(keys.length - 1, 0));
    final key = keys.isEmpty ? null : keys[selected];
    final limits =
        {
          'scale': [.5, 1.5],
          'radius': [0, 256],
          'rotation': [-360, 360],
          'frame': [0, 127],
          'x': [-256, 256],
          'y': [-256, 256],
          'width': [0, 32],
        }[prop] ??
        [0, 1];
    return Column(
      children: [
        Wrap(
          spacing: 12,
          children: [
            menu(branch, ['*', 'left', 'right', 'both'], (v) => branch = v),
            menu(phase, [
              'press',
              'hold',
              'drag',
              'release',
              'idle',
              'cancel',
            ], (v) => phase = v),
            menu(prop, [
              'scale',
              'tint',
              'opacity',
              'radius',
              'width',
              'rotation',
              'frame',
              'x',
              'y',
            ], (v) => prop = v),
            IconButton(
              onPressed: add,
              icon: const Icon(Icons.add_circle_outline),
            ),
            if (key != null)
              IconButton(
                onPressed: () => change((s) {
                  keys.removeAt(selected);
                  if (keys.isEmpty) s['tracks'].remove(prop);
                }),
                icon: const Icon(Icons.remove_circle_outline),
              ),
          ],
        ),
        number(
          'ms',
          duration,
          1,
          10000,
          (v) => change((s) {
            final old = max(1, duration);
            for (final track in (s['tracks'] ?? {}).values) {
              for (final k in track) {
                k['time'] = (k['time'] * v / old).round();
              }
            }
            s['duration'] = v.round();
          }),
        ),
        LayoutBuilder(
          builder: (_, box) {
            final width = max(1.0, box.maxWidth - 30);
            return SizedBox(
              height: 40,
              child: Stack(
                alignment: Alignment.centerLeft,
                children: [
                  const Divider(thickness: 3),
                  for (final (i, k) in keys.indexed)
                    Positioned(
                      left: width * k['time'] / max(1, duration),
                      child: GestureDetector(
                        onTap: () => setState(() => selected = i),
                        onHorizontalDragUpdate: (e) {
                          selected = i;
                          keyValue(
                            'time',
                            (k['time'] + duration * e.delta.dx / width)
                                .round()
                                .clamp(0, duration),
                          );
                        },
                        child: Icon(
                          Icons.diamond,
                          size: 30,
                          color: i == selected
                              ? Theme.of(context).colorScheme.primary
                              : Colors.grey,
                        ),
                      ),
                    ),
                ],
              ),
            );
          },
        ),
        if (key != null) ...[
          number(
            'ms',
            key['time'],
            0,
            max(1, duration),
            (v) => keyValue('time', v.round()),
          ),
          number(
            prop,
            key['value'] is num ? key['value'] : 1,
            limits.first,
            limits.last,
            (v) => keyValue('value', v),
          ),
          menu(
            key['easing'] is String ? key['easing'] : 'linear',
            [
              'linear',
              'outSine',
              'outQuad',
              'outCubic',
              'outQuint',
              'outBack',
              'outElastic',
              'outBounce',
            ],
            (v) => keyValue('easing', v),
          ),
        ],
        Wrap(
          spacing: 10,
          children: [
            for (final fx in ['ripple', 'particles', 'trail'])
              FilterChip(
                label: Text(fx),
                selected: (doc['effects'] ?? []).any((v) => v['type'] == fx),
                onSelected: (on) => edit(() {
                  final list = doc['effects'] ??= [];
                  if (on) {
                    list.add({'type': fx});
                  } else {
                    list.removeWhere((v) => v['type'] == fx);
                  }
                }),
              ),
          ],
        ),
      ],
    );
  }

  bool isFrame(String path) => RegExp(
    r'^cursors/(?:[a-zA-Z0-9][a-zA-Z0-9_.-]*/)*[a-zA-Z0-9][a-zA-Z0-9_.-]*\.png$',
  ).hasMatch(path);

  // PNG IHDR stores the validated square frame size at offset 16.
  int imageSide(String path) {
    if (!isFrame(path) || !file(path).existsSync()) return 512;
    final handle = file(path).openSync();
    try {
      final header = handle.readSync(24);
      return header.length < 24
          ? 512
          : header.buffer.asByteData().getUint32(16);
    } finally {
      handle.closeSync();
    }
  }

  @override
  Widget build(BuildContext context) {
    final assetItem = manifest['cursor']?[role];
    final List images = assetItem == null
        ? []
        : assetItem['frames'] ?? [assetItem['image']];
    final side = images.isEmpty ? 512 : imageSide(images.first);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(t('trialHint')),
        if (busy) const LinearProgressIndicator(),
        if (message.isNotEmpty) SelectableText(message),
        Wrap(
          spacing: 8,
          children: [
            button(t('importPack'), importProject),
            PopupMenuButton<String>(
              enabled: !busy,
              tooltip: t('template'),
              itemBuilder: (_) => [
                for (final x in [
                  'classic',
                  'minimal',
                  'ripple',
                  'sparkle',
                  'comet',
                  'empty',
                ])
                  PopupMenuItem(value: x, child: Text(x)),
              ],
              onSelected: (x) => run(() => create(x)),
              child: Chip(label: Text('+ ${t("template")}')),
            ),
            if (manifest.isNotEmpty)
              PopupMenuButton<Directory>(
                enabled: !busy,
                itemBuilder: (_) => [
                  for (final d in drafts)
                    PopupMenuItem(value: d, child: Text(p.basename(d.path))),
                ],
                onSelected: (x) => run(() => open(x)),
                child: Chip(label: Text(t('drafts'))),
              ),
            IconButton(
              onPressed: undo.isEmpty
                  ? null
                  : () {
                      redo.add(snapshot);
                      restore(undo.removeLast(), remember: false);
                    },
              icon: const Icon(Icons.undo),
            ),
            IconButton(
              onPressed: redo.isEmpty
                  ? null
                  : () {
                      undo.add(snapshot);
                      restore(redo.removeLast(), remember: false);
                    },
              icon: const Icon(Icons.redo),
            ),
          ],
        ),
        if (manifest.isNotEmpty)
          AbsorbPointer(
            absorbing: busy,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (preview != null) MotionPreview(preview!),
                timeline(),
                ExpansionTile(
                  title: Text(t('project')),
                  children: [
                    for (final field in [
                      'id',
                      'version',
                      'name',
                      'author',
                      'license',
                    ])
                      TextFormField(
                        key: ValueKey('${project.path}$field'),
                        initialValue: manifest[field],
                        decoration: InputDecoration(labelText: field),
                        onChanged: (s) => edit(() {
                          manifest[field] = s;
                          if (field == 'license') {
                            file('LICENSE').writeAsStringSync(s);
                          }
                        }),
                      ),
                    TextFormField(
                      key: ValueKey(project.path),
                      initialValue: file('ATTRIBUTION.md').readAsStringSync(),
                      decoration: const InputDecoration(
                        labelText: 'ATTRIBUTION.md',
                      ),
                      onChanged: (s) =>
                          file('ATTRIBUTION.md').writeAsStringSync(s),
                    ),
                    Wrap(
                      spacing: 8,
                      children: [
                        menu(role, widget.roles, (v) => role = v),
                        button(t('addFrame'), () => asset(false)),
                        button(t('texture'), () => asset(true)),
                        if (manifest['cursor'] != null)
                          menu(
                            manifest['type'],
                            ['cursor', 'bundle'],
                            (v) => edit(() {
                              manifest['type'] = v;
                              if (v == 'cursor') {
                                manifest.remove('motion');
                              } else {
                                manifest['motion'] = 'motions/default.json';
                              }
                            }),
                          ),
                      ],
                    ),
                    if (assetItem != null) ...[
                      Wrap(
                        children: [
                          for (final (index, image) in images.indexed)
                            if (isFrame(image))
                              Column(
                                children: [
                                  Image.file(
                                    file(image),
                                    width: 64,
                                    height: 64,
                                  ),
                                  Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      if (index > 0)
                                        IconButton(
                                          icon: const Icon(Icons.arrow_back),
                                          onPressed: () => edit(() {
                                            final previous = images[index - 1];
                                            images[index - 1] = image;
                                            images[index] = previous;
                                          }),
                                        ),
                                      IconButton(
                                        icon: const Icon(Icons.delete_outline),
                                        onPressed: () => edit(() {
                                          if (images.length > 1) {
                                            images.removeAt(index);
                                          } else {
                                            manifest['cursor'].remove(role);
                                            if (manifest['cursor'].isEmpty) {
                                              manifest.remove('cursor');
                                              manifest.remove('inherit');
                                              manifest['type'] = 'motion';
                                              manifest['motion'] =
                                                  'motions/default.json';
                                            }
                                          }
                                        }),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                        ],
                      ),
                      for (int i = 0; i < 2; i++)
                        number(
                          '${t("hotspot")} $i',
                          assetItem['hotspot'][i],
                          0,
                          max(1, side - 1),
                          (v) =>
                              edit(() => assetItem['hotspot'][i] = v.round()),
                        ),
                      number(
                        'ms',
                        assetItem['period'] ?? 80,
                        16,
                        10000,
                        (v) => edit(() => assetItem['period'] = v.round()),
                      ),
                    ],
                  ],
                ),
                ExpansionTile(
                  title: Text(t('source')),
                  children: [
                    TextField(
                      controller: source,
                      minLines: 6,
                      maxLines: 14,
                      style: const TextStyle(fontFamily: 'monospace'),
                    ),
                    button(t('confirm'), validateSource),
                  ],
                ),
                Wrap(
                  spacing: 8,
                  children: [
                    for (final op in ['exportPack', 'importPack', 'publish'])
                      button(t(op), () => buildPack(op)),
                  ],
                ),
              ],
            ),
          ),
      ],
    );
  }
}
