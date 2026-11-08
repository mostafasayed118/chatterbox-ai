/// One-line notice shown above the composer.
enum ChatNoticeKind { contextTrimmed, contentFilter, retrying }

final class ChatNotice {
  const ChatNotice(this.kind, {this.droppedCount = 0, this.detail});

  final ChatNoticeKind kind;
  final int droppedCount;
  final String? detail;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ChatNotice &&
          other.kind == kind &&
          other.droppedCount == droppedCount &&
          other.detail == detail);

  @override
  int get hashCode => Object.hash(kind, droppedCount, detail);

  @override
  String toString() => 'ChatNotice(${kind.name}, dropped: $droppedCount)';
}
