import 'dart:typed_data';

/// Extracts representative frames from a video.
abstract interface class VideoFramePort {
  Future<List<Uint8List>> extractFrames(
    Uint8List bytes, {
    required String fileName,
    required int count,
    required int maxDimension,
  });
}

/// The platform could not decode the video or produced no frames.
final class VideoFrameFailure implements Exception {
  const VideoFrameFailure(this.message);

  final String message;

  @override
  String toString() => 'VideoFrameFailure: $message';
}
