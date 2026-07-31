import 'package:flutter/material.dart';

class AddPrinterDialog extends StatefulWidget {
  const AddPrinterDialog({super.key});
  @override
  State<AddPrinterDialog> createState() => _AddPrinterDialogState();
}

class _AddPrinterDialogState extends State<AddPrinterDialog> {
  final name = TextEditingController(text: 'Keystones Printer');
  final url = TextEditingController(text: 'http://10.0.0.31:7125');

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('Add Moonraker printer'),
        content: SizedBox(
          width: 430,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(controller: name, decoration: const InputDecoration(labelText: 'Printer name')),
            const SizedBox(height: 12),
            TextField(controller: url, decoration: const InputDecoration(labelText: 'Moonraker URL')),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(context, (name.text, url.text)), child: const Text('Add')),
        ],
      );
}
