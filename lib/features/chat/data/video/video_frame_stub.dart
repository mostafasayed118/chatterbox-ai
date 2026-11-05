import '../../domain/ports/video_frame_port.dart';

/// Web has no file-based video decoder in this pipeline.
VideoFramePort? createVideoFramePort() => null;
