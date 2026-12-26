/**
 * IITMA Two-Way Google Sheet Sync Web App
 *
 * Setup:
 * 1. Open your Google Sheet -> Extensions -> Apps Script.
 * 2. Paste this entire file and click Save.
 * 3. Click Deploy -> New deployment -> Select type: Web app.
 * 4. Execute as: "Me", Who has access: "Anyone".
 * 5. Copy the Web App URL and paste it in the IITMA App (Admin -> Sheet Sync Settings).
 */

function doPost(e) {
  try {
    var payload = JSON.parse(e.postData.contents);
    var ss = SpreadsheetApp.getActiveSpreadsheet();
    var sheet = ss.getSheetByName('Main') || ss.getSheets()[0];

    if (payload.action === 'upsertStudent' || payload.action === 'updateFeeStatus') {
      upsertMainRow(sheet, payload);
      return jsonResponse({ ok: true });
    }

    if (payload.action === 'markAttendance') {
      appendAttendanceRow(ss, payload);
      return jsonResponse({ ok: true });
    }

    if (payload.action === 'resetAttendance') {
      resetAttendanceTabs(ss);
      return jsonResponse({ ok: true });
    }

    return jsonResponse({ ok: false, error: 'Unknown action' });
  } catch (err) {
    return jsonResponse({ ok: false, error: err.toString() });
  }
}

function upsertMainRow(sheet, payload) {
  var data = sheet.getDataRange().getValues();
  var headers = data[0].map(function (h) {
    return String(h).trim().toLowerCase();
  });

  var idCol = findCol(headers, ['student id', 'studentid', 'id'], 0);
  var nameCol = findCol(headers, ['student name', 'name'], 1);
  var mobileCol = findCol(headers, ['mobile', 'phone', 'mobile number'], 2);
  var branchCol = findCol(headers, ['branch'], 3);
  var feesCol = findCol(headers, ['fees', 'fee', 'fee status'], 4);
  var passCol = findCol(headers, ['password', 'pass'], 5);

  var targetId = String(payload.studentId || '').trim();
  var rowIndex = -1;
  for (var i = 1; i < data.length; i++) {
    if (String(data[i][idCol]).trim() === targetId) {
      rowIndex = i + 1; // 1-indexed
      break;
    }
  }

  if (rowIndex === -1) {
    var newRow = [];
    for (var c = 0; c < Math.max(headers.length, 6); c++) newRow.push('');
    newRow[idCol] = targetId;
    newRow[nameCol] = payload.name || '';
    newRow[mobileCol] = payload.mobile || '';
    newRow[branchCol] = payload.branch || 'Early Steps';
    newRow[feesCol] = payload.feeStatus || 'Unpaid';
    newRow[passCol] = payload.plainPassword || 'pass123';
    sheet.appendRow(newRow);
  } else {
    if (payload.name !== undefined && payload.name !== null) {
      sheet.getRange(rowIndex, nameCol + 1).setValue(payload.name);
    }
    if (payload.mobile !== undefined && payload.mobile !== null) {
      sheet.getRange(rowIndex, mobileCol + 1).setValue(payload.mobile);
    }
    if (payload.branch !== undefined && payload.branch !== null) {
      sheet.getRange(rowIndex, branchCol + 1).setValue(payload.branch);
    }
    if (payload.feeStatus !== undefined && payload.feeStatus !== null) {
      sheet.getRange(rowIndex, feesCol + 1).setValue(payload.feeStatus);
    }
    if (payload.plainPassword) {
      sheet.getRange(rowIndex, passCol + 1).setValue(payload.plainPassword);
    }
  }
}

function appendAttendanceRow(ss, payload) {
  var tabName = payload.monthTab || 'Attendance';
  var sheet = ss.getSheetByName(tabName);
  if (!sheet) {
    sheet = ss.insertSheet(tabName);
    sheet.appendRow(['Student ID', 'Student Name', 'Attendance Status', 'Time', 'Date', 'Day']);
  } else if (sheet.getLastRow() >= 1 && !sheet.getRange(1, 6).getValue()) {
    sheet.getRange(1, 6).setValue('Day');
  }
  sheet.appendRow([
    payload.studentId || '',
    payload.studentName || '',
    payload.status || 'Present',
    payload.time || '',
    payload.date || '',
    payload.day || ''
  ]);
}

function resetAttendanceTabs(ss) {
  var sheets = ss.getSheets();
  for (var i = 0; i < sheets.length; i++) {
    var s = sheets[i];
    if (s.getName() === 'Main') continue;
    var lastRow = s.getLastRow();
    if (lastRow > 1) {
      s.deleteRows(2, lastRow - 1);
    }
  }
}

function findCol(headers, candidates, fallback) {
  for (var i = 0; i < candidates.length; i++) {
    var idx = headers.indexOf(candidates[i]);
    if (idx !== -1) return idx;
  }
  return fallback;
}

function jsonResponse(obj) {
  return ContentService
    .createTextOutput(JSON.stringify(obj))
    .setMimeType(ContentService.MimeType.JSON);
}
