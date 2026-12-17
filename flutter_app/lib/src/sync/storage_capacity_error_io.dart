import 'dart:io';

import 'package:sqflite_common/sqlite_api.dart';

// Native error numbers used by supported hosts. POSIX reports ENOSPC (28);
// Windows reports ERROR_DISK_FULL (112) or ERROR_HANDLE_DISK_FULL (39).
bool isFileSystemCapacityCode(int? code, {required bool windows}) =>
    windows ? code == 39 || code == 112 : code == 28;

const int _sqliteFullResultCode = 13;

bool isStorageCapacityError(Object error) {
  if (error is FileSystemException) {
    final code = error.osError?.errorCode;
    return isFileSystemCapacityCode(code, windows: Platform.isWindows);
  }
  if (error is DatabaseException) {
    final code = error.getResultCode();
    // Extended SQLite result codes retain the primary code in the low byte.
    return code != null && (code & 0xff) == _sqliteFullResultCode;
  }
  return false;
}
