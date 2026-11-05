import 'package:flutter_test/flutter_test.dart';

import '../../../../helpers/fake_ai_gateway.dart';
import '../../../../helpers/fake_ai_service.dart';
import '../../../../helpers/home_harness.dart';

void main() {
  group('HomeScreen message order', () {
    testWidgets('renders the newest message below the older ones', (
      tester,
    ) async {
      final FakeAiGateway gateway = FakeAiGateway(
        models: FakeAiService.widgetModels,
      );
      await pumpHomeScreen(
        tester,
        FakeAiService(models: FakeAiService.widgetModels),
        gateway: gateway,
      );

      await sendMessage(tester, 'first');
      await settle(tester);

      await sendMessage(tester, 'second');
      await settle(tester);

      final double firstDy = tester.getTopLeft(find.text('first')).dy;
      final double secondDy = tester.getTopLeft(find.text('second')).dy;

      expect(
        secondDy,
        greaterThan(firstDy),
        reason:
            'the transcript is reversed, so the newest message must be '
            'rendered lower on screen than the older one',
      );
    });
  });
}
