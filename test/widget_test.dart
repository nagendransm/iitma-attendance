import 'dart:convert';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:iitma_attendance/models/attendance_record.dart';
import 'package:iitma_attendance/models/fee_payment.dart';
import 'package:iitma_attendance/models/monthly_report.dart';
import 'package:iitma_attendance/models/student.dart';
import 'package:iitma_attendance/screens/student/profile_picker_screen.dart';
import 'package:iitma_attendance/screens/student/student_dashboard_screen.dart';
import 'package:iitma_attendance/services/auth_service.dart';
import 'package:iitma_attendance/services/csv_import_service.dart';
import 'package:iitma_attendance/services/data_repository.dart';
import 'package:iitma_attendance/services/sheet_sync_service.dart';
import 'package:iitma_attendance/services/upi_service.dart';
import 'package:provider/provider.dart';

class InMemoryDataRepository implements DataRepository {
  final Map<String, Student> _students = {};
  final Map<String, AttendanceRecord> _attendance = {};
  final Map<String, FeePayment> _fees = {};

  void seedStudents(List<Student> list) {
    for (final s in list) {
      _students[s.docId] = s;
    }
  }

  @override
  Future<List<Student>> findStudentsByMobile(String mobile) async {
    final norm = Student.normalizeMobile(mobile);
    return _students.values
        .where((s) => s.active && s.mobile == norm)
        .toList();
  }

  @override
  Future<Student?> findStudentById(String studentId) async {
    for (final s in _students.values) {
      if (s.active && s.studentId == studentId.trim()) return s;
    }
    return null;
  }

  @override
  Future<List<Student>> getStudents({String? branch}) async {
    return _students.values.where((s) {
      if (!s.active) return false;
      if (branch != null && branch != 'All Branches' && s.branch != branch) {
        return false;
      }
      return true;
    }).toList();
  }

  @override
  Future<Student> upsertStudent(Student student) async {
    final id = student.docId.isEmpty
        ? '${student.branch.replaceAll(' ', '_')}_${student.studentId}'
        : student.docId;
    final saved = student.copyWith(docId: id);
    _students[id] = saved;
    return saved;
  }

  @override
  Future<void> deleteStudent(String docId) async {
    final s = _students[docId];
    if (s != null) _students[docId] = s.copyWith(active: false);
  }

  @override
  Future<AttendanceRecord?> getAttendanceForDate(
    String studentDocId,
    DateTime date,
  ) async {
    return _attendance[AttendanceRecord.buildDocId(studentDocId, date)];
  }

  @override
  Future<AttendanceRecord> markAttendance({
    required Student student,
    required DateTime date,
    AttendanceStatus status = AttendanceStatus.present,
    String markedBy = 'student',
  }) async {
    final docId = AttendanceRecord.buildDocId(student.docId, date);
    if (markedBy == 'student' && _attendance.containsKey(docId)) {
      throw const DuplicateAttendanceException();
    }
    final rec = AttendanceRecord(
      docId: docId,
      studentDocId: student.docId,
      studentId: student.studentId,
      studentName: student.name,
      branch: student.branch,
      date: AttendanceRecord.formatDateKey(date),
      monthKey: AttendanceRecord.formatMonthKey(date),
      status: status,
      markedAt: date,
      markedBy: markedBy,
    );
    _attendance[docId] = rec;
    return rec;
  }

  @override
  Future<List<AttendanceRecord>> getMonthlyAttendance({
    required String monthKey,
    String? branch,
  }) async {
    return _attendance.values.where((r) {
      if (r.monthKey != monthKey) return false;
      if (branch != null && branch != 'All Branches' && r.branch != branch) {
        return false;
      }
      return true;
    }).toList();
  }

  @override
  Future<List<AttendanceRecord>> getDailyAttendance({
    required String dateKey,
    String? branch,
  }) async {
    return _attendance.values.where((r) {
      if (r.date != dateKey) return false;
      if (branch != null && branch != 'All Branches' && r.branch != branch) {
        return false;
      }
      return true;
    }).toList();
  }

  @override
  Future<int> clearAllAttendance() async {
    final count = _attendance.length;
    _attendance.clear();
    return count;
  }

