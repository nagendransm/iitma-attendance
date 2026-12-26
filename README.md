# IITMA Attendance & Fee Management

Android mobile application built with **Flutter** and **Firebase** for the **Indian Institute of Traditional Martial Arts (IITMA)**, supporting the **Early Steps** and **BHS** branches.

## Features

- **Student Login & Shared Mobile Support**
  - Students look up their profile using either a **10-digit Mobile Number** or **Individual Student ID**.
  - When multiple students (e.g., siblings) share the same mobile number, a **Profile Picker** lets each student log in and mark attendance individually.
  - **One-Tap Daily Attendance** with duplicate check-in prevention for the same date, plus full **Monthly Attendance History** view.
- **Fee Reminder & In-App UPI QR Payment**
  - Displays current month's fee status (`Pending`, `Overdue`, `Paid`) on the student dashboard.
  - Generates an in-app **UPI QR Code** (pre-filled with institute VPA, amount, and `<StudentID>-<MonthKey>` note) alongside **Copy UPI ID** and **Open UPI App** actions.
- **Admin Portal**
  - Branch filter (`All`, `Early Steps`, `BHS`) across **Monthly Results**, **Students**, and **Fees**.
  - Full-screen **Student Profile** view to inspect and edit student details, reset passwords, update fee status, and add/toggle attendance for any date.
  - **Remember Me** support on Admin Login.
- **Two-Way Google Sheets Sync**
  - Pulls new/updated students and fee statuses from Google Sheets (`SheetSyncService`) with duplicate Student ID alerts.
  - Pushes student updates, fee updates, and monthly attendance logs (auto-creating monthly tabs such as `December_2026`) back to Google Sheets via `google_apps_script.gs`.
- **Admission & About Us**
  - Home screen **New Applicants — Admission Form** link for parents.
  - **About Us** page inside Student Login with Master Manikandan's profile, tournament highlights, and embedded training video (`youtube_player_flutter`).

## Project Structure

```text
lib/
├── config/app_config.dart          # Branch constants & --dart-define config
├── models/                         # Student, AttendanceRecord, FeePayment, MonthlyReport
├── services/                       # AuthService, DataRepository, SheetSyncService, UpiService, CsvImportService
└── screens/
    ├── role_selection_screen.dart
    ├── student/                    # Login, Profile Picker, Dashboard, About Us
    └── admin/                      # Login, Dashboard, Monthly Results, Students, Fees, Student Profile
```

## Setup & Build

1. Place your Firebase Android config at `android/app/google-services.json`.
2. Deploy Firestore rules (`firestore.rules`) and enable **Email/Password** and **Anonymous** sign-in in Firebase Authentication.
3. Deploy `google_apps_script.gs` as a Google Apps Script Web App bound to your Google Sheet.
4. Run tests and build the APK:
   ```powershell
   flutter analyze
   flutter test
   flutter build apk --release --dart-define=IITMA_UPI_ID=yourid@bank --dart-define=IITMA_APPS_SCRIPT_URL=https://script.google.com/macros/s/YOUR_ID/exec
   ```
