import 'dart:convert';
import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'marketplace.dart';
import 'motion_preview.dart';
import 'platform.dart';

class InstallLink {
  final String store, work;
  final int version;
  InstallLink._(this.store, this.work, this.version);

  factory InstallLink.parse(String raw) {
    if (raw.length > 2048 ||
        !RegExp(r'^mochira://install\?[^#\s]+$').hasMatch(raw)) {
      throw const FormatException();
    }
    final query = Uri.parse(raw).queryParametersAll;
    if (query.length != 3 || query.values.any((v) => v.length != 1)) {
      throw const FormatException();
    }
    final store = query['store']?.single ?? '';
    final work = query['work']?.single ?? '';
    final id = query['version']?.single ?? '';
    final uri = Uri.parse(store);
    // Compare the canonical origin verbatim so credentials, paths and URL
    // normalization tricks cannot change the host shown in the consent dialog.
    if (!(uri.scheme == 'https' ||
            (uri.scheme == 'http' &&
                ['localhost', '127.0.0.1'].contains(uri.host))) ||
        !RegExp(r'^[a-z0-9.-]+$').hasMatch(uri.host) ||
        uri.port < 1 ||
        uri.port > 65535 ||
        uri.origin != store ||
        !RegExp(
          r'^[a-z][a-z0-9-]{0,30}(\.[a-z][a-z0-9-]{0,30}){1,3}$',
        ).hasMatch(work) ||
        !RegExp(r'^[1-9][0-9]{0,17}$').hasMatch(id)) {
      throw const FormatException();
    }
    return InstallLink._(store, work, int.parse(id));
  }

  // Never reuse Marketplace's authenticated session, even for a trusted host.
  Future<void> preview(
    http.Client client,
    Future<void> Function(Values preview, File file, String hash) show,
  ) async {
    Future<http.StreamedResponse> get(String suffix) async {
      final req = http.Request(
        'GET',
        Uri.parse('$store/api/v1/versions/$version$suffix'),
      )..followRedirects = false;
      final response = await client
          .send(req)
          .timeout(const Duration(seconds: 20));
      if (response.statusCode != 200) {
        throw HttpException('${response.statusCode}');
      }
      return response;
    }

    Stream<List<int>> bounded(http.StreamedResponse r, int max) async* {
      var size = 0;
      await for (final bytes in r.stream.timeout(const Duration(seconds: 20))) {
        size += bytes.length;
        if (size > max) throw const FormatException();
        yield bytes;
      }
    }

    final row = jsonDecode(
      await utf8.decodeStream(bounded(await get(''), 16 << 20)),
    );
    final hash = row['sha256'];
    if (row['id'] != version ||
        row['work'] != work ||
        row['state'] != 'published' ||
        hash is! String ||
        !RegExp(r'^[0-9a-f]{64}$').hasMatch(hash)) {
      throw const FormatException();
    }
    final temp = await Directory.systemTemp.createTemp('mochira-link');
    try {
      final file = File('${temp.path}/preview.mochira');
      await bounded(await get('/download'), 50 << 20).pipe(file.openWrite());
      if ((await sha256.bind(file.openRead()).first).toString() != hash) {
        throw const FormatException();
      }
      final data = await pack(['preview', file.path]);
      if (data['manifest']['id'] != work ||
          data['manifest']['version'] != row['version']) {
        throw const FormatException();
      }
      await show(data, file, hash);
    } finally {
      await temp.delete(recursive: true);
    }
  }
}

typedef Translate = String Function(String);

Future<bool> linkPrompt(
  BuildContext context,
  String title,
  Widget body,
  String? yes,
  Translate t,
) async =>
    await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        scrollable: true,
        title: Text(title),
        content: SizedBox(width: 480, child: body),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(yes == null ? 'OK' : t('cancel')),
          ),
          if (yes != null)
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(yes),
            ),
        ],
      ),
    ) ??
    false;

Widget packagePreview(Values data, String store, String hash, Translate t) {
  final m = data['manifest'];
  return Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    mainAxisSize: MainAxisSize.min,
    children: [
      SelectableText(store),
      MotionPreview(data),
      Text("${m['name']} · v${m['version']}"),
      Text("${m['id']} · ${m['author']} · ${m['license']}"),
      ExpansionTile(
        title: const Text('LICENSE · ATTRIBUTION'),
        children: [SelectableText("${data['license']}\n${data['credits']}")],
      ),
      SelectableText('SHA-256 · $hash', style: const TextStyle(fontSize: 12)),
      Text(t('libraryOnly')),
    ],
  );
}

// Portable copies opt in. Only remove registrations still pointing to this copy.
Future<void> registerPortable(bool enable) async {
  Future<ProcessResult> exec(String command, List<String> args) async {
    final r = await Process.run(command, args);
    if (r.exitCode != 0) throw const FileSystemException();
    return r;
  }

  final exe = Platform.resolvedExecutable;
  if (Platform.isWindows) {
    const key = r'HKCU\Software\Classes\mochira';
    final command = '"$exe" "%1"';
    if (enable) {
      await exec('reg.exe', ['add', key, '/ve', '/d', 'URL:Mochira', '/f']);
      await exec('reg.exe', ['add', key, '/v', 'URL Protocol', '/d', '', '/f']);
      await exec('reg.exe', [
        'add',
        '$key\\shell\\open\\command',
        '/ve',
        '/d',
        command,
        '/f',
      ]);
    } else {
      final r = await exec('reg.exe', [
        'query',
        '$key\\shell\\open\\command',
        '/ve',
      ]);
      if (!r.stdout.toString().trim().endsWith(command)) {
        throw const FileSystemException();
      }
      await exec('reg.exe', ['delete', key, '/f']);
    }
  } else if (Platform.isLinux) {
    if (RegExp(r'["%\\$\x60\r\n]').hasMatch(exe)) throw const FormatException();
    final base =
        Platform.environment['XDG_DATA_HOME'] ??
        "${Platform.environment['HOME']}/.local/share";
    final file = File('$base/applications/mochira-portable.desktop');
    final entry =
        '[Desktop Entry]\nName=Mochira\nType=Application\nExec="$exe" %u\nMimeType=x-scheme-handler/mochira;\nNoDisplay=true\n';
    if (enable) {
      await file.parent.create(recursive: true);
      await file.writeAsString(entry);
    } else if (await file.readAsString() == entry) {
      await file.delete();
    }
    await exec('update-desktop-database', [file.parent.path]);
  }
}
