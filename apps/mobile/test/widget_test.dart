import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:mirandatune/main.dart';
import 'package:mirandatune/screens/onboarding_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    SharedPreferences.setInitialValues(<String, dynamic>{OnboardingScreen.prefKey: true});
  });

  testWidgets('Mirandatune app builds and shows home screen', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const MyApp());
    await tester.pumpAndSettle();

    // App title and home heading should be visible.
    expect(find.text('Mirandatune'), findsOneWidget);
    expect(find.text('O que vamos afinar hoje?'), findsOneWidget);

    // The two main menu cards should be present.
    expect(find.text('Cordas'), findsOneWidget);
    expect(find.text('Bateria'), findsOneWidget);
  });

  testWidgets('Home screen navigates to drum menu on Bateria tap', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const MyApp());
    await tester.pumpAndSettle();

    expect(find.text('Bateria'), findsOneWidget);

    await tester.tap(find.text('Bateria').last);
    await tester.pumpAndSettle();

    // After tapping Bateria we should reach the drum menu screen.
    expect(find.text('Afinador de Bateria'), findsOneWidget);
  });
}
