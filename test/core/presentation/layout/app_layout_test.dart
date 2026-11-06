import 'package:chat_ai_app/core/presentation/layout/app_layout.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('window classes follow the Material 3 breakpoints', () {
    expect(windowClassForWidth(320), WindowClass.compact);
    expect(windowClassForWidth(599.9), WindowClass.compact);
    expect(windowClassForWidth(600), WindowClass.medium);
    expect(windowClassForWidth(839.9), WindowClass.medium);
    expect(windowClassForWidth(840), WindowClass.expanded);
    expect(windowClassForWidth(1199.9), WindowClass.expanded);
    expect(windowClassForWidth(1200), WindowClass.large);
    expect(windowClassForWidth(1600), WindowClass.large);
  });

  testWidgets('the context extension reads the window, not the parent', (
    WidgetTester tester,
  ) async {
    late WindowClass seen;
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(size: Size(800, 600)),
        child: Builder(
          builder: (BuildContext context) {
            seen = context.windowClass;
            return const SizedBox.shrink();
          },
        ),
      ),
    );

    expect(seen, WindowClass.medium);
  });

  Future<void> pumpColumn(
    WidgetTester tester, {
    required Size size,
    required double maxWidth,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: ContentWidth(
          maxWidth: maxWidth,
          child: const SizedBox(
            key: ValueKey<String>('column'),
            width: double.infinity,
            height: 40,
          ),
        ),
      ),
    );
  }

  testWidgets('caps the column and centers it on a wide window', (
    WidgetTester tester,
  ) async {
    await pumpColumn(tester, size: const Size(1000, 800), maxWidth: 720);

    final Finder column = find.byKey(const ValueKey<String>('column'));
    expect(tester.getSize(column).width, 720);
    expect(tester.getTopLeft(column).dx, 140);
  });

  testWidgets('stays full width when the window is narrower than the cap', (
    WidgetTester tester,
  ) async {
    await pumpColumn(tester, size: const Size(360, 800), maxWidth: 720);

    final Finder column = find.byKey(const ValueKey<String>('column'));
    expect(tester.getSize(column).width, 360);
    expect(tester.getTopLeft(column).dx, 0);
  });

  testWidgets('keeps a positive width at the narrowest supported window', (
    WidgetTester tester,
  ) async {
    await pumpColumn(tester, size: const Size(320, 640), maxWidth: 720);

    expect(
      tester.getSize(find.byKey(const ValueKey<String>('column'))).width,
      320,
    );
  });
}
