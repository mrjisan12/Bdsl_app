import 'package:flutter/material.dart';

import '../../core/config/api_config.dart';

/// Shows a dialog to edit the backend base URL and returns the normalized URL,
/// managing its [TextEditingController] lifecycle inside the dialog state so it
/// is never disposed while the closing transition is still running.
Future<String?> showBackendUrlDialog(BuildContext context) {
  return showDialog<String>(
    context: context,
    builder: (_) => const _BackendUrlDialog(),
  );
}

class _BackendUrlDialog extends StatefulWidget {
  const _BackendUrlDialog();

  @override
  State<_BackendUrlDialog> createState() => _BackendUrlDialogState();
}

class _BackendUrlDialogState extends State<_BackendUrlDialog> {
  late final TextEditingController _controller;
  String? _validationError;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: ApiConfig.baseUrl);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final normalized = ApiConfig.tryNormalizeUrl(_controller.text);
    if (normalized == null) {
      setState(() {
        _validationError =
            'Enter a valid IP or URL (e.g. http://192.168.0.105:8000)';
      });
      return;
    }
    Navigator.pop(context, normalized);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Backend Server URL'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _controller,
            keyboardType: TextInputType.url,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _submit(),
            onChanged: (_) {
              if (_validationError != null) {
                setState(() => _validationError = null);
              }
            },
            decoration: InputDecoration(
              hintText: 'http://192.168.0.105:8000',
              labelText: 'PC IP & Port',
              errorText: _validationError,
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _submit,
          child: const Text('Save & Retry'),
        ),
      ],
    );
  }
}
