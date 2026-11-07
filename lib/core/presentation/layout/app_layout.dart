import 'package:flutter/widgets.dart';

/// Material 3 window size classes, keyed on the available width in logical
/// pixels.
///
/// The app is phone-first, so the compact class carries the existing layout
/// and the wider classes only widen the reading column instead of re-inventing
/// the screen.
abstract final class AppBreakpoints {
  /// Phones in portrait and small split-screen panes.
  static const double compact = 600;

  /// Large phones, small tablets and split-screen halves.
  static const double medium = 840;

  /// Tablets and desktop windows.
  static const double expanded = 1200;
}

/// The widest a column of content may grow before it stops being readable.
///
/// A full-width line on a 1280dp tablet runs past a comfortable measure, and a
/// form field stretched to the window edge reads as a layout bug.
abstract final class AppContentWidth {
  /// Transcript and composer.
  static const double chat = 840;

  /// Conversation list.
  static const double list = 760;

  /// Conversation list when it shares the window with the transcript.
  ///
  /// Separate from [list]: the full-screen list may use 760, but a master
  /// pane that leaves the chat usable on an 840dp tablet caps at 360.
  static const double listPane = 360;

  /// Settings and advanced settings.
  static const double settings = 720;

  /// Single-column forms: onboarding, boot recovery, encryption gate.
  static const double form = 480;

  /// Modal bottom sheets and their result lists.
  static const double sheet = 640;
}

/// The width class of a window.
enum WindowClass {
  /// `< 600`.
  compact,

  /// `600 – 839`.
  medium,

  /// `840 – 1199`.
  expanded,

  /// `>= 1200`.
  large,
}

/// The class for an arbitrary width, exposed for tests and builders that
/// already have a width but no [BuildContext].
WindowClass windowClassForWidth(double width) {
  if (width < AppBreakpoints.compact) return WindowClass.compact;
  if (width < AppBreakpoints.medium) return WindowClass.medium;
  if (width < AppBreakpoints.expanded) return WindowClass.expanded;
  return WindowClass.large;
}

/// The width class of the current window.
///
/// Widgets inside a [ContentWidth] must not use this to decide their own
/// width: they see the capped column, not the window. Those use a
/// `LayoutBuilder` instead.
extension WindowClassContext on BuildContext {
  WindowClass get windowClass =>
      windowClassForWidth(MediaQuery.sizeOf(this).width);

  bool get isCompact => windowClass == WindowClass.compact;
}

/// The fraction of the window a modal sheet may take.
///
/// A landscape phone is under 480dp tall, where the usual 0.7–0.8 fraction
/// leaves too little room for a field and its results. Let the sheet use
/// almost the whole window instead; its content scrolls either way.
double sheetHeightFactor(BuildContext context, {required double standard}) {
  return MediaQuery.sizeOf(context).height < 480 ? 0.95 : standard;
}

/// Centers [child] and caps its width at [maxWidth].
///
/// The child keeps its intrinsic height, so this can wrap a `ListView`, a
/// `Column` with an `Expanded`, or a shrink-wrapped form. On a window narrower
/// than [maxWidth] it is a no-op.
class ContentWidth extends StatelessWidget {
  const ContentWidth({
    super.key,
    required this.child,
    this.maxWidth = AppContentWidth.list,
    this.alignment = Alignment.topCenter,
  }) : assert(maxWidth > 0, 'a content column needs a positive width');

  final Widget child;
  final double maxWidth;
  final AlignmentGeometry alignment;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: alignment,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: child,
      ),
    );
  }
}
