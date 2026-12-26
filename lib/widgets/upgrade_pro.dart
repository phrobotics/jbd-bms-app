import 'package:flutter/material.dart';

import '../services/plan_controller.dart';
import '../theme/ph_colors.dart';

const upgradeProMessage = 'Upgrade to Pro to unlock Cell Voltages & Ah Test';

class ProPreviewSwitch extends StatelessWidget {
  const ProPreviewSwitch({super.key, required this.planController});

  final PlanController planController;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: SwitchListTile(
        key: const Key('pro_plan_preview_switch'),
        title: const Text('Pro Plan Preview (Test)'),
        subtitle: Text(
          planController.isPro
              ? 'Pro tools are unlocked for local testing.'
              : 'Free Customer View is on. Turn this on to preview Pro.',
        ),
        secondary: Icon(
          planController.isPro ? Icons.workspace_premium : Icons.lock_outline,
        ),
        value: planController.isPro,
        onChanged: planController.setProPreview,
      ),
    );
  }
}

class UpgradeProCard extends StatelessWidget {
  const UpgradeProCard({super.key});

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
              onPressed: () => showUpgradeProSheet(context),
              child: const Text('Upgrade to Pro'),
            ),
          ],
        ),
      ),
    );
  }
}

Future<void> showUpgradeProSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (context) {
      return SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'PH B Pack Pro',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 6),
              Text(
                'Payment is not connected yet. This sheet is a placeholder for the real checkout flow.',
                style: Theme.of(context).textTheme.bodyMedium,
              ),
              const SizedBox(height: 16),
              const _PlanRow(
                title: 'Free / Customer',
                detail: 'Status, SOC, pack voltage, current, and power.',
              ),
              const SizedBox(height: 10),
              const _PlanRow(
                title: 'Pro',
                detail:
                    'Cell voltages, MOSFET controls, Ah Test, and Service / UART logs.',
                accent: PhColors.emerald,
              ),
              const SizedBox(height: 18),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Close'),
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}

class _PlanRow extends StatelessWidget {
  const _PlanRow({required this.title, required this.detail, this.accent});

  final String title;
  final String detail;
  final Color? accent;

  @override
  Widget build(BuildContext context) {
    return Container(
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
  }
}
