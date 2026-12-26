import 'package:cloud_firestore/cloud_firestore.dart';

enum FeeStatus { pending, submitted, paid, overdue }

/// Tracks a student's monthly fee status and optional UPI UTR reference.
class FeePayment {
  final String docId;
  final String studentDocId;
  final String studentId;
  final String studentName;
  final String branch;
  final String monthKey; // YYYY-MM
  final double amount;
  final FeeStatus status;
  final String? upiRef;
  final DateTime? submittedAt;
  final DateTime? verifiedAt;
  final String? verifiedBy;

  const FeePayment({
    required this.docId,
    required this.studentDocId,
    required this.studentId,
    required this.studentName,
    required this.branch,
    required this.monthKey,
    required this.amount,
    required this.status,
    this.upiRef,
    this.submittedAt,
    this.verifiedAt,
    this.verifiedBy,
  });

  static String buildDocId(String studentDocId, String monthKey) =>
      '${studentDocId}_$monthKey';

  static FeeStatus parseStatus(String raw) {
    switch (raw.trim().toLowerCase()) {
      case 'paid':
        return FeeStatus.paid;
      case 'submitted':
        return FeeStatus.submitted;
      case 'overdue':
        return FeeStatus.overdue;
      case 'unpaid':
      case 'pending':
      default:
        return FeeStatus.pending;
    }
  }

  String get statusLabel {
    switch (status) {
      case FeeStatus.paid:
        return 'Paid';
      case FeeStatus.submitted:
        return 'Submitted';
      case FeeStatus.overdue:
        return 'Overdue';
      case FeeStatus.pending:
        return 'Pending';
    }
  }

  bool get needsPayment =>
      status == FeeStatus.pending || status == FeeStatus.overdue;

  static DateTime? _parseTimestamp(dynamic value) {
    if (value is Timestamp) return value.toDate();
    if (value is DateTime) return value;
    if (value is String) return DateTime.tryParse(value);
    return null;
  }

  factory FeePayment.fromMap(String docId, Map<String, dynamic> map) {
    return FeePayment(
      docId: docId,
      studentDocId: (map['studentDocId'] ?? '').toString(),
      studentId: (map['studentId'] ?? '').toString(),
      studentName: (map['studentName'] ?? '').toString(),
      branch: (map['branch'] ?? '').toString(),
      monthKey: (map['monthKey'] ?? '').toString(),
      amount: (map['amount'] as num?)?.toDouble() ?? 1000.0,
      status: parseStatus((map['status'] ?? 'Pending').toString()),
      upiRef: map['upiRef']?.toString(),
      submittedAt: _parseTimestamp(map['submittedAt']),
      verifiedAt: _parseTimestamp(map['verifiedAt']),
      verifiedBy: map['verifiedBy']?.toString(),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'studentDocId': studentDocId,
      'studentId': studentId,
      'studentName': studentName,
      'branch': branch,
      'monthKey': monthKey,
      'amount': amount,
      'status': statusLabel,
      'upiRef': upiRef,
      'submittedAt':
          submittedAt != null ? Timestamp.fromDate(submittedAt!) : null,
      'verifiedAt': verifiedAt != null ? Timestamp.fromDate(verifiedAt!) : null,
      'verifiedBy': verifiedBy,
    };
  }
}
