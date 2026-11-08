import 'package:chat_ai_app/features/chat/domain/entities/attachment.dart';
import 'package:chat_ai_app/features/chat/domain/entities/message.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const attachment = Attachment(
    id: 'a1',
    kind: InputKind.image,
    mime: 'image/jpeg',
    name: 'photo.jpg',
    sizeBytes: 2048,
    sha256: 'abc123',
    derivedText: 'A whiteboard',
    localPath: '/private/a1.bin',
    width: 1024,
    height: 768,
    durationMs: 1500,
    provenance: AttachmentProvenance.visionModel,
  );

  test('an attachment round-trips every field', () {
    final Attachment restored = Attachment.fromJson(attachment.toJson())!;

    expect(restored, attachment);
    expect(restored.kind, InputKind.image);
    expect(restored.provenance, AttachmentProvenance.visionModel);
    expect(restored.derivedText, 'A whiteboard');
    expect(restored.localPath, '/private/a1.bin');
    expect(restored.width, 1024);
    expect(restored.height, 768);
    expect(restored.durationMs, 1500);
  });

  test('a minimal attachment omits optional fields', () {
    const minimal = Attachment(
      id: 'a2',
      kind: InputKind.text,
      mime: 'text/plain',
      name: 'notes.txt',
      sizeBytes: 10,
      sha256: 'def',
    );

    final Map<String, Object?> json = minimal.toJson();

    expect(json.containsKey('derivedText'), isFalse);
    expect(json.containsKey('width'), isFalse);
    expect(json.containsKey('provenance'), isFalse);
    expect(Attachment.fromJson(json)!.provenance, AttachmentProvenance.native);
  });

  test('an unknown kind falls back to file and bad records are skipped', () {
    expect(
      Attachment.fromJson(<String, Object?>{
        'id': 'a3',
        'kind': 'hologram',
        'mime': 'application/octet-stream',
        'name': 'blob',
        'sizeBytes': 1,
        'sha256': 'x',
      })!.kind,
      InputKind.file,
    );
    expect(Attachment.fromJson('not a map'), isNull);
    expect(
      Attachment.fromJson(<String, Object?>{'id': 'missing-fields'}),
      isNull,
    );
  });

  test('a message round-trips its attachments and keeps equality', () {
    const first = Message(
      text: 'What is this?',
      role: MessageRole.user,
      attachments: <Attachment>[attachment],
    );
    final Message restored = Message.fromJson(first.toJson())!;

    expect(restored.attachments, <Attachment>[attachment]);
    expect(restored, first);
    expect(restored.hashCode, first.hashCode);
  });

  test('a legacy message without attachments loads empty', () {
    final Message restored =
        Message.fromJson(<String, Object?>{'text': 'hello', 'role': 'user'})!;

    expect(restored.attachments, isEmpty);
  });

  test('a malformed attachment is skipped without losing the message', () {
    final Message restored =
        Message.fromJson(<String, Object?>{
          'text': 'hello',
          'role': 'user',
          'attachments': <Object?>[
            attachment.toJson(),
            <String, Object?>{'id': 'broken'},
            'nope',
          ],
        })!;

    expect(restored.attachments, <Attachment>[attachment]);
  });
}
