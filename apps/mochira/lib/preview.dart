import 'dart:math' as math;
import 'package:flutter/material.dart';

/// Only the artwork moves. No native cursor override or global input monitor.
class CursorPreview extends StatefulWidget {
  const CursorPreview({
    super.key,
    required this.role,
    required this.frames,
    required this.hint,
    required this.size,
    required this.speed,
    required this.rgb,
    required this.intensity,
  });
  final String role, hint;
  final int frames, rgb;
  final double size, speed, intensity;
  @override
  State<CursorPreview> createState() => _PreviewState();
}

class _PreviewState extends State<CursorPreview> with TickerProviderStateMixin {
  late final spin = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 792),
  );
  late final press = AnimationController.unbounded(vsync: this, value: 1);
  Offset? point;
  @override
  void initState() {
    super.initState();
    if (widget.frames > 1) {
      spin.repeat();
    }
  }

  @override
  void didUpdateWidget(CursorPreview old) {
    super.didUpdateWidget(old);
    if (widget.frames > 1 && !spin.isAnimating) {
      spin.repeat();
    }
    if (widget.frames == 1) {
      spin.reset();
    }
  }

  @override
  void dispose() {
    spin.dispose();
    press.dispose();
    super.dispose();
  }

  void animate(bool down) => press.animateTo(
    down ? 0.9 : 1,
    duration: Duration(
      milliseconds: ((down ? 800 : 500) / widget.speed).round(),
    ),
    curve: down ? Curves.easeOutQuint : Curves.elasticOut,
  );
  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(22),
    child: Container(
      height: 232,
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [Color(0xff211d32), Color(0xff492d46)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: LayoutBuilder(
        builder: (context, box) => Listener(
          behavior: HitTestBehavior.opaque,
          onPointerDown: (e) {
            setState(() {
              point = e.localPosition;
            });
            animate(true);
          },
          onPointerMove: (e) => setState(() {
            point = e.localPosition;
          }),
          onPointerUp: (_) => animate(false),
          onPointerCancel: (_) => animate(false),
          child: Stack(
            children: [
              const Positioned.fill(child: CustomPaint(painter: _Grid())),
              Positioned(
                top: 18,
                left: 22,
                child: Text(
                  'MOCHIRA   /   ${widget.role.toUpperCase()}',
                  style: const TextStyle(
                    letterSpacing: 1.7,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: Color(0xffffacd2),
                  ),
                ),
              ),
              Positioned(
                left: 12,
                right: 12,
                bottom: 16,
                child: Text(
                  widget.hint,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Color(0xffe3d7e5),
                    fontSize: 13,
                  ),
                ),
              ),
              AnimatedBuilder(
                animation: Listenable.merge([spin, press]),
                builder: (_, child) {
                  final side = widget.size.clamp(24, 48) * 2.35;
                  final x = (point?.dx ?? box.maxWidth / 2).clamp(
                    0,
                    box.maxWidth,
                  );
                  final y = (point?.dy ?? 110).clamp(0, box.maxHeight);
                  return Positioned(
                    left: x - side / 2,
                    top: y - side / 2,
                    child: Transform.scale(
                      scale: press.value,
                      child: Image.asset(
                        'assets/${widget.role}-${(spin.value * widget.frames).floor() % widget.frames}.png',
                        gaplessPlayback: true,
                        width: side,
                        height: side,
                        color: Color(widget.rgb | 0xff000000).withValues(
                          alpha: ((1 - press.value) * 8 * widget.intensity)
                              .clamp(0, 1),
                        ),
                        colorBlendMode: BlendMode.srcATop,
                      ),
                    ),
                  );
                },
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _Grid extends CustomPainter {
  const _Grid();
  @override
  void paint(Canvas canvas, Size size) {
    final dot = Paint()..color = const Color(0x26ffffff);
    for (double y = 12; y < size.height; y += 20) {
      for (double x = 12; x < size.width; x += 20) {
        canvas.drawCircle(Offset(x, y), .9, dot);
      }
    }
    final ring = Paint()
      ..color = const Color(0x35ffacd2)
      ..style = PaintingStyle.stroke;
    for (var i = 1; i <= 3; i++) {
      canvas.drawCircle(
        Offset(size.width / 2, 110),
        math.pow(i, .7).toDouble() * 47,
        ring,
      );
    }
  }

  @override
  bool shouldRepaint(_Grid oldDelegate) => false;
}