  @override
  Future<FeePayment> getOrCreateMonthlyFee({
    required Student student,
    required String monthKey,
  }) async {
    final docId = FeePayment.buildDocId(student.docId, monthKey);
    return _fees[docId] ??
        FeePayment(
          docId: docId,
          studentDocId: student.docId,
          studentId: student.studentId,
          studentName: student.name,
          branch: student.branch,
          monthKey: monthKey,
          amount: student.monthlyFeeAmount,
          status: FeeStatus.pending,
        );
  }

  @override
  Future<List<FeePayment>> getMonthlyFees({
    required String monthKey,
    String? branch,
  }) async {
    return _fees.values.where((f) {
      if (f.monthKey != monthKey) return false;
      if (branch != null && branch != 'All Branches' && f.branch != branch) {
        return false;
      }
      return true;
    }).toList();
  }

  @override
  Future<void> submitUpiPayment({
    required Student student,
    required String monthKey,
    required String upiRef,
  }) async {
    final docId = FeePayment.buildDocId(student.docId, monthKey);
    _fees[docId] = FeePayment(
      docId: docId,
      studentDocId: student.docId,
      studentId: student.studentId,
      studentName: student.name,
      branch: student.branch,
      monthKey: monthKey,
      amount: student.monthlyFeeAmount,
      status: FeeStatus.submitted,
      upiRef: upiRef,
      submittedAt: DateTime.now(),
    );
  }

  @override
  Future<void> updateFeeStatusByAdmin({
    required Student student,
    required String monthKey,
    required FeeStatus status,
    required String adminId,
    String? upiRef,
  }) async {
    final docId = FeePayment.buildDocId(student.docId, monthKey);
    _fees[docId] = FeePayment(
      docId: docId,
      studentDocId: student.docId,
      studentId: student.studentId,
      studentName: student.name,
      branch: student.branch,
      monthKey: monthKey,
      amount: student.monthlyFeeAmount,
      status: status,
      upiRef: upiRef,
      verifiedBy: adminId,
    );
  }
}

