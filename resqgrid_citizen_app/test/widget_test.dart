import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:resqgrid_citizen_app/screens/login_screen.dart';
import 'package:resqgrid_citizen_app/screens/profile_screen.dart';
import 'package:resqgrid_citizen_app/screens/sos_form_screen.dart';
import 'package:resqgrid_core/resqgrid_core.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('Citizen LoginScreen renders login & register toggle', (WidgetTester tester) async {
    await tester.pumpWidget(const MaterialApp(home: LoginScreen()));

    expect(find.text('ResQGrid — Citizen Login'), findsOneWidget);
    expect(find.widgetWithText(ElevatedButton, 'Login'), findsOneWidget);
    expect(find.textContaining('Register'), findsOneWidget);
  });

  testWidgets('SosFormScreen renders need dropdown, description, victims, and submit', (WidgetTester tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: SosFormScreen(token: 'test-token', evidenceType: 'Medical'),
    ));
    await tester.pump();

    expect(find.text('Medical'), findsWidgets);
    expect(find.text('Submit SOS'), findsOneWidget);
    expect(find.byType(TextFormField), findsWidgets);
  });

  testWidgets('ProfileScreen displays citizen name, phone, and role', (WidgetTester tester) async {
    const session = SessionData(
      token: 'tok',
      userId: '1',
      userName: 'Asha Devi',
      role: 'Citizen',
      phone: '9000000001',
    );
    await tester.pumpWidget(const MaterialApp(home: ProfileScreen(session: session)));

    expect(find.text('Asha Devi'), findsOneWidget);
    expect(find.text('9000000001'), findsOneWidget);
    expect(find.text('Citizen'), findsWidgets);
  });
}
