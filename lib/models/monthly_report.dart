import 'attendance_record.dart';
import 'student.dart';

/// Per-student monthly attendance summary.
class StudentMonthlySummary {
  final Student student;
  final int presentDays;
  final int absentDays;
  final int totalClassDays;

  const StudentMonthlySummary({
    required this.student,
    required this.presentDays,
    required this.absentDays,
    required this.totalClassDays,
  });

  double get attendancePercentage {
    if (totalClassDays == 0) return 0.0;
    return (presentDays / totalClassDays) * 100.0;
  }
}

/// Aggregated monthly attendance report for a branch (or all branches).
class MonthlyReport {
  final String monthKey;
  final String branchFilter;
  final int totalClassDays;
  final List<StudentMonthlySummary> summaries;

  const MonthlyReport({
    required this.monthKey,
    required this.branchFilter,
    required this.totalClassDays,
    required this.summaries,
  });

  /// Computes a monthly report from active students and attendance records.
  factory MonthlyReport.compute({
    required String monthKey,
    required String branchFilter,
    required List<Student> students,
    required List<AttendanceRecord> records,
  }) {
    final filteredStudents = branchFilter == 'All Branches'
        ? students.where((s) => s.active).toList()
        : students.where((s) => s.active && s.branch == branchFilter).toList();

    final filteredRecords = records.where((r) {
      if (r.monthKey != monthKey) return false;
      if (branchFilter != 'All Branches' && r.branch != branchFilter) {
        return false;
      }
      return true;
    }).toList();

    final distinctDates = filteredRecords.map((r) => r.date).toSet();
    final totalDays = distinctDates.length;

    final Map<String, List<AttendanceRecord>> byStudent = {};
    for (final rec in filteredRecords) {
      byStudent.putIfAbsent(rec.studentDocId, () => []).add(rec);
    }

    final summaries = filteredStudents.map((student) {
      final recs = byStudent[student.docId] ?? const [];
      final present =
          recs.where((r) => r.status == AttendanceStatus.present).length;
      final absent =
          recs.where((r) => r.status == AttendanceStatus.absent).length;
      return StudentMonthlySummary(
        student: student,
        presentDays: present,
        absentDays: absent,
        totalClassDays: totalDays,
      );
    }).toList()
      ..sort((a, b) => a.student.name.compareTo(b.student.name));

    return MonthlyReport(
      monthKey: monthKey,
      branchFilter: branchFilter,
      totalClassDays: totalDays,
      summaries: summaries,
    );
  }
}
