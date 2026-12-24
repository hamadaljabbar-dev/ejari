import 'dart:math';
import 'dart:typed_data';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Little sounds and vibrations, the same tones as the site's snd(): tap, ok, msg, send.
class Fx {
  static const _tones = {
    'tap': [(880.0, .03)],
    'ok': [(660.0, .08), (990.0, .12)],
    'msg': [(740.0, .09), (988.0, .09), (1318.0, .14)],
    'send': [(520.0, .06), (780.0, .08)],
  };
  static final _cache = <String, Uint8List>{};
  static final _p = AudioPlayer()..setReleaseMode(ReleaseMode.stop);
  static bool? _on;

  static Future<bool> get on async => _on ??= (await SharedPreferences.getInstance()).getBool('snd') ?? true;
  static void setOn(bool v) => _on = v;

  static Uint8List _wav(String k) {
    const sr = 22050;
    final t = _tones[k]!, vol = k == 'tap' ? .25 : .5;
    final total = ((t.length - 1) * .09 + t.last.$2 + .08) * sr;
    final n = total.ceil(), pcm = Int16List(n);
    for (var i = 0; i < t.length; i++) {
      final (f, d) = t[i];
      final s0 = (i * .09 * sr).round(), len = ((d + .06) * sr).round();
      for (var j = 0; j < len && s0 + j < n; j++) {
        final x = j / sr, env = x < .01 ? x / .01 : exp(-(x - .01) / (d / 3 + .01));
        pcm[s0 + j] = (pcm[s0 + j] + sin(2 * pi * f * x) * env * vol * 32767).clamp(-32767, 32767).toInt();
      }
    }
    final b = BytesBuilder();
    void s(String v) => b.add(v.codeUnits);
    void u32(int v) => b.add(Uint8List(4)..buffer.asByteData().setUint32(0, v, Endian.little));
    void u16(int v) => b.add(Uint8List(2)..buffer.asByteData().setUint16(0, v, Endian.little));
    s('RIFF');
    u32(36 + n * 2);
    s('WAVEfmt ');
    u32(16);
    u16(1);
    u16(1);
    u32(sr);
    u32(sr * 2);
    u16(2);
    u16(16);
    s('data');
    u32(n * 2);
    b.add(pcm.buffer.asUint8List());
    return b.toBytes();
  }

  static Future<void> play(String k) async {
    switch (k) {
      case 'tap':
        HapticFeedback.selectionClick();
      case 'ok' || 'send':
        HapticFeedback.lightImpact();
      case 'msg':
        HapticFeedback.mediumImpact();
    }
    try {
      if (!await on) return;
      await _p.play(BytesSource(_cache[k] ??= _wav(k), mimeType: 'audio/wav'), volume: 1);
    } catch (_) {}
  }

  static void tap() => play('tap');
  static void ok() => play('ok');
  static void msg() => play('msg');
  static void send() => play('send');
}

/// Shrinks a little while pressed, like the site's cards and buttons.
class Pressable extends StatefulWidget {
  final Widget child;
  final double scale;
  const Pressable({super.key, required this.child, this.scale = .97});
  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  bool _down = false;
  @override
  Widget build(BuildContext context) => Listener(
        onPointerDown: (_) => setState(() => _down = true),
        onPointerUp: (_) => setState(() => _down = false),
        onPointerCancel: (_) => setState(() => _down = false),
        child: AnimatedScale(scale: _down ? widget.scale : 1, duration: const Duration(milliseconds: 120), curve: Curves.easeOut, child: widget.child),
      );
}

/// Fades and slides its child in the first time it is built.
class FadeIn extends StatefulWidget {
  final Widget child;
  final int delayMs;
  const FadeIn({super.key, required this.child, this.delayMs = 0});
  @override
  State<FadeIn> createState() => _FadeInState();
}

class _FadeInState extends State<FadeIn> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 380));
  @override
  void initState() {
    super.initState();
    Future.delayed(Duration(milliseconds: widget.delayMs), () => mounted ? _c.forward() : null);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final a = CurvedAnimation(parent: _c, curve: Curves.easeOutCubic);
    return FadeTransition(opacity: a, child: SlideTransition(position: Tween(begin: const Offset(0, .06), end: Offset.zero).animate(a), child: widget.child));
  }
}

