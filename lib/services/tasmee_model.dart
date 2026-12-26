import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

/// Tarteel AI's Quran speech model (tarteel-ai/whisper-base-ar-quran, Apache
/// 2.0), exported for sherpa-onnx. Downloaded on first use, not bundled.
class TasmeeModel {
  static const _base = 'https://github.com/madi-madi/quran-kareem-models/'
      'releases/download/whisper-base-ar-quran-v1';

  static const encoder = 'whisper-base-ar-quran-encoder.int8.onnx';
  static const decoder = 'whisper-base-ar-quran-decoder.int8.onnx';
  static const tokens = 'whisper-base-ar-quran-tokens.txt';
  static const vad = 'silero_vad.onnx';

  static const files = <(String, int, String)>[
    (vad, 643854,
        '9e2449e1087496d8d4caba907f23e0bd3f78d91fa552479bb9c23ac09cbb1fd6'),
    (tokens, 816730,
        'b34b360dbb493e781e479794586d661700670d65564001f23024971d1f2fa126'),
    (encoder, 29104806,
        'b400860e75f33f6052d465deae45b80d691d43b1041388d3dd32286ecff40e85'),
    (decoder, 157214336,
        '37955b1f0c97aca836c39f1e75b8cc1cb134bf7779349855a558794b91739821'),
  ];

  static int get size => files.fold(0, (sum, f) => sum + f.$2);
  static int get megabytes => (size / 1000000).round();

  static Future<Directory> directory() async {
    final support = await getApplicationSupportDirectory();
    return Directory('${support.path}/noor_tasmee')
        .create(recursive: true);
  }

  static Future<bool> _whole(File file, int length) async =>
      await file.exists() && await file.length() == length;

  /// Files get their final name only after their contents were checked.
  static Future<bool> ready() async {
    final dir = await directory();
    for (final (name, length, _) in files) {
      if (!await _whole(File('${dir.path}/$name'), length)) return false;
    }
    return true;
  }

  /// Downloads what is missing, continuing an interrupted file where it can.
  static Future<void> download(
      void Function(double) progress, bool Function() cancelled) async {
    final dir = await directory();
    final client = http.Client();
    var done = 0;
    try {
      for (final (name, length, hash) in files) {
        final file = File('${dir.path}/$name');
        if (await _whole(file, length)) {
          done += length;
          continue;
        }
        final part = File('${file.path}.part');
        var have = await part.exists() ? await part.length() : 0;
        if (have > length) {
          await part.delete();
          have = 0;
        }
        if (have < length) {
          final request = http.Request('GET', Uri.parse('$_base/$name'));
          if (have > 0) request.headers['Range'] = 'bytes=$have-';
          final response =
              await client.send(request).timeout(const Duration(seconds: 30));
          if (response.statusCode != 200 && response.statusCode != 206) {
            throw HttpException('HTTP ${response.statusCode}');
          }
          if (response.statusCode == 200) have = 0;
          final sink = part.openWrite(
              mode: have > 0 ? FileMode.append : FileMode.write);
          try {
            await for (final bytes
                in response.stream.timeout(const Duration(seconds: 30))) {
              if (cancelled()) throw const HttpException('Cancelled');
              sink.add(bytes);
              have += bytes.length;
              progress((done + have) / size);
            }
          } finally {
            await sink.close();
          }
        }
        // A short file is kept and continued next time.
        if (await part.length() < length) {
          throw const HttpException('Incomplete');
        }
        if ((await sha256.bind(part.openRead()).first).toString() != hash) {
          await part.delete();
          throw const FormatException('Damaged model file');
        }
        await part.rename(file.path);
        done += length;
        progress(done / size);
      }
    } finally {
      client.close();
    }
  }
}
