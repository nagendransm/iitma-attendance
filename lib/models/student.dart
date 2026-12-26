import 'dart:convert';
import 'package:crypto/crypto.dart';

/// Represents an IITMA student belonging to either the Early Steps or BHS branch.
class Student {
  final String docId;
  final String studentId;
  final String name;
  final String mobile;
  final String branch;
  final String passwordHash;
  final double monthlyFeeAmount;
  final bool active;

  const Student({
    required this.docId,
    required this.studentId,
    required this.name,
    required this.mobile,
    required this.branch,
    required this.passwordHash,
    this.monthlyFeeAmount = 1000.0,
    this.active = true,
  });

  /// Hashes a plain-text password with SHA-256 for storage and verification.
  static String hashPassword(String plainText) {
    final bytes = utf8.encode(plainText.trim());
    return sha256.convert(bytes).toString();
  }

  /// Normalizes mobile numbers to digits only (last 10 digits if prefixed).
  static String normalizeMobile(String raw) {
    final digits = raw.replaceAll(RegExp(r'\D'), '');
    if (digits.length > 10) {
      return digits.substring(digits.length - 10);
    }
    return digits;
  }

  bool verifyPassword(String input) {
    if (passwordHash.isEmpty) return true;
    return passwordHash == hashPassword(input);
  }

  factory Student.fromMap(String docId, Map<String, dynamic> map) {
    return Student(
      docId: docId,
      studentId: (map['studentId'] ?? '').toString().trim(),
      name: (map['name'] ?? '').toString().trim(),
      mobile: normalizeMobile((map['mobile'] ?? '').toString()),
      branch: (map['branch'] ?? 'Early Steps').toString().trim(),
      passwordHash: (map['passwordHash'] ?? '').toString(),
      monthlyFeeAmount: (map['monthlyFeeAmount'] as num?)?.toDouble() ?? 1000.0,
      active: map['active'] as bool? ?? true,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'studentId': studentId,
      'name': name,
      'mobile': normalizeMobile(mobile),
      'branch': branch,
      'passwordHash': passwordHash,
      'monthlyFeeAmount': monthlyFeeAmount,
      'active': active,
    };
  }

  Student copyWith({
    String? docId,
    String? studentId,
    String? name,
    String? mobile,
    String? branch,
    String? passwordHash,
    double? monthlyFeeAmount,
    bool? active,
  }) {
    return Student(
      docId: docId ?? this.docId,
      studentId: studentId ?? this.studentId,
      name: name ?? this.name,
      mobile: mobile ?? this.mobile,
      branch: branch ?? this.branch,
      passwordHash: passwordHash ?? this.passwordHash,
      monthlyFeeAmount: monthlyFeeAmount ?? this.monthlyFeeAmount,
      active: active ?? this.active,
    );
  }
}
