import 'dart:io';
import 'marketplace.dart' show pack;
import 'platform.dart';

/// Installed library paths only. The pack tool validates ownership, digest
/// and compatibility before invoking a platform controller.
class AnimationProfile {
  final String path;
  const AnimationProfile(this.path);
}

class AnimationCapabilities {
  final String backend;
  final int version;
  final bool compatible;
  const AnimationCapabilities(this.backend, this.version, this.compatible);
  bool get layers => backend == 'windows' && version >= 2;
  List<String> get formats => ['MOT1', if (layers) 'MOT2'];
}

class ServiceStatus {
  final Values raw;
  final AnimationCapabilities capabilities;
  final AnimationProfile? profile;
  const ServiceStatus(this.raw, this.capabilities, this.profile);
  bool get running => raw['running'] == true;
  bool get enabled => (raw['preferred'] ?? raw['enabled']) == true;
  bool get effective => raw['effective'] == true;
  bool get autoStart => raw['auto'] == true;
  String? get lastError => raw['controlError'];
}

abstract interface class AnimationService {
  Future<ServiceStatus> getStatus();
  Future<AnimationCapabilities> getCapabilities();
  Future<void> start();
  Future<void> stop();
  Future<void> restart();
  Future<void> setEnabled(bool enabled);
  Future<void> setAutoStart(bool enabled);
  Future<void> setProfile(AnimationProfile profile);
  Future<void> resetProfile();
  Future<void> preview(AnimationProfile profile);
  Stream<ServiceStatus> watchStatus();
}

/// Transport stays in MochiraPlatform. Keep status readback separate from
/// preferences: an unloaded compositor cannot acknowledge an enabled effect.
class DesktopAnimationService implements AnimationService {
  final MochiraPlatform host;
  DesktopAnimationService(this.host);
  @override
  Future<ServiceStatus> getStatus() async {
    final raw = await host.getStatus();
    final cap = AnimationCapabilities(
      raw['backend'] ?? 'unknown',
      raw['serviceVersion'] ?? 1,
      raw['compatible'] ?? Platform.isWindows,
    );
    final path = raw['activeMotion'];
    final profile = path is String ? AnimationProfile(path) : null;
    return ServiceStatus(raw, cap, profile);
  }

  @override
  Future<AnimationCapabilities> getCapabilities() async =>
      (await getStatus()).capabilities;
  @override
  Future<void> start() => host.startService();
  @override
  Future<void> stop() => host.stopService();
  @override
  Future<void> restart() async {
    await stop();
    await start();
  }

  @override
  Future<void> setEnabled(bool enabled) async {
    await host.setFeedbackEnabled(enabled);
    if (!Platform.isMacOS && (await getStatus()).effective != enabled) {
      throw StateError('Feedback not acknowledged');
    }
  }

  @override
  Future<void> setAutoStart(bool enabled) => host.setAutoStart(enabled);
  Future<void> _apply(String op, AnimationProfile? profile) async {
    await pack([op, if (profile != null) profile.path, '--part', 'motion']);
    if (op != 'trial' && (await getStatus()).profile?.path != profile?.path) {
      throw StateError('Profile not acknowledged');
    }
  }

  @override
  Future<void> setProfile(AnimationProfile profile) =>
      _apply('activate', profile);
  @override
  Future<void> resetProfile() => _apply('reset', null);
  @override
  Future<void> preview(AnimationProfile profile) => _apply('trial', profile);
  @override
  Stream<ServiceStatus> watchStatus() async* {
    while (true) {
      yield await getStatus();
      await Future<void>.delayed(const Duration(seconds: 4));
    }
  }
}
