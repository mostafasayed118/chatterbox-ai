import 'dart:io';
import 'dart:typed_data';

import 'package:fc_native_video_thumbnail/fc_native_video_thumbnail.dart';
import 'package:fc_native_video_thumbnail/fc_native_video_thumbnail_platform_interface.dart';
import 'package:path_provider/path_provider.dart';
import 'package:video_player/video_player.dart';

import '../../domain/ports/video_frame_port.dart';

/// Native video frame extraction: video_player supplies the duration, the
/// thumbnail plugin captures at 10/50/90% (or evenly spaced for other counts).
final class NativeVideoFrameAdapter implements VideoFramePort {
  const NativeVideoFrameAdapter();

  @override
  Future<List<Uint8List>> extractFrames(
    Uint8List bytes, {
    required String fileName,
    required int count,
    required int maxDimension,
  }) async {
    final Directory directory = await getTemporaryDirectory();
    final File source = File(
      '${directory.path}${Platform.pathSeparator}'
      'video_${DateTime.now().microsecondsSinceEpoch}_${_safeName(fileName)}',
    );
    await source.writeAsBytes(bytes, flush: true);
    final VideoPlayerController controller = VideoPlayerController.file(source);
    try {
      await controller.initialize();
      final Duration duration = controller.value.duration;
      if (duration <= Duration.zero) {
        throw const VideoFrameFailure('The video duration is unusable.');
      }
      final List<Uint8List> frames = <Uint8List>[];
      for (var i = 0; i < count; i++) {
        final double fraction =
            count == 1 ? 0.5 : 0.1 + (0.8 * i / (count - 1));
        final int milliseconds = (duration.inMilliseconds * fraction).round();
        final Uint8List? frame = await FcNativeVideoThumbnail()
            .saveThumbnailToBytes(
              srcFile: source.path,
              width: maxDimension,
              height: maxDimension,
              at: FcVideoThumbnailTime(
                milliseconds,
                FcVideoThumbnailTimeUnit.milliseconds,
              ),
              quality: 85,
            );
        if (frame != null) frames.add(frame);
      }
      if (frames.isEmpty) {
        throw const VideoFrameFailure('No frame could be extracted.');
      }
      return frames;
    } finally {
      await controller.dispose();
      if (await source.exists()) await source.delete();
    }
  }

  static String _safeName(String name) =>
      name.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
}

/// Native factory; the stub returns null on web.
VideoFramePort? createVideoFramePort() => const NativeVideoFrameAdapter();
