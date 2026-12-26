import 'package:url_launcher/url_launcher.dart';

import '../config/app_config.dart';

/// Builds and launches UPI payment deep links (`upi://pay`) for monthly fees.
class UpiService {
  UpiService._();

  static Uri buildUpiUri({
    required String studentId,
    required String monthKey,
    required double amount,
    String? vpaOverride,
  }) {
    final vpa = vpaOverride ?? AppConfig.upiVpa;
    return Uri(
      scheme: 'upi',
      host: 'pay',
      queryParameters: {
        'pa': vpa,
        'pn': AppConfig.upiPayeeName,
        'am': amount.toStringAsFixed(2),
        'cu': 'INR',
        'tn': '$studentId-$monthKey',
      },
    );
  }

  /// Opens an installed UPI app (GPay, PhonePe, Paytm, etc.).
  /// Returns true if the system launched a UPI handler, false otherwise.
  static Future<bool> launchUpiPayment({
    required String studentId,
    required String monthKey,
    required double amount,
  }) async {
    if (AppConfig.upiVpa == '[IITMA_UPI_ID]' || AppConfig.upiVpa.isEmpty) {
      return false;
    }
    final uri = buildUpiUri(
      studentId: studentId,
      monthKey: monthKey,
      amount: amount,
    );
    return launchUrl(uri, mode: LaunchMode.externalApplication);
  }
}
