import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../protocol/uart_debug_entry.dart';
import '../services/bms_controller.dart';

class UartLogViewer extends StatelessWidget {
  const UartLogViewer({super.key, required this.controller});

  final BmsController controller;

  @override
  Widget build(BuildContext context) {
    final entries = controller.uartDebugLog;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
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
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: dark ? const Color(0xFF0B1014) : const Color(0xFFF4F7F5),
                borderRadius: BorderRadius.circular(12),
              ),
              child: entries.isEmpty
                  ? const Align(
                      alignment: Alignment.topLeft,
                      child: Text('No UART packets yet.'),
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
                              if (entry.label == 'RX')
                                _AckBadge(entry: entry)
                              else
                                const SizedBox(width: 42),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  entry.line,
                                  style: TextStyle(
                                    fontFamily: 'monospace',
                                    fontSize: 11,
                                    color: entry.isErrorAck
                                        ? Theme.of(context).colorScheme.error
                                        : null,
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
}

class _AckBadge extends StatelessWidget {
  const _AckBadge({required this.entry});

  final UartDebugEntry entry;

  @override
  Widget build(BuildContext context) {
    final ack = entry.isAck;
    final error = entry.isErrorAck;
    final label = ack
        ? 'ACK 00'
        : error
        ? 'ERR ${entry.statusByte ?? '80'}'
        : 'RX';
    final color = ack
        ? const Color(0xFF1F8A4C)
        : error
        ? Theme.of(context).colorScheme.error
        : Theme.of(context).colorScheme.outline;
    return Container(
      width: 42,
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
