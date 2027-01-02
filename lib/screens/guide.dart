import 'package:flutter/material.dart';

import '../services/settings.dart';
import 'common.dart';
import 'daily.dart';

/// What every part of the app holds, and how to turn the reminders on.
class GuideScreen extends StatelessWidget {
  const GuideScreen({super.key});

  static const _sections = <(IconData, String, List<String>)>[
    (Icons.notifications_outlined, 'الإشعارات ومواعيدها', [
      'كلها مفعّلة من البداية، ولكل منها موعد تقدر تغيّره أو تطفئه.',
      'الأذان: اختر صوت المؤذن، وأذان الفجر له تسجيل خاص.',
      'إقامة الصلاة: بعد الأذان بـ5 دقائق، وتقدر تغيّرها حتى 30 دقيقة.',
      'أذكار الصباح 7:00، والمساء 17:00، والنوم 22:00.',
      'ورد القراءة 9:00، ثم عند العصر إن لم تكمله، وبعد ساعتين إن توقفت في منتصفه.',
      'ورد السماع 21:00.',
      'الصلاة على النبي ﷺ كل 60 دقيقة، وتتوقف من الأذان إلى نصف ساعة بعده.',
      'آية الصلاة على النبي ﷺ خمس مرات: 10:00، وبعد كل صلاة من الظهر إلى العشاء بـ25 دقيقة، أو في الوقت الذي تختاره لكل مرة.',
      'الجمعة 9:00، والصيام 20:00 من اليوم السابق.',
      'في الصامت أو الهزاز أو أثناء المكالمة لا يصدر صوت للأذان والإقامة والتذكيرات المسجلة.',
      'لإيقاف الصوت: اضغط خفض صوت الهاتف، أو زر الإيقاف في الإشعار.',
      'الأذان والإقامة يحتاجان موقعك، ويُحمَّل صوت الإقامة من الإنترنت مرة واحدة.',
    ]),
    (Icons.today_outlined, 'يومي', [
      'التاريخ الهجري ومواقيت الصلاة بعد تحديد موقعك.',
      'الورد اليومي: اختر مقدار القرآن والأذكار، وتابع ما بقي، وابدأ خطة ختمة.',
      'ورد السماع: اختر أرباعًا أو أجزاء، ويُحسب تلقائيًا وأنت تسمع القرآن في التطبيق.',
      'السبحة الإلكترونية واتجاه القبلة.',
      'آية اليوم وحديث اليوم.',
    ]),
    (Icons.menu_book_outlined, 'المصحف', [
      'مصحف التجويد الملوّن أو مصحف المدينة.',
      'كبّر الصفحة، وقلّبها وهي مكبّرة بالأسهم أسفل الشاشة.',
      'اضغط على أي آية للاستماع أو التفسير.',
      'في الاستماع: من آية لآية، والتكرار، وسرعة التلاوة، واختيار القارئ.',
      'فهرس السور والأجزاء، والبحث في الآيات، وعلامة القراءة.',
    ]),
    (Icons.mosque_outlined, 'الصلاة', [
      'شروط الصلاة وأركانها وواجباتها.',
      'الصلوات الخمس وسننها، وفضل الصلاة، والصلوات الخاصة.',
    ]),
    (Icons.headphones_outlined, 'استماع', [
      'القرآن بالسور أو بالأجزاء والأرباع.',
      'الابتهالات والمدائح.',
      'قوائم التشغيل والتحميلات.',
      'ما تسمعه من القرآن يُحسب في ورد السماع.',
      'يحتاج الإنترنت، وما تحمّله تسمعه بدونه.',
    ]),
    (Icons.auto_stories_outlined, 'السُّنة', [
      'صحيح البخاري وصحيح مسلم بدون إنترنت.',
      'البحث بكلمة أو رقم، ونسخ الحديث مع مصدره.',
    ]),
    (Icons.favorite_border, 'الأذكار', [
      'أذكار الصباح والمساء والنوم وغيرها، مع عدّاد لكل ذكر.',
      'البحث عن ذكر أو قسم.',
    ]),
    (Icons.school_outlined, 'تعلّم', [
      'دروس المشايخ، والفقه، والدروس المكتوبة، والأربعون النووية.',
    ]),
  ];

