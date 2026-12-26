import 'package:flutter_test/flutter_test.dart';
import 'package:noor/services/recitation.dart';

void main() {
  Recitation start(String ayah) => Recitation(ayah.split(' '));
  const fatiha = 'ٱلۡحَمۡدُ لِلَّهِ رَبِّ ٱلۡعَٰلَمِينَ';

  test('الرسم العثماني يطابق الإملاء الذي يكتبه التعرف على الصوت', () {
    const pairs = {
      'ٱلسَّمَٰوَٰتِ': 'السماوات',
      'ٱلصَّلَوٰةَ': 'الصلاة',
      'ءَاتَىٰهُمُ': 'آتاهم',
      'إِبۡرَٰهِـۧمَ': 'إبراهيم',
      'مَٰلِكِ': 'مالك',
    };
    pairs.forEach((written, said) {
      expect(recitationKey(written), recitationKey(said), reason: written);
    });
    final r = start('يَـٰٓأَيُّهَا ٱلنَّاسُ')..hear('يا ايها الناس');
    expect(r.done, isTrue);
    expect(r.mistakes, 0);
  });

  test('القراءة الصحيحة تكشف الكلمات بلا أخطاء', () {
    final r = start(fatiha)..hear('بسم الله الرحمن الرحيم الحمد لله');
    expect(r.next, 2);
    r.hear('لله رب العالمين');
    expect(r.done, isTrue);
    expect(r.mistakes, 0);
  });

  test('الحروف المقطعة فقط تُكشف وحدها', () {
    expect(start('الٓمٓ').done, isTrue);
    expect(start('أَلَمۡ تَرَ').next, 0);
  });

  test('الكلمة الخاطئة والمتروكة تُحسب', () {
    final wrong = start(fatiha)..hear('الحمد لله مالك العالمين');
    expect(wrong.states[2], WordState.wrong);
    expect(wrong.done, isTrue);
    final skipped = start(fatiha)..hear('الحمد رب العالمين');
    expect(skipped.states[1], WordState.skipped);
    expect(skipped.mistakes, 1);
  });
}
