import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../config/app_config.dart';
import '../../services/auth_service.dart';
import '../../services/sheet_sync_service.dart';
import 'fees_tab.dart';
import 'monthly_results_tab.dart';
import 'students_tab.dart';
import 'sync_warnings_dialog.dart';

/// Main Admin workspace with branch filter and 3 management tabs.
class AdminDashboardScreen extends StatefulWidget {
  const AdminDashboardScreen({super.key});

  @override
  State<AdminDashboardScreen> createState() => _AdminDashboardScreenState();
}

class _AdminDashboardScreenState extends State<AdminDashboardScreen> {
  int _tabIndex = 0;
  String _selectedBranch = 'All Branches';
  bool _syncing = false;
  int _syncVersion = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _syncSheet(silent: true));
  }

  Future<void> _syncSheet({bool silent = false}) async {
    if (_syncing) return;
    setState(() => _syncing = true);
    final syncService = context.read<SheetSyncService>();
    final adminId = context.read<AuthService>().currentAdminId ?? 'admin';
    final res = await syncService.syncFromSheet(adminId: adminId);

    if (!mounted) return;
    setState(() {
      _syncing = false;
      if (res.isSuccess) _syncVersion++;
    });

    if (!res.isSuccess) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(res.error!)),
      );
      return;
    }

    final hasDuplicates =
        res.warnings.any((w) => w.contains('Duplicate Student ID'));
    if (!silent || hasDuplicates) {
      if (res.warnings.isNotEmpty) {
        await showSyncWarningsDialog(
          context,
          syncedCount: res.syncedCount,
          warnings: res.warnings,
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Synced ${res.syncedCount} students & fees from Google Sheet.',
            ),
          ),
        );
      }
    }
  }

  Future<void> _showSheetSettingsDialog() async {
    final syncService = context.read<SheetSyncService>();
    final currentUrl = await syncService.getAppsScriptUrl();
    if (!mounted) return;
    final ctrl = TextEditingController(text: currentUrl);

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Two-Way Sheet Sync URL'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Paste your Google Apps Script Web App URL so edits in the app automatically update your Google Sheet:',
            ),
            const SizedBox(height: 12),
            TextField(
              controller: ctrl,
              decoration: const InputDecoration(
                labelText: 'Apps Script Web App URL',
                hintText: 'https://script.google.com/macros/s/.../exec',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Save'),
          ),
        ],
      ),
    );

    if (saved == true) {
      await syncService.setAppsScriptUrl(ctrl.text);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Google Sheet sync URL saved.')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final branches = ['All Branches', ...AppConfig.branches];

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 12,
        title: Row(
          children: [
            ClipOval(
              child: Image.asset(
                'assets/images/iitma_logo_inside.jpg',
                width: 34,
                height: 34,
                fit: BoxFit.cover,
              ),
            ),
            const SizedBox(width: 10),
            const Expanded(
              child: Text(
                'IITMA Admin',
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 18),
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Sync Google Sheet',
            onPressed: _syncing ? null : () => _syncSheet(),
            icon: _syncing
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Icon(Icons.sync),
          ),
          IconButton(
            tooltip: 'Two-Way Sheet Settings',
            icon: const Icon(Icons.settings_outlined),
            onPressed: _showSheetSettingsDialog,
          ),
          IconButton(
            tooltip: 'Logout',
            icon: const Icon(Icons.logout),
            onPressed: () async {
              await context.read<AuthService>().logout();
              if (context.mounted) Navigator.of(context).pop();
            },
          ),
        ],
      ),
      body: Column(
        children: [
          Container(
            width: double.infinity,
            color: const Color(0xFF0F2958),
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 14),
            child: SegmentedButton<String>(
              showSelectedIcon: false,
              style: ButtonStyle(
                backgroundColor: WidgetStateProperty.resolveWith((states) {
                  if (states.contains(WidgetState.selected)) {
                    return const Color(0xFFD4AF37);
                  }
                  return Colors.white.withValues(alpha: 0.12);
                }),
                foregroundColor: WidgetStateProperty.resolveWith((states) {
                  if (states.contains(WidgetState.selected)) {
                    return const Color(0xFF0F2958);
                  }
                  return Colors.white;
                }),
                side: WidgetStateProperty.all(
                  BorderSide(color: Colors.white.withValues(alpha: 0.2)),
                ),
                textStyle: WidgetStateProperty.all(
                  const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                ),
              ),
              segments: branches
                  .map(
                    (b) => ButtonSegment<String>(
                      value: b,
                      label: Text(
                        b == 'All Branches' ? 'All' : b,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  )
                  .toList(),
              selected: {_selectedBranch},
              onSelectionChanged: (selection) {
                if (selection.isNotEmpty) {
                  setState(() => _selectedBranch = selection.first);
                }
              },
            ),
          ),
          Expanded(
            child: IndexedStack(
              index: _tabIndex,
              children: [
                MonthlyResultsTab(
                  key: ValueKey('monthly_$_syncVersion'),
                  branchFilter: _selectedBranch,
                ),
                StudentsTab(
                  key: ValueKey('students_$_syncVersion'),
                  branchFilter: _selectedBranch,
                ),
                FeesTab(
                  key: ValueKey('fees_$_syncVersion'),
                  branchFilter: _selectedBranch,
                ),
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tabIndex,
        onDestinationSelected: (idx) => setState(() => _tabIndex = idx),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.bar_chart),
            label: 'Monthly Results',
          ),
          NavigationDestination(
            icon: Icon(Icons.people),
            label: 'Students',
          ),
          NavigationDestination(
            icon: Icon(Icons.currency_rupee),
            label: 'Fees',
          ),
        ],
      ),
    );
  }
}
