import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mochira/main.dart';
import 'package:mochira/platform.dart';
import 'package:mochira/preview.dart';

class Fake extends MochiraPlatform {
  final List<String> calls = [];
  bool fail = false;
  @override
  Future<Values> getStatus() async => {
    'installed': calls.contains('install'),
    'running': Platform.isMacOS || calls.contains('start'),
    'canApply': true,
    'size': 24,
    'sizes': [24, 32],
    'managed': true,
    'compatible': false,
    'backend': 'mutter',
    'loaded': false,
  };
  @override
  Future<void> command(String op, [Values args = const {}]) async {
    if (fail) {
      throw Exception('offline');
    }
    calls.add(op);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Values catalog;
  setUpAll(() async {
    catalog = jsonDecode(await rootBundle.loadString('assets/catalog.json'));
  });
  test('catalog and localized labels', () {
    expect(catalog['roles'].length, 49);
    expect(systemLanguage(const Locale('zh', 'HK')), 'zh-TW');
    expect(systemLanguage(const Locale('fr')), 'en');
    expect(catalog['languages'].keys, unorderedEquals(languages.keys));
  });
  for (final language in languages.keys) {
    testWidgets('Preview never installs or starts a service ($language)', (
      tester,
    ) async {
      final api = Fake();
      final labels = catalog['languages'][language];
      tester.view.physicalSize = const Size(1120, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [platformProvider.overrideWithValue(api)],
          child: Mochira(catalog, {'language': language}),
        ),
      );
      await tester.pumpAndSettle();
      await tester.drag(find.byType(CursorPreview), const Offset(100, 20));
      await tester.pumpAndSettle();
      expect(api.calls, isEmpty);
      await tester.tap(find.text(labels['install']));
      await tester.pumpAndSettle();
      expect(api.calls, ['install']);
      await tester.tap(find.text(labels['useTheme']));
      await tester.pumpAndSettle();
      expect(api.calls.last, 'apply');
      for (final icon in [
        Icons.near_me_outlined,
        Icons.touch_app_outlined,
        Icons.memory_rounded,
        Icons.tune_rounded,
        Icons.info_outline_rounded,
      ]) {
        await tester.tap(find.byIcon(icon));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }
      await tester.pumpWidget(const SizedBox());
    });
  }
  testWidgets('Start service independently on a compact display', (
    tester,
  ) async {
    final api = Fake();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [platformProvider.overrideWithValue(api)],
        child: Mochira(catalog, {'language': 'en'}),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.memory_rounded));
    await tester.pumpAndSettle();
    await tester.tap(find.text(Platform.isMacOS ? 'Stop' : 'Start'));
    await tester.pumpAndSettle();
    expect(api.calls, [Platform.isMacOS ? 'stop' : 'start']);
    await tester.pumpWidget(const SizedBox());
  });
  testWidgets('Offline service does not claim success', (tester) async {
    final api = Fake()..fail = true;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [platformProvider.overrideWithValue(api)],
        child: Mochira(catalog, {'language': 'en'}),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Install'));
    await tester.pumpAndSettle();
    expect(find.textContaining('offline'), findsOneWidget);
    expect(api.calls, isEmpty);
    await tester.pumpWidget(const SizedBox());
  });
}
