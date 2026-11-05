import 'dart:convert';
import 'dart:typed_data';

import 'package:chat_ai_app/core/ai/domain/api_config.dart';
import 'package:chat_ai_app/features/chat/data/audio/openai_audio_transcription_adapter.dart';
import 'package:chat_ai_app/features/chat/domain/ports/audio_transcription_port.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

OpenAiAudioTranscriptionAdapter _adapter(
  MockClient client, {
  String key = 'k',
}) => OpenAiAudioTranscriptionAdapter(
  config: ApiConfig(baseUrl: 'https://api.test/v1', apiKey: key),
  model: 'whisper-1',
  language: 'ar',
  client: client,
);

void main() {
  test('a successful response returns the trimmed text', () async {
    final client = MockClient((http.Request request) async {
      expect(
        request.url.toString(),
        'https://api.test/v1/audio/transcriptions',
      );
      expect(request.headers['Authorization'], 'Bearer k');
      return http.Response.bytes(
        utf8.encode('{"text":"  مرحبا  "}'),
        200,
        headers: <String, String>{
          'content-type': 'application/json; charset=utf-8',
        },
      );
    });

    final text = await _adapter(client).transcribe(
      Uint8List.fromList(<int>[1, 2, 3]),
      fileName: 'note.mp3',
      mime: 'audio/mpeg',
    );

    expect(text, 'مرحبا');
  });

  test('a non-2xx response is a typed failure', () async {
    final client = MockClient((_) async => http.Response('nope', 401));

    expect(
      () => _adapter(client).transcribe(
        Uint8List.fromList(<int>[1]),
        fileName: 'a.mp3',
        mime: 'audio/mpeg',
      ),
      throwsA(isA<AudioTranscriptionFailure>()),
    );
  });

  test('a malformed body is a typed failure', () async {
    final client = MockClient((_) async => http.Response('not json', 200));

    expect(
      () => _adapter(client).transcribe(
        Uint8List.fromList(<int>[1]),
        fileName: 'a.mp3',
        mime: 'audio/mpeg',
      ),
      throwsA(isA<AudioTranscriptionFailure>()),
    );
  });

  test('a missing key fails before sending', () async {
    final client = MockClient((_) async => http.Response('{}', 200));

    expect(
      () => _adapter(client, key: '  ').transcribe(
        Uint8List.fromList(<int>[1]),
        fileName: 'a.mp3',
        mime: 'audio/mpeg',
      ),
      throwsA(isA<AudioTranscriptionFailure>()),
    );
  });
}
