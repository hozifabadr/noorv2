import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'package:sherpa_onnx/sherpa_onnx.dart' as sherpa;

import 'speech_segments.dart';
import 'tasmee_model.dart';

/// Words heard in a phrase. [isFinal] is false while it is still being said.
typedef Heard = ({String text, bool isFinal});

/// Runs the speech model off the UI thread.
class TasmeeEngine {
  TasmeeEngine._(this._onHeard);
  final void Function(Heard) _onHeard;
  final _inbox = ReceivePort();
  final _ready = Completer<void>();
  SendPort? _worker;
  Completer<void>? _flushing;
  int _epoch = 0;

  static Future<TasmeeEngine> start(void Function(Heard) onHeard) async {
    final engine = TasmeeEngine._(onHeard);
    final dir = (await TasmeeModel.directory()).path;
    engine._inbox.listen(engine._receive);
    try {
      await Isolate.spawn(_run, (engine._inbox.sendPort, dir),
          onError: engine._inbox.sendPort, onExit: engine._inbox.sendPort);
      await engine._ready.future.timeout(const Duration(seconds: 60));
    } catch (_) {
      engine.dispose();
      rethrow;
    }
    return engine;
  }

  void _receive(Object? message) {
    if (message is SendPort) {
      _worker = message;
    } else if (message == 'ready') {
      _ready.complete();
    } else if (message case (int epoch, String text, bool isFinal)) {
      // Words from before a reset are stale.
      if (epoch == _epoch) _onHeard((text: text, isFinal: isFinal));
    } else if (message == 'flushed') {
      _flushing?.complete();
      _flushing = null;
    } else {
      // The worker failed or ended.
      if (!_ready.isCompleted) {
        _ready.completeError(StateError('تعذر تشغيل موديل التسميع'));
      }
      _flushing?.complete();
      _flushing = null;
    }
  }

  void feed(Uint8List pcm) => _worker?.send(pcm);

  /// Drops what was not yet recognized.
  void reset() => _worker?.send(++_epoch);

  /// Recognizes the last phrase after the microphone stopped.
  Future<void> flush() {
    if (_worker == null) return Future.value();
    final flushing = _flushing ??= Completer<void>();
    _worker!.send('flush');
    return flushing.future
        .timeout(const Duration(seconds: 20), onTimeout: () {});
  }

  void dispose() {
    _worker?.send('close');
    _worker = null;
    _inbox.close();
  }

  static void _run((SendPort, String) start) {
    final (out, dir) = start;
    sherpa.initBindings();
    final recognizer = sherpa.OfflineRecognizer(sherpa.OfflineRecognizerConfig(
      model: sherpa.OfflineModelConfig(
        whisper: sherpa.OfflineWhisperModelConfig(
          encoder: '$dir/${TasmeeModel.encoder}',
          decoder: '$dir/${TasmeeModel.decoder}',
          language: 'ar',
          task: 'transcribe',
        ),
        tokens: '$dir/${TasmeeModel.tokens}',
        modelType: 'whisper',
        numThreads: min(4, max(1, Platform.numberOfProcessors ~/ 2)),
        debug: false,
      ),
    ));
    final vad = sherpa.VoiceActivityDetector(
      config: sherpa.VadModelConfig(
        sileroVad: sherpa.SileroVadModelConfig(
          model: '$dir/${TasmeeModel.vad}',
          minSilenceDuration: 0.5,
          minSpeechDuration: 0.1,
          maxSpeechDuration: 30,
        ),
        numThreads: 1,
        debug: false,
      ),
      bufferSizeInSeconds: 30,
    );
    final segments = SpeechSegments();
    final inbox = ReceivePort();
    var epoch = 0;

    void recognize(Float32List samples, bool isFinal) {
      final stream = recognizer.createStream();
      // The default limit cuts off fully vowelled Quran text.
      stream.setOption(key: 'max_tokens_per_second', value: '20');
      stream.acceptWaveform(samples: samples, sampleRate: SpeechSegments.rate);
      recognizer.decode(stream);
      final text = recognizer.getResult(stream).text.trim();
      stream.free();
      out.send((epoch, text, isFinal));
    }

    // Shows words while a long ayah is still being recited.
    final partial = Timer.periodic(const Duration(milliseconds: 500), (_) {
      if (segments.speaking && segments.fresh >= SpeechSegments.rate * 3 ~/ 2) {
        recognize(segments.snapshot(), false);
      }
    });

    inbox.listen((message) {
      if (message is Uint8List) {
        final audio = pcmSamples(message);
        for (var at = 0; at < audio.length; at += 512) {
          final window =
              Float32List.sublistView(audio, at, min(at + 512, audio.length));
          vad.acceptWaveform(window);
          final phrases = segments.add(window, voice: vad.isDetected());
          // Only the detector's yes or no is used, not its own segments.
          while (!vad.isEmpty()) {
            vad.pop();
          }
          for (final phrase in phrases) {
            recognize(phrase, true);
          }
        }
      } else if (message is int) {
        epoch = message;
        segments.clear();
        vad.reset();
      } else if (message == 'flush') {
        final phrase = segments.take();
        if (phrase != null) recognize(phrase, true);
        vad.reset();
        out.send('flushed');
      } else {
        partial.cancel();
        inbox.close();
        vad.free();
        recognizer.free();
      }
    });
    out.send(inbox.sendPort);
    out.send('ready');
  }
}
