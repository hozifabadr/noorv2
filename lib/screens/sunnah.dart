import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/hadith_library.dart';

class SunnahScreen extends StatelessWidget {
  const SunnahScreen({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('السُّنة')),
    body: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text('الصحيحان', style: Theme.of(context).textTheme.headlineSmall),
        const SizedBox(height: 12),
        for (final collection in HadithCollection.values)
          Card(
            child: ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              leading: const CircleAvatar(child: Icon(Icons.menu_book_outlined)),
              title: Text(collection.title, style: Theme.of(context).textTheme.titleLarge),
              subtitle: Text('${collection.count} رواية ونصًا في الطبعة الرقمية'),
              trailing: const Icon(Icons.chevron_left),
              onTap: () => Navigator.push(context, MaterialPageRoute<void>(
                builder: (_) => _CollectionScreen(collection: collection),
              )),
            ),
          ),
        const SizedBox(height: 14),
        const Text('الكتب والأبواب والأحاديث محفوظة داخل التطبيق، وتُقرأ بلا إنترنت. الأرقام وعدد الروايات بحسب الطبعة، وقد تختلف بين الطبعات.'),
        const SizedBox(height: 12),
        const Text('المصدر: open-hadith-data (الإصدار 0.1.0)، مع ذكر الطبعة في كل كتاب.'),
      ],
    ),
  );
}

class _CollectionScreen extends StatefulWidget {
  const _CollectionScreen({required this.collection});
  final HadithCollection collection;
  @override
  State<_CollectionScreen> createState() => _CollectionScreenState();
}

class _CollectionScreenState extends State<_CollectionScreen> {
  late Future<HadithLibrary> _load;
  final _controller = TextEditingController();
  Timer? _timer;
  String _query = '';

  @override
  void initState() {
    super.initState();
    _load = HadithLibrary.load(widget.collection);
  }

  @override
  void dispose() {
    _timer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  void _search(String value) {
    _timer?.cancel();
    _timer = Timer(const Duration(milliseconds: 220), () {
      if (mounted) setState(() => _query = value.trim());
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(widget.collection.title)),
    body: FutureBuilder<HadithLibrary>(
      future: _load,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Center(child: FilledButton(
            onPressed: () => setState(() => _load = HadithLibrary.load(widget.collection)),
            child: const Text('تعذرت القراءة — أعد المحاولة'),
          ));
        }
        if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
        final library = snapshot.data!;
        final results = _query.isEmpty ? <HadithRecord>[] : library.search(_query);
        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
              child: TextField(
                controller: _controller,
                onChanged: _search,
                decoration: InputDecoration(
                  hintText: 'ابحث بكلمة أو رقم حديث',
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: IconButton(
                    tooltip: 'مسح البحث',
                    onPressed: () {
                      _timer?.cancel();
                      _controller.clear();
                      setState(() => _query = '');
                    },
                    icon: const Icon(Icons.clear),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: Text(_query.isEmpty
                    ? '${library.edition} · ${library.books.length} كتابًا'
                    : '${results.length} نتيجة',
                    style: Theme.of(context).textTheme.bodySmall),
              ),
            ),
            Expanded(
              child: _query.isEmpty
                  ? ListView.builder(
                      padding: const EdgeInsets.all(12),
                      itemCount: library.books.length,
                      itemBuilder: (_, i) {
                        final book = library.books[i];
                        return Card(child: ListTile(
                          leading: CircleAvatar(child: Text('${book.id}')),
                          title: Text(book.title),
                          subtitle: Text('${book.chapters.length} بابًا · ${book.count} نصًا'),
                          trailing: const Icon(Icons.chevron_left),
                          onTap: () => Navigator.push(context, MaterialPageRoute<void>(
                            builder: (_) => _BookScreen(book: book, collection: widget.collection),
                          )),
                        ));
                      },
                    )
                  : results.isEmpty
                      ? const Center(child: Text('لم يتم العثور على نتائج. جرّب كلمة أخرى.'))
                      : ListView.builder(
                          padding: const EdgeInsets.all(12),
                          itemCount: results.length,
                          itemBuilder: (_, i) => _ResultTile(record: results[i], collection: widget.collection),
                        ),
            ),
          ],
        );
      },
    ),
  );
}

class _BookScreen extends StatelessWidget {
  const _BookScreen({required this.book, required this.collection});
  final HadithBook book;
  final HadithCollection collection;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(book.title)),
    body: ListView.builder(
      padding: const EdgeInsets.all(12),
      itemCount: book.chapters.length,
      itemBuilder: (_, i) {
        final chapter = book.chapters[i];
        return Card(child: ListTile(
          title: Text(chapter.title),
          subtitle: Text('${chapter.hadiths.length} نصًا'),
          trailing: const Icon(Icons.chevron_left),
          onTap: () => Navigator.push(context, MaterialPageRoute<void>(
            builder: (_) => _ChapterScreen(chapter: chapter, collection: collection),
          )),
        ));
      },
    ),
  );
}

class _ChapterScreen extends StatelessWidget {
  const _ChapterScreen({required this.chapter, required this.collection});
  final HadithChapter chapter;
  final HadithCollection collection;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(chapter.title, maxLines: 1, overflow: TextOverflow.ellipsis)),
    body: ListView.builder(
      padding: const EdgeInsets.all(12),
      itemCount: chapter.hadiths.length,
      itemBuilder: (_, i) => _HadithCard(record: chapter.hadiths[i], collection: collection),
    ),
  );
}

class _ResultTile extends StatelessWidget {
  const _ResultTile({required this.record, required this.collection});
  final HadithRecord record;
  final HadithCollection collection;
  @override
  Widget build(BuildContext context) => Card(child: ListTile(
    title: Text(record.text, maxLines: 3, overflow: TextOverflow.ellipsis),
    subtitle: Text('${record.book}\n${record.reference}'),
    trailing: const Icon(Icons.chevron_left),
    onTap: () => Navigator.push(context, MaterialPageRoute<void>(
      builder: (_) => Scaffold(
        appBar: AppBar(title: Text(collection.title)),
        body: ListView(padding: const EdgeInsets.all(12), children: [
          Text(record.book, style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 6),
          Text(record.chapter),
          const SizedBox(height: 12),
          _HadithCard(record: record, collection: collection),
        ]),
      ),
    )),
  ));
}

class _HadithCard extends StatelessWidget {
  const _HadithCard({required this.record, required this.collection});
  final HadithRecord record;
  final HadithCollection collection;
  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(child: Text(record.reference, style: TextStyle(color: Theme.of(context).colorScheme.primary, fontWeight: FontWeight.bold))),
          IconButton(
            tooltip: 'نسخ الحديث مع المصدر',
            icon: const Icon(Icons.copy_outlined),
            onPressed: () async {
              await Clipboard.setData(ClipboardData(
                text: '${record.text}\n\n${collection.title}، ${record.book}، ${record.chapter}، ${record.reference}',
              ));
              if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('تم نسخ الحديث مع مصدره')),
              );
            },
          ),
        ]),
        // The compilation's introduction contains methodological material and
        // is not all Prophetic hadith; preserve the title and never grade it.
        if (record.book == 'مقدمة') const Text('من مقدمة صحيح مسلم'),
        const Divider(),
        SelectableText(record.text, style: const TextStyle(fontSize: 19, height: 1.9)),
      ]),
    ),
  );
}
