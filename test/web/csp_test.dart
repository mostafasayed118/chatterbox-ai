import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// The full policy the app shell ships. Exact rather than a subset: a dropped
/// or widened directive must fail this test.
const Map<String, String> _expectedDirectives = <String, String>{
  'default-src': "'self'",
  'script-src':
      "'self' 'wasm-unsafe-eval' https://www.gstatic.com/flutter-canvaskit/",
  'style-src': "'self' 'unsafe-inline'",
  'img-src': "'self' data: blob:",
  'font-src': "'self' data:",
  'connect-src': 'https: http://localhost:* http://127.0.0.1:*',
  'worker-src': "'self' blob:",
  'object-src': "'none'",
  'base-uri': "'self'",
  'form-action': "'none'",
  'frame-ancestors': "'none'",
};

Map<String, String> _parseDirectives(String policy) {
  final Map<String, String> directives = <String, String>{};
  for (final String part in policy.split(';')) {
    final String directive = part.trim();
    if (directive.isEmpty) continue;
    final int space = directive.indexOf(' ');
    if (space == -1) {
      directives[directive] = '';
    } else {
      directives[directive.substring(0, space)] =
          directive.substring(space + 1).trim();
    }
  }
  return directives;
}

void main() {
  late String indexHtml;

  setUpAll(() {
    indexHtml = File('web/index.html').readAsStringSync();
  });

  test('web/index.html declares one CSP meta with the exact directives', () {
    final metaTags =
        RegExp(
          r'''<meta\b[^>]*http-equiv\s*=\s*["']Content-Security-Policy["'][^>]*>''',
          caseSensitive: false,
        ).allMatches(indexHtml).toList();

    expect(metaTags, hasLength(1), reason: 'Expected exactly one CSP meta tag');

    final contentMatch = RegExp(
      r'''content\s*=\s*(?:"([^"]*)"|'([^']*)')''',
      caseSensitive: false,
    ).firstMatch(metaTags.single.group(0)!);
    final policy = contentMatch?.group(1) ?? contentMatch?.group(2);

    expect(
      policy,
      isNotNull,
      reason: 'CSP meta must carry a content attribute',
    );
    expect(
      _parseDirectives(policy!),
      _expectedDirectives,
      reason: 'every directive must match the shipped policy exactly',
    );
  });

  test('web/index.html has no inline script elements', () {
    final scriptTags =
        RegExp(
          r'<script\b[^>]*>',
          caseSensitive: false,
        ).allMatches(indexHtml).map((match) => match.group(0)!).toList();

    expect(scriptTags, isNotEmpty);

    for (final tag in scriptTags) {
      expect(
        tag.toLowerCase(),
        contains('src='),
        reason: 'Inline script found: $tag',
      );
    }

    final srcs =
        scriptTags
            .map(
              (tag) => RegExp(
                r'''\bsrc\s*=\s*["']([^"']+)["']''',
                caseSensitive: false,
              ).firstMatch(tag)?.group(1),
            )
            .whereType<String>()
            .toList();

    expect(srcs, contains('splash.js'));
    expect(srcs, contains('flutter_bootstrap.js'));
  });

  test('web/splash.js removes the splash element and clears its background', () {
    final splash = File('web/splash.js');

    expect(splash.existsSync(), isTrue);

    final source = splash.readAsStringSync();
    expect(source.trim(), isNotEmpty);

    final body = RegExp(
      r'function\s+removeSplashFromWeb\s*\(\)\s*\{([\s\S]*?)\}',
    ).firstMatch(source)?.group(1);
    expect(
      body,
      isNotNull,
      reason: 'the global splash remover must be defined',
    );

    expect(
      body,
      contains('document.getElementById("splash")'),
      reason: 'the splash picture must be looked up by its id',
    );
    expect(
      body,
      contains('.remove()'),
      reason: 'the splash element must actually be removed',
    );
    expect(
      body,
      contains('document.body.style.background'),
      reason:
          'the body background must be cleared, not left on the splash colour',
    );
  });
}
