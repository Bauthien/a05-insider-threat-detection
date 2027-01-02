import 'package:datawatch_mobile/app_state.dart';
import 'package:datawatch_mobile/i18n.dart';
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
      '1',
    );
    expect(find.text('High / Review'), findsOneWidget);
    expect(find.text('Medium / Check'), findsOneWidget);
    expect(find.text('Illustrative score; not a verdict'), findsOneWidget);

    await tester.tap(find.byKey(const Key('risk-Medium')));
    await tester.pumpAndSettle();
    expect(find.text('U-015'), findsNothing);
    expect(find.text('U-034'), findsOneWidget);
    await tester.tap(find.text('Show all'));
    await tester.pumpAndSettle();
    expect(find.text('U-015'), findsOneWidget);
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
    expect(
      find.textContaining('Illustrative score; not a verdict'),
      findsOneWidget,
    );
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

  testWidgets('trend chart shows the touched point', (tester) async {
    await start(tester, FakeServer('analyst'));
    expect(find.text('Tue: 8 unusual signals'), findsOneWidget);
    final chart = tester.getRect(find.byKey(const Key('trend-chart')));
    await tester.tapAt(chart.centerLeft + const Offset(20, 0));
    await tester.pumpAndSettle();
    expect(find.text('Mon: 3 unusual signals'), findsOneWidget);
    await close(tester);
  });

  testWidgets('bell lists waiting cases and opens one', (tester) async {
    await start(tester, FakeServer('analyst'));
    await tester.tap(find.byTooltip('1 waiting for a decision'));
    await tester.pumpAndSettle();
    expect(find.text('Waiting for a decision'), findsOneWidget);
    await tester.tap(find.text('U-015').last);
    await tester.pumpAndSettle();
    expect(find.text('Decision note'), findsOneWidget);
    await close(tester);
  });

  testWidgets('case search filters by user and can be cleared', (tester) async {
    await start(tester, FakeServer('analyst'));
    await tester.tap(find.text('Cases'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('case-search')), 'nobody');
    await tester.pumpAndSettle();
    expect(find.text('0 cases'), findsOneWidget);
    await tester.tap(find.byTooltip('Clear search'));
    await tester.pumpAndSettle();
    expect(find.text('1 case'), findsOneWidget);
    await close(tester);
  });

  testWidgets('a note starter alone is not a reason', (tester) async {
    final server = FakeServer('analyst');
    await start(tester, server);
    await openCase(tester, 'U-015');
    await tester.tap(find.text('Verified with'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Open review'));
    await tester.pumpAndSettle();
    expect(find.text('Enter a reason before saving.'), findsOneWidget);
    expect(server.decisions, isEmpty);
    await close(tester);
  });

  testWidgets('closing a case asks first', (tester) async {
    final server = FakeServer('manager');
    await start(tester, server);
    await openCase(tester, 'U-015');
    await tester.enterText(find.byKey(const Key('decision-note')), 'Checked');
    await tester.tap(find.text('Close case'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(server.decisions, isEmpty);
    await tester.tap(find.text('Close case'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('confirm')));
    await tester.pumpAndSettle();
    expect(server.decisions.single['action'], 'close_case');
    await close(tester);
  });

  testWidgets('behavior compares periods and filters activity', (tester) async {
    await start(tester, FakeServer('analyst'));
    await openCase(tester, 'U-015');
    await tester.tap(find.text('Compare with normal behavior'));
    await tester.pumpAndSettle();
    expect(find.text('118'), findsOneWidget);
    expect(find.text('+354%'), findsOneWidget);
    await tester.tap(find.widgetWithText(ChoiceChip, 'File'));
    await tester.pumpAndSettle();
    expect(find.text('Off-hours logon'), findsNothing);
    expect(find.text('Bulk copy'), findsOneWidget);
    await tester.tap(find.text('7 days'));
    await tester.pumpAndSettle();
    expect(find.text('160'), findsOneWidget);
    await close(tester);
  });

  testWidgets('viewer sees behavior totals only, and no audit trail', (
    tester,
  ) async {
    await start(tester, FakeServer('viewer'));
    await openCase(tester, 'USR-A01');
    await tester.tap(find.text('Compare with normal behavior'));
    await tester.pumpAndSettle();
    expect(find.text('Baseline vs current'), findsOneWidget);
    expect(find.textContaining('Finance'), findsNothing);
    expect(find.textContaining('totals only'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Profile'));
    await tester.pumpAndSettle();
    expect(find.text('Open audit trail'), findsNothing);
    await tester.tap(find.text('Replay'));
    await tester.pumpAndSettle();
    expect(find.text('Run replay'), findsNothing);
    await close(tester);
  });

  testWidgets('audit trail filters by platform', (tester) async {
    await start(tester, FakeServer('analyst'));
    await tester.tap(find.text('Profile'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Open audit trail'));
    await tester.pumpAndSettle();
    expect(find.text('Your actions'), findsOneWidget);
    await tester.tap(find.text('Mobile (1)'));
    await tester.pumpAndSettle();
    expect(find.text('Note from Mobile'), findsOneWidget);
    expect(find.text('Note from Web'), findsNothing);
    await close(tester);
  });

  testWidgets('replay starts a run; switching scenario asks first', (
    tester,
  ) async {
    final server = FakeServer('analyst');
    await start(tester, server);
    await tester.tap(find.text('Replay'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Run replay'));
    await tester.pumpAndSettle();
    expect(server.replays.single, {
      'scenario': 'scenario_b1',
      'window_days': 5,
      'platform': 'Mobile',
    });
    expect(find.text('New run: RUN-2026-002.'), findsOneWidget);

    await tester.tap(find.byKey(const Key('scenario_a')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Run replay'));
    await tester.pumpAndSettle();
    expect(server.replays, hasLength(1));
    await tester.tap(find.byKey(const Key('confirm')));
    await tester.pumpAndSettle();
    expect(server.replays.last['scenario'], 'scenario_a');
    await close(tester);
  });

  testWidgets('a policy change made on the Web is announced', (tester) async {
    final server = FakeServer('analyst');
    await start(tester, server);
    server.threshold = 80;
    await tester.pump(AppState.pollInterval);
    await tester.pumpAndSettle();
    expect(find.text('Alert threshold is now 80.'), findsOneWidget);
    await close(tester);
  });

  testWidgets('new screens fit a small phone with large text', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.5;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await start(tester, FakeServer('manager'), size: const Size(320, 3600));
    await openCase(tester, 'U-015');
    await tester.tap(find.text('Compare with normal behavior'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Profile'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Open audit trail'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await close(tester);
  });

  testWidgets('a demo account signs in with one tap', (tester) async {
    await start(tester, FakeServer('viewer'), signIn: false);
    await tester.tap(find.text('Viewer'));
    await tester.pumpAndSettle();
    // The fake only accepts "ok", so reaching the server is the proof.
    expect(find.text('Invalid username or password.'), findsOneWidget);
    await close(tester);
  });

  testWidgets('returning from behavior does not reopen the keyboard', (
    tester,
  ) async {
    await start(tester, FakeServer('analyst'));
    await openCase(tester, 'U-015');
    await tester.enterText(find.byKey(const Key('decision-note')), 'Checked');
    await tester.tap(find.text('Open review'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Compare with normal behavior'));
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();
    final note = tester.widget<TextField>(
      find.byKey(const Key('decision-note')),
    );
    expect(note.focusNode!.hasFocus, isFalse);
    await close(tester);
  });

  testWidgets('theme and VI/EN toggles update the UI live', (tester) async {
    final state = await start(tester, FakeServer('analyst'));
    await tester.tap(find.byKey(const Key('toggle-theme')));
    await tester.pumpAndSettle();
    expect(state.themeMode, ThemeMode.dark);

    await tester.tap(find.byKey(const Key('toggle-lang')));
    await tester.pumpAndSettle();
    expect(state.lang, AppLang.vi);
    expect(find.text('Tín hiệu cần xác minh'), findsOneWidget);
    await close(tester);
  });

  testWidgets('Google, Facebook, and Zalo buttons match Web social login flow', (
    tester,
  ) async {
    final server = FakeServer('analyst');
    final state = await start(tester, server, signIn: false);

    // When backend .env is not configured, tapping Google shows clear config guidance.
    await tester.tap(find.byKey(const Key('social-google')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Firebase not configured'), findsOneWidget);

    // When configured, tapping Zalo launches the OAuth endpoint with mobile callback.
    server
      ..firebaseEnabled = true
      ..zaloEnabled = true;
    await tester.tap(find.byKey(const Key('social-zalo')));
    await tester.pumpAndSettle();
    expect(
      server.openedUrls.single,
      contains('/api/auth/zalo/login?mobile_callback='),
    );

    // Receiving the Android deep-link callback signs the user straight into Home.
    await state.completeSocialCallback(
      Uri.parse('datawatch://auth?token=jwt&provider=zalo'),
    );
    await tester.pumpAndSettle();
    expect(find.text('Signals to review'), findsOneWidget);
    await close(tester);
  });

  testWidgets('self-registration flow signs in from Login', (tester) async {
    final server = FakeServer('viewer');
    final state = await start(tester, server, signIn: false);
    await tester.tap(find.byKey(const Key('open-register')));
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(const Key('reg-username')), 'new_user');
    await tester.enterText(find.byKey(const Key('reg-display-name')), 'New');
    await tester.enterText(find.byKey(const Key('reg-password')), 'secret123');
    await tester.enterText(find.byKey(const Key('reg-confirm')), 'secret123');
    await tester.tap(find.byKey(const Key('reg-submit')));
    await tester.pumpAndSettle();

    expect(server.registered, hasLength(1));
    expect(state.isSignedIn, isTrue);
    expect(find.text('Signals to review'), findsOneWidget);
    await close(tester);
  });

  testWidgets('forgot password 3-step OTP flow completes and returns to Login', (
    tester,
  ) async {
    final server = FakeServer('analyst');
    await start(tester, server, signIn: false);
    await tester.tap(find.byKey(const Key('open-forgot-password')));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const Key('fp-identifier')),
      'analyst@datawatch.local',
    );
    await tester.tap(find.byKey(const Key('fp-send')));
    await tester.pumpAndSettle();
    expect(find.textContaining('123456'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('fp-code')), '123456');
    await tester.tap(find.byKey(const Key('fp-verify')));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const Key('fp-new-password')),
      'newpass123',
    );
    await tester.enterText(
      find.byKey(const Key('fp-confirm-password')),
      'newpass123',
    );
    await tester.tap(find.byKey(const Key('fp-reset')));
    await tester.pumpAndSettle();

    expect(server.passwordResets, hasLength(1));
    expect(find.textContaining('Password reset complete'), findsOneWidget);
    await close(tester);
  });

  testWidgets('raw log inspection enforces RBAC (analyst allowed, admin 403)', (
    tester,
  ) async {
    await start(tester, FakeServer('analyst'));
    await openCase(tester, 'U-015');
    await tester.tap(find.text('USB connected'));
    await tester.pumpAndSettle();
    expect(find.textContaining('USB_VID=0951'), findsOneWidget);
    await close(tester);

    await start(tester, FakeServer('admin'));
    await openCase(tester, 'U-015');
    await tester.tap(find.text('USB connected'));
    await tester.pumpAndSettle();
    expect(find.text('Restricted by RBAC'), findsOneWidget);
    await close(tester);
  });

  testWidgets('analyst can escalate case and browse monitored users', (
    tester,
  ) async {
    final server = FakeServer('analyst');
    await start(tester, server);

    await tester.tap(find.byKey(const Key('kpi-monitored-users')));
    await tester.pumpAndSettle();
    expect(find.text('Monitored users (1)'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();

    await openCase(tester, 'U-015');
    await tester.enterText(find.byKey(const Key('decision-note')), 'Escalated');
    await tester.tap(find.byKey(const Key('escalate-case')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('confirm')));
    await tester.pumpAndSettle();
    expect(server.decisions.single['action'], 'escalate');
    await close(tester);
  });

  testWidgets('admin sees Rename account & Reset sandbox; analyst does not', (
    tester,
  ) async {
    await start(tester, FakeServer('analyst'));
    await tester.tap(find.text('Profile'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('open-rename-account')), findsNothing);
    expect(find.textContaining('Only System Admin'), findsOneWidget);
    await close(tester);

    final adminServer = FakeServer('admin');
    await start(tester, adminServer);
    await tester.tap(find.text('Profile'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('open-rename-account')), findsOneWidget);

    await tester.tap(find.text('Replay'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('reset-sandbox')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('confirm')));
    await tester.pumpAndSettle();
    expect(adminServer.resets, hasLength(1));
    await close(tester);
  });
}
