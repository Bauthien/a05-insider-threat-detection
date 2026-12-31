import 'package:datawatch_mobile/api_client.dart';
import 'package:datawatch_mobile/app_state.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_server.dart';

void main() {
  late FakeServer server;
  late AppState state;

  setUp(() async {
    server = FakeServer('analyst');
    state = await server.state();
    await state.login('test', 'analyst', 'ok');
    await state.refresh();
    await pumpEventQueue();
  });
  tearDown(() => state.dispose());

  test('normalizes server addresses typed by hand', () {
    expect(normalizeBaseUrl(' 192.168.1.5:8000/ '), 'http://192.168.1.5:8000');
    expect(normalizeBaseUrl('https://a.ngrok.app'), 'https://a.ngrok.app');
    expect(normalizeBaseUrl(''), isNull);
    expect(normalizeBaseUrl('ftp://x'), isNull);
  });

  test('keeps the session across restarts', () async {
    final again = AppState(
      api: ApiClient(baseUrl: 'http://other'),
      prefs: state.prefs,
    );
    expect(again.user?.username, 'analyst');
    expect(again.api.token, 'jwt');
    expect(again.api.baseUrl, 'http://test');
  });

  test('sends decisions as Mobile and syncs the new status', () async {
    await state.decide('EV-210', 'open_review', '  Verified  ');
    expect(server.decisions.single, {
      'action': 'open_review',
      'reason_note': 'Verified',
      'platform': 'Mobile',
    });
    expect(state.cases.single.caseStatus, 'In Review');
  });

  test('never sends a blank decision note', () async {
    await expectLater(
      state.decide('EV-210', 'open_review', '   '),
      throwsA(isA<ApiException>()),
    );
    expect(server.decisions, isEmpty);
  });

  test('picks up policy changes made on the Web', () async {
    server.threshold = 80;
    await state.refresh();
    expect(state.overview!.state.threshold, 80);
  });

  test('an expired token signs out and clears stored credentials', () async {
    server.expired = true;
    await state.refresh();
    expect(state.isSignedIn, isFalse);
    expect(state.signedOutReason, isNotNull);
    expect(state.prefs.getString('token'), isNull);
  });

  test('losing the network keeps the last data and reports it', () async {
    server.offline = true;
    await state.refresh();
    expect(state.isSignedIn, isTrue);
    expect(state.overview, isNotNull);
    expect(state.error, contains('Cannot reach the server'));
  });

  test('one sync never sends parallel requests', () async {
    server.maxInFlight = 0;
    await state.refresh();
    expect(server.maxInFlight, 1);
  });

  test('a crashed server is reported as a server error', () async {
    server.crashed = true;
    await state.refresh();
    expect(state.error, 'Server error (500).');
  });

  test('a response arriving after sign-out is discarded', () async {
    final pending = state.refresh();
    await state.logout();
    await pending;
    expect(state.overview, isNull);
    expect(state.isSignedIn, isFalse);
  });
}
