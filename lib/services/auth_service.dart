import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

import '../config/app_config.dart';
import '../models/student.dart';
import 'data_repository.dart';
import 'sheet_sync_service.dart';

/// Result of a student lookup by mobile number or student ID.
class StudentLookupResult {
  final List<Student> matches;
  final String? error;

  const StudentLookupResult({this.matches = const [], this.error});

  bool get isSingleMatch => matches.length == 1;
  bool get isMultipleMatches => matches.length > 1;
  bool get isEmpty => matches.isEmpty;
}

/// Manages Admin and Student authentication state.
class AuthService extends ChangeNotifier {
  final DataRepository _repo;
  final SheetSyncService? _sheetSync;
  final FirebaseAuth? _auth;
  final FirebaseFirestore? _db;

  Student? _currentStudent;
  String? _currentAdminId;
  bool _isAdmin = false;

  AuthService({
    required DataRepository repository,
    SheetSyncService? sheetSyncService,
    FirebaseAuth? firebaseAuth,
    FirebaseFirestore? firestore,
  })  : _repo = repository,
        _sheetSync = sheetSyncService,
        _auth = firebaseAuth,
        _db = firestore;

  Student? get currentStudent => _currentStudent;
  String? get currentAdminId => _currentAdminId;
  bool get isAdmin => _isAdmin;
  bool get isLoggedIn => _currentStudent != null || _isAdmin;

  /// Ensures a Firebase session exists (anonymous for students) so Firestore rules allow scoped reads/writes.
  Future<void> _ensureStudentFirebaseSession() async {
    final auth = _auth;
    if (auth == null) return;
    if (auth.currentUser == null) {
      await auth.signInAnonymously();
    }
  }

  /// Looks up students by either 10-digit Mobile Number or individual Student ID.
  Future<StudentLookupResult> lookupStudents(String identifier) async {
    final trimmed = identifier.trim();
    if (trimmed.isEmpty) {
      return const StudentLookupResult(
        error: 'Please enter your Mobile Number or Student ID.',
      );
    }

    await _ensureStudentFirebaseSession();

    // Check live Google Sheet first so newly added students or updated
    // passwords in the Sheet work immediately on login.
    if (_sheetSync != null) {
      final sheetMatches = await _sheetSync.findStudentsInSheet(trimmed);
      if (sheetMatches != null) {
        if (sheetMatches.isNotEmpty) {
          return StudentLookupResult(matches: sheetMatches);
        }
        return const StudentLookupResult(
          error: 'No active student found for that Mobile Number or Student ID.',
        );
      }
    }

    final normalizedDigits = Student.normalizeMobile(trimmed);
    // Treat 10-digit numbers as mobile numbers first; otherwise check Student ID.
    if (normalizedDigits.length == 10) {
      final byMobile = await _repo.findStudentsByMobile(normalizedDigits);
      if (byMobile.isNotEmpty) {
        return StudentLookupResult(matches: byMobile);
      }
    }

    final byId = await _repo.findStudentById(trimmed);
    if (byId != null) {
      return StudentLookupResult(matches: [byId]);
    }

    return const StudentLookupResult(
      error: 'No active student found for that Mobile Number or Student ID.',
    );
  }

  /// Logs in a specific [Student] profile after optional password check.
  bool loginStudent(Student student, {String? password}) {
    if (password != null && !student.verifyPassword(password)) {
      return false;
    }
    _currentStudent = student;
    _isAdmin = false;
    _currentAdminId = null;
    notifyListeners();
    return true;
  }

  /// Authenticates an Admin using User ID (or email) and password via Firebase Auth.
  Future<String?> loginAdmin({
    required String userId,
    required String password,
  }) async {
    final trimmedId = userId.trim();
    if (trimmedId.isEmpty || password.isEmpty) {
      return 'Admin User ID and password are required.';
    }

    final auth = _auth ?? FirebaseAuth.instance;
    final db = _db ?? FirebaseFirestore.instance;
    final email = trimmedId.contains('@')
        ? trimmedId
        : '$trimmedId@${AppConfig.adminEmailDomain}';

    try {
      final cred = await auth.signInWithEmailAndPassword(
        email: email,
        password: password,
      );
      final uid = cred.user?.uid;
      if (uid == null) {
        return 'Authentication failed. Please try again.';
      }

      final adminDoc = await db.collection('admins').doc(uid).get();
      if (!adminDoc.exists) {
        await auth.signOut();
        return 'This account is not authorized as an IITMA Admin.';
      }

      _isAdmin = true;
      _currentAdminId =
          (adminDoc.data()?['adminId'] ?? trimmedId).toString();
      _currentStudent = null;
      notifyListeners();
      return null;
    } on FirebaseAuthException catch (e) {
      return e.message ?? 'Invalid Admin credentials.';
    }
  }

  Future<void> logout() async {
    _currentStudent = null;
    _currentAdminId = null;
    _isAdmin = false;
    if (_auth != null && _auth.currentUser != null) {
      await _auth.signOut();
    }
    notifyListeners();
  }
}
