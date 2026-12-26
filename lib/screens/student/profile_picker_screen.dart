import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../models/student.dart';
import '../../services/auth_service.dart';
import 'student_dashboard_screen.dart';

/// Displays all students sharing the same mobile number so each can mark
/// attendance and view fees individually.
class ProfilePickerScreen extends StatelessWidget {
  final String mobile;
  final List<Student> students;

  const ProfilePickerScreen({
    super.key,
    required this.mobile,
    required this.students,
  });

  Future<void> _selectStudent(BuildContext context, Student student) async {
    final auth = context.read<AuthService>();
    String? password;

    if (student.passwordHash.isNotEmpty) {
      final ctrl = TextEditingController();
      password = await showDialog<String>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text('Password for ${student.name}'),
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
              child: const Text('Login'),
            ),
          ],
        ),
      );
      if (password == null || !context.mounted) return;
    }

    final ok = auth.loginStudent(student, password: password);
    if (!context.mounted) return;

    if (!ok) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Incorrect password for ${student.name}.')),
      );
      return;
    }

    await Navigator.of(context).pushReplacement(
      MaterialPageRoute(
        builder: (_) => StudentDashboardScreen(student: student),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Select Your Profile')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            color: Theme.of(context).colorScheme.primaryContainer,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                'Multiple students are registered with $mobile. '
                'Tap your name below to mark your own attendance.',
                style: Theme.of(context).textTheme.bodyMedium,
              ),
            ),
          ),
          const SizedBox(height: 12),
          ...students.map(
            (s) => Card(
              margin: const EdgeInsets.only(bottom: 10),
              child: ListTile(
                leading: CircleAvatar(
                  child: Text(
                    s.name.isNotEmpty ? s.name[0].toUpperCase() : '?',
                  ),
                ),
                title: Text(
                  s.name,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                subtitle: Text('ID: ${s.studentId} • Branch: ${s.branch}'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => _selectStudent(context, s),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
