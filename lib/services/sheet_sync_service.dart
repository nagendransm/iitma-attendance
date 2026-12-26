import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../config/app_config.dart';
import '../models/attendance_record.dart';
import '../models/fee_payment.dart';
import '../models/student.dart';
import 'csv_import_service.dart';
import 'data_repository.dart';

/// Result of syncing students and fee statuses from the Google Sheet.
class SheetSyncResult {
  final int syncedCount;
  final List<String> warnings;
  final String? error;

  const SheetSyncResult({
    this.syncedCount = 0,
    this.warnings = const [],
    this.error,
  });

  bool get isSuccess => error == null;
}

/// Two-way sync between Google Sheets and [DataRepository] (Cloud Firestore):
/// - Pulls live CSV exports from Google Sheets into Firestore.
/// - Pushes student, fee, and attendance edits back to Google Sheets via
///   the deployed Google Apps Script Web App URL.
class SheetSyncService {
  static const _prefScriptUrl = 'iitma_apps_script_url';

  final DataRepository _repo;
  final http.Client _client;
  final String sheetId;
  String? _appsScriptUrlOverride;

  SheetSyncService({
    required DataRepository repository,
    http.Client? client,
    this.sheetId = AppConfig.defaultGoogleSheetId,
    String? appsScriptUrl,
  })  : _repo = repository,
        _client = client ?? http.Client(),
        _appsScriptUrlOverride = appsScriptUrl;

  Uri get exportCsvUri => Uri.parse(
        'https://docs.google.com/spreadsheets/d/$sheetId/export?format=csv&_ts=${DateTime.now().millisecondsSinceEpoch}',
      );

  Future<String> getAppsScriptUrl() async {
    if (_appsScriptUrlOverride != null && _appsScriptUrlOverride!.isNotEmpty) {
      return _appsScriptUrlOverride!;
    }
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(_prefScriptUrl) ?? '';
    return saved.isNotEmpty ? saved : AppConfig.appsScriptUrl;
  }

  Future<void> setAppsScriptUrl(String url) async {
    final trimmed = url.trim();
    _appsScriptUrlOverride = trimmed;
    final prefs = await SharedPreferences.getInstance();
    if (trimmed.isEmpty) {
      await prefs.remove(_prefScriptUrl);
    } else {
      await prefs.setString(_prefScriptUrl, trimmed);
    }
  }

  /// Pulls the latest rows from the Google Sheet and upserts them into Firestore.
  Future<SheetSyncResult> syncFromSheet({
    String defaultBranch = 'Early Steps',
    String adminId = 'sheet_sync',
    DateTime? forDate,
  }) async {
    try {
      final response = await _client.get(
        exportCsvUri,
        headers: const {'Cache-Control': 'no-cache'},
      );
      if (response.statusCode != 200) {
        return SheetSyncResult(
          error:
              'Could not fetch Google Sheet (HTTP ${response.statusCode}). '
              'Ensure the sheet is shared as "Anyone with the link can view".',
        );
      }

      final body = response.body;
      if (body.trimLeft().startsWith('<!DOCTYPE html') ||
          body.trimLeft().startsWith('<html')) {
        return const SheetSyncResult(
          error:
              'Google Sheet returned a login page instead of CSV. '
              'Set Sheet sharing to "Anyone with the link (Viewer)".',
        );
      }

      final parsed = CsvImportService.parseStudentsCsv(
        body,
        defaultBranch: defaultBranch,
      );

      final monthKey =
          AttendanceRecord.formatMonthKey(forDate ?? DateTime.now());

      final sheetDocIds = <String>{};
      for (final row in parsed.rows) {
        final saved = await _repo.upsertStudent(row.student);
        sheetDocIds.add(saved.docId);
        await _repo.updateFeeStatusByAdmin(
          student: saved,
          monthKey: monthKey,
          status: row.initialFeeStatus,
          adminId: adminId,
        );
      }

      // Deactivate students that were removed from the Google Sheet
      // (only when the sheet returned at least 1 valid student row).
      if (sheetDocIds.isNotEmpty) {
        final existing = await _repo.getStudents();
        for (final student in existing) {
          if (!sheetDocIds.contains(student.docId)) {
            await _repo.deleteStudent(student.docId);
          }
        }
      }

      return SheetSyncResult(
        syncedCount: parsed.rows.length,
        warnings: parsed.warnings,
      );
    } catch (e) {
      return SheetSyncResult(error: 'Sheet sync failed: $e');
    }
  }

