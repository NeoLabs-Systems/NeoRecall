import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:neorecall/src/sync/storage_capacity_error.dart';
import 'package:neorecall/src/sync/storage_capacity_error_io.dart'
    show isFileSystemCapacityCode;

void main() {
  test('file system error numbers belong to their platform', () {
    for (final code in [null, 13, 28, 39, 112]) {
      expect(isFileSystemCapacityCode(code, windows: false), code == 28);
      expect(
        isFileSystemCapacityCode(code, windows: true),
        code == 39 || code == 112,
      );
    }
  });

  test('only explicit operating-system capacity errors are storage full', () {
    expect(
      isStorageCapacityError(
        FileSystemException(
          'write',
          '',
          OSError('full', Platform.isWindows ? 112 : 28),
        ),
      ),
      isTrue,
    );
    expect(
      isStorageCapacityError(
        const FileSystemException('write', '', OSError('denied', 13)),
      ),
      isFalse,
    );
    expect(isStorageCapacityError(StateError('database unavailable')), isFalse);
  });
}
