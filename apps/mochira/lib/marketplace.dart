import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:crypto/crypto.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:url_launcher/url_launcher.dart';
import 'platform.dart';

final toolsRoot = Platform.isMacOS
    ? p.join(bin, '../Helpers/motion')
    : p.join(bin, 'motion');
Future<dynamic> pack(List<String> args) async {
  final program = Platform.isWindows
      ? 'python'
      : Platform.isLinux
      ? '/usr/bin/python3'
      : 'python3';
  final script = p.join(toolsRoot, 'pack.py');
  final result = await Process.run(program, [
    '-X',
    'utf8',
    script,
    ...args,
  ], stdoutEncoding: utf8).timeout(const Duration(seconds: 60));
  if (result.exitCode != 0) throw Exception(result.stderr);
  return jsonDecode(result.stdout);
}

class Marketplace {
  static const origin = String.fromEnvironment(
    'MOCHIRA_STORE',
    defaultValue: 'http://localhost:8080',
  );
  static const storage = FlutterSecureStorage();
  static String? token;
  String get key => 'mochira-${sha256.convert(utf8.encode(origin))}';
  Uri uri(String path) {
    final base = Uri.parse(origin);
    if (base.scheme != 'https' &&
        !(base.scheme == 'http' &&
            ['localhost', '127.0.0.1'].contains(base.host))) {
      throw FormatException(origin);
    }
    return base.resolve('/api/v1/$path');
  }

  Future<dynamic> send(http.BaseRequest request, {File? destination}) async {
    if (token != null) request.headers['Authorization'] = 'Bearer $token';
    request.followRedirects = false;
    final result = await request.send().timeout(const Duration(seconds: 60));
    if (result.statusCode < 200 || result.statusCode >= 300) {
      throw HttpException(
        '${result.statusCode} ${await result.stream.bytesToString()}',
      );
    }
    if (destination != null) {
      var size = 0;
      await result.stream
          .timeout(const Duration(seconds: 20))
          .map((chunk) {
            size += chunk.length;
            if (size > 50 * 1024 * 1024) throw const FormatException('50 MiB');
            return chunk;
          })
          .pipe(destination.openWrite());
      return;
    }
    return jsonDecode(await result.stream.bytesToString());
  }

  Future<dynamic> call(String path, [String method = 'GET', Values? data]) {
    final req = http.Request(method, uri(path));
    if (data != null) {
      req.headers['content-type'] = 'application/json';
      req.bodyBytes = utf8.encode(jsonEncode(data));
    }
    return send(req);
  }

  Future<void> restore() async {
    try {
      token ??= await storage.read(key: key);
    } catch (_) {
      /* Keyring unavailable. Keep sessions in memory only. */
    }
  }

  Future<void> login() async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final random = Random.secure();
    final proof = base64Url
        .encode(List.generate(32, (_) => random.nextInt(256)))
        .replaceAll('=', '');
    final challenge = base64Url
        .encode(sha256.convert(utf8.encode(proof)).bytes)
        .replaceAll('=', '');
    try {
      final target = uri(
        'me',
      ).resolve('/auth/start?port=${server.port}&challenge=$challenge');
      if (!await launchUrl(target, mode: LaunchMode.externalApplication)) {
        throw Exception(target);
      }
      final callback = await server.first.timeout(const Duration(minutes: 3));
      final code = callback.uri.queryParameters['code'];
      callback.response.write('Mochira');
      await callback.response.close();
      if (code == null || callback.uri.path != '/callback') {
        throw const FormatException('OAuth');
      }
      final req = http.Request('POST', target.resolve('/auth/exchange'))
        ..bodyFields = {'code': code, 'verifier': proof};
      token = (await send(req))['token'];
      try {
        await storage.write(key: key, value: token);
      } catch (_) {
        /* No plaintext fallback. */
      }
    } finally {
      await server.close(force: true);
    }
  }

  Future<void> logout() async {
    try {
      await call('me', 'POST');
    } finally {
      token = null;
      try {
        await storage.delete(key: key);
      } catch (_) {}
    }
  }

  Future<void> download(Values v) async {
    final temp = await Directory.systemTemp.createTemp('mochira');
    try {
      final file = File(p.join(temp.path, 'download.mochira'));
      await send(
        http.Request('GET', uri('versions/${v['id']}/download')),
        destination: file,
      );
      await pack(['import', file.path, '--sha256', v['sha256']]);
    } finally {
      await temp.delete(recursive: true);
    }
  }

  Future<void> publish(File file, Values manifest) async {
    await call('works', 'POST', manifest);
    final req = http.MultipartRequest(
      'POST',
      uri('works/${manifest['id']}/versions'),
    );
    req.fields.addAll({'version': manifest['version'], 'permission': 'yes'});
    req.files.add(await http.MultipartFile.fromPath('file', file.path));
    final id = (await send(req))['id'];
    for (var i = 0; i < 30; i++) {
      await Future<void>.delayed(const Duration(seconds: 2));
      final v = await call('versions/$id');
      if (v['state'] == 'checking') continue;
      if (v['state'] != 'draft') throw Exception(v['reason']);
      await call('versions/$id/submit', 'POST');
      return;
    }
    throw TimeoutException('dashboard');
  }
}
