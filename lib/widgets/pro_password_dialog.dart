import 'package:flutter/material.dart';

import '../services/plan_controller.dart';
import '../services/pro_access_config.dart';

Future<bool> promptProUnlock(
  BuildContext context,
  PlanController planController,
) async {
  if (planController.isPro) return true;
  final unlocked = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (context) => const ProPasswordDialog(),
  );
  if (unlocked != true) return false;
  await planController.setProPreview(true);
  if (context.mounted) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Pro unlocked for testing')));
  }
  return true;
}

class ProPasswordDialog extends StatefulWidget {
  const ProPasswordDialog({super.key});

  @override
  State<ProPasswordDialog> createState() => _ProPasswordDialogState();
}

class _ProPasswordDialogState extends State<ProPasswordDialog> {
  final _password = TextEditingController();
  bool _obscure = true;
  String? _error;

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  void _unlock() {
    if (ProAccessConfig.accepts(_password.text)) {
      Navigator.pop(context, true);
      return;
    }
    setState(() => _error = 'Invalid password. Please try again.');
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      icon: const Icon(Icons.lock_outline),
      title: const Text('Unlock Pro'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            key: const Key('pro_password_field'),
            controller: _password,
            obscureText: _obscure,
            autofocus: true,
            onSubmitted: (_) => _unlock(),
            decoration: InputDecoration(
              labelText: 'Password',
              errorText: _error,
              suffixIcon: IconButton(
                key: const Key('pro_password_visibility'),
                tooltip: _obscure ? 'Show password' : 'Hide password',
                onPressed: () => setState(() => _obscure = !_obscure),
                icon: Icon(_obscure ? Icons.visibility : Icons.visibility_off),
              ),
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const Key('pro_password_unlock'),
          onPressed: _unlock,
          child: const Text('Unlock'),
        ),
      ],
    );
  }
}
