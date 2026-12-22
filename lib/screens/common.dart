import 'package:flutter/material.dart';

import '../services/settings.dart';

/// يعرض مؤشر تحميل أو رسالة خطأ حتى تصل البيانات.
class Loader<T> extends StatelessWidget {
  const Loader({super.key, required this.future, required this.builder});

  final Future<T> future;
  final Widget Function(T data) builder;

  @override
  Widget build(BuildContext context) => FutureBuilder<T>(
    future: future,
    builder: (context, snap) {
      if (snap.hasError) {
        return const Center(child: Text('تعذر تحميل البيانات'));
      }
      final data = snap.data;
      if (data == null) {
        return const Center(child: CircularProgressIndicator());
      }
      return builder(data);
    },
  );
}

class FontSizeButton extends StatelessWidget {
  const FontSizeButton({super.key});

  @override
  Widget build(BuildContext context) => IconButton(
    icon: const Icon(Icons.format_size),
    tooltip: 'حجم الخط',
    onPressed: () => showModalBottomSheet<void>(
      context: context,
      builder: (_) => ValueListenableBuilder<double>(
        valueListenable: Settings.fontSize,
        builder: (_, size, __) => Padding(
          padding: const EdgeInsets.all(24),
          child: Slider(
            min: 18,
            max: 44,
            value: size,
            onChanged: Settings.setFontSize,
          ),
        ),
      ),
    ),
  );
}

void open(BuildContext context, Widget screen) =>
    Navigator.push(context, MaterialPageRoute<void>(builder: (_) => screen));
