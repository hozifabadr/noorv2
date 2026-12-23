import 'package:flutter/material.dart';

import '../services/settings.dart';

Future<void> showAppearanceSheet(BuildContext context) =>
    showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) => const AppearanceSettings(),
    );

class AppearanceButton extends StatelessWidget {
  const AppearanceButton({super.key});

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: 'المظهر والوضع الليلي',
    icon: Icon(Theme.of(context).brightness == Brightness.dark
        ? Icons.dark_mode_outlined
        : Icons.light_mode_outlined),
    onPressed: () => showAppearanceSheet(context),
  );
}

class AppearanceSettings extends StatelessWidget {
  const AppearanceSettings({super.key});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    const modes = [
      (ThemeMode.system, 'حسب النظام', Icons.brightness_auto_outlined),
      (ThemeMode.light, 'الوضع النهاري', Icons.light_mode_outlined),
      (ThemeMode.dark, 'الوضع الليلي', Icons.dark_mode_outlined),
    ];
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('المظهر', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 12),
            ValueListenableBuilder<ThemeMode>(
              valueListenable: Settings.themeMode,
              builder: (_, selected, __) => Column(
                children: [
                  for (final item in modes)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: ListTile(
                        key: ValueKey(item.$1),
                        leading: Icon(item.$3),
                        title: Text(item.$2),
                        selected: selected == item.$1,
                        selectedColor: scheme.onPrimaryContainer,
                        selectedTileColor: scheme.primaryContainer,
                        tileColor: scheme.surfaceContainerLow,
                        trailing: Icon(selected == item.$1
                            ? Icons.check_circle
                            : Icons.radio_button_unchecked),
                        onTap: () => Settings.setThemeMode(item.$1),
                      ),
                    ),
                ],
              ),
            ),
            const Divider(),
            ValueListenableBuilder<bool>(
              valueListenable: Settings.nightMushaf,
              builder: (_, enabled, __) => SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('قراءة المصحف بألوان ليلية'),
                subtitle: const Text('تخفيف سطوع الصفحات في الوضع الليلي فقط. أوقفه لاستعادة ألوان المصحف الأصلية.'),
                value: enabled,
                onChanged: Settings.setNightMushaf,
              ),
            ),
            const Divider(),
            ValueListenableBuilder<bool>(
              valueListenable: Settings.startupDuaSound,
              builder: (_, enabled, __) => SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('صوت دعاء البداية'),
                subtitle: const Text('تشغيل الدعاء عند فتح نور من جديد.'),
                value: enabled,
                onChanged: Settings.setStartupDuaSound,
              ),
            ),
            const SizedBox(height: 8),
            FilledButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('تم'),
            ),
          ],
        ),
      ),
    );
  }
}
