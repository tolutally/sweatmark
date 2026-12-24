import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sweatmark/services/account_storage.dart';
import 'package:sweatmark/services/storage_service.dart';

void main() {
  late Directory root;
  setUp(
      () async => root = await Directory.systemTemp.createTemp('draft-order-'));
  tearDown(() => root.delete(recursive: true));

  StorageService service(Future<Directory> Function() documentsDirectory) =>
      StorageService(
          account: AccountStorage('order-test',
              documentsDirectory: documentsDirectory));

  test('the last requested draft wins when its path resolves first', () async {
    final newerSaved = Completer<void>();
    // The older save's path resolves only after the newer save has finished, or
    // after a delay when the newer save is correctly queued behind it.
    final slow = service(() async {
      await Future.any([
        newerSaved.future,
        Future<void>.delayed(const Duration(milliseconds: 200)),
      ]);
      return root;
    });
    final fast = service(() async => root);

    final older = slow.saveDraftWorkout({'workoutName': 'older'});
    final newer = fast
        .saveDraftWorkout({'workoutName': 'newer'}).then(newerSaved.complete);
    await Future.wait([older, newer]);

    expect((await fast.getDraftWorkout())!['workoutName'], 'newer');
  });

  test('a failed path lookup does not block the next draft', () async {
    final failing = service(() async => throw const FileSystemException('no'));
    final working = service(() async => root);

    final failed = expectLater(
        failing.saveDraftWorkout({'workoutName': 'lost'}),
        throwsA(isA<FileSystemException>()));
    await working.saveDraftWorkout({'workoutName': 'kept'});
    await failed;

    expect((await working.getDraftWorkout())!['workoutName'], 'kept');
  });
}
