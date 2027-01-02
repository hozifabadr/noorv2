import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'ward.dart';

/// The adhkar that can be part of the daily ward.
const wardAdhkarNames = {
  'morning': 'أذكار الصباح',
  'evening': 'أذكار المساء',
  'sleep': 'أذكار النوم',
};

/// Which of them a category of adhkar is, if any.
String? wardKindOf(String title) => title == 'أذكار الصباح'
    ? 'morning'
    : title == 'أذكار المساء'
        ? 'evening'
        : title.contains('النوم')
            ? 'sleep'
            : null;

class DailyStore extends ChangeNotifier {
  DailyStore._();
  static final instance = DailyStore._();
  SharedPreferences? _store;
  SharedPreferences get _prefs => _store!;
  bool get ready => _store != null;

  /// Changes whenever the ward does, so the reminders can be rewritten.
  final wardChanged = ValueNotifier<int>(0);

  void _wardNotify() {
    wardChanged.value++;
    notifyListeners();
  }

  Future<void> init() async {
    _store = await SharedPreferences.getInstance();
  }

  static String dayKey(DateTime date) =>
      '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
  String get _today => dayKey(DateTime.now());
  int get goal => (_prefs.getInt('wardGoal') ?? 5).clamp(1, 604).toInt();
  Set<int> get pages => (_prefs.getStringList('wardPages-$_today') ?? [])
      .map(int.tryParse)
      .whereType<int>()
      .toSet();
  bool get morning => _prefs.getBool('wardMorning-$_today') ?? false;
  bool get evening => _prefs.getBool('wardEvening-$_today') ?? false;
  int get tasbeeh => _prefs.getInt('tasbeehCount') ?? 0;
  int get tasbeehType =>
      (_prefs.getInt('tasbeehType') ?? 0).clamp(0, 4).toInt();
  String? get khatmaStart => _prefs.getString('khatmaStart');
  int get khatmaDays => _prefs.getInt('khatmaDays') ?? 30;
  int get khatmaPages => (_prefs.getStringList('khatmaPages') ?? []).length;

  Future<void> setGoal(int value) async {
    await _prefs.setInt('wardGoal', value.clamp(1, 604).toInt());
    await _prefs.setBool('wardInRubs', false);
    _wardNotify();
  }

  /// The listening ward, in quarters of a hizb a day.
  static const maxListenRubs = 240;
  int get listenRubs =>
      (_prefs.getInt('listenRubs') ?? 1).clamp(1, maxListenRubs).toInt();
  double get listened => _prefs.getDouble('listenHeard-$_today') ?? 0;
  // A moment is lost between files: do not ask for it again.
  bool get listenDone => listened >= listenRubs - 0.03;
  int get listenLeft =>
      listenDone ? 0 : listenRubs - (listened + 0.03).floor();

  Future<void> setListenRubs(int rubs) async {
    await _prefs.setInt('listenRubs', rubs.clamp(1, maxListenRubs).toInt());
    _wardNotify();
  }

  /// Called while a recitation is playing. The reminders are rewritten only
  /// when the ward is completed, and when listening stops.
  Future<void> addListened(double rubs) async {
    final before = listenDone;
    await _prefs.setDouble('listenHeard-$_today', listened + rubs);
    if (!before && listenDone) {
      _wardNotify();
    } else {
      notifyListeners();
    }
  }

  void listeningStopped() => wardChanged.value++;

  /// Whether the ward was chosen in quarters rather than pages.
  bool get inRubs => _prefs.getBool('wardInRubs') ?? false;

  Future<void> setGoalRubs(int rubs) async {
    await _prefs.setInt(
        'wardGoal', (rubs * pagesPerRub).ceil().clamp(1, 604).toInt());
    await _prefs.setBool('wardInRubs', true);
    _wardNotify();
  }

  String get sizeLabel => wardSizeLabel(goal, inRubs: inRubs);
  String? get remainingLabel =>
      wardRemainingLabel(pages.length, goal, inRubs: inRubs);
  bool get quranDone => pages.length >= goal;

  Set<String> get adhkarChoice =>
      (_prefs.getStringList('wardAdhkar') ?? ['morning', 'evening']).toSet();

  Future<void> chooseAdhkar(String kind, bool included) async {
    final set = {...adhkarChoice};
    included ? set.add(kind) : set.remove(kind);
    await _prefs.setStringList('wardAdhkar', set.toList());
    _wardNotify();
  }

  bool done(String kind) =>
      _prefs.getBool('ward${_suffix(kind)}-$_today') ?? false;

  static String _suffix(String kind) =>
      '${kind[0].toUpperCase()}${kind.substring(1)}';

  Future<void> setDone(String kind, bool done) async {
    await _prefs.setBool('ward${_suffix(kind)}-$_today', done);
    if (!done) await _prefs.remove('dhikrLeft-$kind-$_today');
    _wardNotify();
  }

