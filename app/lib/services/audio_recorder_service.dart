import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

enum StartRecordingResult { started, permissionDenied, failed }

class AudioRecorderService {
  final AudioRecorder _recorder = AudioRecorder();
  String? _currentPath;

  Future<StartRecordingResult> start() async {
    try {
      if (await _recorder.isRecording()) {
        await _recorder.cancel();
      }
      if (!await _recorder.hasPermission()) {
        return StartRecordingResult.permissionDenied;
      }

      final directory = await getTemporaryDirectory();
      final path =
          '${directory.path}${Platform.pathSeparator}'
          'sale_${DateTime.now().millisecondsSinceEpoch}.m4a';

      await _recorder.start(
        const RecordConfig(
          encoder: AudioEncoder.aacLc,
          bitRate: 128000,
          sampleRate: 44100,
          numChannels: 1,
          echoCancel: true,
          noiseSuppress: true,
        ),
        path: path,
      );
      _currentPath = path;
      return StartRecordingResult.started;
    } catch (_) {
      return StartRecordingResult.failed;
    }
  }

  Future<String?> stop() async {
    try {
      final path = await _recorder.stop();
      final result = (path != null && path.isNotEmpty) ? path : _currentPath;
      _currentPath = null;
      return result;
    } catch (_) {
      _currentPath = null;
      return null;
    }
  }

  Future<void> cancel() async {
    try {
      await _recorder.cancel();
    } catch (_) {
      // Nothing was being recorded.
    }
    _currentPath = null;
  }

  Future<void> cleanupOldRecordings() async {
    try {
      final directory = await getTemporaryDirectory();
      final cutoff = DateTime.now().subtract(const Duration(hours: 24));
      await for (final entity in directory.list()) {
        if (entity is! File) {
          continue;
        }
        final name = entity.uri.pathSegments.last;
        if (!name.startsWith('sale_') || !name.endsWith('.m4a')) {
          continue;
        }
        try {
          final stat = await entity.stat();
          if (stat.modified.isBefore(cutoff)) {
            await entity.delete();
          }
        } catch (_) {
          // Another cleanup pass can try again later.
        }
      }
    } catch (_) {
      // The OS also clears the app's temporary directory.
    }
  }

  Future<void> dispose() => _recorder.dispose();
}
