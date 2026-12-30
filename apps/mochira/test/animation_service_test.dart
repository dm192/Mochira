import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:mochira/animation_service.dart';
import 'package:mochira/platform.dart';

class _Host extends MochiraPlatform {
  final calls = <String>[];
  final Values status = {
    'serviceVersion': 2,
    'backend': 'windows',
    'preferred': true,
    'effective': false,
    'activeMotion': 'local.bloom',
  };
  @override
  Future<Values> getStatus() async => status;
  @override
  Future<void> command(String op, [Values args = const {}]) async {
    calls.add(op);
  }
}

void main() {
  test('Restart preserves startup and selection', () async {
    final host = _Host();
    final service = DesktopAnimationService(host);
    await service.restart();
    expect(host.calls, ['stop', 'start']);
    final snapshot = await service.getStatus();
    expect(snapshot.profile?.path, 'local.bloom');
    expect(snapshot.capabilities.formats, ['MOT1', 'MOT2']);
    host.status['backend'] = 'kwin';
    expect((await service.getCapabilities()).formats, ['MOT1']);
  });

  test('A preference alone does not acknowledge enable', () async {
    final service = DesktopAnimationService(_Host());
    final snapshot = await service.getStatus();
    expect(snapshot.enabled, isTrue);
    expect(snapshot.effective, isFalse);
    if (!Platform.isMacOS) {
      await expectLater(service.setEnabled(true), throwsStateError);
    }
  });
}
