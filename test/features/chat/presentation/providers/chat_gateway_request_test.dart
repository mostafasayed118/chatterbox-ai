import 'dart:typed_data';

import 'package:chat_ai_app/core/ai/domain/ai_gateway.dart';
import 'package:chat_ai_app/core/ai/domain/ai_model.dart';
import 'package:chat_ai_app/core/ai/domain/ai_service.dart';
import 'package:chat_ai_app/core/ai/domain/ai_types.dart';
import 'package:chat_ai_app/core/ai/domain/advanced_settings.dart';
import 'package:chat_ai_app/core/ai/domain/context_budget.dart';
import 'package:chat_ai_app/core/ai/presentation/providers/advanced_settings_provider.dart';
import 'package:chat_ai_app/core/ai/presentation/providers/ai_providers.dart';
import 'package:chat_ai_app/core/storage/data/repositories/prefs_settings_repository.dart';
import 'package:chat_ai_app/core/storage/presentation/providers/settings_repository_provider.dart';
import 'package:chat_ai_app/features/chat/data/datasources/prefs_conversation_store.dart';
import 'package:chat_ai_app/features/chat/domain/entities/chat_notice.dart';
import 'package:chat_ai_app/features/chat/domain/entities/attachment.dart';
import 'package:chat_ai_app/features/chat/domain/entities/draft_attachment.dart';
import 'package:chat_ai_app/features/chat/domain/entities/conversation.dart';
import 'package:chat_ai_app/features/chat/domain/entities/message.dart';
import 'package:chat_ai_app/features/chat/domain/ports/attachment_blob_store.dart';
import 'package:chat_ai_app/features/chat/presentation/providers/chat_provider.dart';
import 'package:chat_ai_app/features/chat/presentation/providers/draft_attachment_provider.dart';
import 'package:chat_ai_app/features/chat/presentation/providers/initial_chat_snapshot.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../helpers/chat_container.dart';
import '../../../../helpers/fake_ai_service.dart';

class _FakeBlobStore implements AttachmentBlobStore {
  _FakeBlobStore(this.bytes);

  final Uint8List bytes;
  String? readPath;

  @override
  Future<String> write(String id, Uint8List bytes) async => '/private/$id.bin';

  @override
  Future<Uint8List?> read(String path) async {
    readPath = path;
    return bytes;
  }

  @override
  Future<void> delete(String path) async {}
}

class _FakeGateway implements AiGateway {
  _FakeGateway(this.events);

  final List<AiEvent> events;
  final List<AiRequest> requests = <AiRequest>[];

  @override
  Future<List<AiModel>> listModels() async => const <AiModel>[];

  @override
  Future<AiReply> complete(AiRequest request) async =>
      const AiReply(content: '');

  @override
  Stream<AiEvent> stream(AiRequest request) {
    requests.add(request);
    return Stream<AiEvent>.fromIterable(events);
  }

  @override
  void dispose() {}
}

