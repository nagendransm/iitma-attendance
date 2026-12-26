import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../models/fee_payment.dart';
import '../../models/student.dart';
import '../../services/auth_service.dart';
import '../../services/data_repository.dart';
import '../../services/sheet_sync_service.dart';
import 'student_profile_screen.dart';

/// Admin tab for verifying UPI references and updating student fee statuses.
class FeesTab extends StatefulWidget {
  final String branchFilter;

  const FeesTab({super.key, required this.branchFilter});

  @override
  State<FeesTab> createState() => _FeesTabState();
}

class _FeesTabState extends State<FeesTab> {
  DateTime _selectedMonth = DateTime(DateTime.now().year, DateTime.now().month);
  List<Student> _students = [];
  Map<String, FeePayment> _feesByStudentDoc = {};
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadFees();
  }

  @override
  void didUpdateWidget(covariant FeesTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.branchFilter != widget.branchFilter) {
      _loadFees();
    }
  }

  Future<void> _loadFees() async {
    setState(() => _loading = true);
    final repo = context.read<DataRepository>();
    final monthKey = DateFormat('yyyy-MM').format(_selectedMonth);

    final students = await repo.getStudents(branch: widget.branchFilter);
    final fees = await repo.getMonthlyFees(
      monthKey: monthKey,
      branch: widget.branchFilter,
    );

    if (!mounted) return;
    setState(() {
      _students = students;
      _feesByStudentDoc = {for (final f in fees) f.studentDocId: f};
      _loading = false;
    });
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
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          res.isSuccess
              ? 'Synced ${res.syncedCount} fee records from Google Sheet.'
              : res.error!,
        ),
      ),
    );
    await _loadFees();
  }

  Future<void> _setStatus(Student student, FeeStatus status) async {
    final repo = context.read<DataRepository>();
    final syncService = context.read<SheetSyncService>();
    final adminId = context.read<AuthService>().currentAdminId ?? 'admin';
    final monthKey = DateFormat('yyyy-MM').format(_selectedMonth);
    final existing = _feesByStudentDoc[student.docId];

    await repo.updateFeeStatusByAdmin(
      student: student,
      monthKey: monthKey,
      status: status,
      adminId: adminId,
      upiRef: existing?.upiRef,
    );
    await syncService.pushStudentToSheet(
      student: student,
      feeStatus: status,
    );
    await _loadFees();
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
                onPressed: () {
                  setState(() {
                    _selectedMonth = DateTime(
                      _selectedMonth.year,
                      _selectedMonth.month - 1,
                    );
                  });
                  _loadFees();
                },
                icon: const Icon(Icons.chevron_left),
              ),
              Expanded(
                child: Text(
                  'Fees — $monthLabel',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                ),
              ),
              IconButton(
                onPressed: () {
                  setState(() {
                    _selectedMonth = DateTime(
                      _selectedMonth.year,
                      _selectedMonth.month + 1,
                    );
                  });
                  _loadFees();
                },
                icon: const Icon(Icons.chevron_right),
              ),
              IconButton(
                tooltip: 'Refresh from Google Sheet',
                onPressed: _loading ? null : _refreshFromSheet,
                icon: const Icon(Icons.refresh),
              ),
            ],
          ),
        ),
        const Divider(),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : _students.isEmpty
                  ? const Center(child: Text('No students found.'))
                  : ListView.separated(
                      itemCount: _students.length,
                      separatorBuilder: (_, _) => const Divider(height: 1),
                      itemBuilder: (context, index) {
                        final student = _students[index];
                        final fee = _feesByStudentDoc[student.docId];
                        final status = fee?.status ?? FeeStatus.pending;
                        final statusText = fee?.statusLabel ?? 'Pending';

                        return Card(
                          margin: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                          child: ListTile(
                            onTap: () async {
                              await Navigator.of(context).push(
                                MaterialPageRoute(
                                  builder: (_) =>
                                      StudentProfileScreen(student: student),
                                ),
                              );
                              if (mounted) await _loadFees();
                            },
                            title: Text(
                              student.name,
                              style:
                                  const TextStyle(fontWeight: FontWeight.w600),
                            ),
                            subtitle: Text(
                              'ID: ${student.studentId} • ${student.branch} • ₹${(fee?.amount ?? student.monthlyFeeAmount).toStringAsFixed(0)}',
                            ),
                            trailing: PopupMenuButton<FeeStatus>(
                            onSelected: (s) => _setStatus(student, s),
                            itemBuilder: (_) => const [
                              PopupMenuItem(
                                value: FeeStatus.paid,
                                child: Text('Mark Paid'),
                              ),
                              PopupMenuItem(
                                value: FeeStatus.pending,
                                child: Text('Mark Pending'),
                              ),
                              PopupMenuItem(
                                value: FeeStatus.overdue,
                                child: Text('Mark Overdue'),
                              ),
                            ],
                            child: Chip(
                              label: Text(statusText),
                              backgroundColor: status == FeeStatus.paid
                                  ? Colors.green.shade100
                                  : status == FeeStatus.submitted
                                      ? Colors.blue.shade100
                                      : Colors.amber.shade100,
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
