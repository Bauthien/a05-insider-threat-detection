import 'package:datawatch_mobile/app_state.dart';
import 'package:datawatch_mobile/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_server.dart';

void main() {
  Future<AppState> start(
    WidgetTester tester,
    FakeServer server, {
    bool signIn = true,
    Size size = const Size(360, 2400),
  }) async {
    tester.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final state = await server.state();
    if (signIn) await state.login('test', server.role, 'ok');
    await tester.pumpWidget(DataWatchApp(state: state));
    await tester.pumpAndSettle();
    return state;
  }

  Future<void> close(WidgetTester tester) =>
      tester.pumpWidget(const SizedBox());

  Future<void> openCase(WidgetTester tester, String userId) async {
    await tester.tap(find.text(userId).first);
    await tester.pumpAndSettle();
  }

  testWidgets('login shows server errors, then opens Home', (tester) async {
    await start(tester, FakeServer('analyst'), signIn: false);
    await tester.enterText(find.byKey(const Key('username')), 'analyst');
    await tester.enterText(find.byKey(const Key('password')), 'bad');
    await tester.tap(find.text('Sign in'));
    await tester.pumpAndSettle();
    expect(find.text('Invalid username or password.'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('password')), 'ok');
    await tester.tap(find.text('Sign in'));
    await tester.pumpAndSettle();
    expect(find.text('Signals to review'), findsOneWidget);
    await close(tester);
  });

  testWidgets('Home shows risk as text and filters the list', (tester) async {
    await start(tester, FakeServer('analyst'));
    expect(
      tester.widget<Text>(find.byKey(const Key('signal-count'))).data,
      '2',
    );
    expect(find.text('High / Review'), findsOneWidget);
    expect(find.text('Medium / Check'), findsOneWidget);
    expect(find.text('Illustrative score; not a verdict'), findsOneWidget);

    await tester.tap(find.text('Filter'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Medium').last);
    await tester.pumpAndSettle();
    expect(find.text('U-015'), findsNothing);
    expect(find.text('U-034'), findsOneWidget);
    await close(tester);
  });

  testWidgets('analyst must enter a note, then the decision syncs', (
    tester,
  ) async {
    final server = FakeServer('analyst');
    await start(tester, server);
    await openCase(tester, 'U-015');
    expect(find.text('Elevated'), findsOneWidget);
    expect(find.text('Unverified'), findsOneWidget);
    expect(find.text('Illustrative score; not a verdict'), findsOneWidget);
    expect(find.text('Close case'), findsNothing);

    await tester.tap(find.text('Open review'));
    await tester.pumpAndSettle();
    expect(find.text('Enter a reason before saving.'), findsOneWidget);
    expect(server.decisions, isEmpty);

    await tester.enterText(find.byKey(const Key('decision-note')), 'Checked');
    await tester.tap(find.text('Open review'));
    await tester.pumpAndSettle();
    expect(server.decisions.single['platform'], 'Mobile');
    expect(find.text('In Review'), findsWidgets);
    await close(tester);
  });

  testWidgets('background sync does not erase a note being typed', (
    tester,
  ) async {
    final state = await start(tester, FakeServer('analyst'));
    await openCase(tester, 'U-015');
    await tester.enterText(find.byKey(const Key('decision-note')), 'Draft');
    await tester.pump(AppState.pollInterval);
    await tester.pumpAndSettle();
    expect(state.revision, greaterThan(1));
    expect(find.text('Draft'), findsOneWidget);
    await close(tester);
  });

  testWidgets('viewer sees no summary, logs, history or actions', (
    tester,
  ) async {
    await start(tester, FakeServer('viewer'));
    await openCase(tester, 'USR-A01');
    expect(find.textContaining('Finance'), findsNothing);
    expect(find.text('Related activity'), findsNothing);
    expect(find.text('Decision history'), findsNothing);
    expect(find.text('Earlier note'), findsNothing);
    expect(find.text('Open review'), findsNothing);
    expect(find.textContaining('Read-only access'), findsOneWidget);
    await close(tester);
  });

  testWidgets('manager can close a case, admin cannot decide', (tester) async {
    await start(tester, FakeServer('manager'));
    await openCase(tester, 'U-015');
    expect(find.text('Close case'), findsOneWidget);
    await close(tester);

    await start(tester, FakeServer('admin'));
    await openCase(tester, 'U-015');
    expect(find.text('Open review'), findsNothing);
    expect(find.text('Related activity'), findsOneWidget);
    await close(tester);
  });

  testWidgets('Replay previews first and changes the server on Apply', (
    tester,
  ) async {
    final server = FakeServer('analyst');
    await start(tester, server);
    await tester.tap(find.text('Replay'));
    await tester.pumpAndSettle();

    await tester.drag(find.byType(Slider), const Offset(400, 0));
    await tester.pumpAndSettle();
    expect(find.text('90'), findsWidgets);
    expect(find.text('1 → 0'), findsOneWidget); // High
    expect(server.policies, isEmpty);

    await tester.tap(find.text('1 day'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Apply to Web and Mobile'));
    await tester.pumpAndSettle();
    expect(server.policies.single, {
      'threshold': 90,
      'window_days': 1,
      'platform': 'Mobile',
    });
    expect(find.text('Alerts now'), findsOneWidget);
    await close(tester);
  });

  testWidgets('viewer cannot change the policy', (tester) async {
    await start(tester, FakeServer('viewer'));
    await tester.tap(find.text('Replay'));
    await tester.pumpAndSettle();
    expect(tester.widget<Slider>(find.byType(Slider)).onChanged, isNull);
    expect(find.text('Apply to Web and Mobile'), findsNothing);
    await close(tester);
  });

  testWidgets('expired session closes an open case and explains why', (
    tester,
  ) async {
    final server = FakeServer('analyst');
    await start(tester, server);
    await openCase(tester, 'U-015');
    server.expired = true;
    await tester.pump(AppState.pollInterval);
    await tester.pumpAndSettle();
    expect(find.text('Sign in'), findsOneWidget);
    expect(find.textContaining('Your session has ended'), findsOneWidget);
    await close(tester);
  });

  testWidgets('layouts fit a small phone with large text', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.5;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await start(tester, FakeServer('manager'), size: const Size(320, 3600));
    for (final tab in ['Cases', 'Replay', 'Profile', 'Home']) {
      await tester.tap(find.text(tab).last);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: tab);
    }
    await openCase(tester, 'U-015');
    expect(tester.takeException(), isNull);
    await close(tester);
  });
}
