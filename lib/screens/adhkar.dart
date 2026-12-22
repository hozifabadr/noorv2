import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/repository.dart';
import '../services/settings.dart';
import '../services/daily_store.dart';
import 'common.dart';

class AdhkarScreen extends StatelessWidget {
  const AdhkarScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('الأذكار')),
      body: Loader<List<DhikrCategory>>(
        future: Repository.adhkar,
        builder: (cats) => ListView.builder(
          padding: const EdgeInsets.all(16),
          itemCount: cats.length,
          itemBuilder: (context, i) => Card(child: ListTile(
            leading: const CircleAvatar(child: Icon(Icons.favorite_border)),
            title: Text(cats[i].title),
            subtitle: Text('${cats[i].items.length} ذكر'),
            trailing: const Icon(Icons.arrow_forward_ios, size: 14),
            onTap: () => open(context, DhikrScreen(category: cats[i])),
          )),
        ),
      ),
    );
  }
}

class DhikrScreen extends StatefulWidget {
  const DhikrScreen({super.key, required this.category});

  final DhikrCategory category;

  @override
  State<DhikrScreen> createState() => _DhikrScreenState();
}

class _DhikrScreenState extends State<DhikrScreen> {
  late final List<int> _left = [for (final d in widget.category.items) d.count];

  @override
  Widget build(BuildContext context) {
    final items = widget.category.items;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.category.title),
        actions: const [FontSizeButton()],
      ),
      body: ValueListenableBuilder<double>(
        valueListenable: Settings.fontSize,
        builder: (context, size, _) => ListView.builder(
          padding: const EdgeInsets.all(12),
          itemCount: items.length,
          itemBuilder: (context, i) {
            final d = items[i];
            final done = _left[i] == 0;
            return Card(
              color: done
                  ? Theme.of(context).colorScheme.secondaryContainer
                  : null,
              child: InkWell(
                onTap: done
                    ? null
                    : () {
                        HapticFeedback.lightImpact();
                        setState(() => _left[i]--);
                        if (_left.every((v) => v == 0)) {
                          if (widget.category.title == 'أذكار الصباح') {
                            DailyStore.instance.setDhikr(true, true);
                          } else if (widget.category.title == 'أذكار المساء') {
                            DailyStore.instance.setDhikr(false, true);
                          }
                        }
                      },
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    children: [
                      Text(
                        d.text,
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: size - 4, height: 1.9),
                      ),
                      if (d.note.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Text(d.note, textAlign: TextAlign.center),
                      ],
                      if (d.source.isNotEmpty)
                        ExpansionTile(
                          title: const Text('المصدر'),
                          children: [Text(d.source)],
                        ),
                      const SizedBox(height: 8),
                      Chip(label: Text(done ? 'تم' : 'المتبقي: ${_left[i]}')),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
