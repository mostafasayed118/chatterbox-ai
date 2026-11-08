import 'dart:convert';

/// A reusable prompt the user can insert into the composer.
final class PromptTemplate {
  const PromptTemplate({
    required this.id,
    required this.title,
    required this.body,
    this.updatedAtMs = 0,
  });

  final String id;
  final String title;
  final String body;
  final int updatedAtMs;

  PromptTemplate copyWith({String? title, String? body}) => PromptTemplate(
    id: id,
    title: title ?? this.title,
    body: body ?? this.body,
    updatedAtMs: updatedAtMs,
  );

  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'title': title,
    'body': body,
    'updatedAtMs': updatedAtMs,
  };

  static PromptTemplate? fromJson(Object? json) {
    if (json is! Map) return null;
    final id = json['id'];
    final title = json['title'];
    final body = json['body'];
    if (id is! String || id.isEmpty) return null;
    if (title is! String || title.trim().isEmpty) return null;
    if (body is! String || body.trim().isEmpty) return null;
    return PromptTemplate(
      id: id,
      title: title,
      body: body,
      updatedAtMs: json['updatedAtMs'] is int ? json['updatedAtMs']! as int : 0,
    );
  }
}

/// Reads the saved prompt library, skipping entries a corrupt write left behind.
List<PromptTemplate> promptsFromJson(String? raw) {
  if (raw == null || raw.trim().isEmpty) return const <PromptTemplate>[];
  try {
    final decoded = jsonDecode(raw);
    if (decoded is! List) return const <PromptTemplate>[];
    return <PromptTemplate>[
      for (final Object? entry in decoded)
        if (PromptTemplate.fromJson(entry) case final PromptTemplate prompt)
          prompt,
    ];
  } on FormatException {
    return const <PromptTemplate>[];
  }
}

String promptsToJson(List<PromptTemplate> prompts) =>
    jsonEncode(<Object?>[for (final PromptTemplate p in prompts) p.toJson()]);

/// Adds [prompt] at the top, or replaces the one with the same id.
List<PromptTemplate> upsertPrompt(
  List<PromptTemplate> prompts,
  PromptTemplate prompt,
) {
  final next = <PromptTemplate>[
    prompt,
    for (final PromptTemplate existing in prompts)
      if (existing.id != prompt.id) existing,
  ];
  return next;
}
