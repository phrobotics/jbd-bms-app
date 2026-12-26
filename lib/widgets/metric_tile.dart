import 'package:flutter/material.dart';

import '../theme/ph_theme.dart';

class MetricTile extends StatelessWidget {
  const MetricTile({
    super.key,
    required this.label,
    required this.value,
    this.hint,
  });

  final String label;
  final String value;
  final String? hint;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(label, style: Theme.of(context).textTheme.labelMedium),
            const SizedBox(height: 4),
            Text(
              value,
              style: phTabular(Theme.of(context).textTheme.titleMedium),
            ),
            if (hint != null)
              Text(hint!, style: Theme.of(context).textTheme.bodySmall),
          ],
        ),
      ),
    );
  }
}
