import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../models/student.dart';
import '../../services/auth_service.dart';
import 'about_us_screen.dart';
import 'profile_picker_screen.dart';
import 'student_dashboard_screen.dart';

/// Allows students to look up their account via Mobile Number or Student ID.
class StudentLoginScreen extends StatefulWidget {
  const StudentLoginScreen({super.key});

  @override
  State<StudentLoginScreen> createState() => _StudentLoginScreenState();
}

class _StudentLoginScreenState extends State<StudentLoginScreen> {
  final _identifierCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  bool _loading = false;
  String? _error;

  @override
  void dispose() {
    _identifierCtrl.dispose();
    _passwordCtrl.dispose();
    super.dispose();
  }

  Future<void> _handleLookup() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    final auth = context.read<AuthService>();
    try {
      final result = await auth.lookupStudents(_identifierCtrl.text);
      if (!mounted) return;

      if (result.error != null || result.isEmpty) {
        setState(() {
          _error = result.error ?? 'No matching student found.';
          _loading = false;
        });
        return;
      }

      if (result.isMultipleMatches) {
        setState(() => _loading = false);
        await Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => ProfilePickerScreen(
              mobile: _identifierCtrl.text.trim(),
              students: result.matches,
            ),
          ),
        );
        return;
      }

      final student = result.matches.first;
      await _verifyAndProceed(student);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'Lookup failed: $e';
        _loading = false;
      });
    }
  }

  Future<void> _verifyAndProceed(Student student) async {
    final auth = context.read<AuthService>();
    var password = _passwordCtrl.text;

    if (student.passwordHash.isNotEmpty && password.isEmpty) {
      setState(() => _loading = false);
      final entered = await _promptPassword(student);
      if (entered == null || !mounted) return;
      password = entered;
    }

    final ok = auth.loginStudent(
      student,
      password: student.passwordHash.isEmpty ? null : password,
    );

    if (!mounted) return;
    if (!ok) {
      setState(() {
        _error = 'Incorrect password for ${student.name}.';
        _loading = false;
      });
      return;
    }

    setState(() => _loading = false);
    await Navigator.of(context).pushReplacement(
      MaterialPageRoute(
        builder: (_) => StudentDashboardScreen(student: student),
      ),
    );
  }

  Future<String?> _promptPassword(Student student) async {
    final ctrl = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Enter Password for ${student.name}'),
        content: TextField(
          controller: ctrl,
          obscureText: true,
          autofocus: true,
          decoration: const InputDecoration(
            labelText: 'Password',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text),
            child: const Text('Continue'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Student Login'),
        actions: [
          TextButton.icon(
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const AboutUsScreen()),
              );
            },
            icon: const Icon(Icons.info_outline, color: Colors.white),
            label: const Text(
              'About Us',
              style: TextStyle(color: Colors.white),
            ),
          ),
        ],
      ),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Login with Mobile Number or Student ID',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 8),
                Text(
                  'If multiple students share a mobile number, you will be able to select your individual profile.',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                ),
                const SizedBox(height: 24),
                TextField(
                  controller: _identifierCtrl,
                  keyboardType: TextInputType.text,
                  decoration: const InputDecoration(
                    labelText: 'Mobile Number or Student ID',
                    hintText: 'e.g. 9600574007 or 63258',
                    prefixIcon: Icon(Icons.badge_outlined),
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: _passwordCtrl,
                  obscureText: true,
                  decoration: const InputDecoration(
                    labelText: 'Password (if single profile)',
                    prefixIcon: Icon(Icons.lock_outline),
                    border: OutlineInputBorder(),
                  ),
                ),
                if (_error != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    _error!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ],
                const SizedBox(height: 24),
                FilledButton(
                  onPressed: _loading ? null : _handleLookup,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    child: _loading
                        ? const SizedBox(
                            height: 20,
                            width: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Text('Continue'),
                  ),
                ),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => const AboutUsScreen(),
                      ),
                    );
                  },
                  icon: const Icon(Icons.info_outline),
                  label: const Padding(
                    padding: EdgeInsets.symmetric(vertical: 12),
                    child: Text('About Us & Training Video'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
