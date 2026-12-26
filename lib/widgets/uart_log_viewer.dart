import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../protocol/uart_debug_entry.dart';
import '../services/bms_controller.dart';
import '../theme/ph_colors.dart';
import '../theme/ph_theme.dart';

class UartLogViewer extends StatelessWidget {
  const UartLogViewer({super.key, required this.controller});

  final BmsController controller;

  @override
  Widget build(BuildContext context) {
    final entries = controller.uartDebugLog;
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'TX/RX Hex Log',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                TextButton(
                  onPressed: entries.isEmpty
                      ? null
                      : () async {
                          final text = entries
                              .map((entry) => entry.line)
                              .join('\n');
                          await Clipboard.setData(ClipboardData(text: text));
                          if (!context.mounted) return;
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('UART logs copied')),
                          );
                        },
                  child: const Text('Copy Logs'),
                ),
                TextButton(
                  onPressed: entries.isEmpty
                      ? null
                      : controller.clearUartDebugLog,
                  child: const Text('Clear'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Container(
              constraints: const BoxConstraints(minHeight: 180, maxHeight: 320),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFF07090C),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: PhColors.hairline),
              ),
              child: entries.isEmpty
                  ? const Align(
                      alignment: Alignment.topLeft,
                      child: Text(
                        'No UART packets yet.',
                        style: TextStyle(
                          fontFamily: 'monospace',
                          color: PhColors.muted,
                        ),
                      ),
                    )
                  : ListView.builder(
                      itemCount: entries.length,
                      itemBuilder: (context, index) {
                        final entry = entries[index];
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 6),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _LineBadge(entry: entry),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  entry.line,
                                  style: phTabular(
                                    TextStyle(
                                      fontFamily: 'monospace',
                                      fontSize: 11,
                                      height: 1.35,
                                      color: _lineColor(entry),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Color _lineColor(UartDebugEntry entry) {
    if (entry.label == 'TX') return PhColors.cyan;
    if (entry.isErrorAck) return PhColors.coral;
    if (entry.label == 'RX') return PhColors.emerald;
    return PhColors.muted;
  }
}

class _LineBadge extends StatelessWidget {
  const _LineBadge({required this.entry});

  final UartDebugEntry entry;

  @override
  Widget build(BuildContext context) {
    final ack = entry.isAck;
    final error = entry.isErrorAck;
    final tx = entry.label == 'TX';
    final label = tx
        ? 'TX'
        : ack
        ? 'ACK 00'
        : error
        ? 'ERR ${entry.statusByte ?? '80'}'
        : entry.label;
    final color = tx
        ? PhColors.cyan
        : ack
        ? PhColors.emerald
        : error
        ? PhColors.coral
        : PhColors.muted;
    return Container(
      width: 52,
      padding: const EdgeInsets.symmetric(vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        label,
        textAlign: TextAlign.center,
        style: TextStyle(
          color: color,
          fontSize: 9,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}
