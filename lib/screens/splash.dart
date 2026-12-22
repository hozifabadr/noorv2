import 'package:flutter/material.dart';

import 'home.dart';

class NoorSplash extends StatefulWidget {
  const NoorSplash({super.key});

  @override
  State<NoorSplash> createState() => _NoorSplashState();
}

class _NoorSplashState extends State<NoorSplash>
    with SingleTickerProviderStateMixin {
  late final AnimationController _animation;
  bool _started = false;

  @override
  void initState() {
    super.initState();
    _animation =
        AnimationController(
          vsync: this,
          duration: const Duration(milliseconds: 1800),
        )..addStatusListener((status) {
          if (status == AnimationStatus.completed) _finish();
        });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (MediaQuery.disableAnimationsOf(context)) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _finish());
    } else {
      _animation.forward();
    }
  }

  void _finish() {
    if (!mounted) return;
    Navigator.of(context).pushReplacement(
      PageRouteBuilder<void>(
        pageBuilder: (_, __, ___) => const HomeScreen(),
        transitionDuration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 250),
        transitionsBuilder: (_, animation, __, child) =>
            FadeTransition(opacity: animation, child: child),
      ),
    );
  }

  @override
  void dispose() {
    _animation.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF103F32),
      body: SafeArea(
        child: Center(
          child: AnimatedBuilder(
            animation: _animation,
            builder: (_, __) {
              final mark = Curves.easeOutCubic.transform(
                (_animation.value / 0.32).clamp(0.0, 1.0).toDouble(),
              );
              final reveal = Curves.easeInOut.transform(
                ((_animation.value - 0.23) / 0.57).clamp(0.0, 1.0).toDouble(),
              );
              return Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Opacity(
                    opacity: mark,
                    child: Transform.scale(
                      scale: 0.84 + 0.16 * mark,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(36),
                        child: Image.asset(
                          'assets/branding/noor_icon.png',
                          width: 156,
                          height: 156,
                          semanticLabel: 'شعار نور',
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  ClipRect(
                    clipper: _ArabicReveal(reveal),
                    child: const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 12),
                      child: Text(
                        'نُــور',
                        textDirection: TextDirection.rtl,
                        style: TextStyle(
                          fontFamily: 'AmiriQuran',
                          fontSize: 100,
                          height: 1.9,
                          color: Color(0xFFF7E3A5),
                        ),
                      ),
                    ),
                  ),
                  Opacity(opacity: reveal, child: const Text('✦  القرآن الكريم والأذكار  ✦', style: TextStyle(color: Color(0xFFF7E3A5), fontSize: 15))),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _ArabicReveal extends CustomClipper<Rect> {
  const _ArabicReveal(this.progress);
  final double progress;

  @override
  Rect getClip(Size size) =>
      Rect.fromLTRB(size.width * (1 - progress), 0, size.width, size.height);

  @override
  bool shouldReclip(_ArabicReveal oldClipper) =>
      oldClipper.progress != progress;
}
