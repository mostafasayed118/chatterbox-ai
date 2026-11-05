import 'package:chat_ai_app/core/ai/domain/ai_types.dart';
import 'package:chat_ai_app/features/chat/domain/ports/web_search_port.dart';
import 'package:chat_ai_app/features/chat/presentation/providers/chat_provider.dart';
import 'package:chat_ai_app/features/chat/presentation/providers/web_search_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../../helpers/chat_container.dart';
import '../../../../helpers/fake_ai_gateway.dart';

final class FakeWebSearch implements WebSearchPort {
  FakeWebSearch({this.results = const <WebSearchResult>[], this.failure});

  final List<WebSearchResult> results;
  final WebSearchFailure? failure;
  final List<String> queries = <String>[];

  @override
  Future<List<WebSearchResult>> search(String query, {int limit = 5}) async {
    queries.add(query);
    if (failure != null) throw failure!;
    return results.take(limit).toList();
  }
}

const List<WebSearchResult> _results = <WebSearchResult>[
  WebSearchResult(
    title: 'Flutter docs',
    url: 'https://flutter.dev/docs',
    snippet: 'Build apps for any screen.',
  ),
];

Future<ProviderContainer> _container({
  required FakeAiGateway gateway,
  required FakeWebSearch search,
  bool enabled = true,
}) async {
  SharedPreferences.setMockInitialValues(<String, Object>{
    WebSearchEnabledNotifier.storageKey: enabled,
  });
  final SharedPreferences prefs = await SharedPreferences.getInstance();
  return buildChatContainer(
    gateway: gateway,
    prefs: prefs,
    extraOverrides: <Override>[webSearchPortProvider.overrideWithValue(search)],
  );
}

void main() {
  test('an enabled globe adds results to the request', () async {
    final gateway = FakeAiGateway();
    final search = FakeWebSearch(results: _results);
    final container = await _container(gateway: gateway, search: search);

    await container.read(chatProvider.notifier).send('what is flutter?');

    expect(search.queries, <String>['what is flutter?']);
    final AiRequest request = gateway.lastRequest!;
    final AiMessage system = request.messages.first;
    expect(system.role, AiRole.system);
    expect(system.plainText, contains('Web search results for:'));
    expect(system.plainText, contains('https://flutter.dev/docs'));
    final AiMessage user = request.messages.last;
    expect(user.plainText, 'what is flutter?');
  });

  test('a disabled globe never searches', () async {
    final gateway = FakeAiGateway();
    final search = FakeWebSearch(results: _results);
    final container = await _container(
      gateway: gateway,
      search: search,
      enabled: false,
    );

    await container.read(chatProvider.notifier).send('what is flutter?');

    expect(search.queries, isEmpty);
    expect(
      gateway.lastRequest!.messages.any(
        (AiMessage message) =>
            message.role == AiRole.system &&
            message.plainText.contains('Web search'),
      ),
      isFalse,
    );
  });

  test('a failed search sends anyway and reports a notice', () async {
    final gateway = FakeAiGateway();
    final search = FakeWebSearch(failure: const WebSearchFailure('offline'));
    final container = await _container(gateway: gateway, search: search);

    await container.read(chatProvider.notifier).send('what is flutter?');

    expect(gateway.lastRequest, isNotNull);
    expect(
      container.read(webSearchNoticeProvider).notice,
      WebSearchNotice.failed,
    );
  });

  test('an empty result set reports the empty notice', () async {
    final gateway = FakeAiGateway();
    final search = FakeWebSearch();
    final container = await _container(gateway: gateway, search: search);

    await container.read(chatProvider.notifier).send('what is flutter?');

    expect(
      container.read(webSearchNoticeProvider).notice,
      WebSearchNotice.empty,
    );
  });

  test('the globe choice survives a rebuild', () async {
    final container = await _container(
      gateway: FakeAiGateway(),
      search: FakeWebSearch(),
      enabled: false,
    );
    expect(container.read(webSearchEnabledProvider), isFalse);

    final saved = await container
        .read(webSearchEnabledProvider.notifier)
        .setEnabled(true);

    expect(saved, isTrue);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool(WebSearchEnabledNotifier.storageKey), isTrue);

    final rebuilt = await buildChatContainer(prefs: prefs);
    expect(rebuilt.read(webSearchEnabledProvider), isTrue);
  });
}
