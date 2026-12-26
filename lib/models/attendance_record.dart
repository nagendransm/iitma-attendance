import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:intl/intl.dart';

enum AttendanceStatus { present, absent }

/// Daily attendance record for a single student.
/// Uses deterministic document ID `<studentDocId>_<YYYY-MM-DD>` to prevent duplicates.
class AttendanceRecord {
  final String docId;
  final String studentDocId;
  final String studentId;
  final String studentName;
  final String branch;
  final String date; // YYYY-MM-DD
  final String monthKey; // YYYY-MM
  final AttendanceStatus status;
  final DateTime markedAt;
  final String markedBy; // 'student' | 'admin'

  const AttendanceRecord({
    required this.docId,
    required this.studentDocId,
    required this.studentId,
    required this.studentName,
    required this.branch,
    required this.date,
    required this.monthKey,
    required this.status,
    required this.markedAt,
    required this.markedBy,
  });

  static String formatDateKey(DateTime dt) => DateFormat('yyyy-MM-dd').format(dt);

  static String formatMonthKey(DateTime dt) => DateFormat('yyyy-MM').format(dt);

  static String buildDocId(String studentDocId, DateTime dt) =>
      '${studentDocId}_${formatDateKey(dt)}';

  String get statusLabel =>
      status == AttendanceStatus.present ? 'Present' : 'Absent';

  factory AttendanceRecord.fromMap(String docId, Map<String, dynamic> map) {
    final rawStatus = (map['status'] ?? 'Present').toString().toLowerCase();
    final rawMarkedAt = map['markedAt'];
    DateTime parsedMarkedAt;
    if (rawMarkedAt is Timestamp) {
      parsedMarkedAt = rawMarkedAt.toDate();
    } else if (rawMarkedAt is DateTime) {
      parsedMarkedAt = rawMarkedAt;
    } else if (rawMarkedAt is String) {
      parsedMarkedAt = DateTime.tryParse(rawMarkedAt) ?? DateTime.now();
    } else {
      parsedMarkedAt = DateTime.now();
    }

    return AttendanceRecord(
      docId: docId,
      studentDocId: (map['studentDocId'] ?? '').toString(),
      studentId: (map['studentId'] ?? '').toString(),
      studentName: (map['studentName'] ?? '').toString(),
      branch: (map['branch'] ?? '').toString(),
      date: (map['date'] ?? '').toString(),
      monthKey: (map['monthKey'] ?? '').toString(),
      status: rawStatus == 'absent'
          ? AttendanceStatus.absent
          : AttendanceStatus.present,
      markedAt: parsedMarkedAt,
      markedBy: (map['markedBy'] ?? 'student').toString(),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'studentDocId': studentDocId,
      'studentId': studentId,
      'studentName': studentName,
      'branch': branch,
      'date': date,
      'monthKey': monthKey,
      'status': statusLabel,
      'markedAt': Timestamp.fromDate(markedAt),
      'markedBy': markedBy,
    };
  }
}
