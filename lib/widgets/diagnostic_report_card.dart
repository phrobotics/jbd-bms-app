import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/diagnostic_report.dart';

class DiagnosticReportCard extends StatefulWidget {
  const DiagnosticReportCard({super.key, required this.store});

  final DiagnosticReportStore store;

  @override
  State<DiagnosticReportCard> createState() => _DiagnosticReportCardState();
}

class _DiagnosticReportCardState extends State<DiagnosticReportCard> {
  String _analysis = '';

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.store,
      builder: (context, _) {
        final hasEntries = widget.store.entries.isNotEmpty;
        return Card(
          margin: const EdgeInsets.all(8),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  alignment: WrapAlignment.spaceBetween,
                  children: [
                    Text(
                      'Panic / Write Report (${widget.store.entries.length})',
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    Wrap(
                      spacing: 4,
                      children: [
                        TextButton.icon(
                          icon: const Icon(Icons.analytics),
                          label: const Text('Scan'),
                          onPressed: hasEntries
                              ? () => setState(
                                  () =>
                                      _analysis = widget.store.analyzeLatest(),
                                )
                              : null,
                        ),
                        IconButton(
                          tooltip: 'Copy report',
                          icon: const Icon(Icons.copy),
                          onPressed: hasEntries
                              ? () {
                                  Clipboard.setData(
                                    ClipboardData(
                                      text: widget.store.buildFullReport(),
                                    ),
                                  );
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                      content: Text('Report copied'),
                                    ),
                                  );
                                }
                              : null,
                        ),
                        IconButton(
                          tooltip: 'Clear report',
                          icon: const Icon(Icons.delete_outline),
                          onPressed: hasEntries
                              ? () {
                                  widget.store.clear();
                                  setState(() => _analysis = '');
                                }
                              : null,
                        ),
                      ],
                    ),
                  ],
                ),
                if (_analysis.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Text(
                      _analysis,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                        fontSize: 13,
                      ),
                    ),
                  ),
                if (hasEntries)
                  SelectableText(
                    widget.store.entries.first.toReadableText(),
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 11,
                    ),
                  )
                else
                  Text(
                    'Write, factory-mode, timeout, checksum, 0x80, and 0x84 events will appear here.',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}
