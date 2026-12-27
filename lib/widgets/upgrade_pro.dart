import 'package:flutter/material.dart';

import '../services/plan_controller.dart';
import '../theme/ph_colors.dart';
import 'pro_password_dialog.dart';

const upgradeProMessage = 'Upgrade to Pro to unlock Cell Voltages & Ah Test';

class ProPreviewSwitch extends StatelessWidget {
  const ProPreviewSwitch({super.key, required this.planController});

  final PlanController planController;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Column(
        children: [
          SwitchListTile(
            key: const Key('pro_plan_preview_switch'),
            title: const Text('Pro Plan Preview (Test)'),
            subtitle: Text(
              planController.isPro
                  ? 'Pro tools are unlocked for local testing.'
                  : 'Free Customer View is on. Turn this on to preview Pro.',
            ),
            secondary: Icon(
              planController.isPro
                  ? Icons.workspace_premium
                  : Icons.lock_outline,
            ),
            value: planController.isPro,
            onChanged: (enabled) async {
              if (enabled) {
                await promptProUnlock(context, planController);
                return;
              }
              await planController.setProPreview(false);
            },
          ),
          if (planController.isPro)
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                key: const Key('lock_pro_button'),
                onPressed: () => planController.setProPreview(false),
                child: const Text('Lock Pro'),
              ),
            ),
        ],
      ),
    );
  }
}

class UpgradeProCard extends StatelessWidget {
  const UpgradeProCard({super.key, required this.planController});

  final PlanController planController;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.lock_outline,
                  size: 18,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
                const SizedBox(width: 8),
                Text(
                  'Pro features',
                  style: Theme.of(context).textTheme.titleSmall,
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              upgradeProMessage,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            const SizedBox(height: 12),
            FilledButton(
              key: const Key('upgrade_to_pro_button'),
              onPressed: () => showUpgradeProSheet(context, planController),
              child: const Text('Upgrade to Pro'),
            ),
          ],
        ),
      ),
    );
  }
}

Future<void> showUpgradeProSheet(
  BuildContext context,
  PlanController planController,
) async {
  final openPassword = await showModalBottomSheet<bool>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (sheetContext) {
      return SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'PH B Pack Pro',
                style: Theme.of(sheetContext).textTheme.titleLarge,
              ),
              const SizedBox(height: 6),
              Text(
                'Payment is not connected yet. Tap Pro Plan to unlock testing with the temporary password.',
                style: Theme.of(sheetContext).textTheme.bodyMedium,
              ),
              const SizedBox(height: 16),
              const _PlanRow(
                title: 'Free / Customer',
                detail: 'Status, SOC, pack voltage, current, and power.',
              ),
              const SizedBox(height: 10),
              _PlanRow(
                key: const Key('pro_plan_card'),
                title: 'Pro Plan',
                detail:
                    'Cell voltages, MOSFET controls, Ah Test, and Service / UART logs.',
                accent: PhColors.emerald,
                onTap: () => Navigator.pop(sheetContext, true),
              ),
              const SizedBox(height: 18),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: () => Navigator.pop(sheetContext, false),
                  child: const Text('Close'),
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
  if (openPassword == true && context.mounted) {
    await promptProUnlock(context, planController);
  }
}

class _PlanRow extends StatelessWidget {
  const _PlanRow({
    super.key,
    required this.title,
    required this.detail,
    this.accent,
    this.onTap,
  });

  final String title;
  final String detail;
  final Color? accent;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final row = Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: accent ?? Theme.of(context).colorScheme.outline,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: 4),
          Text(detail, style: Theme.of(context).textTheme.bodySmall),
        ],
      ),
    );
    if (onTap == null) return row;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: row,
      ),
    );
  }
}
