import 'package:material_ui/material_ui.dart';

/// Displays duplicate Student IDs and other sheet sync warnings to the Admin.
Future<void> showSyncWarningsDialog(
  BuildContext context, {
  required int syncedCount,
  required List<String> warnings,
}) {
  final duplicateWarnings =
      warnings.where((w) => w.contains('Duplicate Student ID')).toList();
  final otherWarnings =
      warnings.where((w) => !w.contains('Duplicate Student ID')).toList();

  return showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Row(
        children: [
          Icon(
            duplicateWarnings.isNotEmpty
                ? Icons.warning_amber_rounded
                : Icons.info_outline,
            color: duplicateWarnings.isNotEmpty ? Colors.orange : Colors.blue,
          ),
          const SizedBox(width: 8),
          const Expanded(child: Text('Sheet Sync Alerts')),
        ],
      ),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Synced $syncedCount rows from Google Sheet.'),
              if (duplicateWarnings.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text(
                  'Duplicate Student IDs Found (${duplicateWarnings.length}):',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: Theme.of(ctx).colorScheme.error,
                  ),
                ),
                const SizedBox(height: 4),
                const Text(
                  'Each student must have a unique Student ID. Please update these in your Google Sheet or edit them in the app:',
                ),
                const SizedBox(height: 6),
                ...duplicateWarnings.map(
                  (w) => Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Text('• $w'),
                  ),
                ),
              ],
              if (otherWarnings.isNotEmpty) ...[
                const SizedBox(height: 12),
                const Text(
                  'Other Notes:',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 4),
                ...otherWarnings.map(
                  (w) => Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Text('• $w'),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        FilledButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('OK'),
        ),
      ],
    ),
  );
}
