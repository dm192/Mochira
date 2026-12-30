import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:path/path.dart' as p;

typedef Values = Map<String, dynamic>;

/// An operation completes after the native adapter accepts it. Always
/// re-read status before reporting an applied theme or enabled animation.
abstract class MochiraPlatform {
  Future<Values> getStatus();
  Future<Values> getCapabilities() => getStatus();
  Future<void> command(String op, [Values args = const {}]);
  Future<void> installTheme() => command('install');
  Future<void> applyTheme(int size) => command('apply', {'size': size});
  Future<void> restoreTheme() => command('restore');
  Future<void> uninstallTheme() => command('uninstall');
  Future<void> setFeedbackEnabled(bool on) =>
      command(on ? 'enable' : 'disable');
  Future<void> setFeedbackOptions(Values args) => command('options', args);
  Future<void> startService() => command('start');
  Future<void> stopService() => command('stop');
  Future<void> setAutoStart(bool on) => command(on ? 'autoOn' : 'autoOff');
  Stream<Values> watchStatus() async* {
    while (true) {
      yield await getStatus();
      await Future<void>.delayed(const Duration(seconds: 4));
    }
  }
}

final bin = p.dirname(Platform.resolvedExecutable);
final macService = p.normalize(p.join(bin, '../Helpers/MochiraService.app'));
final configFile = File(
  p.join(
    Platform.isWindows
        ? Platform.environment['APPDATA']!
        : Platform.isMacOS
        ? p.join(
            Platform.environment['HOME']!,
            'Library',
            'Application Support',
          )
        : Platform.environment['XDG_CONFIG_HOME'] ??
              p.join(Platform.environment['HOME']!, '.config'),
    'mochira',
    'desktop.json',
  ),
);

Future<dynamic> runJson(String program, List<String> args) async {
  final result = await Process.run(
    program,
    args,
    stdoutEncoding: utf8,
  ).timeout(const Duration(seconds: 15));
  if (result.exitCode != 0) {
    throw Exception(result.stderr.toString().trim());
  }
  return jsonDecode(result.stdout);
}

class LocalPlatform extends MochiraPlatform {
  int _id = 0;
  Future<Values> _mac(String op, Values args) async {
    final socket = await Socket.connect(
      InternetAddress(
        p.join(Directory.systemTemp.path, 'mochira-v1.sock'),
        type: InternetAddressType.unix,
      ),
      0,
      timeout: const Duration(seconds: 2),
    );
    try {
      final id = ++_id;
      socket.writeln(jsonEncode({'v': 1, 'id': id, 'op': op, 'args': args}));
      await socket.flush();
      final line = await socket
          .cast<List<int>>()
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .first
          .timeout(const Duration(seconds: 5));
      final response = jsonDecode(line);
      if (response['id'] != id ||
          response['v'] != 1 ||
          response['error'] != null) {
        throw Exception(response['error'] ?? 'Protocol mismatch');
      }
      return response['result'] as Values;
    } finally {
      socket.destroy();
    }
  }

  Future<dynamic> _windows(String op) =>
      runJson(p.join(bin, 'MochiraCtl.exe'), [op]);

  Future<dynamic> _ctl(String op) => runJson(p.join(bin, 'mochiractl'), [op]);
  Future<dynamic> _theme(String op, [Values args = const {}]) => runJson(
    '/usr/bin/python3',
    [p.join(bin, 'theme.py'), op, if (op == 'apply') '${args['size']}'],
  );

  @override
  Future<Values> getStatus() async {
    late Values status;
    if (Platform.isWindows) {
      status = await _windows('status');
    } else if (Platform.isMacOS) {
      try {
        status = await _mac('status', {});
      } on SocketException {
        status = await runJson(p.join(macService, 'Contents/MacOS/Mochira'), [
          '--inspect',
        ]);
      }
    } else {
      final theme = await _theme('theme');
      try {
        status = {...theme, ...await _ctl('status')};
      } catch (e) {
        status = {
          ...theme,
          'protocol': 1,
          'running': false,
          'controlError': '$e',
        };
      }
    }
    if (status['protocol'] != 1) {
      throw const FormatException('Protocol mismatch');
    }
    if (!Platform.isMacOS) {
      final file = File(p.join(configFile.parent.path, 'active.json'));
      try {
        if (await file.exists()) {
          final active = jsonDecode(await file.readAsString());
          if (active is Map) status['activeMotion'] = active['motion'];
        }
      } on FileSystemException catch (e) {
        status['controlError'] = '$e';
      } on FormatException catch (e) {
        status['controlError'] = '$e';
      }
    }
    return status;
  }

  @override
  Future<void> command(String op, [Values args = const {}]) async {
    if (op == 'start') {
      final program = Platform.isLinux
          ? p.join(bin, 'mochirad')
          : Platform.isWindows
          ? p.join(bin, 'MochiraService.exe')
          : '/usr/bin/open';
      await Process.start(
        program,
        Platform.isMacOS ? [macService] : [],
        mode: ProcessStartMode.detached,
      );
    } else if (Platform.isWindows) {
      await _windows(op);
    } else if (Platform.isMacOS) {
      await _mac(op, args);
    } else if (['enable', 'disable', 'stop'].contains(op)) {
      await _ctl(op);
    } else {
      await _theme(op, args);
    }
    if (op == 'start' || op == 'stop') {
      for (var i = 0; i < 30; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 200));
        if ((await getStatus())['running'] == (op == 'start')) {
          return;
        }
      }
      throw TimeoutException(op);
    }
  }
}
