import 'package:flutter/material.dart';

class SaveAngleNameDialog extends StatefulWidget {
  final String initialName;

  const SaveAngleNameDialog({super.key, required this.initialName});

  @override
  State<SaveAngleNameDialog> createState() => _SaveAngleNameDialogState();
}

class _SaveAngleNameDialogState extends State<SaveAngleNameDialog> {
  late final TextEditingController _nameController;
  String? _validationError;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.initialName);
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  void _save() {
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      setState(() => _validationError = 'Vui lòng nhập tên góc chụp.');
      return;
    }
    Navigator.of(context).pop(name);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Lưu vào Angle Vault'),
      content: TextField(
        key: const ValueKey('save-angle-name-field'),
        controller: _nameController,
        autofocus: true,
        maxLength: 40,
        decoration: InputDecoration(
          labelText: 'Tên góc chụp',
          hintText: 'Ví dụ: Hoàng hôn bên biển',
          errorText: _validationError,
        ),
        onChanged: (value) {
          if (_validationError != null && value.trim().isNotEmpty) {
            setState(() => _validationError = null);
          }
        },
        onSubmitted: (_) => _save(),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Hủy'),
        ),
        FilledButton(
          key: const ValueKey('save-angle-confirm'),
          onPressed: _save,
          child: const Text('Lưu'),
        ),
      ],
    );
  }
}
