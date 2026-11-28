import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:resqgrid_resq_app/screens/login_screen.dart';

void main() {
  testWidgets('shows the volunteer login screen', (WidgetTester tester) async {
    await tester.pumpWidget(const MaterialApp(home: LoginScreen()));

    expect(find.text('ResQGrid Volunteer — Login'), findsOneWidget);
    expect(find.text('Phone'), findsOneWidget);
    expect(find.text('Password'), findsOneWidget);
    expect(find.text('Login'), findsOneWidget);
  });
}