import 'dart:async';

import 'package:flutter/material.dart';

import 'home.dart';
import '../theme/noor_wordmark.dart';

const startupDua =
    'اللَّهُمَّ اغْفِرْ لِلْمُسْلِمِينَ وَالْمُسْلِمَاتِ، وَالْمُؤْمِنِينَ وَالْمُؤْمِنَاتِ، الْأَحْيَاءِ مِنْهُمْ، وَارْحَمِ الْأَمْوَاتَ.';

class NoorSplash extends StatefulWidget {
  const NoorSplash({super.key});

  @override
  State<NoorSplash> createState() => _NoorSplashState();
}

class _NoorSplashState extends State<NoorSplash>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final AnimationController _animation;
  final String _dua = DateTime.now().millisecondsSinceEpoch % 2 == 0 ? startupDua : 'اللَّهُمَّ اجْعَلِ الْقُرْآنَ رَبِيعَ قُلُوبِنَا وَنُورَ صُدُورِنَا';
  bool _started = false;
  bool _leaving = false;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _animation = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1800),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (MediaQuery.disableAnimationsOf(context)) {
      _animation.value = 1;
    } else {
      _animation.forward();
    }
    // Long enough to read the words.
    _timer = Timer(const Duration(seconds: 4), _finish);
  }

  void _finish() {
    if (!mounted || _leaving) return;
    _leaving = true;
    _timer?.cancel();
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
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Leaving the app skips the greeting screen.
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      _finish();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    _animation.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const gold = Color(0xFFF7E3A5);
    return Scaffold(
      backgroundColor: const Color(0xFF103F32),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
            child: AnimatedBuilder(
              animation: _animation,
              builder: (_, __) {
                final mark = Curves.easeOutCubic.transform(
                  (_animation.value / 0.32).clamp(0.0, 1.0).toDouble(),
                );
                final reveal = Curves.easeInOut.transform(
                  ((_animation.value - 0.23) / 0.57).clamp(0.0, 1.0).toDouble(),
                );
                final duaReveal = Curves.easeOut.transform(
                  ((_animation.value - 0.35) / 0.65).clamp(0.0, 1.0).toDouble(),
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
                            width: 120,
                            height: 120,
                            semanticLabel: 'شعار نور',
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    ClipRect(
                      clipper: _ArabicReveal(reveal),
                      child: const Padding(
                        padding: EdgeInsets.symmetric(horizontal: 12),
                        child: NoorWordmark(size: 82, color: gold),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Opacity(
                      opacity: duaReveal,
                      child: Text(
                        _dua,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: gold,
                          fontSize: 22,
                          height: 1.9,
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Container(width: 160 * duaReveal, height: 2, color: gold),
                    const SizedBox(height: 22),
                    Wrap(
                      alignment: WrapAlignment.center,
                      spacing: 12,
                      runSpacing: 8,
                      children: [
                        TextButton.icon(
                          onPressed: _finish,
                          style: TextButton.styleFrom(foregroundColor: gold),
                          icon: const Icon(Icons.arrow_back),
                          label: const Text('دخول التطبيق'),
                        ),
                      ],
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
