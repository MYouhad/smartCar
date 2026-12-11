import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smartcar/features/splash/presentation/pages/splash_page.dart';

void main() {
  testWidgets(
    'Static splash scaffold shows an error and invokes retry and continue actions',
    (tester) async {
      var retryCount = 0;
      var continueCount = 0;

      await tester.pumpWidget(MaterialApp(
        home: StaticSplashView(
          errorMessage: 'No internet connection.',
          onRetry: () => retryCount++,
          onContinue: () => continueCount++,
        ),
      ));

      expect(find.byType(Scaffold), findsOneWidget);
      expect(find.text('No internet connection.'), findsOneWidget);

      await tester.tap(find.text('Retry'));
      await tester.tap(find.text('Continue'));

      expect(retryCount, 1);
      expect(continueCount, 1);
    },
  );
}
