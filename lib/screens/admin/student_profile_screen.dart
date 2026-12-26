import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../config/app_config.dart';
import '../../models/attendance_record.dart';
import '../../models/fee_payment.dart';
import '../../models/student.dart';
import '../../services/auth_service.dart';
import '../../services/data_repository.dart';
import '../../services/sheet_sync_service.dart';

/// Full-screen Admin view of an individual student's profile, fees, password,
/// and monthly attendance history with ability to add or edit attendance.
class StudentProfileScreen extends StatefulWidget {
  final Student student;

  const StudentProfileScreen({super.key, required this.student});

  @override
  State<StudentProfileScreen> createState() => _StudentProfileScreenState();
}

class _StudentProfileScreenState extends State<StudentProfileScreen> {
  late Student _student;
  late TextEditingController _idCtrl;
  late TextEditingController _nameCtrl;
  late TextEditingController _mobileCtrl;
  late TextEditingController _feeAmountCtrl;
  final _passCtrl = TextEditingController();
  late String _branch;

  DateTime _selectedMonth = DateTime(DateTime.now().year, DateTime.now().month);
  FeePayment? _fee;
  FeeStatus _feeStatus = FeeStatus.pending;
  List<AttendanceRecord> _attendance = [];
  bool _loading = true;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _student = widget.student;
    _idCtrl = TextEditingController(text: _student.studentId);
    _nameCtrl = TextEditingController(text: _student.name);
    _mobileCtrl = TextEditingController(text: _student.mobile);
    _feeAmountCtrl = TextEditingController(
      text: _student.monthlyFeeAmount.toStringAsFixed(0),
    );
    _branch = AppConfig.branches.contains(_student.branch)
        ? _student.branch
        : AppConfig.branches.first;
    _loadProfileData();
  }

  @override
  void dispose() {
    _idCtrl.dispose();
    _nameCtrl.dispose();
    _mobileCtrl.dispose();
    _feeAmountCtrl.dispose();
    _passCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadProfileData() async {
    setState(() => _loading = true);
    final repo = context.read<DataRepository>();
    final monthKey = DateFormat('yyyy-MM').format(_selectedMonth);

    try {
      final fee = await repo.getOrCreateMonthlyFee(
        student: _student,
        monthKey: monthKey,
      );
      final allMonthAttendance = await repo.getMonthlyAttendance(
        monthKey: monthKey,
        branch: _student.branch,
      );
      final studentRecords = allMonthAttendance
          .where((r) => r.studentDocId == _student.docId)
          .toList()
        ..sort((a, b) => b.date.compareTo(a.date));

      if (!mounted) return;
      setState(() {
        _fee = fee;
        _feeStatus = fee.status;
        _attendance = studentRecords;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _loading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to load profile: $e')),
      );
    }
  }

  Future<void> _saveProfileAndFees() async {
    setState(() => _saving = true);
    final repo = context.read<DataRepository>();
    final syncService = context.read<SheetSyncService>();
    final adminId = context.read<AuthService>().currentAdminId ?? 'admin';
    final monthKey = DateFormat('yyyy-MM').format(_selectedMonth);

    final parsedFee =
        double.tryParse(_feeAmountCtrl.text.trim()) ?? _student.monthlyFeeAmount;

    final updated = _student.copyWith(
      studentId: _idCtrl.text.trim(),
      name: _nameCtrl.text.trim(),
      mobile: Student.normalizeMobile(_mobileCtrl.text),
      branch: _branch,
      monthlyFeeAmount: parsedFee,
      passwordHash: _passCtrl.text.trim().isEmpty
          ? _student.passwordHash
          : Student.hashPassword(_passCtrl.text),
    );

    try {
      final saved = await repo.upsertStudent(updated);
      await repo.updateFeeStatusByAdmin(
        student: saved,
        monthKey: monthKey,
        status: _feeStatus,
        adminId: adminId,
        upiRef: _fee?.upiRef,
      );
      final pushed = await syncService.pushStudentToSheet(
            student: saved,
            feeStatus: _feeStatus,
            plainPassword: _passCtrl.text.trim(),
          );
      if (!mounted) return;
      setState(() {
        _student = saved;
        _passCtrl.clear();
        _saving = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            pushed
                ? 'Saved to App & Google Sheet.'
                : 'Saved to App (set Sheet Web App URL to push to Sheet).',
          ),
        ),
      );
      await _loadProfileData();
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Save failed: $e')),
      );
    }
  }

  Future<void> _toggleAttendanceStatus(AttendanceRecord rec) async {
    final repo = context.read<DataRepository>();
    final nextStatus = rec.status == AttendanceStatus.present
        ? AttendanceStatus.absent
        : AttendanceStatus.present;
    final parsedDate = DateTime.tryParse(rec.date) ?? DateTime.now();

    await repo.markAttendance(
      student: _student,
      date: parsedDate,
      status: nextStatus,
      markedBy: 'admin',
    );
    await _loadProfileData();
  }

  Future<void> _addOrEditAttendanceForDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime.now(),
      firstDate: DateTime(2024),
      lastDate: DateTime(2030),
    );
    if (picked == null || !mounted) return;

    final status = await showDialog<AttendanceStatus>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(DateFormat('dd MMM yyyy').format(picked)),
        content: const Text('Select attendance status for this date:'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, AttendanceStatus.absent),
            child: const Text('Mark Absent'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, AttendanceStatus.present),
            child: const Text('Mark Present'),
          ),
        ],
      ),
    );
    if (status == null || !mounted) return;

    final repo = context.read<DataRepository>();
    await repo.markAttendance(
      student: _student,
      date: picked,
      status: status,
      markedBy: 'admin',
    );
    setState(() {
      _selectedMonth = DateTime(picked.year, picked.month);
    });
    await _loadProfileData();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final monthLabel = DateFormat('MMMM yyyy').format(_selectedMonth);
    final presentCount =
        _attendance.where((r) => r.status == AttendanceStatus.present).length;
    final absentCount =
        _attendance.where((r) => r.status == AttendanceStatus.absent).length;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          _student.name,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          TextButton.icon(
            onPressed: _saving ? null : _saveProfileAndFees,
            icon: const Icon(Icons.save_outlined, color: Colors.white),
            label: const Text(
              'Save',
              style: TextStyle(color: Colors.white),
            ),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                // Header Card
                Card(
                  color: const Color(0xFF0F2958),
                  child: Padding(
                    padding: const EdgeInsets.all(18),
                    child: Row(
                      children: [
                        CircleAvatar(
                          radius: 28,
                          backgroundColor: const Color(0xFFD4AF37),
                          foregroundColor: const Color(0xFF0F2958),
                          child: Text(
                            _student.name.isNotEmpty
                                ? _student.name[0].toUpperCase()
                                : '?',
                            style: const TextStyle(
                              fontSize: 24,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                _student.name,
                                style: theme.textTheme.titleLarge?.copyWith(
                                  color: Colors.white,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'ID: ${_student.studentId} • ${_student.branch}',
                                style: const TextStyle(color: Colors.white70),
                              ),
                              Text(
                                'Mobile: ${_student.mobile.isEmpty ? 'Not set' : _student.mobile}',
                                style: const TextStyle(color: Colors.white70),
                              ),
                              const SizedBox(height: 6),
                              Chip(
                                visualDensity: VisualDensity.compact,
                                label: Text(
                                  'Fee: ${_fee?.statusLabel ?? 'Pending'} (₹${_student.monthlyFeeAmount.toStringAsFixed(0)})',
                                ),
                                backgroundColor: _feeStatus == FeeStatus.paid
                                    ? Colors.green.shade100
                                    : Colors.amber.shade100,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),

                // Attendance Details (directly below Student Details)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                'Attendance Details',
                                style: theme.textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                            FilledButton.tonalIcon(
                              onPressed: _addOrEditAttendanceForDate,
                              icon: const Icon(Icons.edit_calendar, size: 18),
                              label: const Text('Add / Edit'),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            IconButton(
                              onPressed: () {
                                setState(() {
                                  _selectedMonth = DateTime(
                                    _selectedMonth.year,
                                    _selectedMonth.month - 1,
                                  );
                                });
                                _loadProfileData();
                              },
                              icon: const Icon(Icons.chevron_left),
                            ),
                            Expanded(
                              child: Text(
                                '$monthLabel  •  Present: $presentCount  |  Absent: $absentCount',
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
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
                                _loadProfileData();
                              },
                              icon: const Icon(Icons.chevron_right),
                            ),
                          ],
                        ),
                        const Divider(),
                        if (_attendance.isEmpty)
                          const Padding(
                            padding: EdgeInsets.symmetric(vertical: 16),
                            child: Text(
                              'No attendance records for this month. Tap "Add / Edit" to mark.',
                              textAlign: TextAlign.center,
                            ),
                          )
                        else
                          ..._attendance.map(
                            (rec) => ListTile(
                              contentPadding: EdgeInsets.zero,
                              title: Text(rec.date),
                              subtitle: Text(
                                'Marked ${DateFormat('h:mm a').format(rec.markedAt)} (${rec.markedBy})',
                              ),
                              trailing: ActionChip(
                                label: Text(rec.statusLabel),
                                backgroundColor:
                                    rec.status == AttendanceStatus.present
                                        ? Colors.green.shade100
                                        : Colors.red.shade100,
                                onPressed: () => _toggleAttendanceStatus(rec),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),

                // Editing Options (Student Details, Fees & Password)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          'Edit Details, Fees & Password',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          controller: _nameCtrl,
                          decoration:
                              const InputDecoration(labelText: 'Student Name'),
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: _idCtrl,
                                decoration: const InputDecoration(
                                  labelText: 'Student ID',
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: DropdownButtonFormField<String>(
                                initialValue: _branch,
                                decoration:
                                    const InputDecoration(labelText: 'Branch'),
                                items: AppConfig.branches
                                    .map(
                                      (b) => DropdownMenuItem(
                                        value: b,
                                        child: Text(b),
                                      ),
                                    )
                                    .toList(),
                                onChanged: (v) {
                                  if (v != null) setState(() => _branch = v);
                                },
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        TextField(
                          controller: _mobileCtrl,
                          keyboardType: TextInputType.phone,
                          decoration: const InputDecoration(
                            labelText: 'Mobile Number',
                          ),
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: _feeAmountCtrl,
                                keyboardType: TextInputType.number,
                                decoration: const InputDecoration(
                                  labelText: 'Fee Amount (₹)',
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: DropdownButtonFormField<FeeStatus>(
                                initialValue: _feeStatus,
                                decoration: InputDecoration(
                                  labelText: 'Fee ($monthLabel)',
                                ),
                                items: FeeStatus.values
                                    .map(
                                      (s) => DropdownMenuItem(
                                        value: s,
                                        child: Text(
                                          s.name[0].toUpperCase() +
                                              s.name.substring(1),
                                        ),
                                      ),
                                    )
                                    .toList(),
                                onChanged: (v) {
                                  if (v != null) setState(() => _feeStatus = v);
                                },
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        TextField(
                          controller: _passCtrl,
                          decoration: const InputDecoration(
                            labelText: 'New Password (optional)',
                            hintText: 'Leave blank to keep existing password',
                          ),
                        ),
                        const SizedBox(height: 16),
                        FilledButton.icon(
                          onPressed: _saving ? null : _saveProfileAndFees,
                          icon: const Icon(Icons.check),
                          label: Text(
                            _saving ? 'Saving...' : 'Save Profile & Fees',
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
    );
  }
}
