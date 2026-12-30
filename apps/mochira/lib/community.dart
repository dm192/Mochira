import 'animation_service.dart';
import 'dart:io';
import 'dart:async';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'marketplace.dart';
import 'motion_preview.dart';
import 'platform.dart';
import 'studio.dart';

class CommunityPage extends StatefulWidget {
  final int page;
  final String? initialPath;
  final AnimationService? animations;
  final String Function(String) t;
  final List<String> roles;
  const CommunityPage(
    this.page,
    this.t,
    this.roles, {
    this.initialPath,
    this.animations,
    super.key,
  });
  @override
  State<CommunityPage> createState() => _CommunityPageState();
}

class _CommunityPageState extends State<CommunityPage> {
  final api = Marketplace();
  final search = TextEditingController();
  Values account = {}, active = {};
  List rows = [], versions = [];
  Values? detail, preview;
  bool busy = false, saved = false, mine = false;
  String category = '', author = '', message = '';
  int offset = 0;
  String t(String key) => widget.t(key);
  bool get online => widget.page == 6;
  @override
  void initState() {
    super.initState();
    run(() async {
      await load();
      for (final row in rows) {
        if (widget.initialPath != null && row['path'] == widget.initialPath) {
          await inspect(row);
        }
      }
    });
  }

  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  Future<void> run(Future<void> Function() task) async {
    if (busy) return;
    setState(() {
      busy = true;
      message = '';
    });
    try {
      await task();
    } catch (e) {
      message = e.toString();
    } finally {
      if (mounted) {
        setState(() {
          busy = false;
        });
      }
    }
  }

  Future<void> load() async {
    detail = null;
    preview = null;
    versions = [];
    if (widget.page == 8) return;
    if (online) {
      await api.restore();
      account = await api.call('me');
      final q = Uri(
        queryParameters: {
          'q': search.text,
          'category': category,
          'author': author,
          'offset': '$offset',
          if (saved) 'favorites': '1',
        },
      ).query;
      rows = await api.call(mine ? 'dashboard' : 'works?$q');
    } else {
      final result = await pack(['list']);
      rows = result['items'];
      active = result['active'];
    }
  }

  Future<void> inspect(Values row) async {
    if (row['id'] != null) {
      final v = await api.call('versions/${row['id']}');
      versions = await api.call('works/${row['work']}/versions');
      detail = v;
      preview = v['preview'];
    } else {
      preview = await pack(['preview', row['path']]);
      detail = row;
    }
  }