void main() {
  test('a gateway turn sends the advanced options and one answer', () async {
    final prefs = await mockPreferences();
    final settings = PrefsSettingsRepository(prefs);
    await settings.put(
      AdvancedSettingsNotifier.storageKey,
      const AdvancedSettings(
        maxTokens: 2048,
        contextPolicy: ContextPolicy.full,
        temperature: 0.4,
        topP: 0.8,
        seed: 7,
      ).toJson(),
    );
    final gateway = _FakeGateway(const <AiEvent>[
      AiDelta(content: 'hello'),
      AiFinished(),
    ]);
    final container = await buildChatContainer(
      prefs: prefs,
      extraOverrides: <Override>[
        aiGatewayProvider.overrideWithValue(gateway),
        settingsRepositoryProvider.overrideWithValue(settings),
      ],
    );

    container.read(chatProvider.notifier).newConversation();
    await container.read(chatProvider.notifier).send('hi');

    final request = gateway.requests.single;
    expect(request.modelId, isNotEmpty);
    expect(request.options.maxTokens, 2048);
    expect(request.options.temperature, 0.4);
    expect(request.options.topP, 0.8);
    expect(request.options.seed, 7);
    expect(request.messages.last.plainText, 'hi');

    final messages = container.read(chatProvider).messages;
    expect(messages.last.text, 'hello');
    expect(messages.last.isError, isFalse);
  });

  test('a trimmed context sets the notice after the answer', () async {
    final prefs = await mockPreferences();
    final store = PrefsConversationStore(prefs);
    final messages = <Message>[
      for (var i = 0; i < 60; i++)
        Message(
          text: 'message $i ${'x' * 500}',
          role: i.isEven ? MessageRole.user : MessageRole.assistant,
        ),
    ];
    await store.saveAll(<Conversation>[
      Conversation(id: 'c1', messages: messages, updatedAtMs: 100),
    ]);
    await store.saveActiveId('c1');
    final settings = PrefsSettingsRepository(prefs);
    await settings.put(
      AdvancedSettingsNotifier.storageKey,
      const AdvancedSettings(
        contextBudgetTokens: 4000,
        showTrimNotice: true,
      ).toJson(),
    );
    final gateway = _FakeGateway(const <AiEvent>[
      AiDelta(content: 'ok'),
      AiFinished(),
    ]);
    final container = await buildChatContainer(
      prefs: prefs,
      extraOverrides: <Override>[
        aiGatewayProvider.overrideWithValue(gateway),
        settingsRepositoryProvider.overrideWithValue(settings),
      ],
    );

    await container.read(chatProvider.notifier).send('new');

    final notice = container.read(chatProvider).notice;
    expect(notice, isNotNull);
    expect(notice!.kind, ChatNoticeKind.contextTrimmed);
    expect(notice.droppedCount, greaterThan(0));
  });

  test('without a gateway override the old service still runs', () async {
    final fake = FakeAiService(
      streamChunks: const <AiStreamEvent>[
        AiStreamEvent(contentDelta: 'old answer', done: true),
      ],
    );
    final container = await buildChatContainer(fake: fake);

    container.read(chatProvider.notifier).newConversation();
    await container.read(chatProvider.notifier).send('hi');

    expect(container.read(chatProvider).messages.last.text, 'old answer');
    expect(fake.calls, hasLength(1));
  });

  test('attachment parts reach the gateway and persist as metadata', () async {
    final prefs = await mockPreferences();
    final gateway = _FakeGateway(const <AiEvent>[
      AiDelta(content: 'ok'),
      AiFinished(),
    ]);
    final container = await buildChatContainer(
      prefs: prefs,
      extraOverrides: <Override>[
        aiGatewayProvider.overrideWithValue(gateway),
        settingsRepositoryProvider.overrideWithValue(
          PrefsSettingsRepository(prefs),
        ),
      ],
    );
    const image = Attachment(
      id: 'img1',
      kind: InputKind.image,
      mime: 'image/png',
      name: 'photo.png',
      sizeBytes: 4,
      sha256: 'h',
    );
    const text = Attachment(
      id: 'txt1',
      kind: InputKind.text,
      mime: 'text/plain',
      name: 'notes.txt',
      sizeBytes: 5,
      sha256: 'h2',
      derivedText: 'File: notes.txt (Text)\n\nhello',
    );

    container.read(chatProvider.notifier).newConversation();
    await container
        .read(chatProvider.notifier)
        .send(
          'look',
          attachments: <NormalizedAttachment>[
            ImageAttachment(image, Uint8List.fromList(<int>[1, 2, 3, 4])),
            const TextAttachment(text, 'File: notes.txt (Text)\n\nhello'),
          ],
        );

    final AiMessage request = gateway.requests.single.messages.last;
    expect(request.parts.whereType<ImagePart>(), hasLength(1));
    expect(
      request.parts.whereType<TextPart>().map((TextPart p) => p.text).join(),
      allOf(contains('look'), contains('hello')),
    );

    final Message saved = container
        .read(chatProvider)
        .messages
        .firstWhere((Message message) => message.isUser);
    expect(saved.attachments, <Attachment>[image, text]);
  });

  test('a persisted image is re-sent from the blob store', () async {
    final prefs = await mockPreferences();
    final store = _FakeBlobStore(Uint8List.fromList(<int>[7, 7, 7]));
    final gateway = _FakeGateway(const <AiEvent>[
      AiDelta(content: 'ok'),
      AiFinished(),
    ]);
    final container = await buildChatContainer(
      prefs: prefs,
      extraOverrides: <Override>[
        aiGatewayProvider.overrideWithValue(gateway),
        settingsRepositoryProvider.overrideWithValue(
          PrefsSettingsRepository(prefs),
        ),
        attachmentBlobStoreProvider.overrideWithValue(store),
        aiModelsProvider.overrideWith(
          (ref) async => <AiModel>[
            const AiModel(id: AiModel.defaultId, supportsVision: true),
          ],
        ),
        initialChatSnapshotProvider.overrideWithValue((
          conversations: <Conversation>[
            const Conversation(
              id: 'c1',
              updatedAtMs: 1,
              messages: <Message>[
                Message(
                  text: 'first',
                  role: MessageRole.user,
                  attachments: <Attachment>[
                    Attachment(
                      id: 'img1',
                      kind: InputKind.image,
                      mime: 'image/png',
                      name: 'photo.png',
                      sizeBytes: 3,
                      sha256: 'h',
                      localPath: '/blob/img1.bin',
                    ),
                  ],
                ),
                Message(text: 'answer', role: MessageRole.assistant),
              ],
            ),
          ],
          activeId: 'c1',
        )),
      ],
    );

    await container.read(chatProvider.notifier).send('again');

    final request = gateway.requests.single;
    final AiMessage firstUser = request.messages.firstWhere(
      (AiMessage message) => message.role == AiRole.user,
    );
    expect(firstUser.parts.whereType<ImagePart>(), hasLength(1));
    expect(store.readPath, '/blob/img1.bin');
  });

  test('a filtered gateway answer sets the filter notice', () async {
    final prefs = await mockPreferences();
    final gateway = _FakeGateway(const <AiEvent>[
      AiDelta(content: 'partial'),
      AiNotice(AiNoticeKind.contentFilter),
      AiFinished(finishReason: 'content_filter'),
    ]);
    final container = await buildChatContainer(
      prefs: prefs,
      extraOverrides: <Override>[
        aiGatewayProvider.overrideWithValue(gateway),
        settingsRepositoryProvider.overrideWithValue(
          PrefsSettingsRepository(prefs),
        ),
      ],
    );

    container.read(chatProvider.notifier).newConversation();
    await container.read(chatProvider.notifier).send('hi');

    expect(container.read(chatProvider).messages.last.text, 'partial');
    expect(
      container.read(chatProvider).notice?.kind,
      ChatNoticeKind.contentFilter,
    );
  });
}