  static const _steps = [
    'الإشعارات كلها مفعّلة من البداية، فقط وافق على الإذن عند فتح التطبيق.',
    'لو ظهر زر «تفعيل المنبهات في الموعد المحدد» اضغط عليه.',
    'حدّد موقعك من الإعدادات ← الموقع ومواقيت الصلاة، لحساب مواعيد الصلاة.',
    'ادخل كل قسم لتغيّر المواعيد أو تطفئ ما لا تريده: الأذان والإقامة، الأذكار، الصلاة على النبي ﷺ، ورد القراءة والسماع، الصيام ويوم الجمعة.',
    'من إعدادات الهاتف اجعل بطارية «نور» غير مقيّدة (Unrestricted).',
    'ارفع صوت الوسائط (الميديا) حتى تسمع التذكير.',
    'افتح التطبيق ولو مرة كل أسبوعين لتتجدد المواعيد.',
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('دليل التطبيق')),
      body: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('طريقة تفعيل الإشعارات',
                      style: theme.textTheme.titleLarge),
                  const SizedBox(height: 8),
                  for (var i = 0; i < _steps.length; i++)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Text('${i + 1}. ${_steps[i]}',
                          style: const TextStyle(height: 1.7)),
                    ),
                  const SizedBox(height: 8),
                  FilledButton.icon(
                    onPressed: () => open(context, const ReminderScreen()),
                    icon: const Icon(Icons.notifications_outlined),
                    label: const Text('افتح الإشعارات'),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => open(context,
                        const ReminderScreen(section: NotifySection.location)),
                    icon: const Icon(Icons.location_on_outlined),
                    label: const Text('حدّد موقعك'),
                  ),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(8),
            child: Text('أقسام التطبيق', style: theme.textTheme.titleLarge),
          ),
          for (final (icon, title, lines) in _sections)
            Card(
              child: ExpansionTile(
                leading: Icon(icon),
                title: Text(title),
                childrenPadding:
                    const EdgeInsets.fromLTRB(16, 0, 16, 16),
                expandedCrossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final line in lines)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 3),
                      child: Text('• $line',
                          style: const TextStyle(height: 1.7)),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// The button of the guide. Until the guide has been opened once, the screen
/// darkens around it when the app starts.
class GuideButton extends StatefulWidget {
  const GuideButton({super.key});

  @override
  State<GuideButton> createState() => _GuideButtonState();
}

class _GuideButtonState extends State<GuideButton> {
  final _key = GlobalKey();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _highlight());
  }

  Future<void> _openGuide() async {
    await Settings.setGuideSeen();
    if (mounted) open(context, const GuideScreen());
  }

  Future<void> _highlight() async {
    if (!mounted || Settings.guideSeen) return;
    // Wait for the fade from the splash screen.
    await Future<void>.delayed(const Duration(milliseconds: 400));
    final box = _key.currentContext?.findRenderObject();
    if (!mounted || box is! RenderBox || !box.hasSize) return;
    if (ModalRoute.of(context)?.isCurrent != true) return;
    final hole =
        (box.localToGlobal(Offset.zero) & box.size).inflate(4);
    final pressed = await showGeneralDialog<bool>(
      context: context,
      barrierColor: Colors.transparent,
      transitionDuration: const Duration(milliseconds: 250),
      transitionBuilder: (_, animation, __, child) =>
          FadeTransition(opacity: animation, child: child),
      pageBuilder: (dialog, _, __) => _Spotlight(hole: hole),
    );
    if (pressed == true) await _openGuide();
  }

  @override
  Widget build(BuildContext context) => Card(
        key: _key,
        margin: const EdgeInsets.only(bottom: 12),
        color: Theme.of(context).colorScheme.secondaryContainer,
        child: ListTile(
          leading: const Icon(Icons.explore),
          title: const Text('دليل التطبيق'),
          subtitle: const Text('كل الأقسام وطريقة تفعيل الإشعارات'),
          trailing: const Icon(Icons.arrow_forward_ios, size: 16),
          onTap: _openGuide,
        ),
      );
}

class _Spotlight extends StatelessWidget {
  const _Spotlight({required this.hole});
  final Rect hole;

  @override
  Widget build(BuildContext context) {
    const gold = Color(0xFFF7E3A5);
    final size = MediaQuery.sizeOf(context);
    return Material(
      type: MaterialType.transparency,
      child: Stack(children: [
        Positioned.fill(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => Navigator.pop(context, false),
            child: CustomPaint(painter: _HolePainter(hole, gold)),
          ),
        ),
        // A tap on the lit button opens the guide.
        Positioned.fromRect(
          rect: hole,
          child: Semantics(
            button: true,
            label: 'دليل التطبيق',
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => Navigator.pop(context, true),
            ),
          ),
        ),
        Positioned(
          top: hole.bottom + 8,
          left: 24,
          right: 24,
          height: (size.height - hole.bottom - 24).clamp(0.0, size.height),
          child: SingleChildScrollView(
            child: Column(children: [
              const Icon(Icons.arrow_upward, color: gold, size: 36),
              const Text(
                'ابدأ من هنا\nاعرف كل ما في «نور» وفعّل الإشعارات حتى لا يفوتك الأذان والأذكار.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.white, fontSize: 19, height: 1.8),
              ),
              const SizedBox(height: 12),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('افتح الدليل'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                style: TextButton.styleFrom(foregroundColor: gold),
                child: const Text('لاحقًا'),
              ),
            ]),
          ),
        ),
      ]),
    );
  }
}

/// A dark veil with a clear window and a gold ring around it.
class _HolePainter extends CustomPainter {
  const _HolePainter(this.hole, this.ring);
  final Rect hole;
  final Color ring;

  @override
  void paint(Canvas canvas, Size size) {
    final window = RRect.fromRectAndRadius(hole, const Radius.circular(16));
    canvas.drawPath(
      Path()
        ..fillType = PathFillType.evenOdd
        ..addRect(Offset.zero & size)
        ..addRRect(window),
      Paint()..color = const Color(0xD9000000),
    );
    canvas.drawRRect(
      window,
      Paint()
        ..color = ring
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3,
    );
  }

  @override
  bool shouldRepaint(_HolePainter old) => old.hole != hole || old.ring != ring;
}
