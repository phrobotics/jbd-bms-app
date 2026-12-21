import 'package:flutter/material.dart';

import '../services/widget_controller.dart';
import '../services/widget_settings.dart';
import 'widget_preview_card.dart';

class WidgetSettingsSection extends StatelessWidget {
  const WidgetSettingsSection({super.key, required this.controller});

  final WidgetController controller;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        final settings = controller.settings;
        return Card(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 14, 12, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Home Screen Widget',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 4),
                Text(
                  'Customize the PH B Pack battery widget, then pin it to the Android home screen.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: 12),
                WidgetPreviewCard(
                  settings: settings,
                  snapshot: controller.snapshot,
                ),
                const SizedBox(height: 12),
                FilledButton.icon(
                  onPressed: () async {
                    final pinned = await controller.pinToHome();
                    if (!context.mounted) return;
                    final message = pinned
                        ? 'Confirm the pin request on your home screen.'
                        : (controller.pinHint ??
                              'Add the widget from the home-screen Widgets menu.');
                    ScaffoldMessenger.of(
                      context,
                    ).showSnackBar(SnackBar(content: Text(message)));
                  },
                  icon: const Icon(Icons.add_to_home_screen),
                  label: const Text('Pin to Home Screen'),
                ),
                const SizedBox(height: 16),
                Text('Theme', style: Theme.of(context).textTheme.labelLarge),
                const SizedBox(height: 8),
                SegmentedButton<WidgetThemeStyle>(
                  segments: const [
                    ButtonSegment(
                      value: WidgetThemeStyle.dark,
                      label: Text('Dark'),
                    ),
                    ButtonSegment(
                      value: WidgetThemeStyle.light,
                      label: Text('Light'),
                    ),
                    ButtonSegment(
                      value: WidgetThemeStyle.translucent,
                      label: Text('Glass'),
                    ),
                  ],
                  selected: {settings.theme},
                  onSelectionChanged: (value) {
                    controller.updateSettings(
                      settings.copyWith(theme: value.first),
                    );
                  },
                ),
                if (settings.theme == WidgetThemeStyle.translucent) ...[
                  const SizedBox(height: 8),
                  Text(
                    'Background opacity ${(settings.opacity * 100).round()}%',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  Slider(
                    min: 0.35,
                    max: 1,
                    value: settings.opacity,
                    onChanged: (value) {
                      controller.updateSettings(
                        settings.copyWith(opacity: value),
                      );
                    },
                  ),
                ],
                const SizedBox(height: 8),
                Text(
                  'Accent color',
                  style: Theme.of(context).textTheme.labelLarge,
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  children: [
                    for (final accent in WidgetAccent.presets)
                      ChoiceChip(
                        label: Text(accent.label),
                        selected: settings.accentId == accent.id,
                        selectedColor: accent.color.withValues(alpha: 0.24),
                        avatar: CircleAvatar(
                          backgroundColor: accent.color,
                          radius: 8,
                        ),
                        onSelected: (_) {
                          controller.updateSettings(
                            settings.copyWith(accentId: accent.id),
                          );
                        },
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  'Visible data',
                  style: Theme.of(context).textTheme.labelLarge,
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Voltage'),
                  value: settings.showVoltage,
                  onChanged: (value) => controller.updateSettings(
                    settings.copyWith(showVoltage: value),
                  ),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Current'),
                  value: settings.showCurrent,
                  onChanged: (value) => controller.updateSettings(
                    settings.copyWith(showCurrent: value),
                  ),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Power'),
                  value: settings.showPower,
                  onChanged: (value) => controller.updateSettings(
                    settings.copyWith(showPower: value),
                  ),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Temperature'),
                  value: settings.showTemperature,
                  onChanged: (value) => controller.updateSettings(
                    settings.copyWith(showTemperature: value),
                  ),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Last updated'),
                  value: settings.showUpdated,
                  onChanged: (value) => controller.updateSettings(
                    settings.copyWith(showUpdated: value),
                  ),
                ),
                Text(
                  'Layout style',
                  style: Theme.of(context).textTheme.labelLarge,
                ),
                const SizedBox(height: 8),
                SegmentedButton<WidgetLayoutStyle>(
                  segments: const [
                    ButtonSegment(
                      value: WidgetLayoutStyle.compact,
                      label: Text('Compact'),
                    ),
                    ButtonSegment(
                      value: WidgetLayoutStyle.detailed,
                      label: Text('Detailed'),
                    ),
                  ],
                  selected: {settings.layout},
                  onSelectionChanged: (value) {
                    controller.updateSettings(
                      settings.copyWith(layout: value.first),
                    );
                  },
                ),
                const SizedBox(height: 8),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Background Live Sync'),
                  subtitle: const Text(
                    'Keeps a minimal notification so the widget can refresh while PH B Pack stays connected.',
                  ),
                  value: settings.liveSync,
                  onChanged: (value) => controller.updateSettings(
                    settings.copyWith(liveSync: value),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Update interval',
                  style: Theme.of(context).textTheme.labelLarge,
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<WidgetUpdateInterval>(
                  key: ValueKey(settings.interval),
                  initialValue: settings.interval,
                  decoration: const InputDecoration(
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                  items: [
                    for (final interval in WidgetUpdateInterval.values)
                      DropdownMenuItem(
                        value: interval,
                        child: Text(interval.label),
                      ),
                  ],
                  onChanged: (value) {
                    if (value == null) return;
                    controller.updateSettings(
                      settings.copyWith(interval: value),
                    );
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
