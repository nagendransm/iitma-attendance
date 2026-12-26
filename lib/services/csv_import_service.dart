import 'package:csv/csv.dart';

import '../config/app_config.dart';
import '../models/fee_payment.dart';
import '../models/student.dart';

/// Parsed student row along with initial fee status from the Google Sheet.
class ParsedStudentRow {
  final Student student;
  final FeeStatus initialFeeStatus;

  const ParsedStudentRow({
    required this.student,
    required this.initialFeeStatus,
  });
}

/// Result of parsing a CSV export of the IITMA Google Sheet.
class CsvImportResult {
  final List<ParsedStudentRow> rows;
  final List<String> warnings;

  const CsvImportResult({required this.rows, required this.warnings});
}

/// Parses CSV exports matching the "Early Steps" / "BHS" Google Sheet format:
/// `Student ID, Student Name, Mobile, Branch, Fees , Password`
class CsvImportService {
  CsvImportService._();

  static CsvImportResult parseStudentsCsv(
    String csvContent, {
    String defaultBranch = 'Early Steps',
  }) {
    final warnings = <String>[];
    final rows = <ParsedStudentRow>[];
    final seenIds = <String, int>{};

    final parsed = csv.decode(csvContent);
    if (parsed.isEmpty) {
      return const CsvImportResult(rows: [], warnings: ['CSV is empty.']);
    }

    // Build header index map (case-insensitive, trimmed)
    final headerRow = parsed.first
        .map((cell) => cell.toString().trim().toLowerCase())
        .toList();

    int colIndex(List<String> candidates, int fallback) {
      for (final c in candidates) {
        final idx = headerRow.indexOf(c);
        if (idx != -1) return idx;
      }
      return fallback;
    }

    final idIdx = colIndex(['student id', 'studentid', 'id'], 0);
    final nameIdx = colIndex(['student name', 'name'], 1);
    final mobileIdx = colIndex(['mobile', 'phone', 'mobile number'], 2);
    final branchIdx = colIndex(['branch'], 3);
    final passIdx = colIndex(['password', 'pass'], 5);

    // The sheet can have both a Fee Status column ("Paid"/"Unpaid") and a
    // Fee Amount column ("1200") named "Fees". Collect all matching indices.
    final feeColIndices = <int>[];
    for (var idx = 0; idx < headerRow.length; idx++) {
      final h = headerRow[idx];
      if (h == 'fees' ||
          h == 'fee' ||
          h == 'fee status' ||
          h == 'fee amount' ||
          h == 'amount') {
        feeColIndices.add(idx);
      }
    }
    if (feeColIndices.isEmpty) {
      feeColIndices.add(4);
    }

    for (var i = 1; i < parsed.length; i++) {
      final row = parsed[i];
      if (row.isEmpty) continue;

      String cell(int idx) =>
          idx < row.length ? row[idx].toString().trim() : '';

      final studentId = cell(idIdx);
      final name = cell(nameIdx);
      if (studentId.isEmpty && name.isEmpty) continue;

      if (studentId.isEmpty || name.isEmpty) {
        warnings.add('Row ${i + 1}: Missing Student ID or Name — skipped.');
        continue;
      }

      if (seenIds.containsKey(studentId)) {
        warnings.add(
          'Row ${i + 1}: Duplicate Student ID "$studentId" ($name) — first seen on row ${seenIds[studentId]}.',
        );
      } else {
        seenIds[studentId] = i + 1;
      }

      final mobile = Student.normalizeMobile(cell(mobileIdx));
      if (mobile.isEmpty) {
        warnings.add('Row ${i + 1} ($name / $studentId): Blank mobile number.');
      }

      final rawBranch = cell(branchIdx);
      final branch = AppConfig.branches.contains(rawBranch)
          ? rawBranch
          : defaultBranch;

      var feeStatus = FeeStatus.pending;
      var feeAmount = AppConfig.defaultMonthlyFee;
      for (final fIdx in feeColIndices) {
        final rawFee = cell(fIdx);
        if (rawFee.isEmpty) continue;
        final numeric = double.tryParse(rawFee);
        if (numeric != null && numeric > 0) {
          feeAmount = numeric;
        } else {
          feeStatus = FeePayment.parseStatus(rawFee);
        }
      }

      final rawPass = cell(passIdx);
      final passwordHash =
          rawPass.isEmpty ? '' : Student.hashPassword(rawPass);

      final docId = '${branch.replaceAll(' ', '_')}_$studentId';
      rows.add(
        ParsedStudentRow(
          student: Student(
            docId: docId,
            studentId: studentId,
            name: name,
            mobile: mobile,
            branch: branch,
            passwordHash: passwordHash,
            monthlyFeeAmount: feeAmount,
            active: true,
          ),
          initialFeeStatus: feeStatus,
        ),
      );
    }

    return CsvImportResult(rows: rows, warnings: warnings);
  }
}