  /// Pushes student profile and fee status updates back to the Google Sheet.
  /// Returns `true` if pushed, `false` if no Apps Script URL is configured.
  Future<bool> pushStudentToSheet({
    required Student student,
    required FeeStatus feeStatus,
    String? plainPassword,
  }) async {
    final url = await getAppsScriptUrl();
    if (url.isEmpty) return false;

    final sheetFeeLabel = feeStatus == FeeStatus.paid ? 'Paid' : 'Unpaid';
    final res = await _client.post(
      Uri.parse(url),
      headers: const {'Content-Type': 'application/json'},
      body: jsonEncode({
        'action': 'upsertStudent',
        'studentId': student.studentId,
        'name': student.name,
        'mobile': student.mobile,
        'branch': student.branch,
        'feeStatus': sheetFeeLabel,
        if (plainPassword != null && plainPassword.isNotEmpty)
          'plainPassword': plainPassword,
      }),
    );
    return res.statusCode >= 200 && res.statusCode < 400;
  }

  /// Appends a student's attendance row to the monthly Google Sheet tab
  /// (e.g. `December_2026`), creating the tab automatically if it doesn't exist.
  Future<bool> pushAttendanceToSheet(AttendanceRecord record) async {
    final url = await getAppsScriptUrl();
    if (url.isEmpty) return false;

    final monthTab = DateFormat('MMMM_yyyy').format(record.markedAt);
    final timeStr = DateFormat('h:mm a').format(record.markedAt);
    final dateStr = DateFormat('dd-MM-yyyy').format(record.markedAt);
    final dayStr = DateFormat('EEEE').format(record.markedAt);

    final res = await _client.post(
      Uri.parse(url),
      headers: const {'Content-Type': 'application/json'},
      body: jsonEncode({
        'action': 'markAttendance',
        'monthTab': monthTab,
        'studentId': record.studentId,
        'studentName': record.studentName,
        'status': record.statusLabel,
        'time': timeStr,
        'date': dateStr,
        'day': dayStr,
      }),
    );
    return res.statusCode >= 200 && res.statusCode < 400;
  }

  /// Clears attendance rows in all monthly Google Sheet tabs (preserving `Main`).
  Future<bool> resetAttendanceInSheet() async {
    final url = await getAppsScriptUrl();
    if (url.isEmpty) return false;

    final res = await _client.post(
      Uri.parse(url),
      headers: const {'Content-Type': 'application/json'},
      body: jsonEncode({'action': 'resetAttendance'}),
    );
    return res.statusCode >= 200 && res.statusCode < 400;
  }

  /// Fetches the live fee status & amount for a single student from Google Sheet
  /// (read-only) so the Student Dashboard always reflects sheet updates.
  Future<FeePayment?> fetchStudentFeeFromSheet({
    required Student student,
    required String monthKey,
  }) async {
    try {
      final response = await _client.get(
        exportCsvUri,
        headers: const {'Cache-Control': 'no-cache'},
      );
      if (response.statusCode != 200) return null;
      final body = response.body;
      if (body.trimLeft().startsWith('<!DOCTYPE html') ||
          body.trimLeft().startsWith('<html')) {
        return null;
      }

      final parsed = CsvImportService.parseStudentsCsv(
        body,
        defaultBranch: student.branch,
      );
      for (final row in parsed.rows) {
        if (row.student.studentId == student.studentId &&
            row.student.branch == student.branch) {
          return FeePayment(
            docId: FeePayment.buildDocId(student.docId, monthKey),
            studentDocId: student.docId,
            studentId: student.studentId,
            studentName: student.name,
            branch: student.branch,
            monthKey: monthKey,
            amount: row.student.monthlyFeeAmount,
            status: row.initialFeeStatus,
          );
        }
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  /// Looks up students directly from the live Google Sheet by 10-digit mobile
  /// number or Student ID. Returns `null` if the sheet is unreachable.
  Future<List<Student>?> findStudentsInSheet(String identifier) async {
    final trimmed = identifier.trim();
    if (trimmed.isEmpty) return [];

    try {
      final response = await _client.get(
        exportCsvUri,
        headers: const {'Cache-Control': 'no-cache'},
      );
      if (response.statusCode != 200) return null;
      final body = response.body;
      if (body.trimLeft().startsWith('<!DOCTYPE html') ||
          body.trimLeft().startsWith('<html')) {
        return null;
      }

      final parsed = CsvImportService.parseStudentsCsv(body);
      final normalizedDigits = Student.normalizeMobile(trimmed);
      if (normalizedDigits.length == 10) {
        final byMobile = parsed.rows
            .map((r) => r.student)
            .where((s) => s.mobile == normalizedDigits)
            .toList();
        if (byMobile.isNotEmpty) return byMobile;
      }

      return parsed.rows
          .map((r) => r.student)
          .where((s) => s.studentId == trimmed)
          .toList();
    } catch (_) {
      return null;
    }
  }
}
