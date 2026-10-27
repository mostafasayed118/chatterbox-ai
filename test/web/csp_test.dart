import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  late String indexHtml;

  setUpAll(() {
    indexHtml = File('web/index.html').readAsStringSync();
  });

  test('web/index.html declares one CSP meta with the required directives', () {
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
    expect(policy, contains("default-src 'self'"));
    expect(policy, contains("object-src 'none'"));
    expect(policy, contains("base-uri 'self'"));

    final scriptSrc = RegExp(
      r'(?:^|;)\s*script-src\s+([^;]*)',
    ).firstMatch(policy!)?.group(1);

    expect(scriptSrc, isNotNull, reason: 'CSP must declare script-src');
    expect(scriptSrc, isNot(contains("'unsafe-inline'")));
    expect(scriptSrc, isNot(contains("'unsafe-eval'")));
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

  test('web/splash.js exists and defines the global splash remover', () {
    final splash = File('web/splash.js');

    expect(splash.existsSync(), isTrue);

    final source = splash.readAsStringSync();
    expect(source.trim(), isNotEmpty);
    expect(source, contains('removeSplashFromWeb'));
  });
}