  /// The repetitions still left for each dhikr of a category today.
  List<int>? dhikrLeft(String kind) => _prefs
      .getStringList('dhikrLeft-$kind-$_today')
      ?.map((v) => int.tryParse(v) ?? 0)
      .toList();

  Future<void> saveDhikrLeft(String kind, List<int> left) async {
    await _prefs.setStringList(
        'dhikrLeft-$kind-$_today', [for (final v in left) '$v']);
    notifyListeners();
  }

  int? _itemsLeft(String kind) => dhikrLeft(kind)?.where((v) => v > 0).length;

  /// Called when the reader or the adhkar are left: remind in two hours if
  /// something was started and not finished.
  Future<void> noteInterrupted() async {
    if (_resumeParts().isEmpty) {
      await _prefs.remove('wardResumeAt');
    } else {
      await _prefs.setInt(
          'wardResumeAt',
          DateTime.now()
              .add(const Duration(hours: 2))
              .millisecondsSinceEpoch);
    }
    wardChanged.value++;
  }

  List<String> _resumeParts() => [
        if (pages.isNotEmpty && !quranDone) '$remainingLabel من القرآن',
        for (final kind in wardAdhkarNames.keys)
          if (adhkarChoice.contains(kind) &&
              !done(kind) &&
              dhikrLeft(kind) != null)
            '${adhkarItemsLabel(_itemsLeft(kind)!)} من ${wardAdhkarNames[kind]}',
      ];

  /// The Quran ward is reminded of on its own; the adhkar of the ward are
  /// named only once the Quran part has been read.
  WardStatus status() {
    final chosen = [
      for (final k in wardAdhkarNames.keys)
        if (adhkarChoice.contains(k)) k
    ];
    String quran(String amount) => '$quranWardText: $amount من القرآن';
    String? adhkar(Iterable<String> parts) => parts.isEmpty
        ? null
        : 'بقي من أذكار وردك: ${parts.join('، و')}';
    String? left(Iterable<String> kinds) => !quranDone
        ? quran(pages.isEmpty ? sizeLabel : remainingLabel!)
        : adhkar([
            for (final k in kinds)
              if (!done(k)) wardAdhkarNames[k]!,
          ]);

    // What was stopped in the middle, the Quran first.
    final resume = !quranDone && pages.isNotEmpty
        ? quran(remainingLabel!)
        : adhkar([
            for (final k in chosen)
              if (!done(k) && dhikrLeft(k) != null)
                '${adhkarItemsLabel(_itemsLeft(k)!)} من ${wardAdhkarNames[k]}',
          ]);
    final at = _prefs.getInt('wardResumeAt');
    return WardStatus(
      date: DateTime.now(),
      fullText: quran(sizeLabel),
      afternoonFullText: quran(sizeLabel),
      todayText: left(chosen),
      // Only the morning adhkar are overdue by the afternoon.
      afternoonText: left([if (chosen.contains('morning')) 'morning']),
      resumeText: resume,
      resumeAt:
          at == null ? null : DateTime.fromMillisecondsSinceEpoch(at),
      listenText: listenDone
          ? null
          : 'بقي من ورد السماع: ${listenLabel(listenLeft)}',
      listenFullText: 'ورد السماع اليوم: ${listenLabel(listenRubs)}',
    );
  }

  Future<void> markPage(int page) async {
    if (page < 1 || page > 604) return;
    final set = pages;
    final planned = _prefs.getStringList('khatmaPages') ?? const [];
    // Nothing to write if both the day and the khatma already have it.
    if (!set.add(page) &&
        (khatmaStart == null || planned.contains('$page'))) return;
    await _prefs.setStringList(
      'wardPages-$_today',
      set.map((v) => '$v').toList(),
    );
    if (khatmaStart != null) {
      final plan = {...?_prefs.getStringList('khatmaPages'), '$page'};
      await _prefs.setStringList('khatmaPages', plan.toList());
    }
    _wardNotify();
  }

  Future<void> setDhikr(bool isMorning, bool done) =>
      setDone(isMorning ? 'morning' : 'evening', done);

  Future<void> startKhatma(int days) async {
    await _prefs.setString('khatmaStart', _today);
    await _prefs.setInt('khatmaDays', days);
    await _prefs.setStringList('khatmaPages', []);
    await setGoal((604 / days).ceil());
  }

  Future<void> countTasbeeh() async {
    await _prefs.setInt('tasbeehCount', tasbeeh + 1);
    notifyListeners();
  }

  Future<void> selectTasbeeh(int type) async {
    await _prefs.setInt('tasbeehType', type);
    await _prefs.setInt('tasbeehCount', 0);
    notifyListeners();
  }

  Future<void> resetTasbeeh() async {
    await _prefs.setInt('tasbeehCount', 0);
    notifyListeners();
  }
}
