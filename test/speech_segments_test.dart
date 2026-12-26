import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:noor/services/speech_segments.dart';

Float32List audio(double seconds, [double level = 0.5]) =>
    Float32List((seconds * SpeechSegments.rate).round())
      ..fillRange(0, (seconds * SpeechSegments.rate).round(), level);

void main() {
  test('الوقفة تنهي العبارة، والصمت قبلها لا يتراكم', () {
    final segments = SpeechSegments();
    expect(segments.add(audio(5, 0), voice: false), isEmpty);
    expect(segments.add(audio(2), voice: true), isEmpty);
    final phrases = segments.add(audio(1, 0), voice: true);
    expect(phrases.single.length, (3.3 * 16000).round());
    expect(segments.take(), isNull);
  });

  test('سكتة قصيرة داخل الكلمة لا تقطعها', () {
    final segments = SpeechSegments();
    expect(segments.add(audio(2), voice: true), isEmpty);
    expect(segments.add(audio(0.4, 0), voice: false), isEmpty);
    expect(segments.add(audio(1), voice: true), isEmpty);
  });

  test('النفس الطويل يُقطع عند أهدأ موضع', () {
    final segments = SpeechSegments();
    expect(segments.add(audio(12), voice: true), isEmpty);
    expect(segments.add(audio(0.3, 0), voice: true), isEmpty);
    final phrase = segments.add(audio(6), voice: true).single;
    expect(phrase.length, inInclusiveRange(12 * 16000, (12.3 * 16000).round()));
    expect(segments.take()!.length, (18.3 * 16000).round() - phrase.length);
  });

  test('تحويل صوت الميكروفون إلى عينات', () {
    final samples = pcmSamples(Uint8List.fromList([0, 0, 0, 0x80, 0, 0x40]));
    expect(samples, [0, -1, 0.5]);
  });
}
