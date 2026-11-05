import 'dart:convert';
import 'dart:typed_data';

import 'package:chat_ai_app/core/ai/domain/api_config.dart';
import 'package:http/http.dart' as http;

import '../../domain/ports/audio_transcription_port.dart';

/// OpenAI-compatible `/audio/transcriptions` client.
final class OpenAiAudioTranscriptionAdapter implements AudioTranscriptionPort {
  OpenAiAudioTranscriptionAdapter({
    required this.config,
    required this.model,
    required this.language,
    http.Client? client,
  }) : _client = client ?? http.Client();

  static const Duration timeout = Duration(seconds: 120);

  final ApiConfig config;
  final String model;
  final String language;
  final http.Client _client;

  @override
  Future<String> transcribe(
    Uint8List bytes, {
    required String fileName,
    required String mime,
  }) async {
    if (!config.hasApiKey) {
      throw const AudioTranscriptionFailure('No API key is configured.');
    }
    final String base = config.baseUrl.replaceAll(RegExp(r'/+$'), '');
    final http.MultipartRequest request = http.MultipartRequest(
      'POST',
      Uri.parse('$base/audio/transcriptions'),
    )..headers['Authorization'] = 'Bearer ${config.apiKey}';
    request.fields['model'] = model;
    if (language.isNotEmpty) request.fields['language'] = language;
    request.files.add(
      http.MultipartFile.fromBytes('file', bytes, filename: fileName),
    );

    final http.StreamedResponse streamed = await _client
        .send(request)
        .timeout(timeout);
    final http.Response response = await http.Response.fromStream(streamed);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw AudioTranscriptionFailure(
        'The transcription endpoint returned ${response.statusCode}.',
      );
    }
    final Object? decoded = _json(response.body);
    final Object? text = decoded is Map ? decoded['text'] : null;
    if (text is! String || text.trim().isEmpty) {
      throw const AudioTranscriptionFailure(
        'The transcription response had no text.',
      );
    }
    return text.trim();
  }

  static Object? _json(String body) {
    try {
      return const JsonDecoder().convert(body);
    } on FormatException {
      return null;
    }
  }
}
