import 'package:cloud_firestore/cloud_firestore.dart';

import '../config/app_config.dart';
import '../models/attendance_record.dart';
import '../models/fee_payment.dart';
import '../models/student.dart';

/// Exception thrown when a student tries to mark attendance more than once on the same date.
class DuplicateAttendanceException implements Exception {
  final String message;
  const DuplicateAttendanceException([
    this.message = 'Attendance has already been marked for today.',
  ]);

  @override
  String toString() => message;
}

/// Abstract data repository enabling clean separation between Firestore and unit tests.
abstract class DataRepository {
  Future<List<Student>> findStudentsByMobile(String mobile);
  Future<Student?> findStudentById(String studentId);
  Future<List<Student>> getStudents({String? branch});
  Future<Student> upsertStudent(Student student);
  Future<void> deleteStudent(String docId);

  Future<AttendanceRecord?> getAttendanceForDate(
    String studentDocId,
    DateTime date,
  );
  Future<AttendanceRecord> markAttendance({
    required Student student,
    required DateTime date,
    AttendanceStatus status = AttendanceStatus.present,
    String markedBy = 'student',
  });
  Future<List<AttendanceRecord>> getMonthlyAttendance({
    required String monthKey,
    String? branch,
  });
  Future<List<AttendanceRecord>> getDailyAttendance({
    required String dateKey,
    String? branch,
  });
  Future<int> clearAllAttendance();

  Future<FeePayment> getOrCreateMonthlyFee({
    required Student student,
    required String monthKey,
  });
  Future<List<FeePayment>> getMonthlyFees({
    required String monthKey,
    String? branch,
  });
  Future<void> submitUpiPayment({
    required Student student,
    required String monthKey,
    required String upiRef,
  });
  Future<void> updateFeeStatusByAdmin({
    required Student student,
    required String monthKey,
    required FeeStatus status,
    required String adminId,
    String? upiRef,
  });
}

/// Cloud Firestore implementation of [DataRepository].
class FirestoreRepository implements DataRepository {
  final FirebaseFirestore _db;

  FirestoreRepository({FirebaseFirestore? firestore})
      : _db = firestore ?? FirebaseFirestore.instance;

  CollectionReference<Map<String, dynamic>> get _students =>
      _db.collection('students');

  CollectionReference<Map<String, dynamic>> get _attendance =>
      _db.collection('attendance');

  CollectionReference<Map<String, dynamic>> get _feePayments =>
      _db.collection('feePayments');

  @override
  Future<List<Student>> findStudentsByMobile(String mobile) async {
    final normalized = Student.normalizeMobile(mobile);
    if (normalized.isEmpty) return [];
    final snap = await _students
        .where('mobile', isEqualTo: normalized)
        .where('active', isEqualTo: true)
        .get();
    return snap.docs.map((d) => Student.fromMap(d.id, d.data())).toList();
  }

  @override
  Future<Student?> findStudentById(String studentId) async {
    final trimmed = studentId.trim();
    if (trimmed.isEmpty) return null;
    final snap = await _students
        .where('studentId', isEqualTo: trimmed)
        .where('active', isEqualTo: true)
        .limit(1)
        .get();
    if (snap.docs.isEmpty) return null;
    final doc = snap.docs.first;
    return Student.fromMap(doc.id, doc.data());
  }

  @override
  Future<List<Student>> getStudents({String? branch}) async {
    Query<Map<String, dynamic>> query = _students.where('active', isEqualTo: true);
    if (branch != null && branch != 'All Branches') {
      query = query.where('branch', isEqualTo: branch);
    }
    final snap = await query.get();
    final list = snap.docs.map((d) => Student.fromMap(d.id, d.data())).toList();
    list.sort((a, b) => a.name.compareTo(b.name));
    return list;
  }

  @override
  Future<Student> upsertStudent(Student student) async {
    final docRef = student.docId.isEmpty
        ? _students.doc('${student.branch.replaceAll(' ', '_')}_${student.studentId}')
        : _students.doc(student.docId);

    final data = student.toMap()
      ..['createdAt'] = FieldValue.serverTimestamp();
    await docRef.set(data, SetOptions(merge: true));
    return student.copyWith(docId: docRef.id);
  }

  @override
  Future<void> deleteStudent(String docId) async {
    await _students.doc(docId).update({'active': false});
  }

  @override
  Future<AttendanceRecord?> getAttendanceForDate(
    String studentDocId,
    DateTime date,
  ) async {
    final docId = AttendanceRecord.buildDocId(studentDocId, date);
    final doc = await _attendance.doc(docId).get();
    if (!doc.exists || doc.data() == null) return null;
    return AttendanceRecord.fromMap(doc.id, doc.data()!);
  }