  Future<bool> confirm(String prompt) async =>
      await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(prompt),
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
      ) ??
      false;
  Future<void> report() async {
    var reason = '';
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(t('report')),
        content: TextField(onChanged: (s) => reason = s),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(t('confirm')),
          ),
        ],
      ),
    );
    if (ok == true && reason.trim().isNotEmpty) {
      await api.call('reports', 'POST', {
        'version': detail!['id'],
        'reason': reason,
      });
      message = '✓';
    }
  }

  Widget action(String label, Future<void> Function() task) => OutlinedButton(
    onPressed: busy ? null : () => run(task),
    child: Text(label),
  );
  Future<void> apply(String op, String part) async {
    if (!await confirm(t('localOnly'))) return;
    final service = widget.animations;
    if (part == 'motion' && !Platform.isMacOS && service != null) {
      if (op == 'reset') {
        await service.resetProfile();
      } else {
        final profile = AnimationProfile(detail!['path']);
        if (op == 'trial') {
          await service.preview(profile);
        } else {
          await service.setProfile(profile);
        }
      }
    } else {
      await pack([op, if (op != 'reset') detail!['path'], '--part', part]);
    }
    await load();
  }

  List<Widget> controls(Values row) {
    final m = row['manifest'];
    final fav = (account['favorites'] ?? []).contains(row['work']);
    return [
      if (preview?['motion']?['version'] == 2)
        Text("Motion v2 · ${t('linuxLayers')} · ${t('overlayLayers')}"),
      if (preview?['timeline'] != null)
        MotionPreview(preview!, key: ValueKey(row)),
      SelectableText(
        [
          m['name'],
          m['version'],
          m['license'],
          row['notes'],
          row['reason'],
          row['sha256'],
        ].whereType<String>().join(' · '),
      ),
      if (preview != null)
        ExpansionTile(
          title: Text('LICENSE · ATTRIBUTION'),
          children: [
            SelectableText(
              "${preview!['license'] ?? ''}\n${preview!['credits'] ?? ''}",
            ),
          ],
        ),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          action('←', load),
          if (row['id'] != null) ...[
            for (final v in versions) action(v['version'], () => inspect(v)),
            if (row['state'] == 'published') ...[
              action(t('importPack'), () async {
                await api.download(row);
                message = '✓ ${t("library")}';
              }),
              if (account['id'] != null) ...[
                action('${fav ? "♥" : "♡"} ${t("saved")}', () async {
                  await api.call(
                    'favorites/${row['work']}',
                    fav ? 'DELETE' : 'PUT',
                  );
                  account = await api.call('me');
                }),
                action(t('report'), report),
              ],
            ],
            if (['draft', 'rejected'].contains(row['state']))
              action(t('publish'), () async {
                await api.call('versions/${row['id']}/submit', 'POST');
                await load();
              }),
          ] else ...[
            if (m['motion'] != null)
              action(t('applyMotion'), () => apply('activate', 'motion')),
            if (m['cursor'] != null)
              action(t('applyCursor'), () => apply('activate', 'cursor')),
            if (m['motion'] != null)
              action(t('try30'), () => apply('trial', 'motion')),
            action(t('refresh'), () async {
              final remote = await api.call('works/${m["id"]}');
              message = "${m['version']} → ${remote['version']}";
              await inspect(remote);
            }),
            action(t('exportPack'), () async {
              final dest = await getSaveLocation(
                suggestedName: "${m['id']}.mochira",
              );
              if (dest != null) await pack(['export', row['path'], dest.path]);
            }),
            action(t('uninstall'), () async {
              if (await confirm(t('uninstall'))) {
                await pack(['uninstall', row['path']]);
                await load();
              }
            }),
          ],
        ],
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    if (widget.page == 8) return Studio(widget.t, widget.roles);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(t('trialHint')),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            action(t('refresh'), load),
            if (online) ...[
              if (Marketplace.token == null)
                action('GitHub ↗', () async {
                  await api.login();
                  await load();
                })
              else ...[
                action("${account['name'] ?? ''} · ${t('signOut')}", () async {
                  await api.logout();
                  saved = mine = false;
                  await load();
                }),
                action(t('saved'), () async {
                  offset = 0;
                  saved = !saved;
                  mine = false;
                  await load();
                }),
                action(t('submission'), () async {
                  offset = 0;
                  mine = !mine;
                  saved = false;
                  await load();
                }),
              ],
              if (author.isNotEmpty || mine || saved)
                action(t('store'), () async {
                  offset = 0;
                  author = '';
                  saved = mine = false;
                  await load();
                }),
            ] else ...[
              action(t('importPack'), () async {
                final file = await openFile(
                  acceptedTypeGroups: [
                    const XTypeGroup(label: 'Mochira', extensions: ['mochira']),
                  ],
                );
                if (file != null) {
                  await pack(['import', file.path]);
                  await load();
                }
              }),
              for (final part in ['motion', 'cursor'])
                if (active[part] != null)
                  action('${t("restore")} · $part', () => apply('reset', part)),
            ],
          ],
        ),
        if (busy) const LinearProgressIndicator(),
        if (message.isNotEmpty) SelectableText(message),
        if (detail != null)
          ...controls(detail!)
        else ...[
          if (online && !mine)
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: search,
                    decoration: InputDecoration(labelText: t('search')),
                    onSubmitted: (_) => run(() async {
                      offset = 0;
                      await load();
                    }),
                  ),
                ),
                DropdownButton<String>(
                  value: category,
                  items: [
                    for (final s in ['', 'cursor', 'motion', 'bundle'])
                      DropdownMenuItem(
                        value: s,
                        child: Text(s.isEmpty ? '✦' : s),
                      ),
                  ],
                  onChanged: busy
                      ? null
                      : (v) => run(() async {
                          offset = 0;
                          category = v!;
                          await load();
                        }),
                ),
                action(t('search'), () async {
                  offset = 0;
                  await load();
                }),
              ],
            ),
          if (!online) Text(t('localOnly')),
          for (final row in rows)
            Card(
              child: ListTile(
                leading: Icon(
                  !online && active.values.contains(row['path'])
                      ? Icons.check_circle
                      : Icons.auto_awesome_outlined,
                ),
                title: Text(
                  "${row['manifest']['name'] ?? row['work']} · ${row['version'] ?? row['manifest']['version']}",
                ),
                subtitle: Text(
                  "${row['category'] ?? row['manifest']['type']}  ${row['state'] ?? ''}",
                ),
                trailing: online
                    ? action('@${row['author']}', () async {
                        mine = saved = false;
                        offset = 0;
                        author = '${row['owner']}';
                        search.clear();
                        category = '';
                        await load();
                      })
                    : null,
                onTap: () => run(() => inspect(row)),
              ),
            ),
          if (online && !mine)
            Wrap(
              children: [
                if (offset > 0)
                  action('←', () async {
                    offset -= 48;
                    await load();
                  }),
                if (rows.length == 48)
                  action('→', () async {
                    offset += 48;
                    await load();
                  }),
              ],
            ),
        ],
      ],
    );
  }
}
