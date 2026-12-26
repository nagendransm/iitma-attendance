import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../config/app_config.dart';
import '../../models/attendance_record.dart';
import '../../models/fee_payment.dart';
import '../../models/student.dart';
import '../../services/auth_service.dart';
import '../../services/csv_import_service.dart';
import '../../services/data_repository.dart';
import '../../services/sheet_sync_service.dart';
import 'student_profile_screen.dart';
import 'sync_warnings_dialog.dart';

/// Admin tab for viewing, adding, and CSV-importing students.
class StudentsTab extends StatefulWidget {
  final String branchFilter;

  const StudentsTab({super.key, required this.branchFilter});

  @override
  State<StudentsTab> createState() => _StudentsTabState();
}

class _StudentsTabState extends State<StudentsTab> {
  List<Student> _students = [];
  String _search = '';
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadStudents();
  }

  @override
  void didUpdateWidget(covariant StudentsTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.branchFilter != widget.branchFilter) {
      _loadStudents();
    }
  }

  Future<void> _loadStudents() async {
    setState(() => _loading = true);
    final repo = context.read<DataRepository>();
    final list = await repo.getStudents(branch: widget.branchFilter);
    if (!mounted) return;
    setState(() {
      _students = list;
      _loading = false;
    });
  }

  Future<void> _refreshFromSheet() async {
    setState(() => _loading = true);
    final sync = context.read<SheetSyncService>();
    final adminId = context.read<AuthService>().currentAdminId ?? 'admin';
    final res = await sync.syncFromSheet(adminId: adminId);
    if (!mounted) return;
    if (!res.isSuccess) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(res.error!)),
      );
    } else if (res.warnings.isNotEmpty) {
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
    await _loadStudents();
  }

  Future<void> _openStudentProfile(Student student) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => StudentProfileScreen(student: student),
      ),
    );
    if (mounted) await _loadStudents();
  }

  Future<void> _resetStudentPassword(Student student) async {
    final ctrl = TextEditingController();
    final newPassword = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Reset Password — ${student.name}'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: const InputDecoration(
            labelText: 'New Password',
            hintText: 'Enter new student password',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
            child: const Text('Update Password'),
          ),
        ],
      ),
    );

    if (newPassword == null || newPassword.isEmpty || !mounted) return;
    final repo = context.read<DataRepository>();
    final sync = context.read<SheetSyncService>();
    final monthKey = AttendanceRecord.formatMonthKey(DateTime.now());

    final updated = student.copyWith(
      passwordHash: Student.hashPassword(newPassword),
    );
    await repo.upsertStudent(updated);
    final currentFee = await repo.getOrCreateMonthlyFee(
      student: updated,
      monthKey: monthKey,
    );
    final pushed = await sync.pushStudentToSheet(
      student: updated,
      feeStatus: currentFee.status,
      plainPassword: newPassword,
    );

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          pushed
              ? 'Password updated in App & Google Sheet.'
              : 'Password updated in App (Sheet push failed).',
        ),
      ),
    );
    await _loadStudents();
  }

  Future<void> _showAddStudentDialog() async {
    final idCtrl = TextEditingController();
    final nameCtrl = TextEditingController();
    final mobileCtrl = TextEditingController();
    final passCtrl = TextEditingController();
    var branch = AppConfig.branches.first;

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: const Text('Add Student'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: idCtrl,
                  decoration: const InputDecoration(labelText: 'Student ID'),
                ),
                TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(labelText: 'Student Name'),
                ),
                TextField(
                  controller: mobileCtrl,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(labelText: 'Mobile Number'),
                ),
                DropdownButtonFormField<String>(
                  initialValue: branch,
                  decoration: const InputDecoration(labelText: 'Branch'),
                  items: AppConfig.branches
                      .map((b) => DropdownMenuItem(value: b, child: Text(b)))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setLocal(() => branch = v);
                  },
                ),
                TextField(
                  controller: passCtrl,
                  decoration: const InputDecoration(labelText: 'Password'),
                ),
              ],
            ),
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
      ),
    );

    if (saved != true || !mounted) return;
    final repo = context.read<DataRepository>();
    final savedStudent = await repo.upsertStudent(
      Student(
        docId: '',
        studentId: idCtrl.text.trim(),
        name: nameCtrl.text.trim(),
        mobile: Student.normalizeMobile(mobileCtrl.text),
        branch: branch,
        passwordHash: passCtrl.text.trim().isEmpty
            ? ''
            : Student.hashPassword(passCtrl.text),
        monthlyFeeAmount: AppConfig.defaultMonthlyFee,
      ),
    );
    if (mounted) {
      await context.read<SheetSyncService>().pushStudentToSheet(
            student: savedStudent,
            feeStatus: FeeStatus.pending,
            plainPassword: passCtrl.text.trim(),
          );
    }
    await _loadStudents();
  }

  Future<void> _showCsvImportDialog() async {
    final csvCtrl = TextEditingController();
    final defaultBranch = widget.branchFilter == 'All Branches'
        ? AppConfig.branches.first
        : widget.branchFilter;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Import Students CSV'),
        content: SizedBox(
          width: 400,
          child: TextField(
            controller: csvCtrl,
            maxLines: 8,
            decoration: const InputDecoration(
              hintText:
                  'Paste CSV exported from Google Sheet\n(Student ID, Student Name, Mobile, Branch, Fees, Password)',
              border: OutlineInputBorder(),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Import'),
          ),
        ],
      ),
    );

    if (confirmed != true || csvCtrl.text.trim().isEmpty || !mounted) return;
    final parsed = CsvImportService.parseStudentsCsv(
      csvCtrl.text,
      defaultBranch: defaultBranch,
    );

    final repo = context.read<DataRepository>();
    final adminId = context.read<AuthService>().currentAdminId ?? 'admin';
    final monthKey = AttendanceRecord.formatMonthKey(DateTime.now());

    for (final item in parsed.rows) {
      final saved = await repo.upsertStudent(item.student);
      await repo.updateFeeStatusByAdmin(
        student: saved,
        monthKey: monthKey,
        status: item.initialFeeStatus,
        adminId: adminId,
      );
    }

    if (!mounted) return;
    await _loadStudents();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Imported ${parsed.rows.length} students (${parsed.warnings.length} warnings).',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final visible = _students.where((s) {
      if (_search.isEmpty) return true;
      final q = _search.toLowerCase();
      return s.name.toLowerCase().contains(q) ||
          s.studentId.toLowerCase().contains(q) ||
          s.mobile.contains(q);
    }).toList();

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  decoration: const InputDecoration(
                    hintText: 'Search name, ID, or mobile',
                    prefixIcon: Icon(Icons.search),
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                  onChanged: (v) => setState(() => _search = v),
                ),
              ),
              const SizedBox(width: 8),
              IconButton(
                tooltip: 'Refresh from Google Sheet',
                onPressed: _loading ? null : _refreshFromSheet,
                icon: const Icon(Icons.refresh),
              ),
              IconButton.filledTonal(
                tooltip: 'Import CSV',
                onPressed: _showCsvImportDialog,
                icon: const Icon(Icons.upload_file),
              ),
              const SizedBox(width: 4),
              IconButton.filled(
                tooltip: 'Add Student',
                onPressed: _showAddStudentDialog,
                icon: const Icon(Icons.person_add),
              ),
            ],
          ),
        ),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : visible.isEmpty
                  ? const Center(child: Text('No students found.'))
                  : ListView.builder(
                      padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
                      itemCount: visible.length,
                      itemBuilder: (context, index) {
                        final s = visible[index];
                        return Card(
                          margin: const EdgeInsets.only(bottom: 8),
                          child: ListTile(
                            leading: CircleAvatar(
                              backgroundColor: const Color(0xFF0F2958)
                                  .withValues(alpha: 0.1),
                              foregroundColor: const Color(0xFF0F2958),
                              child: Text(
                                s.name.isNotEmpty
                                    ? s.name[0].toUpperCase()
                                    : '?',
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                            title: Text(
                              s.name,
                              style:
                                  const TextStyle(fontWeight: FontWeight.w600),
                            ),
                            subtitle: Text(
                              'ID: ${s.studentId} • ${s.branch} • '
                              'Mobile: ${s.mobile.isEmpty ? 'N/A' : s.mobile}',
                            ),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                IconButton(
                                  tooltip: 'Reset Password',
                                  icon: const Icon(Icons.lock_reset),
                                  onPressed: () => _resetStudentPassword(s),
                                ),
                                const Icon(Icons.chevron_right),
                              ],
                            ),
                            onTap: () => _openStudentProfile(s),
                          ),
                        );
                      },
                    ),
        ),
      ],
    );
  }
}
