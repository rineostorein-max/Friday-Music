import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:musify/utilities/atomic_audio_download.dart';

void main() {
  late Directory directory;
  late File target;
  setUp(() async {
    directory = await Directory.systemTemp.createTemp('lokify-atomic-');
    target = File('${directory.path}/offline.audio');
  });
  tearDown(() => directory.delete(recursive: true));

  test('publishes a complete audio file with all chunks in order', () async {
    await writeAudioDownload(
      target,
      Stream.fromIterable([
        [1, 2],
        [],
        [3, 4],
      ]),
    );
    expect(await target.readAsBytes(), [1, 2, 3, 4]);
    expect(await File('${target.path}.part').exists(), isFalse);
  });

  Stream<List<int>> interrupted() async* {
    yield [1, 2];
    throw const FileSystemException('Interrupted');
  }

  test('a broken stream leaves no partial playable file', () async {
    await expectLater(
      writeAudioDownload(target, interrupted()),
      throwsA(isA<FileSystemException>()),
    );
    expect(await target.exists(), isFalse);
    expect(await File('${target.path}.part').exists(), isFalse);
  });

  test('a retry with no bytes preserves the last good audio', () async {
    await target.writeAsBytes([9]);
    await expectLater(
      writeAudioDownload(target, const Stream.empty()),
      throwsA(isA<FileSystemException>()),
    );
    expect(await target.readAsBytes(), [9]);
    expect(await File('${target.path}.part').exists(), isFalse);
  });
}
