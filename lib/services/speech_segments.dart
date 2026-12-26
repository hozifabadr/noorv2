import 'dart:math';
import 'dart:typed_data';

/// Collects microphone samples (16 kHz) and cuts them into phrases at pauses.
///
/// The voice detector alone may miss a long vowel or end a word at a doubled
/// letter, so a pause is judged by loudness compared with the phrase itself.
/// The detector only says when speech starts, and ends a phrase in a noisy
/// room where the loudness never drops.
class SpeechSegments {
  static const rate = 16000;
  static const _frame = rate ~/ 10;
  static const _longest = 180; // frames
  static const _earliestCut = 80;
  static const _pause = 7;
  static const _noVoice = 15;
  static const _lead = 6;

  final _frames = <Float32List>[];
  final _levels = <double>[];
  final _voices = <bool>[];
  final _partial = <double>[];
  bool _voiceInFrame = false;
  double _peak = 0; // of this phrase
  double _loudest = 0; // of this session

  bool speaking = false;

  /// Samples added since the last [snapshot].
  int fresh = 0;

  /// Adds audio, with whether a voice is heard in it. Returns the phrases that
  /// this audio finished.
  List<Float32List> add(Float32List audio, {required bool voice}) {
    final done = <Float32List>[];
    for (final sample in audio) {
      _partial.add(sample);
      _voiceInFrame |= voice;
      if (_partial.length < _frame) continue;
      final phrase = _addFrame(Float32List.fromList(_partial), _voiceInFrame);
      if (phrase != null) done.add(phrase);
      _partial.clear();
      _voiceInFrame = false;
    }
    return done;
  }

  Float32List? _addFrame(Float32List frame, bool voice) {
    var energy = 0.0;
    for (final s in frame) {
      energy += s * s;
    }
    final level = sqrt(energy / frame.length);
    _frames.add(frame);
    _levels.add(level);
    _voices.add(voice);
    fresh += frame.length;
    if (!speaking) {
      // Breaths and echoes are far quieter than the recitation.
      if (voice && level > max(0.005, _loudest * 0.15)) {
        speaking = true;
        _peak = level;
      } else if (_frames.length > _lead) {
        // Keep a little before, so the first letter is not clipped.
        _drop(1);
      }
      return null;
    }
    _peak = max(_peak, level);
    _loudest = max(_loudest, level);
    final quiet = _levels.length >= _pause &&
        _levels.skip(_levels.length - _pause).every((l) => l < _peak * 0.12);
    final unvoiced = _voices.length >= _noVoice &&
        !_voices.skip(_voices.length - _noVoice).contains(true);
    if (quiet || unvoiced) return take();
    if (_frames.length < _longest) return null;
    var cut = _earliestCut;
    for (var i = _earliestCut; i < _frames.length; i++) {
      if (_levels[i] < _levels[cut]) cut = i;
    }
    final phrase = _join(cut + 1);
    _drop(cut + 1);
    return phrase;
  }

  Float32List _join(int count) {
    final joined = Float32List(count * _frame);
    for (var i = 0; i < count; i++) {
      joined.setAll(i * _frame, _frames[i]);
    }
    return joined;
  }

  void _drop(int count) {
    _frames.removeRange(0, count);
    _levels.removeRange(0, count);
    _voices.removeRange(0, count);
  }

  /// The unfinished phrase so far.
  Float32List snapshot() {
    fresh = 0;
    return _join(_frames.length);
  }

  /// Ends the phrase now. Null when nothing was said.
  Float32List? take() {
    final phrase = speaking ? _join(_frames.length) : null;
    clear();
    return phrase;
  }

  void clear() {
    _frames.clear();
    _levels.clear();
    _voices.clear();
    _partial.clear();
    _voiceInFrame = false;
    _peak = 0;
    speaking = false;
    fresh = 0;
  }
}

/// Little-endian 16-bit PCM to samples between -1 and 1.
Float32List pcmSamples(Uint8List bytes) {
  final data = ByteData.sublistView(bytes);
  return Float32List.fromList([
    for (var i = 0; i + 1 < bytes.length; i += 2)
      data.getInt16(i, Endian.little) / 32768,
  ]);
}