  @override
  Future<AttendanceRecord> markAttendance({
    required Student student,
    required DateTime date,
    AttendanceStatus status = AttendanceStatus.present,
    String markedBy = 'student',
  }) async {
    final docId = AttendanceRecord.buildDocId(student.docId, date);
    final docRef = _attendance.doc(docId);

    final record = AttendanceRecord(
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

    if (markedBy == 'student') {
      // Atomic transaction prevents duplicate check-ins on the same day.
      await _db.runTransaction((tx) async {
        final existing = await tx.get(docRef);
        if (existing.exists) {
          throw const DuplicateAttendanceException();
        }
        tx.set(docRef, record.toMap());
      });
    } else {
      await docRef.set(record.toMap(), SetOptions(merge: true));
    }

    return record;
  }

  @override
  Future<List<AttendanceRecord>> getMonthlyAttendance({
    required String monthKey,
    String? branch,
  }) async {
    Query<Map<String, dynamic>> query =
        _attendance.where('monthKey', isEqualTo: monthKey);
    if (branch != null && branch != 'All Branches') {
      query = query.where('branch', isEqualTo: branch);
    }
    final snap = await query.get();
    return snap.docs
        .map((d) => AttendanceRecord.fromMap(d.id, d.data()))
        .toList();
  }

  @override
  Future<List<AttendanceRecord>> getDailyAttendance({
    required String dateKey,
    String? branch,
  }) async {
    Query<Map<String, dynamic>> query =
        _attendance.where('date', isEqualTo: dateKey);
    if (branch != null && branch != 'All Branches') {
      query = query.where('branch', isEqualTo: branch);
    }
    final snap = await query.get();
    return snap.docs
        .map((d) => AttendanceRecord.fromMap(d.id, d.data()))
        .toList();
  }

  @override
  Future<int> clearAllAttendance() async {
    final snap = await _attendance.get();
    var count = 0;
    WriteBatch batch = _db.batch();
    for (final doc in snap.docs) {
      batch.delete(doc.reference);
      count++;
      if (count % 400 == 0) {
        await batch.commit();
        batch = _db.batch();
      }
    }
    if (count % 400 != 0) {
      await batch.commit();
    }
    return count;
  }

  @override
  Future<FeePayment> getOrCreateMonthlyFee({
    required Student student,
    required String monthKey,
  }) async {
    final docId = FeePayment.buildDocId(student.docId, monthKey);
    final doc = await _feePayments.doc(docId).get();
    if (doc.exists && doc.data() != null) {
      return FeePayment.fromMap(doc.id, doc.data()!);
    }

    return FeePayment(
      docId: docId,
      studentDocId: student.docId,
      studentId: student.studentId,
      studentName: student.name,
      branch: student.branch,
      monthKey: monthKey,
      amount: student.monthlyFeeAmount > 0
          ? student.monthlyFeeAmount
          : AppConfig.defaultMonthlyFee,
      status: FeeStatus.pending,
    );
  }

  @override
  Future<List<FeePayment>> getMonthlyFees({
    required String monthKey,
    String? branch,
  }) async {
    Query<Map<String, dynamic>> query =
        _feePayments.where('monthKey', isEqualTo: monthKey);
    if (branch != null && branch != 'All Branches') {
      query = query.where('branch', isEqualTo: branch);
    }
    final snap = await query.get();
    return snap.docs.map((d) => FeePayment.fromMap(d.id, d.data())).toList();
  }

  @override
  Future<void> submitUpiPayment({
    required Student student,
    required String monthKey,
    required String upiRef,
  }) async {
    final docId = FeePayment.buildDocId(student.docId, monthKey);
    final payment = FeePayment(
      docId: docId,
      studentDocId: student.docId,
      studentId: student.studentId,
      studentName: student.name,
      branch: student.branch,
      monthKey: monthKey,
      amount: student.monthlyFeeAmount > 0
          ? student.monthlyFeeAmount
          : AppConfig.defaultMonthlyFee,
      status: FeeStatus.submitted,
      upiRef: upiRef.trim(),
      submittedAt: DateTime.now(),
    );
    await _feePayments.doc(docId).set(payment.toMap(), SetOptions(merge: true));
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
    final now = DateTime.now();
    final payment = FeePayment(
      docId: docId,
      studentDocId: student.docId,
      studentId: student.studentId,
      studentName: student.name,
      branch: student.branch,
      monthKey: monthKey,
      amount: student.monthlyFeeAmount > 0
          ? student.monthlyFeeAmount
          : AppConfig.defaultMonthlyFee,
      status: status,
      upiRef: upiRef,
      verifiedAt: status == FeeStatus.paid ? now : null,
      verifiedBy: status == FeeStatus.paid ? adminId : null,
    );
    await _feePayments.doc(docId).set(payment.toMap(), SetOptions(merge: true));
  }
}
