import 'dart:io';

/// Publish a completed file only after the stream and disk writes succeed.
Future<void> writeAudioDownload(File target, Stream<List<int>> chunks) async {
  final pending = File('${target.path}.part');
  RandomAccessFile? writer;
  var length = 0;
  try {
    writer = await pending.open(mode: FileMode.writeOnly);
    await for (final chunk in chunks.timeout(const Duration(seconds: 45))) {
      if (chunk.isEmpty) continue;
      await writer.writeFrom(chunk);
      length += chunk.length;
    }
    if (length == 0) throw const FileSystemException('Empty audio download');
    await writer.flush();
    await writer.close();
    writer = null;
    await pending.rename(target.path);
  } finally {
    if (writer != null) {
      try {
        await writer.close();
      } on FileSystemException {
        // Preserve the original failure.
      }
    }
    if (await pending.exists()) await pending.delete();
  }
}
