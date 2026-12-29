import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mochira/motion_preview.dart';

void main() {
  testWidgets('Motion plays through drag and release in the preview only', (
    tester,
  ) async {
    final frame = <String, dynamic>{
      'scale': 1,
      'color': '#ffaa99',
      'tint': 0,
      'opacity': 1,
      'x': 0,
      'y': 0,
      'radius': 0,
      'width': 0,
      'rotation': 0,
      'frame': 0,
    };
    final tracks = <String, dynamic>{
      for (final name in ['idle', 'press', 'drag', 'release', 'hold', 'cancel'])
        name: <String, dynamic>{
          'duration': 50,
          'loop': 1,
          'frames': List.filled(65, frame),
        },
    };
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MotionPreview({
            'timeline': {'left': tracks},
            'images': {},
            'manifest': {},
            'motion': {
              'effects': [
                for (final type in ['trail', 'particles', 'ripple'])
                  <String, dynamic>{'type': type},
              ],
            },
          }),
        ),
      ),
    );
    final gesture = await tester.startGesture(const Offset(100, 100));
    await tester.pump(const Duration(milliseconds: 10));
    expect(find.text('left · press'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 60));
    expect(find.text('left · hold'), findsOneWidget);
    await gesture.moveBy(const Offset(45, 0));
    await tester.pump();
    expect(find.text('left · drag'), findsOneWidget);
    await gesture.up();
    await tester.pump();
    expect(find.text('left · release'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 70));
    expect(find.text('left · idle'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
}
