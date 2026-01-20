import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_app/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('Chat App UI smoke test', (WidgetTester tester) async {
    // Mock SharedPreferences
    SharedPreferences.setMockInitialValues({});

    // Build our app and trigger a frame.
    await tester.pumpWidget(const ChatApp());

    // Verify that empty state is shown.
    expect(find.textContaining('No contacts yet'), findsOneWidget);

    // Tap the '+' button.
    await tester.tap(find.byType(FloatingActionButton));
    await tester.pumpAndSettle();

    // Verify dialog opens.
    expect(find.text('Add Contact'), findsOneWidget);

    // Enter name and IP.
    await tester.enterText(find.widgetWithText(TextField, 'Name'), 'Test User');
    await tester.enterText(find.widgetWithText(TextField, 'IP Address (e.g. 192.168.1.5)'), '127.0.0.1');

    // Tap Add.
    await tester.tap(find.text('Add'));
    await tester.pumpAndSettle();

    // Verify contact is added to list.
    expect(find.text('Test User'), findsOneWidget);
    expect(find.text('127.0.0.1'), findsOneWidget);

    // Tap the contact to open chat.
    await tester.tap(find.text('Test User'));
    await tester.pumpAndSettle();

    // Verify Chat Screen opens.
    expect(find.text('Test User'), findsOneWidget); // AppBar title
    expect(find.byType(TextField), findsOneWidget); // Message input

    // Go back to HomeScreen
    await tester.tap(find.byIcon(Icons.arrow_back));
    await tester.pumpAndSettle();

    // Toggle UDP Switch
    expect(find.text('TCP'), findsOneWidget);
    await tester.tap(find.byType(Switch));
    await tester.pump();
    expect(find.text('UDP'), findsOneWidget);
  });
}
