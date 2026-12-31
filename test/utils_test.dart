import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ethio_tutor/utils/temp_file_cleanup.dart';

void main() {
  late Directory dir;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('ethio_tutor_test_');
  });

  tearDown(() async {
    if (await dir.exists()) {
      await dir.delete(recursive: true);
    }
  });

  test('does not throw when the directory does not exist', () async {
    final missing = Directory('${dir.path}/does_not_exist');
    await expectLater(cleanOldTempFiles(missing), completes);
  });

  test('leaves a directory with no files untouched', () async {
    await expectLater(cleanOldTempFiles(dir), completes);
    expect(await dir.list().length, 0);
  });

  test('deletes files older than maxAge and keeps recent ones', () async {
    final oldFile = File('${dir.path}/old.m4a')..writeAsBytesSync([1, 2, 3]);
    final newFile = File('${dir.path}/new.m4a')..writeAsBytesSync([4, 5, 6]);
    await oldFile
        .setLastModified(DateTime.now().subtract(const Duration(hours: 2)));

    await cleanOldTempFiles(dir, maxAge: const Duration(minutes: 30));

    expect(await oldFile.exists(), isFalse);
    expect(await newFile.exists(), isTrue);
  });

  test('does not delete files newer than maxAge', () async {
    final recent = File('${dir.path}/recent.m4a')..writeAsBytesSync([1]);

    await cleanOldTempFiles(dir, maxAge: const Duration(hours: 1));

    expect(await recent.exists(), isTrue);
  });
}
