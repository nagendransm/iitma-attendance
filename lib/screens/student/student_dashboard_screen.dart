import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../config/app_config.dart';
import '../../models/attendance_record.dart';
import '../../models/fee_payment.dart';
import '../../models/student.dart';
import '../../services/auth_service.dart';
import '../../services/data_repository.dart';
import '../../services/sheet_sync_service.dart';
import '../../services/upi_service.dart';
import 'about_us_screen.dart';

/// Modern student dashboard with 1-tap attendance, fee reminder + UPI pay,
/// and full monthly attendance history.
class StudentDashboardScreen extends StatefulWidget {
  final Student student;

  const StudentDashboardScreen({super.key, required this.student});

  @override
  State<StudentDashboardScreen> createState() => _StudentDashboardScreenState();
}

class _StudentDashboardScreenState extends State<StudentDashboardScreen> {
  AttendanceRecord? _todayRecord;
  FeePayment? _currentFee;
  DateTime _selectedMonth = DateTime(DateTime.now().year, DateTime.now().month);
  List<AttendanceRecord> _monthHistory = [];
  bool _loading = true;
  bool _marking = false;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _loading = true);
    final repo = context.read<DataRepository>();
    SheetSyncService? syncService;
    try {
      syncService = context.read<SheetSyncService>();
    } catch (_) {
      syncService = null;
    }
    final now = DateTime.now();
    final currentMonthKey = AttendanceRecord.formatMonthKey(now);
    final selectedMonthKey = DateFormat('yyyy-MM').format(_selectedMonth);

    try {
      final todayRec =
          await repo.getAttendanceForDate(widget.student.docId, now);
      var fee = await repo.getOrCreateMonthlyFee(
        student: widget.student,
        monthKey: currentMonthKey,
      );
      if (syncService != null) {
        final sheetFee = await syncService.fetchStudentFeeFromSheet(
          student: widget.student,
          monthKey: currentMonthKey,
        );
        if (sheetFee != null) {
          fee = sheetFee;
        }
      }
      final allMonthRecs = await repo.getMonthlyAttendance(
        monthKey: selectedMonthKey,
        branch: widget.student.branch,
      );
      final studentMonthRecs = allMonthRecs
          .where((r) => r.studentDocId == widget.student.docId)
          .toList()
        ..sort((a, b) => b.date.compareTo(a.date));

      if (!mounted) return;
      setState(() {
        _todayRecord = todayRec;
        _currentFee = fee;
        _monthHistory = studentMonthRecs;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _loading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to load dashboard: $e')),
      );
    }
  }

  Future<void> _markPresent() async {
    setState(() => _marking = true);
    final repo = context.read<DataRepository>();
    SheetSyncService? syncService;
    try {
      syncService = context.read<SheetSyncService>();
    } catch (_) {
      syncService = null;
    }
    try {
      final rec = await repo.markAttendance(
        student: widget.student,
        date: DateTime.now(),
        status: AttendanceStatus.present,
        markedBy: 'student',
      );
      if (syncService != null) {
        try {
          await syncService.pushAttendanceToSheet(rec);
        } catch (_) {
          // Non-fatal: attendance is already saved in Firestore.
        }
      }
      if (!mounted) return;
      setState(() {
        _todayRecord = rec;
        _marking = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Attendance marked for today!')),
      );
      await _loadData();
    } on DuplicateAttendanceException catch (e) {
      if (!mounted) return;
      setState(() => _marking = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.message)),
      );
      _loadData();
    } catch (e) {
      if (!mounted) return;
      setState(() => _marking = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not mark attendance: $e')),
      );
    }
  }

  Future<void> _payViaUpi() async {
    final fee = _currentFee;
    if (fee == null) return;

    final upiPayload = UpiService.buildUpiUri(
      studentId: widget.student.studentId,
      monthKey: fee.monthKey,
      amount: fee.amount,
    ).toString();

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Pay ₹${fee.amount.toStringAsFixed(0)} via UPI',
                style: Theme.of(ctx).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
              ),
              const SizedBox(height: 6),
              Text(
                'Use the phone number, UPI ID, or scan the QR code below in GPay, PhonePe, or Paytm.',
                style: Theme.of(ctx).textTheme.bodySmall,
              ),
              const SizedBox(height: 14),
              // 1. Phone Number
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: const Color(0xFFF4F6FB),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: const Color(0xFFD5DCE8)),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: const [
                          Text(
                            '1. GPay / PhonePe / Paytm Number',
                            style:
                                TextStyle(fontSize: 12, color: Colors.black54),
                          ),
                          SizedBox(height: 2),
                          Text(
                            AppConfig.upiPhone,
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 16,
                            ),
                          ),
                        ],
                      ),
                    ),
                    FilledButton.tonalIcon(
                      onPressed: () async {
                        await Clipboard.setData(
                          const ClipboardData(text: AppConfig.upiPhone),
                        );
                        if (ctx.mounted) {
                          ScaffoldMessenger.of(ctx).showSnackBar(
                            const SnackBar(
                              content: Text('Phone number copied to clipboard.'),
                            ),
                          );
                        }
                      },
                      icon: const Icon(Icons.copy, size: 18),
                      label: const Text('Copy'),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              // 2. UPI ID
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: const Color(0xFFF4F6FB),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: const Color(0xFFD5DCE8)),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            '2. IITMA UPI ID',
                            style:
                                TextStyle(fontSize: 12, color: Colors.black54),
                          ),
                          const SizedBox(height: 2),
                          const Text(
                            AppConfig.upiVpa,
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 15,
                            ),
                          ),
                          Text(
                            'Note: ${widget.student.studentId}-${fee.monthKey}',
                            style: const TextStyle(
                              fontSize: 12,
                              color: Colors.black54,
                            ),
                          ),
                        ],
                      ),
                    ),
                    FilledButton.tonalIcon(
                      onPressed: () async {
                        await Clipboard.setData(
                          const ClipboardData(text: AppConfig.upiVpa),
                        );
                        if (ctx.mounted) {
                          ScaffoldMessenger.of(ctx).showSnackBar(
                            const SnackBar(
                              content: Text('UPI ID copied to clipboard.'),
                            ),
                          );
                        }
                      },
                      icon: const Icon(Icons.copy, size: 18),
                      label: const Text('Copy'),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              // 3. QR Code
              const Text(
                '3. Scan UPI QR Code',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12, color: Colors.black54),
              ),
              const SizedBox(height: 8),
              Center(
                child: Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: const Color(0xFFD5DCE8)),
                  ),
                  child: QrImageView(
                    data: upiPayload,
                    version: QrVersions.auto,
                    size: 190,
                    backgroundColor: Colors.white,
                  ),
                ),
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () async {
                    final launched = await UpiService.launchUpiPayment(
                      studentId: widget.student.studentId,
                      monthKey: fee.monthKey,
                      amount: fee.amount,
                    );
                    if (!launched && ctx.mounted) {
                      ScaffoldMessenger.of(ctx).showSnackBar(
                        const SnackBar(
                          content: Text(
                            'Could not open UPI app. Use QR or Copy UPI ID above.',
                          ),
                        ),
                      );
                    }
                  },
                  icon: const Icon(Icons.open_in_new),
                  label: const Text('Open UPI App'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _changeMonth(int delta) {
    setState(() {
      _selectedMonth =
          DateTime(_selectedMonth.year, _selectedMonth.month + delta);
    });
    _loadData();
  }

  Future<void> _changePasswordDialog() async {
    final currentCtrl = TextEditingController();
    final newCtrl = TextEditingController();
    final confirmCtrl = TextEditingController();
    String? localError;

    final newPassword = await showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: const Text('Change Password'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (widget.student.passwordHash.isNotEmpty) ...[
                  TextField(
                    controller: currentCtrl,
                    obscureText: true,
                    decoration: const InputDecoration(
                      labelText: 'Current Password',
                    ),
                  ),
                  const SizedBox(height: 10),
                ],
                TextField(
                  controller: newCtrl,
                  obscureText: true,
                  decoration: const InputDecoration(
                    labelText: 'New Password',
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: confirmCtrl,
                  obscureText: true,
                  decoration: const InputDecoration(
                    labelText: 'Confirm New Password',
                  ),
                ),
                if (localError != null) ...[
                  const SizedBox(height: 10),
                  Text(
                    localError!,
                    style: TextStyle(
                      color: Theme.of(ctx).colorScheme.error,
                      fontSize: 13,
                    ),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                if (widget.student.passwordHash.isNotEmpty &&
                    !widget.student.verifyPassword(currentCtrl.text)) {
                  setLocal(() => localError = 'Current password is incorrect.');
                  return;
                }
                final next = newCtrl.text.trim();
                if (next.length < 4) {
                  setLocal(
                    () => localError = 'Password must be at least 4 characters.',
                  );
                  return;
                }
                if (next != confirmCtrl.text.trim()) {
                  setLocal(() => localError = 'Passwords do not match.');
                  return;
                }
                Navigator.pop(ctx, next);
              },
              child: const Text('Update'),
            ),
          ],
        ),
      ),
    );

    if (newPassword == null || !mounted) return;

    final repo = context.read<DataRepository>();
    SheetSyncService? syncService;
    try {
      syncService = context.read<SheetSyncService>();
    } catch (_) {
      syncService = null;
    }

    final updated = widget.student.copyWith(
      passwordHash: Student.hashPassword(newPassword),
    );

    var pushed = false;
    if (syncService != null) {
      try {
        pushed = await syncService.pushStudentToSheet(
          student: updated,
          feeStatus: _currentFee?.status ?? FeeStatus.pending,
          plainPassword: newPassword,
        );
      } catch (_) {
        pushed = false;
      }
    }

    try {
      await repo.upsertStudent(updated);
    } catch (_) {
      // Student client may not have Firestore write permission on students;
      // Google Sheet update still takes effect immediately for login.
    }

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          pushed
              ? 'Password updated successfully.'
              : 'Could not reach Google Sheet to update password.',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final todayLabel = DateFormat('EEE, dd MMM yyyy').format(DateTime.now());
    final currentMonthLabel = DateFormat('MMMM yyyy').format(DateTime.now());
    final selectedMonthLabel = DateFormat('MMMM yyyy').format(_selectedMonth);

    final presentCount =
        _monthHistory.where((r) => r.status == AttendanceStatus.present).length;
    final absentCount =
        _monthHistory.where((r) => r.status == AttendanceStatus.absent).length;

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 12,
        title: Row(
          children: [
            ClipOval(
              child: Image.asset(
                'assets/images/iitma_logo_inside.jpg',
                width: 32,
                height: 32,
                fit: BoxFit.cover,
              ),
            ),
            const SizedBox(width: 10),
            const Expanded(
              child: Text(
                'Student Portal',
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 18),
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Change Password',
            icon: const Icon(Icons.lock_reset),
            onPressed: _changePasswordDialog,
          ),
          IconButton(
            tooltip: 'About Us',
            icon: const Icon(Icons.info_outline),
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const AboutUsScreen()),
              );
            },
          ),
          IconButton(
            tooltip: 'Refresh',
            icon: const Icon(Icons.refresh),
            onPressed: _loadData,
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
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _loadData,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  // Hero Profile Card
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [Color(0xFF0B1F44), Color(0xFF173E82)],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Row(
                      children: [
                        CircleAvatar(
                          radius: 28,
                          backgroundColor: const Color(0xFFD4AF37),
                          foregroundColor: const Color(0xFF0B1F44),
                          child: Text(
                            widget.student.name.isNotEmpty
                                ? widget.student.name[0].toUpperCase()
                                : '?',
                            style: const TextStyle(
                              fontSize: 22,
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
                                widget.student.name,
                                style: theme.textTheme.titleLarge?.copyWith(
                                  color: Colors.white,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'ID: ${widget.student.studentId} • ${widget.student.branch}',
                                style: const TextStyle(color: Colors.white70),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),

                  // Fee Reminder Card
                  if (_currentFee != null)
                    _buildFeeBanner(theme, currentMonthLabel),
                  const SizedBox(height: 14),

                  // Today's Attendance Card
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(18),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              const Icon(
                                Icons.today_outlined,
                                color: Color(0xFF0B1F44),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'Today\'s Attendance',
                                  style: theme.textTheme.titleMedium?.copyWith(
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                              Text(
                                todayLabel,
                                style: theme.textTheme.bodySmall,
                              ),
                            ],
                          ),
                          const SizedBox(height: 14),
                          if (_todayRecord != null)
                            Container(
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                color: Colors.green.shade50,
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(color: Colors.green.shade300),
                              ),
                              child: Row(
                                children: [
                                  Icon(
                                    Icons.check_circle,
                                    color: Colors.green.shade700,
                                    size: 30,
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          'Marked ${_todayRecord!.statusLabel} for Today',
                                          style: TextStyle(
                                            fontWeight: FontWeight.bold,
                                            color: Colors.green.shade900,
                                          ),
                                        ),
                                        Text(
                                          'Time: ${DateFormat('h:mm a').format(_todayRecord!.markedAt)}',
                                          style: TextStyle(
                                            color: Colors.green.shade800,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            )
                          else
                            FilledButton.icon(
                              onPressed: _marking ? null : _markPresent,
                              icon: const Icon(Icons.fingerprint),
                              label: Padding(
                                padding:
                                    const EdgeInsets.symmetric(vertical: 14),
                                child: Text(
                                  _marking ? 'Marking...' : 'Mark Present',
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),

                  // Full Attendance History Card
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(18),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            'Your Attendance History',
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              IconButton(
                                onPressed: () => _changeMonth(-1),
                                icon: const Icon(Icons.chevron_left),
                              ),
                              Expanded(
                                child: Text(
                                  selectedMonthLabel,
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              IconButton(
                                onPressed: () => _changeMonth(1),
                                icon: const Icon(Icons.chevron_right),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              Expanded(
                                child: _MetricPill(
                                  label: 'Present',
                                  value: '$presentCount',
                                  color: Colors.green,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: _MetricPill(
                                  label: 'Absent',
                                  value: '$absentCount',
                                  color: Colors.red,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: _MetricPill(
                                  label: 'Total',
                                  value: '${_monthHistory.length}',
                                  color: const Color(0xFF0B1F44),
                                ),
                              ),
                            ],
                          ),
                          const Divider(height: 24),
                          if (_monthHistory.isEmpty)
                            const Padding(
                              padding: EdgeInsets.symmetric(vertical: 16),
                              child: Text(
                                'No attendance records found for this month.',
                                textAlign: TextAlign.center,
                              ),
                            )
                          else
                            ..._monthHistory.map((rec) {
                              final parsed = DateTime.tryParse(rec.date);
                              final formattedDate = parsed != null
                                  ? DateFormat('EEE, dd MMM yyyy').format(parsed)
                                  : rec.date;
                              final isPresent =
                                  rec.status == AttendanceStatus.present;
                              return ListTile(
                                contentPadding: EdgeInsets.zero,
                                leading: Icon(
                                  isPresent
                                      ? Icons.check_circle_outline
                                      : Icons.cancel_outlined,
                                  color: isPresent
                                      ? Colors.green.shade700
                                      : Colors.red.shade700,
                                ),
                                title: Text(
                                  formattedDate,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                subtitle: Text(
                                  'Time: ${DateFormat('h:mm a').format(rec.markedAt)}',
                                ),
                                trailing: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: isPresent
                                        ? Colors.green.shade100
                                        : Colors.red.shade100,
                                    borderRadius: BorderRadius.circular(20),
                                  ),
                                  child: Text(
                                    rec.statusLabel,
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 12,
                                      color: isPresent
                                          ? Colors.green.shade900
                                          : Colors.red.shade900,
                                    ),
                                  ),
                                ),
                              );
                            }),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
    );
  }

  Widget _buildFeeBanner(ThemeData theme, String monthLabel) {
    final fee = _currentFee!;
    final isNeedsPayment = fee.needsPayment;
    final bgColor = isNeedsPayment
        ? Colors.amber.shade50
        : fee.status == FeeStatus.submitted
            ? Colors.blue.shade50
            : Colors.green.shade50;
    final borderColor = isNeedsPayment
        ? Colors.amber.shade400
        : fee.status == FeeStatus.submitted
            ? Colors.blue.shade300
            : Colors.green.shade300;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(
                isNeedsPayment
                    ? Icons.warning_amber_rounded
                    : Icons.receipt_long,
                color: isNeedsPayment
                    ? Colors.amber.shade900
                    : theme.colorScheme.primary,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '$monthLabel Fee: ${fee.statusLabel} (₹${fee.amount.toStringAsFixed(0)})',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),
          if (isNeedsPayment) ...[
            const SizedBox(height: 8),
            const Text(
              'Reminder: Your monthly fee payment is due. Tap below to pay via UPI.',
            ),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: _payViaUpi,
              icon: const Icon(Icons.payment),
              label: const Text('Pay via UPI'),
            ),
          ],
        ],
      ),
    );
  }
}

class _MetricPill extends StatelessWidget {
  final String label;
  final String value;
  final Color color;

  const _MetricPill({
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        children: [
          Text(
            value,
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: color,
            ),
          ),
          Text(
            label,
            style: TextStyle(fontSize: 12, color: color),
          ),
        ],
      ),
    );
  }
}
