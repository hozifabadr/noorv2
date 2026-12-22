import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noor/screens/devotional.dart';
import 'package:noor/services/adhan.dart';
import 'package:noor/services/downloads.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('أصوات الأذان التسعة موجودة فعليًا', () async {
    await AdhanVoice.init();
    expect(AdhanVoice.installedVoices.length, 8);
    for (final voice in [...AdhanVoice.voices, AdhanVoice.fajr]) {
      expect(voice.installed, isTrue);
      expect((await rootBundle.load(voice.mp3)).lengthInBytes, greaterThan(10000));
      expect((await rootBundle.load('assets/audio/${voice.caf}')).lengthInBytes, greaterThan(10000));
    }
  });

  test('فهرس الابتهالات والمدائح من مصادر مختلفة', () async {
    final catalog = await DevotionalCatalog.data;
    expect(catalog.length, 24);
    expect(catalog.map((t) => t.artist).toSet(), containsAll([
      'سيد النقشبندي', 'محمد عمران', 'نصر الدين طوبار', 'طه الفشني',
    ]));
    expect(catalog.map((t) => t.category).toSet(), containsAll(['ابتهال', 'مديح']));
    expect(catalog.map((t) => t.uri).toSet().length, catalog.length);
    expect(catalog.every((t) => t.uri.scheme == 'https'), isTrue);
    for (final track in catalog) {
      final data = await rootBundle.load(track.asset);
      expect(data.lengthInBytes, greaterThan(10000));
    }
  });

  test('مفاتيح التحميل ثابتة وتفرق بين نُسخ التلاوة', () {
    final a = Uri.parse('https://example.com/reciter1/001.mp3');
    final b = Uri.parse('https://example.com/reciter2/001.mp3');
    expect(QuranDownloads.keyFor(a), hasLength(64));
    expect(QuranDownloads.keyFor(a), QuranDownloads.keyFor(Uri.parse(a.toString())));
    expect(QuranDownloads.keyFor(a), isNot(QuranDownloads.keyFor(b)));
  });
}
