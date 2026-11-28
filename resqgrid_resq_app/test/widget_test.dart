import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:resqgrid_core/resqgrid_core.dart';
import 'package:resqgrid_resq_app/screens/camp_dashboard.dart';
import 'package:resqgrid_resq_app/screens/hospital_dashboard.dart';
import 'package:resqgrid_resq_app/screens/login_screen.dart';
import 'package:resqgrid_resq_app/screens/ngo_dashboard.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('Volunteer LoginScreen renders title and fields', (WidgetTester tester) async {
    await tester.pumpWidget(const MaterialApp(home: LoginScreen()));

    expect(find.text('ResQGrid Volunteer — Login'), findsOneWidget);
    expect(find.text('Phone'), findsOneWidget);
    expect(find.text('Password'), findsOneWidget);
    expect(find.text('Login'), findsOneWidget);
  });

  testWidgets('HospitalDashboard renders all 6 hospital resource fields', (WidgetTester tester) async {
    const session = SessionData(
      token: 'tok',
      userId: '3',
      userName: 'Ghatal Rural Hospital',
      role: 'Hospital',
      phone: '9000000003',
    );
    await tester.pumpWidget(const MaterialApp(home: HospitalDashboard(session: session)));
    await tester.pumpAndSettle();

    expect(find.textContaining('Hospital'), findsWidgets);
    expect(find.textContaining('Beds'), findsOneWidget);
    expect(find.textContaining('Doctors'), findsOneWidget);
    expect(find.textContaining('Blood'), findsOneWidget);
    expect(find.textContaining('Medicine'), findsOneWidget);
    expect(find.textContaining('Oxygen'), findsOneWidget);
    expect(find.textContaining('IncomingPatients'), findsOneWidget);
  });

  testWidgets('NgoDashboard renders NGO inventory and add-custom button', (WidgetTester tester) async {
    const session = SessionData(
      token: 'tok',
      userId: '5',
      userName: 'Sundarban Relief NGO',
      role: 'NGO',
      phone: '9000000005',
    );
    await tester.pumpWidget(const MaterialApp(home: NgoDashboard(session: session)));
    await tester.pump();

    expect(find.textContaining('NGO'), findsWidgets);
    expect(find.text('Save Inventory'), findsOneWidget);
  });

  testWidgets('CampDashboard renders capacity and occupied fields', (WidgetTester tester) async {
    const session = SessionData(
      token: 'tok',
      userId: '6',
      userName: 'Ghatal High School Camp',
      role: 'Camp',
      phone: '9000000006',
    );
    await tester.pumpWidget(const MaterialApp(home: CampDashboard(session: session)));
    await tester.pumpAndSettle();

    expect(find.textContaining('Camp'), findsWidgets);
    expect(find.textContaining('Capacity'), findsOneWidget);
    expect(find.textContaining('Occupied'), findsOneWidget);
  });
}
