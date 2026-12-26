/// Application-wide constants and configurable settings for IITMA.
class AppConfig {
  AppConfig._();

  static const String instituteName = 'Indian Institute of Traditional Martial Arts';
  static const String instituteShortName = 'IITMA';

  static const List<String> branches = ['Early Steps', 'BHS'];

  /// UPI ID (VPA) for receiving monthly fees.
  /// Override at build time via: --dart-define=IITMA_UPI_ID=yourid@bank
  static const String upiVpa = String.fromEnvironment(
    'IITMA_UPI_ID',
    defaultValue: '[IITMA_UPI_ID]',
  );

  /// UPI Phone number for GPay / PhonePe / Paytm.
  static const String upiPhone = String.fromEnvironment(
    'IITMA_UPI_PHONE',
    defaultValue: '9941233343',
  );

  static const String upiPayeeName = 'IITMA';

  /// Default monthly fee in INR when a student record does not specify one.
  static const double defaultMonthlyFee = 1000.0;

  /// Domain suffix appended when mapping an Admin User ID to Firebase Auth email.
  static const String adminEmailDomain = 'iitma.local';

  /// Google Sheet ID for live student & fee sync (Early Steps / BHS).
  static const String defaultGoogleSheetId =
      '1ZS2e46mZpffUcBz2sXsiC-CblLX0Bq1N30X2EmfebSw';

  /// Apps Script Web App URL for pushing app edits back to Google Sheets.
  static const String appsScriptUrl = String.fromEnvironment(
    'IITMA_APPS_SCRIPT_URL',
    defaultValue: '',
  );
}
