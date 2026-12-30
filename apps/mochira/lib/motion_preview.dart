import 'dart:convert';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'platform.dart';

class MotionPreview extends StatefulWidget {
  final Values data;
  final String target;
  const MotionPreview(this.data, {super.key, this.target = 'full'});
  @override
  State<MotionPreview> createState() => _MotionPreviewState();
}

class _MotionPreviewState extends State<MotionPreview>
    with SingleTickerProviderStateMixin {
  late final Ticker ticker;
  String phase = 'idle', button = 'left';
  int now = 0, start = 0;
  final starts = <String, int>{'idle': 0};
  List<Values> get layers =>
      (widget.data['motion']['effects'] as List? ?? []).cast<Values>();
  bool get pending => layers.any((fx) {
    final began = starts[fx['trigger']];
    return began != null && now - began < fx['delay'] + fx['duration'];
  });
  void enter(String next) {
    if (next == 'press' || next == 'cancel') starts.clear();
    if (next == 'release') starts.remove('drag');
    phase = next;
    starts[next] = start = now;
  }

  Offset? point;
  final trail = <Offset>[];
  @override
  void initState() {
    super.initState();
    ticker = createTicker((t) {
      now = t.inMilliseconds;

      final ms = state['duration'] as int;
      if (now - start >= ms && ['press', 'release', 'cancel'].contains(phase)) {
        enter(phase == 'press' ? 'hold' : 'idle');
      }
      setState(() {});
      if (phase == 'idle' && !animated && !pending) ticker.stop();
    });
    if (animated || pending) ticker.start();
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
      if (next != phase || next == 'press') enter(next);
      point = e.localPosition;
      trail.add(point!);
      if (trail.length > 128) trail.removeAt(0);
    });
  }

  Iterable<Widget> layer(
    Values fx,
    Offset pos,
    double time,
    Values parent,
    Color ink,
  ) sync* {
    var frame = parent;
    final samples = fx['samples'];
    if (samples != null) {
      final began = starts[fx['trigger']];
      if (began == null || !fx['buttons'].contains(button)) return;
      time = (now - began - fx['delay']) / fx['duration'];
      if (time < 0 || time >= 1) return;
      frame = samples[(time * 64).round()];
      pos += Offset(
        (frame['x'] - parent['x']) * 1.0,
        (frame['y'] - parent['y']) * 1.0,
      );
    } else if (phase == 'idle') {
      return;
    }
    if (fx['type'] == 'sprite') {
      final paths = fx['textures'] as List;
      yield Positioned(
        left: pos.dx - 32,
        top: pos.dy - 32,
        child: Transform.rotate(
          angle: frame['rotation'] * pi / 180,
          child: Transform.scale(
            scale: frame['scale'] * 1.0,
            child: Opacity(
              opacity: frame['opacity'] * 1.0,
              child: Image.memory(
                base64Decode(
                  widget.data['images'][paths[frame['frame'].round() %
                      paths.length]],
                ),
                width: 64,
                height: 64,
              ),
            ),
          ),
        ),
      );
    } else {
      yield Positioned.fill(
        child: CustomPaint(
          painter: Effects([fx], pos, trail, time, ink, frame),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final duration = state['duration'] as int, loop = state['loop'] as int;
    final time = duration == 0 ? 1.0 : (now - start) / duration;
    final t = loop == 0 || time < loop ? time % 1 : 1.0;
    final Values f = {...state['frames'][(t * 64).round()]};
    if (widget.target == 'linux') {
      f.addAll({'rotation': 0, 'opacity': 1, 'x': 0, 'y': 0});
    }
    final data = widget.data;
    final List? enabled = data['motion']['buttons'];
    final effects =
        widget.target == 'linux' ||
            (enabled != null && button != 'both' && !enabled.contains(button))
        ? <Values>[]
        : layers;
    final cursor = data['motion']['cursorIndex'] ?? effects.length;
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
                    for (var i = 0; i <= effects.length; i++) ...[
                      if (i == cursor || effects.isEmpty)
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
                      if (i < effects.length)
                        ...layer(effects[i], pos, t, f, ink),
                    ],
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
      final independent = fx['samples'] != null;
      final base = independent
          ? color(frame['color'])
          : fx['color'] == null
          ? ink
          : color(fx['color']);
      final paint = Paint()
        ..color = base.withValues(
          alpha: (independent ? 1.0 : 1 - t) * frame['opacity'],
        );
      final radius = independent
          ? frame['radius'] * frame['scale'] * 1.0
          : frame['radius'] > 0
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
          int seed = fx['seed'] ?? 7;
          double random() {
            seed = (seed * 1664525 + 1013904223) & 0xffffffff;
            return seed / 4294967296;
          }
          for (int i = 0; i < (fx['count'] ?? 24); i++) {
            c.drawCircle(
              pos +
                  Offset.fromDirection(
                    random() * 2 * pi + frame['rotation'] * pi / 180,
                    radius * (.25 + random()),
                  ),
              1 + 3 * random(),
              paint,
            );
          }
        case 'trail':
          final count = min<int>(trail.length, fx['length'] ?? 16);
          for (int i = 0; i < count; i++) {
            paint.color = base.withValues(
              alpha: (1 - i / count) * (independent ? frame['opacity'] : .65),
            );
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
