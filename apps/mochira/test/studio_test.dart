import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mochira/studio.dart';

void main() {
  testWidgets('Studio edits only the selected draft and supports undo and redo', (
    tester,
  ) async {
    final root = Directory.systemTemp.createTempSync('mochira-test');
    addTearDown(() => root.deleteSync(recursive: true));
    final project = Directory('${root.path}/draft');
    Directory('${project.path}/motions').createSync(recursive: true);
    File('${project.path}/manifest.json').writeAsStringSync(
      '{"type":"motion","name":"Draft","id":"local.test","version":"1.0.0","author":"test","license":"test"}',
    );
    File('${project.path}/ATTRIBUTION.md').writeAsStringSync('author');
    final motion = File('${project.path}/motions/default.json');
    motion.writeAsStringSync('{"version":1,"states":{}}');
    final calls = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: Studio(
              (key) => key,
              ['default'],
              draftsDirectory: root,
              runTool: (args) async {
                calls.add(args.first);
                return null;
              },
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.add_circle_outline));
    await tester.pump();
    expect(
      jsonDecode(
        motion.readAsStringSync(),
      )['states']['press']['tracks']['scale'][0]['time'],
      250,
    );
    await tester.tap(find.byIcon(Icons.undo));
    await tester.pump();
    expect(jsonDecode(motion.readAsStringSync())['states'], isEmpty);
    await tester.tap(find.byIcon(Icons.redo));
    await tester.pump(const Duration(milliseconds: 400));
    expect(
      jsonDecode(motion.readAsStringSync())['states']['press']['duration'],
      500,
    );
    expect(calls, ['preview', 'preview']);
    await tester.ensureVisible(find.text('layers'));
    await tester.tap(find.text('layers'));
    await tester.pump();
    final converted = jsonDecode(motion.readAsStringSync());
    expect(converted['version'], 2);
    expect(converted['layers'].single['states']['press']['duration'], 500);
    final lock = find.byIcon(Icons.lock_open);
    await tester.ensureVisible(lock);
    await tester.tap(lock);
    await tester.pump();
    expect(
      jsonDecode(motion.readAsStringSync())['layers'].single['locked'],
      true,
    );
    await tester.tap(find.byIcon(Icons.undo));
    await tester.pump();
    expect(
      jsonDecode(motion.readAsStringSync())['layers'].single['locked'],
      isNull,
    );
    await tester.pumpWidget(const SizedBox());
  });
}