void main() {
  late InMemoryDataRepository repo;
  late AuthService auth;

  final mithran = Student(
    docId: 'Early_Steps_63258',
    studentId: '63258',
    name: 'Mithran.S.P',
    mobile: '9600574007',
    branch: 'Early Steps',
    passwordHash: Student.hashPassword('pass123'),
  );
  final nethra = Student(
    docId: 'Early_Steps_75619',
    studentId: '75619',
    name: 'Nethra.S.P',
    mobile: '9600574007',
    branch: 'Early Steps',
    passwordHash: Student.hashPassword('pass123'),
  );
  final bhsStudent = Student(
    docId: 'BHS_10001',
    studentId: '10001',
    name: 'Arjun.K',
    mobile: '9876500001',
    branch: 'BHS',
    passwordHash: Student.hashPassword('bhs123'),
  );

  setUp(() {
    repo = InMemoryDataRepository();
    repo.seedStudents([mithran, nethra, bhsStudent]);
    auth = AuthService(repository: repo);
  });

  test('Shared mobile number returns multiple profiles for disambiguation',
      () async {
    final result = await auth.lookupStudents('9600574007');
    expect(result.isMultipleMatches, isTrue);
    expect(result.matches.length, 2);
    expect(
      result.matches.map((s) => s.name),
      containsAll(['Mithran.S.P', 'Nethra.S.P']),
    );
  });

  test('Individual student ID lookup returns single profile', () async {
    final result = await auth.lookupStudents('10001');
    expect(result.isSingleMatch, isTrue);
    expect(result.matches.first.branch, 'BHS');
  });

  test('Duplicate attendance on the same day is prevented for students',
      () async {
    final today = DateTime(2026, 8, 29, 16, 10);
    await repo.markAttendance(student: mithran, date: today);

    // Sibling Nethra sharing the same mobile can still mark individually
    await repo.markAttendance(student: nethra, date: today);

    // Mithran trying again on the same day throws DuplicateAttendanceException
    expect(
      () => repo.markAttendance(student: mithran, date: today),
      throwsA(isA<DuplicateAttendanceException>()),
    );
  });

  test('Monthly report computes branch-filtered attendance percentages',
      () async {
    await repo.markAttendance(
      student: mithran,
      date: DateTime(2026, 8, 1),
    );
    await repo.markAttendance(
      student: mithran,
      date: DateTime(2026, 8, 2),
    );
    await repo.markAttendance(
      student: nethra,
      date: DateTime(2026, 8, 1),
    );
    await repo.markAttendance(
      student: bhsStudent,
      date: DateTime(2026, 8, 1),
    );

    final students = await repo.getStudents(branch: 'Early Steps');
    final records = await repo.getMonthlyAttendance(
      monthKey: '2026-08',
      branch: 'Early Steps',
    );
    final report = MonthlyReport.compute(
      monthKey: '2026-08',
      branchFilter: 'Early Steps',
      students: students,
      records: records,
    );

    expect(report.totalClassDays, 2);
    expect(report.summaries.length, 2);
    final mithranSummary =
        report.summaries.firstWhere((s) => s.student.studentId == '63258');
    final nethraSummary =
        report.summaries.firstWhere((s) => s.student.studentId == '75619');
    expect(mithranSummary.attendancePercentage, 100.0);
    expect(nethraSummary.attendancePercentage, 50.0);
  });

  test('CSV importer parses Google Sheet format and flags duplicates & blanks',
      () {
    const sampleCsv = '''
Student ID,Student Name,Mobile,Branch,Fees ,Password,Fees
43204,Iniya.C,,Early Steps,Unpaid,mani123,1200
13981,Dhanyaa.S,9367999499,Early Steps,Unpaid,pass123,1200
13981,Sathana.K,9940638982,Early Steps,Paid,pass123,1500
''';

    final res = CsvImportService.parseStudentsCsv(sampleCsv);
    expect(res.rows.length, 3);
    expect(res.rows[0].student.mobile, isEmpty);
    expect(res.rows[0].student.monthlyFeeAmount, 1200.0);
    expect(res.rows[0].initialFeeStatus, FeeStatus.pending);
    expect(res.rows[2].student.monthlyFeeAmount, 1500.0);
    expect(res.rows[2].initialFeeStatus, FeeStatus.paid);
    expect(res.warnings.length, 2); // blank mobile + duplicate ID 13981
  });

  test('UPI URI builder formats deep link with student ID and month', () {
    final uri = UpiService.buildUpiUri(
      studentId: '63258',
      monthKey: '2026-08',
      amount: 1000,
      vpaOverride: 'iitma@upi',
    );
    expect(uri.scheme, 'upi');
    expect(uri.host, 'pay');
    expect(uri.queryParameters['pa'], 'iitma@upi');
    expect(uri.queryParameters['pn'], 'IITMA');
    expect(uri.queryParameters['am'], '1000.00');
    expect(uri.queryParameters['tn'], '63258-2026-08');
  });

  testWidgets('ProfilePickerScreen lists all students sharing a mobile number',
      (tester) async {
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<DataRepository>.value(value: repo),
          ChangeNotifierProvider<AuthService>.value(value: auth),
        ],
        child: MaterialApp(
          home: ProfilePickerScreen(
            mobile: '9600574007',
            students: [mithran, nethra],
          ),
        ),
      ),
    );

    expect(find.text('Mithran.S.P'), findsOneWidget);
    expect(find.text('Nethra.S.P'), findsOneWidget);
    expect(find.textContaining('63258'), findsOneWidget);
    expect(find.textContaining('75619'), findsOneWidget);
  });

  test('SheetSyncService pulls new students, updates fees, and removes deleted students',
      () async {
    const sheetCsv = '''
Student ID,Student Name,Mobile,Branch,Fees ,Password,Fees
99901,New Student,9123456789,BHS,Paid,pass123,1200
''';
    final mockClient = MockClient(
      (_) async => http.Response(sheetCsv, 200),
    );
    final sync = SheetSyncService(repository: repo, client: mockClient);
    final now = DateTime(2026, 8, 29);

    final result = await sync.syncFromSheet(forDate: now);
    expect(result.isSuccess, isTrue);
    expect(result.syncedCount, 1);

    final activeStudents = await repo.getStudents();
    expect(activeStudents.length, 1);
    expect(activeStudents.first.studentId, '99901');
    expect(activeStudents.first.monthlyFeeAmount, 1200.0);

    final fee = await repo.getOrCreateMonthlyFee(
      student: activeStudents.first,
      monthKey: '2026-08',
    );
    expect(fee.status, FeeStatus.paid);
  });

  test('SheetSyncService pushes student and fee updates to Apps Script URL',
      () async {
    late Map<String, dynamic> capturedBody;
    final mockClient = MockClient((req) async {
      capturedBody = jsonDecode(req.body) as Map<String, dynamic>;
      return http.Response('{"ok":true}', 200);
    });
    final sync = SheetSyncService(
      repository: repo,
      client: mockClient,
      appsScriptUrl: 'https://script.google.com/macros/s/test/exec',
    );

    final ok = await sync.pushStudentToSheet(
      student: mithran,
      feeStatus: FeeStatus.paid,
      plainPassword: 'newpass',
    );
    expect(ok, isTrue);
    expect(capturedBody['action'], 'upsertStudent');
    expect(capturedBody['studentId'], '63258');
    expect(capturedBody['feeStatus'], 'Paid');
    expect(capturedBody['plainPassword'], 'newpass');
  });

  testWidgets('StudentDashboardScreen shows full monthly attendance history',
      (tester) async {
    final now = DateTime.now();
    await repo.markAttendance(
      student: mithran,
      date: DateTime(now.year, now.month, 1, 16, 15),
    );

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<DataRepository>.value(value: repo),
          ChangeNotifierProvider<AuthService>.value(value: auth),
        ],
        child: MaterialApp(
          home: StudentDashboardScreen(student: mithran),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Your Attendance History'), findsOneWidget);
    expect(find.text('Mark Present'), findsOneWidget);
    expect(find.textContaining('Present'), findsWidgets);
  });

  test('SheetSyncService pushes attendance to monthly Google Sheet tab',
      () async {
    late Map<String, dynamic> capturedBody;
    final mockClient = MockClient((req) async {
      capturedBody = jsonDecode(req.body) as Map<String, dynamic>;
      return http.Response('{"ok":true}', 200);
    });
    final sync = SheetSyncService(
      repository: repo,
      client: mockClient,
      appsScriptUrl: 'https://script.google.com/macros/s/test/exec',
    );

    final rec = AttendanceRecord(
      docId: 'Early_Steps_63258_2026-12-26',
      studentDocId: mithran.docId,
      studentId: mithran.studentId,
      studentName: mithran.name,
      branch: mithran.branch,
      date: '2026-12-26',
      monthKey: '2026-12',
      status: AttendanceStatus.present,
      markedAt: DateTime(2026, 12, 26, 16, 10),
      markedBy: 'student',
    );

    final ok = await sync.pushAttendanceToSheet(rec);
    expect(ok, isTrue);
    expect(capturedBody['action'], 'markAttendance');
    expect(capturedBody['monthTab'], 'December_2026');
    expect(capturedBody['studentId'], '63258');
    expect(capturedBody['studentName'], 'Mithran.S.P');
    expect(capturedBody['status'], 'Present');
    expect(capturedBody['date'], '26-12-2026');
    expect(capturedBody['day'], 'Saturday');
  });

  test('AuthService verifies student ID and password directly from Google Sheet',
      () async {
    const sheetCsv = '''
Student ID,Student Name,Mobile,Branch,Fees ,Password,Fees
77777,Brand New Student,9000011111,Early Steps,Unpaid,secret99,1200
''';
    final mockClient = MockClient(
      (_) async => http.Response(sheetCsv, 200),
    );
    final sync = SheetSyncService(repository: repo, client: mockClient);
    final sheetAuth = AuthService(repository: repo, sheetSyncService: sync);

    final lookup = await sheetAuth.lookupStudents('77777');
    expect(lookup.isSingleMatch, isTrue);
    expect(lookup.matches.first.name, 'Brand New Student');
    expect(
      sheetAuth.loginStudent(lookup.matches.first, password: 'wrong'),
      isFalse,
    );
    expect(
      sheetAuth.loginStudent(lookup.matches.first, password: 'secret99'),
      isTrue,
    );
  });

  test('SheetSyncService sends resetAttendance action to Apps Script URL',
      () async {
    late Map<String, dynamic> capturedBody;
    final mockClient = MockClient((req) async {
      capturedBody = jsonDecode(req.body) as Map<String, dynamic>;
      return http.Response('{"ok":true}', 200);
    });
    final sync = SheetSyncService(
      repository: repo,
      client: mockClient,
      appsScriptUrl: 'https://script.google.com/macros/s/test/exec',
    );

    final ok = await sync.resetAttendanceInSheet();
    expect(ok, isTrue);
    expect(capturedBody['action'], 'resetAttendance');
  });
}
