import 'package:flutter/material.dart';

import 'adhkar.dart';
import 'learn.dart';
import 'listen.dart';
import 'quran.dart';
import 'daily.dart';
import 'prayer_guide.dart';
import 'sunnah.dart';
import '../services/reminders.dart';
import '../services/prayer.dart';
import 'common.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) => _firstStart());
  }

  /// Every reminder is on from the start, so ask for what they need once.
  Future<void> _firstStart() async {
    final prefs = PrayerPreferences.instance;
    if (!Reminders.instance.available ||
        !prefs.enabled ||
        prefs.askedPermissions) {
      return;
    }
    await prefs.setBool('askedPermissions', true);
    await Reminders.instance.requestPermissions();
    await Reminders.instance.refresh();
    if (!mounted || prefs.place != null) return;
    final set = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('حدّد موقعك'),
        content: const Text(
            'الأذان والإقامة يحتاجان موقعك لحساب مواعيد الصلاة.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('لاحقًا'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('تحديد الموقع'),
          ),
        ],
      ),
    );
    if (set == true && mounted) {
      open(context, const ReminderScreen(section: NotifySection.location));
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      Reminders.instance.refresh();
      if (mounted) setState(() {});
    }
  }

  int _tab = 0;

  static const _screens = [
    DailyScreen(),
    QuranScreen(),
    PrayerGuideScreen(),
    ListenScreen(),
    SunnahScreen(),
    AdhkarScreen(),
    LearnScreen(),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(index: _tab, children: _screens),
      bottomNavigationBar: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const MiniPlayer(),
          Container(
            decoration: BoxDecoration(border: Border(top: BorderSide(
              color: Theme.of(context).colorScheme.outlineVariant,
            ))),
            child: LayoutBuilder(builder: (context, constraints) {
              final minWidth = 7 * 68.0;
              return SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: SizedBox(
                  width: constraints.maxWidth < minWidth ? minWidth : constraints.maxWidth,
                  child: NavigationBar(
            selectedIndex: _tab,
            onDestinationSelected: (i) => setState(() => _tab = i),
            destinations: const [
              NavigationDestination(
                icon: Icon(Icons.today_outlined),
                selectedIcon: Icon(Icons.today),
                label: 'يومي',
              ),
              NavigationDestination(
                icon: Icon(Icons.menu_book_outlined),
                selectedIcon: Icon(Icons.menu_book),
                label: 'المصحف',
              ),
              NavigationDestination(
                icon: Icon(Icons.mosque_outlined),
                selectedIcon: Icon(Icons.mosque),
                label: 'الصلاة',
              ),
              NavigationDestination(
                icon: Icon(Icons.headphones_outlined),
                selectedIcon: Icon(Icons.headphones),
                label: 'استماع',
              ),
              NavigationDestination(
                icon: Icon(Icons.auto_stories_outlined),
                selectedIcon: Icon(Icons.auto_stories),
                label: 'السُّنة',
              ),
              NavigationDestination(
                icon: Icon(Icons.favorite_border),
                selectedIcon: Icon(Icons.favorite),
                label: 'الأذكار',
              ),
              NavigationDestination(icon: Icon(Icons.school_outlined), selectedIcon: Icon(Icons.school), label: 'تعلّم'),
            ],
                  ),
                ),
              );
            }),
          ),
        ],
      ),
    );
  }
}
