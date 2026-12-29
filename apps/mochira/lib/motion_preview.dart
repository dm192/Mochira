import 'dart:convert';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'platform.dart';

class MotionPreview extends StatefulWidget {
  final Values data;
  const MotionPreview(this.data, {super.key});
  @override
  State<MotionPreview> createState() => _MotionPreviewState();
}

class _MotionPreviewState extends State<MotionPreview>
    with SingleTickerProviderStateMixin {
  late final Ticker ticker;
  String phase = 'idle', button = 'left';
  int now = 0, start = 0;
  Offset? point;
  final trail = <Offset>[];
  @override
  void initState() {
    super.initState();
    ticker = createTicker((t) {
      now = t.inMilliseconds;
      if (phase == 'idle') {
        setState(() {});
        return;
      }
      final ms = state['duration'] as int;
      if (now - start >= ms && ['press', 'release', 'cancel'].contains(phase)) {
        phase = phase == 'press' ? 'hold' : 'idle';
        start = now;
      }
      setState(() {});
      if (phase == 'idle' && !animated) ticker.stop();
    });
    if (animated) ticker.start();
  }

  bool get animated =>
      widget.data['manifest']['cursor']?['default']?['frames'] != null;
  @override
  void didUpdateWidget(covariant MotionPreview oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (animated && !ticker.isActive) ticker.start();
    if (!animated && phase == 'idle') ticker.stop();
  }

  @override
  void dispose() {
    ticker.dispose();
    super.dispose();
  }

  Values get state => widget.data['timeline'][button][phase];
  void move(PointerEvent e, String next) {
    setState(() {
      if (!ticker.isActive) {
        now = start = 0;
        ticker.start();
      }
      if (next == 'press') {
        button = e.buttons == 3
            ? 'both'
            : e.buttons == 2
            ? 'right'
            : 'left';
        trail.clear();
      }
      if (next != phase) {
        phase = next;
        start = now;
      }
      point = e.localPosition;
      trail.add(point!);
      if (trail.length > 128) trail.removeAt(0);
    });
  }

  @override
  Widget build(BuildContext context) {
    final duration = state['duration'] as int, loop = state['loop'] as int;
    final time = duration == 0 ? 1.0 : (now - start) / duration;
    final t = loop == 0 || time < loop ? time % 1 : 1.0;
    final f = state['frames'][(t * 64).round()];
    final data = widget.data;
    final effects = (data['motion']['effects'] as List? ?? []).cast<Values>();
    final item = data['manifest']['cursor']?['default'];
    final frames = item?['frames'];
    final path =
        item?['image'] ??
        (frames == null
            ? null
            : frames[(now ~/ (item['period'] ?? 80)) % frames.length]);
    final image = data['images'][path];
    final ink = color(f['color']);
    return ClipRRect(
      borderRadius: BorderRadius.circular(18),
      child: ColoredBox(
        color: const Color(0xffedeafa),
        child: Listener(
          behavior: HitTestBehavior.opaque,
          onPointerDown: (e) => move(e, 'press'),
          onPointerMove: (e) => move(e, 'drag'),
          onPointerUp: (e) => move(e, 'release'),
          onPointerCancel: (e) => move(e, 'cancel'),
          child: SizedBox(
            height: 210,
            width: double.infinity,
            child: LayoutBuilder(
              builder: (_, size) {
                final pos =
                    (point ?? size.biggest.center(Offset.zero)) +
                    Offset(f['x'] * 1.0, f['y'] * 1.0);
                return Stack(
                  children: [
                    if (phase != 'idle')
                      Positioned.fill(
                        child: CustomPaint(
                          painter: Effects(effects, pos, trail, t, ink, f),
                        ),
                      ),
                    Positioned(
                      left: pos.dx - 24,
                      top: pos.dy - 24,
                      child: Transform.rotate(
                        angle: f['rotation'] * pi / 180,
                        child: Transform.scale(
                          scale: f['scale'] * 1.0,
                          child: Opacity(
                            opacity: f['opacity'] * 1.0,
                            child: ColorFiltered(
                              colorFilter: ColorFilter.mode(
                                ink.withValues(alpha: f['tint'] * 1.0),
                                BlendMode.srcATop,
                              ),
                              child: image == null
                                  ? Image.asset(
                                      'assets/default-0.png',
                                      width: 48,
                                    )
                                  : Image.memory(
                                      base64Decode(image),
                                      width: 48,
                                    ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    if (phase != 'idle')
                      for (final fx in effects.where(
                        (e) => e['type'] == 'sprite',
                      ))
                        Positioned(
                          left: pos.dx - 32,
                          top: pos.dy - 32,
                          child: Opacity(
                            opacity: f['opacity'] * 1.0,
                            child: Image.memory(
                              base64Decode(
                                data['images'][fx['textures'][f['frame']
                                        .round() %
                                    fx['textures'].length]],
                              ),
                              width: 64,
                            ),
                          ),
                        ),
                    Positioned(
                      left: 14,
                      bottom: 10,
                      child: Text(
                        '$button · $phase',
                        style: const TextStyle(color: Color(0xff534389)),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

Color color(String hex) =>
    Color(0xff000000 | int.parse(hex.substring(1), radix: 16));

class Effects extends CustomPainter {
  final List<Values> effects;
  final Offset pos;
  final List<Offset> trail;
  final double t;
  final Color ink;
  final Values frame;
  Effects(this.effects, this.pos, this.trail, this.t, this.ink, this.frame);
  @override
  bool shouldRepaint(Effects oldDelegate) => true;
  @override
  void paint(Canvas c, Size size) {
    for (final fx in effects) {
      final base = fx['color'] == null ? ink : color(fx['color']);
      final paint = Paint()
        ..color = base.withValues(alpha: (1 - t) * frame['opacity']);
      final radius = frame['radius'] > 0
          ? frame['radius'] * 1.0
          : (fx['radius'] ?? 76) * t;
      switch (fx['type']) {
        case 'ripple':
          paint.style = PaintingStyle.stroke;
          paint.strokeWidth = frame['width'] > 0
              ? frame['width'] * 1.0
              : (fx['width'] ?? 3) * 1.0;
          c.drawCircle(pos, radius, paint);
        case 'particles':
          final rng = Random(fx['seed'] ?? 7);
          for (int i = 0; i < (fx['count'] ?? 24); i++) {
            c.drawCircle(
              pos +
                  Offset.fromDirection(
                    rng.nextDouble() * 2 * pi,
                    radius * (.25 + rng.nextDouble()),
                  ),
              1 + 3 * rng.nextDouble(),
              paint,
            );
          }
        case 'trail':
          final count = min<int>(trail.length, fx['length'] ?? 16);
          for (int i = 0; i < count; i++) {
            paint.color = base.withValues(alpha: (1 - i / count) * .65);
            c.drawCircle(
              trail[trail.length - i - 1],
              8 * (1 - i / count),
              paint,
            );
          }
      }
    }
  }
}
