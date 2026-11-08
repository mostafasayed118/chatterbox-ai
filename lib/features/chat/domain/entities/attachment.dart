/// What an attachment is, from the pipeline's point of view.
enum InputKind { image, pdf, text, audio, video, file }

/// How the bytes sent to the model were produced.
///
/// [native] means the model consumed the original. Every other value means the
/// app converted it and the UI must say so.
enum AttachmentProvenance { native, visionModel, ocr, transcript, frames }

/// One file carried by a chat message.
final class Attachment {
  const Attachment({
    required this.id,
    required this.kind,
    required this.mime,
    required this.name,
    required this.sizeBytes,
    required this.sha256,
    this.derivedText,
    this.localPath,
    this.width,
    this.height,
    this.durationMs,
    this.provenance = AttachmentProvenance.native,
  });

  final String id;
  final InputKind kind;
  final String mime;
  final String name;
  final int sizeBytes;
  final String sha256;

  /// OCR text, transcript or vision description, when the model received one.
  final String? derivedText;

  /// App-private path holding the encrypted original, when one was written.
  final String? localPath;
  final int? width;
  final int? height;
  final int? durationMs;
  final AttachmentProvenance provenance;

  /// Returns a copy with a persisted original path.
  Attachment copyWith({String? localPath}) => Attachment(
    id: id,
    kind: kind,
    mime: mime,
    name: name,
    sizeBytes: sizeBytes,
    sha256: sha256,
    derivedText: derivedText,
    localPath: localPath ?? this.localPath,
    width: width,
    height: height,
    durationMs: durationMs,
    provenance: provenance,
  );

  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'kind': kind.name,
    'mime': mime,
    'name': name,
    'sizeBytes': sizeBytes,
    'sha256': sha256,
    if (derivedText != null) 'derivedText': derivedText,
    if (localPath != null) 'localPath': localPath,
    if (width != null) 'width': width,
    if (height != null) 'height': height,
    if (durationMs != null) 'durationMs': durationMs,
    if (provenance != AttachmentProvenance.native)
      'provenance': provenance.name,
  };

  /// Returns null for an unusable record so one bad attachment is skipped.
  static Attachment? fromJson(Object? json) {
    if (json is! Map) return null;
    final id = json['id'];
    final mime = json['mime'];
    final name = json['name'];
    final sizeBytes = json['sizeBytes'];
    final sha256 = json['sha256'];
    if (id is! String ||
        mime is! String ||
        name is! String ||
        sizeBytes is! int ||
        sha256 is! String) {
      return null;
    }
    final rawDerived = json['derivedText'];
    final rawPath = json['localPath'];
    final rawWidth = json['width'];
    final rawHeight = json['height'];
    final rawDuration = json['durationMs'];
    return Attachment(
      id: id,
      kind: _kindFromName(json['kind']),
      mime: mime,
      name: name,
      sizeBytes: sizeBytes,
      sha256: sha256,
      derivedText: rawDerived is String ? rawDerived : null,
      localPath: rawPath is String ? rawPath : null,
      width: rawWidth is int ? rawWidth : null,
      height: rawHeight is int ? rawHeight : null,
      durationMs: rawDuration is int ? rawDuration : null,
      provenance: _provenanceFromName(json['provenance']),
    );
  }

  static InputKind _kindFromName(Object? name) {
    for (final InputKind kind in InputKind.values) {
      if (kind.name == name) return kind;
    }
    return InputKind.file;
  }

  static AttachmentProvenance _provenanceFromName(Object? name) {
    for (final AttachmentProvenance provenance in AttachmentProvenance.values) {
      if (provenance.name == name) return provenance;
    }
    return AttachmentProvenance.native;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is Attachment &&
          other.id == id &&
          other.kind == kind &&
          other.mime == mime &&
          other.name == name &&
          other.sizeBytes == sizeBytes &&
          other.sha256 == sha256 &&
          other.derivedText == derivedText &&
          other.localPath == localPath &&
          other.width == width &&
          other.height == height &&
          other.durationMs == durationMs &&
          other.provenance == provenance);

  @override
  int get hashCode => Object.hash(
    id,
    kind,
    mime,
    name,
    sizeBytes,
    sha256,
    derivedText,
    localPath,
    width,
    height,
    durationMs,
    provenance,
  );

  @override
  String toString() =>
      'Attachment(${kind.name}, $name, $sizeBytes bytes, ${provenance.name})';
}
