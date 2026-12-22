import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

class DailyStore extends ChangeNotifier {
  DailyStore._();
  static final instance = DailyStore._();
  late SharedPreferences _prefs;

  Future<void> init() async {
    _prefs = await SharedPreferences.getInstance();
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
    notifyListeners();
  }

  Future<void> markPage(int page) async {
    if (page < 1 || page > 604) return;
    final set = pages..add(page);
    await _prefs.setStringList(
      'wardPages-$_today',
      set.map((v) => '$v').toList(),
    );
    if (khatmaStart != null) {
      final plan = {...?_prefs.getStringList('khatmaPages'), '$page'};
      await _prefs.setStringList('khatmaPages', plan.toList());
    }
    notifyListeners();
  }

  Future<void> setDhikr(bool isMorning, bool done) async {
    await _prefs.setBool(
      'ward${isMorning ? 'Morning' : 'Evening'}-$_today',
      done,
    );
    notifyListeners();
  }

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
