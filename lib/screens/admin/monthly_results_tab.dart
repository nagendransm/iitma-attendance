import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../models/monthly_report.dart';
import '../../services/auth_service.dart';
import '../../services/data_repository.dart';
import '../../services/sheet_sync_service.dart';
import 'student_profile_screen.dart';

/// Displays monthly attendance totals and per-student percentages by branch.
class MonthlyResultsTab extends StatefulWidget {
  final String branchFilter;

  const MonthlyResultsTab({super.key, required this.branchFilter});

  @override
  State<MonthlyResultsTab> createState() => _MonthlyResultsTabState();
}

class _MonthlyResultsTabState extends State<MonthlyResultsTab> {
  DateTime _selectedMonth = DateTime(DateTime.now().year, DateTime.now().month);
  MonthlyReport? _report;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadReport();
  }

  @override
  void didUpdateWidget(covariant MonthlyResultsTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.branchFilter != widget.branchFilter) {
      _loadReport();
    }
  }

  Future<void> _loadReport() async {
    setState(() => _loading = true);
    final repo = context.read<DataRepository>();
    final monthKey = DateFormat('yyyy-MM').format(_selectedMonth);

    try {
      final students = await repo.getStudents(branch: widget.branchFilter);
      final records = await repo.getMonthlyAttendance(
        monthKey: monthKey,
        branch: widget.branchFilter,
      );
      if (!mounted) return;
      setState(() {
        _report = MonthlyReport.compute(
          monthKey: monthKey,
          branchFilter: widget.branchFilter,
          students: students,
          records: records,
        );
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _loading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to load report: $e')),
      );
    }
  }

  Future<void> _refreshFromSheet() async {
    setState(() => _loading = true);
    final sync = context.read<SheetSyncService>();
    final adminId = context.read<AuthService>().currentAdminId ?? 'admin';
    final res = await sync.syncFromSheet(
      adminId: adminId,
      forDate: _selectedMonth,
    );
    if (!mounted) return;
    if (!res.isSuccess) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(res.error!)),
      );
    }
    await _loadReport();
  }

  Future<void> _changeMonth(int delta) async {
    setState(() {
      _selectedMonth =
          DateTime(_selectedMonth.year, _selectedMonth.month + delta);
    });
    await _loadReport();
  }

  Future<void> _confirmResetAllAttendance() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Reset All Attendance?'),
        content: const Text(
          'This will permanently delete all previous attendance records across all branches and months.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(ctx).colorScheme.error,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete All'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _loading = true);
    final repo = context.read<DataRepository>();
    final sync = context.read<SheetSyncService>();
    final deleted = await repo.clearAllAttendance();
    var sheetReset = false;
    try {
      sheetReset = await sync.resetAttendanceInSheet();
    } catch (_) {
      sheetReset = false;
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          sheetReset
              ? 'Cleared $deleted attendance records in App & Google Sheet.'
              : 'Cleared $deleted attendance records in App (Sheet reset failed).',
        ),
      ),
    );
    await _loadReport();
  }

  @override
  Widget build(BuildContext context) {
    final monthLabel = DateFormat('MMMM yyyy').format(_selectedMonth);

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: Row(
            children: [
              IconButton(
                onPressed: () => _changeMonth(-1),
                icon: const Icon(Icons.chevron_left),
              ),
              Expanded(
                child: Text(
                  monthLabel,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                ),
              ),
              IconButton(
                onPressed: () => _changeMonth(1),
                icon: const Icon(Icons.chevron_right),
              ),
              IconButton(
                tooltip: 'Refresh from Google Sheet',
                onPressed: _loading ? null : _refreshFromSheet,
                icon: const Icon(Icons.refresh),
              ),
              IconButton(
                tooltip: 'Reset All Attendance',
                onPressed: _loading ? null : _confirmResetAllAttendance,
                icon: const Icon(Icons.delete_sweep_outlined),
              ),
            ],
          ),
        ),
        if (_report != null)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Row(
              children: [
                Expanded(
                  child: _StatChip(
                    label: 'Class Days',
                    value: '${_report!.totalClassDays}',
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _StatChip(
                    label: 'Students',
                    value: '${_report!.summaries.length}',
                  ),
                ),
              ],
            ),
          ),
        const Divider(),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : _report == null || _report!.summaries.isEmpty
                  ? const Center(child: Text('No students found for this filter.'))
                  : ListView.builder(
                      padding: const EdgeInsets.fromLTRB(12, 4, 12, 16),
                      itemCount: _report!.summaries.length,
                      itemBuilder: (context, index) {
                        final item = _report!.summaries[index];
                        final pct = item.attendancePercentage;
                        return Card(
                          margin: const EdgeInsets.only(bottom: 8),
                          child: ListTile(
                            onTap: () async {
                              await Navigator.of(context).push(
                                MaterialPageRoute(
                                  builder: (_) => StudentProfileScreen(
                                    student: item.student,
                                  ),
                                ),
                              );
                              if (mounted) await _loadReport();
                            },
                            leading: CircleAvatar(
                              backgroundColor: const Color(0xFF0F2958)
                                  .withValues(alpha: 0.1),
                              foregroundColor: const Color(0xFF0F2958),
                              child: Text(
                                item.student.name.isNotEmpty
                                    ? item.student.name[0].toUpperCase()
                                    : '?',
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                            title: Text(
                              item.student.name,
                              style:
                                  const TextStyle(fontWeight: FontWeight.w600),
                            ),
                            subtitle: Text(
                              'ID: ${item.student.studentId} • ${item.student.branch} • '
                              'Present: ${item.presentDays}/${item.totalClassDays}',
                            ),
                            trailing: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 5,
                              ),
                              decoration: BoxDecoration(
                                color: pct >= 75
                                    ? Colors.green.shade100
                                    : pct >= 50
                                        ? Colors.amber.shade100
                                        : Colors.red.shade100,
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Text(
                                '${pct.toStringAsFixed(0)}%',
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  color: pct >= 75
                                      ? Colors.green.shade900
                                      : pct >= 50
                                          ? Colors.amber.shade900
                                          : Colors.red.shade900,
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
        ),
      ],
    );
  }
}

class _StatChip extends StatelessWidget {
  final String label;
  final String value;

  const _StatChip({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
        child: Column(
          children: [
            Text(value, style: Theme.of(context).textTheme.titleLarge),
            Text(label, style: Theme.of(context).textTheme.bodySmall),
          ],
        ),
      ),
    );
  }
}
