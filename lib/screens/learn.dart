import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/repository.dart';
import '../services/settings.dart';
import 'common.dart';

class LearnScreen extends StatelessWidget {
  const LearnScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('تعلّم دينك')),
      body: Loader<List<Sheikh>>(
        future: Repository.sheikhs,
        builder: (sheikhs) => ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
          children: [
            for (final sheikh in sheikhs)
              Card(
                child: ListTile(
                  leading: const CircleAvatar(
                    child: Icon(Icons.school_outlined),
                  ),
                  title: Text('الشيخ ${sheikh.name}'),
                  subtitle: Text('${sheikh.lessons.length} درس أو سلسلة'),
                  trailing: const Icon(Icons.arrow_forward_ios, size: 16),
                  onTap: () => open(context, SheikhScreen(sheikh: sheikh)),
                ),
              ),
            Card(
              child: ListTile(
                leading: const CircleAvatar(child: Icon(Icons.menu_book_outlined)),
                title: const Text('الفقه'),
                subtitle: const Text('شرح أخصر المختصرات'),
                trailing: const Icon(Icons.arrow_forward_ios, size: 16),
                onTap: () => open(context, const FiqhScreen()),
              ),
            ),
            const Divider(height: 30),
            ListTile(
              leading: const Icon(Icons.menu_book_outlined),
              title: const Text('الدروس المكتوبة'),
              onTap: () => open(context, const WrittenLessonsScreen()),
            ),
            ListTile(
              leading: const Icon(Icons.book_outlined),
              title: const Text('الأربعون النووية'),
              onTap: () => open(context, const HadithScreen()),
            ),
            ListTile(
              leading: const Icon(Icons.play_circle_outline),
              title: const Text('فيديوهات عامة'),
              onTap: () => open(context, const VideosScreen()),
            ),
            const AboutListTile(
              icon: Icon(Icons.info_outline),
              applicationName: 'نور',
              aboutBoxChildren: [
                Text(
                  'صدقة جارية، نسألكم الدعاء.\n\n'
                  'المصحف: النسخة الرقمية لمصحف المدينة النبوية (حفص)، مجمع الملك فهد لطباعة المصحف الشريف، طبعة ١٤٤١هـ.\n'
                  'فهرس الصفحات والأجزاء: Tanzil (CC BY).\n'
                  'التفسير الميسر: مجمع الملك فهد عبر AlQuran.cloud (ar.muyassar).\n'
                  'أذان المدينة: عصام بخاري، Assabile.\n'
                  'نص القرآن: QuranEnc عبر quran-json (CC BY 4.0).\n'
                  'أذكار الصباح والمساء: Seen Arabic (MIT).\n'
                  'باقي الأذكار: حصن المسلم، ملف Adhkar-json.\n'
                  'الأربعين النووية: nawawi-40-hadith-data (CC BY 4.0).\n'
                  'التلاوات: MP3 Quran وWay2Quran.\n'
                  'خطا Amiri Quran وNoto Sans Arabic (OFL).',
                ),
              ],
              child: Text('عن التطبيق'),
            ),
          ],
        ),
      ),
    );
  }
}

class SheikhScreen extends StatelessWidget {
  const SheikhScreen({super.key, required this.sheikh});
  final Sheikh sheikh;

  @override
  Widget build(BuildContext context) {
    final lessons = sheikh.lessons
        .where((l) => l.url.trim().isNotEmpty)
        .toList();
    return Scaffold(
      appBar: AppBar(title: Text('الشيخ ${sheikh.name}')),
      body: lessons.isEmpty
          ? const Center(child: Text('ستُضاف روابط الدروس قريبًا إن شاء الله'))
          : ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: lessons.length,
              itemBuilder: (context, i) => Card(child: ListTile(
                leading: const Icon(Icons.play_circle_outline),
                title: Text(lessons[i].title),
                trailing: const Icon(Icons.open_in_new, size: 18),
                onTap: () => _openLesson(context, lessons[i].url),
              )),
            ),
    );
  }
}

Future<void> _openLesson(BuildContext context, String url) async {
  final uri = Uri.tryParse(url.trim());
  var ok = false;
  if (uri != null && uri.scheme == 'https' && uri.host.isNotEmpty) {
    try {
      ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      ok = false;
    }
  }
  if (!ok && context.mounted) {
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('تعذر فتح الرابط')));
  }
}

class WrittenLessonsScreen extends StatelessWidget {
  const WrittenLessonsScreen({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('الدروس المكتوبة')),
    body: Loader<List<Section>>(
      future: Repository.learn,
      builder: (sections) => ListView(
        children: [
          for (final s in sections)
            ExpansionTile(
              title: Text(s.title),
              children: [
                for (final l in s.lessons)
                  ListTile(
                    title: Text(l.title),
                    onTap: () =>
                        open(context, TextScreen(title: l.title, body: l.body)),
                  ),
              ],
            ),
        ],
      ),
    ),
  );
}

class TextScreen extends StatelessWidget {
  const TextScreen({super.key, required this.title, required this.body});

  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(title), actions: const [FontSizeButton()]),
      body: ValueListenableBuilder<double>(
        valueListenable: Settings.fontSize,
        builder: (_, size, __) => SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: SelectableText(
            body,
            style: TextStyle(fontSize: size - 6, height: 1.9),
          ),
        ),
      ),
    );
  }
}

class HadithScreen extends StatelessWidget {
  const HadithScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('الأربعين النووية')),
      body: Loader<List<String>>(
        future: Repository.nawawi,
        builder: (list) => ListView.builder(
          itemCount: list.length,
          itemBuilder: (context, i) => ListTile(
            leading: CircleAvatar(child: Text('${i + 1}')),
            title: Text(list[i], maxLines: 2, overflow: TextOverflow.ellipsis),
            onTap: () => open(
              context,
              TextScreen(title: 'الحديث ${i + 1}', body: list[i]),
            ),
          ),
        ),
      ),
    );
  }
}

class VideosScreen extends StatelessWidget {
  const VideosScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('الفيديوهات')),
      body: Loader<List<Video>>(
        future: Repository.videos,
        builder: (videos) => videos.isEmpty
            ? const Center(child: Text('قريبًا إن شاء الله'))
            : ListView(
                children: [
                  for (final v in videos)
                    ListTile(
                      leading: const Icon(Icons.playlist_play),
                      title: Text(v.title),
                      subtitle: Text(v.section),
                      onTap: () => _openLesson(context, v.url),
                    ),
                ],
              ),
      ),
    );
  }
}

class FiqhScreen extends StatelessWidget {
  const FiqhScreen({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('الفقه')),
    body: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(child: ListTile(
          leading: const Icon(Icons.play_circle_outline),
          title: const Text('شرح أخصر المختصرات'),
          subtitle: const Text('الشيخ علاء حامد'),
          trailing: const Icon(Icons.open_in_new, size: 18),
          onTap: () => _openLesson(context,
            'https://youtube.com/playlist?list=PLmMs1l4JDBTBWx9aGJu0BGBAy6ojjjj8w&si=DP_LyubLSFHzLxtR'),
        )),
      ],
    ),
  );
}