/// A burst of coloured paper over the screen, for a published ad or a payment.
void celebrate(BuildContext context) {
  final o = Overlay.maybeOf(context, rootOverlay: true);
  if (o == null) return;
  Fx.ok();
  late OverlayEntry e;
  e = OverlayEntry(builder: (_) => _Confetti(onDone: () => e.remove()));
  o.insert(e);
}

class _Confetti extends StatefulWidget {
  final VoidCallback onDone;
  const _Confetti({required this.onDone});
  @override
  State<_Confetti> createState() => _ConfettiState();
}

class _ConfettiState extends State<_Confetti> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 2200))
    ..forward().whenComplete(widget.onDone);
  final _r = Random();
  late final _bits = List.generate(90, (_) => (
        x: _r.nextDouble(),
        vx: (_r.nextDouble() - .5) * .6,
        vy: -(.9 + _r.nextDouble() * .7),
        spin: (_r.nextDouble() - .5) * 14,
        size: 6 + _r.nextDouble() * 7,
        color: const [Color(0xFFF5B800), Color(0xFFF2662B), Color(0xFF22B07D), Color(0xFF2266D6), Color(0xFF8A4FD3), Color(0xFFE53935)][_r.nextInt(6)],
      ));
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
        child: AnimatedBuilder(
          animation: _c,
          builder: (_, __) => CustomPaint(size: MediaQuery.sizeOf(context), painter: _ConfettiPainter(_bits, _c.value)),
        ),
      );
}

class _ConfettiPainter extends CustomPainter {
  final List<({double x, double vx, double vy, double spin, double size, Color color})> bits;
  final double t;
  _ConfettiPainter(this.bits, this.t);
  @override
  void paint(Canvas canvas, Size s) {
    final p = Paint();
    for (final b in bits) {
      final x = (b.x + b.vx * t) * s.width, y = s.height * (1.0 + b.vy * t + 1.6 * t * t);
      p.color = b.color.withValues(alpha: t > .8 ? (1 - t) / .2 : 1);
      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(b.spin * t);
      canvas.drawRect(Rect.fromCenter(center: Offset.zero, width: b.size, height: b.size * .55), p);
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_ConfettiPainter o) => o.t != t;
}

/// Grey card shapes that shine while the listings load.
class Shimmer extends StatefulWidget {
  final Widget child;
  const Shimmer({super.key, required this.child});
  @override
  State<Shimmer> createState() => _ShimmerState();
}

class _ShimmerState extends State<Shimmer> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1300))..repeat();
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final base = dark ? const Color(0xFF242424) : const Color(0xFFE9E7E0), hi = dark ? const Color(0xFF363636) : const Color(0xFFF7F6F2);
    return AnimatedBuilder(
      animation: _c,
      builder: (_, child) => ShaderMask(
        blendMode: BlendMode.srcATop,
        shaderCallback: (r) => LinearGradient(
          colors: [base, hi, base],
          stops: const [.35, .5, .65],
          begin: Alignment(-1.5 + 3 * _c.value, -.3),
          end: Alignment(-.5 + 3 * _c.value, .3),
        ).createShader(r),
        child: child,
      ),
      child: widget.child,
    );
  }
}

class CardSkeleton extends StatelessWidget {
  const CardSkeleton({super.key});
  @override
  Widget build(BuildContext context) {
    Widget box(double h, [double? w]) => Container(height: h, width: w, decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(10)));
    return Shimmer(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          box(190),
          const SizedBox(height: 10),
          box(18, 180),
          const SizedBox(height: 8),
          box(14, 120),
          const SizedBox(height: 8),
          Row(children: [box(30, 90), const SizedBox(width: 8), box(30, 90)]),
        ]),
      ),
    );
  }
}

/// Counts up from zero to the number in [text] (keeps any non-digit suffix).
class CountUp extends StatelessWidget {
  final String text;
  final TextStyle? style;
  const CountUp(this.text, {super.key, this.style});
  @override
  Widget build(BuildContext context) {
    final m = RegExp(r'^(\d+)(.*)$').firstMatch(text.replaceAll(',', ''));
    if (m == null) return Text(text, style: style);
    final n = int.parse(m.group(1)!), rest = m.group(2)!;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: n.toDouble()),
      duration: Duration(milliseconds: 600 + (n.clamp(0, 900))),
      curve: Curves.easeOutCubic,
      builder: (_, v, __) => Text('${v.round()}$rest', style: style),
    );
  }
}
