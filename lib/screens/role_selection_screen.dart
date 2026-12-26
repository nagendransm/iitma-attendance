import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../config/app_config.dart';
import 'admin/admin_login_screen.dart';
import 'student/student_login_screen.dart';

/// Modern entry screen with Student Login, New Applicant Admission Form, and
/// top-corner Admin Login.
class RoleSelectionScreen extends StatelessWidget {
  const RoleSelectionScreen({super.key});

  static final Uri _admissionFormUri =
      Uri.parse('https://forms.gle/2gU4ALBh7WNVixbs9');

  Future<void> _openAdmissionForm(BuildContext context) async {
    final launched = await launchUrl(
      _admissionFormUri,
      mode: LaunchMode.externalApplication,
    );
    if (!launched && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not open admission form link.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Color(0xFF0B1F44),
              Color(0xFF13336B),
              Color(0xFFF4F6FB),
              Color(0xFFF4F6FB),
            ],
            stops: [0.0, 0.34, 0.34, 1.0],
          ),
        ),
        child: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    IconButton.filledTonal(
                      tooltip: 'Admin Login',
                      style: IconButton.styleFrom(
                        backgroundColor: Colors.white.withValues(alpha: 0.14),
                        foregroundColor: Colors.white,
                      ),
                      icon: const Icon(Icons.admin_panel_settings_outlined),
                      onPressed: () {
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => const AdminLoginScreen(),
                          ),
                        );
                      },
                    ),
                  ],
                ),
              ),
              Expanded(
                child: Center(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 440),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Card(
                            elevation: 8,
                            shadowColor:
                                const Color(0xFF0B1F44).withValues(alpha: 0.18),
                            child: Padding(
                              padding: const EdgeInsets.all(24),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Center(
                                    child: Container(
                                      padding: const EdgeInsets.all(4),
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        border: Border.all(
                                          color: const Color(0xFFD4AF37),
                                          width: 2.5,
                                        ),
                                      ),
                                      child: ClipOval(
                                        child: Image.asset(
                                          'assets/images/iitma_logo_inside.jpg',
                                          width: 108,
                                          height: 108,
                                          fit: BoxFit.cover,
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 16),
                                  Text(
                                    AppConfig.instituteShortName,
                                    textAlign: TextAlign.center,
                                    style:
                                        theme.textTheme.headlineMedium?.copyWith(
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: 1.5,
                                      color: const Color(0xFF0B1F44),
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    AppConfig.instituteName,
                                    textAlign: TextAlign.center,
                                    style: theme.textTheme.bodyMedium?.copyWith(
                                      color: theme.colorScheme.onSurfaceVariant,
                                    ),
                                  ),
                                  const SizedBox(height: 24),
                                  FilledButton.icon(
                                    onPressed: () {
                                      Navigator.of(context).push(
                                        MaterialPageRoute(
                                          builder: (_) =>
                                              const StudentLoginScreen(),
                                        ),
                                      );
                                    },
                                    icon: const Icon(Icons.how_to_reg),
                                    label: const Padding(
                                      padding:
                                          EdgeInsets.symmetric(vertical: 15),
                                      child: Text('Student Login'),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: 16),
                          Card(
                            child: Padding(
                              padding: const EdgeInsets.all(20),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Row(
                                    children: [
                                      const Icon(
                                        Icons.assignment_ind_outlined,
                                        color: Color(0xFF0B1F44),
                                      ),
                                      const SizedBox(width: 8),
                                      Text(
                                        'New Applicants — Admission Form',
                                        style: theme.textTheme.titleMedium
                                            ?.copyWith(
                                          fontWeight: FontWeight.bold,
                                          color: const Color(0xFF0B1F44),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 10),
                                  const Text(
                                    'Dear Parents,\n\n'
                                    'Kindly fill out the Google Form for your child’s admission process to our institute.\n'
                                    'Please submit the required details through the link at your earliest convenience, so we can proceed further.\n\n'
                                    'Thank you for your cooperation and continued support.\n\n'
                                    '– Management, IIT Martial Arts',
                                    style: TextStyle(height: 1.45),
                                  ),
                                  const SizedBox(height: 14),
                                  OutlinedButton.icon(
                                    onPressed: () =>
                                        _openAdmissionForm(context),
                                    icon: const Icon(Icons.open_in_new),
                                    label: const Padding(
                                      padding:
                                          EdgeInsets.symmetric(vertical: 12),
                                      child: Text('Fill Admission Google Form'),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
