import json

from django.core.exceptions import PermissionDenied
from django.db import DatabaseError, connection
from django.test import Client, TestCase
from django.test.utils import CaptureQueriesContext

from dashboard.models import ActivityLog, AuditLog, DatasetVersion, FacilityZone, RiskEvent, SimulationRun, SystemState
from dashboard.services import ensure_seed_data


class DataWatchRBACAndWorkflowTests(TestCase):
    def setUp(self):
        ensure_seed_data()

    def _login_api(self, username, password):
        client = Client()
        resp = client.post(
            '/api/auth/login',
            data=json.dumps({'username': username, 'password': password}),
            content_type='application/json',
        )
        return client, resp

    def test_unauthenticated_redirects_and_api_401(self):
        client = Client()
        for url in ['/overview', '/timeline/', '/cases', '/logs', '/audit', '/admin-panel', '/profile']:
            r = client.get(url)
            self.assertEqual(r.status_code, 302, f'Expected redirect on {url}')
            self.assertTrue(r['Location'].startswith('/login'))

        api_r = client.get('/api/overview')
        self.assertEqual(api_r.status_code, 401)

    def test_login_returns_jwt_and_enforces_locked_account(self):
        admin_client, resp = self._login_api('admin', '123')
        self.assertEqual(resp.status_code, 200)
        body = resp.json()
        self.assertIn('token', body)
        self.assertEqual(body['user']['role'], 'admin')

        # Test JWT Bearer token auth on a fresh anonymous client
        jwt_client = Client()
        r_jwt = jwt_client.get('/api/overview', HTTP_AUTHORIZATION=f"Bearer {body['token']}")
        self.assertEqual(r_jwt.status_code, 200)

        # Lock viewer account via Admin API and verify viewer cannot sign in
        users_resp = admin_client.get('/api/admin/users').json()
        viewer_id = next(u['id'] for u in users_resp['users'] if u['username'] == 'viewer')
        lock_r = admin_client.patch(
            f'/api/admin/users/{viewer_id}',
            data=json.dumps({'is_locked': True}),
            content_type='application/json',
        )
        self.assertEqual(lock_r.status_code, 200)

        _, locked_login = self._login_api('viewer', 'Viewer@123')
        self.assertEqual(locked_login.status_code, 403)

    def test_viewer_rbac_restrictions_every_matrix_row(self):
        client, resp = self._login_api('viewer', 'Viewer@123')
        self.assertEqual(resp.status_code, 200)

        # Overview anonymized
        ov = client.get('/api/overview').json()
        self.assertTrue(all(ev['user_id'].startswith('USR-') for ev in ov['events']))

        # Replay, Threshold, Reset blocked
        self.assertEqual(client.post('/api/replay/start', '{}', content_type='application/json').status_code, 403)
        self.assertEqual(client.post('/api/threshold', json.dumps({'threshold': 80}), content_type='application/json').status_code, 403)
        self.assertEqual(client.post('/api/replay/reset', '{}', content_type='application/json').status_code, 403)

        # Timeline summary only (detailed milestones hidden)
        tl = client.get('/api/timeline/U-015').json()
        self.assertTrue(tl['timeline_restricted'])
        self.assertEqual(tl['timeline_events'], [])

        # Cases decision blocked
        self.assertEqual(
            client.post('/api/cases/EV-210/decision', json.dumps({'action': 'open_review', 'reason_note': 'test'}), content_type='application/json').status_code,
            403,
        )

        # Log Explorer counts only + raw_detail 403
        logs_res = client.get('/api/logs').json()
        self.assertTrue(logs_res['restricted'])
        self.assertEqual(logs_res['rows'], [])
        first_log = ActivityLog.objects.first()
        self.assertEqual(client.get(f'/api/logs/{first_log.id}/detail').status_code, 403)

        # Audit Trail & Admin Panel blocked (Web + API)
        self.assertEqual(client.get('/audit').status_code, 403)
        self.assertEqual(client.get('/api/audit').status_code, 403)
        self.assertEqual(client.get('/api/audit/export?format=csv').status_code, 403)
        self.assertEqual(client.get('/admin-panel').status_code, 403)
        self.assertEqual(client.get('/api/admin/models').status_code, 403)

    def test_analyst_workflow_mandatory_reason_mobile_sync_and_rbac(self):
        client, resp = self._login_api('analyst', 'Analyst@123')
        self.assertEqual(resp.status_code, 200)
        token = resp.json()['token']

        # Mandatory reason note enforced (empty blocked with 400)
        empty_note = client.post(
            '/api/cases/EV-210/decision',
            data=json.dumps({'action': 'open_review', 'reason_note': '   ', 'platform': 'Web'}),
            content_type='application/json',
        )
        self.assertEqual(empty_note.status_code, 400)

        # Mobile sync decision via JWT Bearer token with platform=Mobile
        mobile_client = Client()
        mob_resp = mobile_client.post(
            '/api/cases/EV-210/decision',
            data=json.dumps({
                'action': 'open_review',
                'reason_note': 'Verified off-hours USB copy from Flutter Mobile triage.',
                'platform': 'Mobile',
            }),
            content_type='application/json',
            HTTP_AUTHORIZATION=f'Bearer {token}',
        )
        self.assertEqual(mob_resp.status_code, 200)
        self.assertEqual(RiskEvent.objects.get(event_id='EV-210').case_status, RiskEvent.STATUS_IN_REVIEW)

        # Analyst cannot Close case
        close_resp = client.post(
            '/api/cases/EV-210/decision',
            data=json.dumps({'action': 'close_case', 'reason_note': 'Trying to close'}),
            content_type='application/json',
        )
        self.assertEqual(close_resp.status_code, 403)

        # Analyst CAN inspect raw_detail
        first_log = ActivityLog.objects.first()
        raw_resp = client.get(f'/api/logs/{first_log.id}/detail')
        self.assertEqual(raw_resp.status_code, 200)
        self.assertIn('raw_detail', raw_resp.json())

        # Analyst Audit Trail scoped to own only & cannot export
        aud = client.get('/api/audit').json()
        self.assertTrue(aud['scoped_own_only'])
        self.assertTrue(all(e['reviewer'] == 'analyst' for e in aud['entries']))
        self.assertTrue(any(e['event_id'] == 'EV-210' and e['platform'] == 'Mobile' for e in aud['entries']))
        self.assertEqual(client.get('/api/audit/export?format=csv').status_code, 403)

        # Analyst can view Model Lab read-only but cannot switch model or reset demo
        self.assertEqual(client.get('/admin-panel').status_code, 200)
        self.assertEqual(client.get('/api/admin/models').status_code, 200)
        self.assertEqual(client.post('/api/admin/models/activate', json.dumps({'model_key': 'autoencoder'}), content_type='application/json').status_code, 403)
        self.assertEqual(client.post('/api/replay/reset', '{}', content_type='application/json').status_code, 403)

    def test_manager_close_case_full_audit_and_exports(self):
        client, _ = self._login_api('manager', 'Manager@123')

        close_r = client.post(
            '/api/cases/EV-210/decision',
            data=json.dumps({
                'action': 'close_case',
                'reason_note': 'Reviewed with synthetic finance manager; legitimate scheduled audit backup.',
                'platform': 'Web',
            }),
            content_type='application/json',
        )
        self.assertEqual(close_r.status_code, 200)
        self.assertEqual(RiskEvent.objects.get(event_id='EV-210').case_status, RiskEvent.STATUS_CLOSED)

        # Manager sees all reviewers in Audit Trail and can export CSV & JSON
        aud = client.get('/api/audit').json()
        self.assertFalse(aud['scoped_own_only'])
        csv_r = client.get('/api/audit/export?format=csv')
        self.assertEqual(csv_r.status_code, 200)
        self.assertIn('text/csv', csv_r['Content-Type'])
        json_r = client.get('/api/audit/export?format=json')
        self.assertEqual(json_r.status_code, 200)
        self.assertIn('application/json', json_r['Content-Type'])

    def test_admin_separation_of_duties_replay_reset_and_model_switch(self):
        client, _ = self._login_api('admin', '123')

        # Separation of duties: Admin cannot issue case decisions or read raw_detail
        self.assertEqual(
            client.post('/api/cases/EV-210/decision', json.dumps({'action': 'open_review', 'reason_note': 'Admin note'}), content_type='application/json').status_code,
            403,
        )
        first_log = ActivityLog.objects.first()
        self.assertEqual(client.get(f'/api/logs/{first_log.id}/detail').status_code, 403)

        # Admin CAN switch model version, run replay, and reset demo
        sw = client.post('/api/admin/models/activate', json.dumps({'model_key': 'isolation_forest'}), content_type='application/json')
        self.assertEqual(sw.status_code, 200)
        self.assertEqual(SystemState.get_solo().model_version, 'iso-forest-v2.1')

        old_run = SystemState.get_solo().current_run_id
        rep = client.post('/api/replay/start', json.dumps({'scenario': 'scenario_a'}), content_type='application/json')
        self.assertEqual(rep.status_code, 200)
        self.assertNotEqual(SystemState.get_solo().current_run_id, old_run)

        rst = client.post('/api/replay/reset', json.dumps({'scenario': 'scenario_b1', 'seed': 42}), content_type='application/json')
        self.assertEqual(rst.status_code, 200)
        self.assertEqual(SystemState.get_solo().active_scenario, SystemState.SCENARIO_B1)

    def test_audit_log_immutability_and_qa_labels(self):
        entry = AuditLog.objects.first()
        entry.reason_note = 'Tampered'
        with self.assertRaises(PermissionDenied):
            entry.save()
        with self.assertRaises(PermissionDenied):
            entry.delete()

        # Verify mandatory QA labels on rendered pages
        client, _ = self._login_api('analyst', 'Analyst@123')
        ov_html = client.get('/overview').content.decode('utf-8')
        self.assertIn('ILLUSTRATIVE DATA', ov_html)
        self.assertIn('Illustrative score; not a verdict', ov_html)
        self.assertIn('Activity deviation over time', ov_html)

        login_html = Client().get('/login').content.decode('utf-8')
        self.assertIn('Offline / Sandbox Environment', login_html)
        self.assertIn('Quick Demo Account', login_html)

    def test_postgis_spatial_geofence_api_and_db_level_trigger(self):
        self.assertTrue(DatasetVersion.objects.exists())
        self.assertEqual(FacilityZone.objects.count(), 4)
        self.assertTrue(SimulationRun.objects.exists())

        analyst_client, _ = self._login_api('analyst', 'Analyst@123')
        sp_resp = analyst_client.get('/api/spatial/geofence')
        self.assertEqual(sp_resp.status_code, 200)
        sp_data = sp_resp.json()
        self.assertEqual(sp_data['srid'], 4326)
        self.assertEqual(sp_data['geojson']['type'], 'FeatureCollection')
        self.assertGreaterEqual(len(sp_data['geojson']['features']), 5)

        # Viewer receives anonymized user_id on spatial GeoJSON endpoint too
        viewer_client, _ = self._login_api('viewer', 'Viewer@123')
        v_data = viewer_client.get('/api/spatial/geofence').json()
        event_feats = [f for f in v_data['geojson']['features'] if f['properties']['feature_kind'] == 'activity_event']
        self.assertTrue(all(f['properties']['user_id'].startswith('USR-') for f in event_feats))

        # Verify PostgreSQL DB-level trigger blocks raw SQL UPDATE/DELETE on dashboard_auditlog
        if connection.vendor == 'postgresql':
            audit_id = AuditLog.objects.first().id
            with self.assertRaises(DatabaseError):
                with connection.cursor() as cur:
                    cur.execute('DELETE FROM dashboard_auditlog WHERE id = %s;', [audit_id])

    def test_unified_9_modules_bilingual_flag_toggle_and_alert_actions(self):
        client, _ = self._login_api('analyst', 'Analyst@123')

        # Verify all 9 unified module routes render HTTP 200 and include horizontal circular VN/US flags
        routes = [
            '/overview', '/logs', '/anomalies', '/risk-analysis',
            '/alerts', '/cases', '/timeline/U-015', '/monitored-users',
            '/reports', '/audit', '/admin-panel', '/profile',
        ]
        for rt in routes:
            resp = client.get(rt)
            self.assertEqual(resp.status_code, 200, f'Failed on {rt}')
            html = resp.content.decode('utf-8')
            self.assertIn('dw-flag-vn', html)
            self.assertIn('dw-flag-us', html)

        # Verify new JSON APIs (5 KPIs + 4 charts on Overview, Anomalies, Risk Analysis, Monitored Users, Reports, Notifications)
        ov = client.get('/api/overview').json()
        self.assertIn('activities_today', ov['kpi'])
        self.assertIn('tier4_distribution', ov['charts'])
        self.assertIn('normal_vs_anomalous', ov['charts'])
        self.assertIn('anomaly_categories', ov['charts'])

        self.assertEqual(client.get('/api/anomalies').status_code, 200)
        self.assertEqual(client.get('/api/risk-analysis').status_code, 200)
        self.assertEqual(client.get('/api/monitored-users').status_code, 200)
        self.assertEqual(client.get('/api/reports').status_code, 200)
        self.assertEqual(client.get('/api/notifications').status_code, 200)

        # Verify Alert Assign, Escalate, and Dismiss (False Positive) actions
        assign_r = client.post('/api/cases/EV-210/assign', json.dumps({'assignee': 'analyst'}), content_type='application/json')
        self.assertEqual(assign_r.status_code, 200)

        esc_r = client.post('/api/cases/EV-212/decision', json.dumps({
            'action': 'escalate',
            'reason_note': 'Escalating outbound attachment burst to Security Manager.',
        }), content_type='application/json')
        self.assertEqual(esc_r.status_code, 200)
        self.assertEqual(RiskEvent.objects.get(event_id='EV-212').case_status, RiskEvent.STATUS_ESCALATED)

        fp_r = client.post('/api/cases/EV-213/decision', json.dumps({
            'action': 'mark_false_positive',
            'reason_note': 'Confirmed authorized legal review batch.',
        }), content_type='application/json')
        self.assertEqual(fp_r.status_code, 200)
        self.assertEqual(RiskEvent.objects.get(event_id='EV-213').case_status, RiskEvent.STATUS_DISMISSED)

    def test_web_and_mobile_share_one_three_level_risk_scale(self):
        client, _ = self._login_api('analyst', 'Analyst@123')
        client.post('/api/threshold', json.dumps({'threshold': 70, 'window_days': 7}), content_type='application/json')

        cases = {c['event_id']: c for c in client.get('/api/cases').json()['cases']}
        self.assertEqual((cases['EV-210']['risk'], cases['EV-210']['action']), ('High', 'Review'))
        self.assertEqual((cases['EV-209']['risk'], cases['EV-209']['action']), ('Medium', 'Check'))

        # Filtering by a level returns only that level, on every endpoint the web uses
        for url, key in (('/api/cases?risk=High', 'cases'), ('/api/overview?risk=High', 'events'), ('/api/anomalies?tier=High', 'anomalies')):
            rows = client.get(url).json()[key]
            self.assertTrue(rows, url)
            self.assertEqual({r['risk'] for r in rows}, {'High'}, url)

        # Every payload that carries a score carries the same 3-level label
        high = [c for c in cases.values() if c['risk'] == 'High']
        for url, key in (('/api/risk-analysis', 'ranking'), ('/api/monitored-users', 'users'), ('/api/notifications', 'notifications'), ('/api/logs', 'rows')):
            for row in client.get(url).json()[key]:
                self.assertIn(row['risk'], ('High', 'Medium', 'Low'), url)
        ov = client.get('/api/overview?window=7').json()
        self.assertEqual([d['level'] for d in ov['charts']['risk_distribution']], ['Low', 'Medium', 'High'])
        self.assertEqual(sum(d['count'] for d in ov['charts']['risk_distribution']), len(ov['events']))
        self.assertEqual(client.get('/api/anomalies').json()['kpi']['high_risk_anomalies'], len(high))
        self.assertEqual(client.get('/api/reports').json()['summary']['critical_high_events'], len(high))

    def test_notifications_revision_changes_after_a_mobile_decision(self):
        client, _ = self._login_api('analyst', 'Analyst@123')
        before = client.get('/api/notifications').json()
        self.assertEqual(before['revision'], client.get('/api/notifications').json()['revision'])
        self.assertEqual(before['state']['threshold'], SystemState.get_solo().threshold)
        r = client.post('/api/cases/EV-210/decision', json.dumps({
            'action': 'open_review', 'reason_note': 'Checked on phone.', 'platform': 'Mobile',
        }), content_type='application/json')
        self.assertEqual(r.status_code, 200)
        self.assertNotEqual(before['revision'], client.get('/api/notifications').json()['revision'])

    def test_reading_pages_does_not_write_to_the_database(self):
        client, _ = self._login_api('analyst', 'Analyst@123')
        urls = ('/api/overview', '/api/cases', '/api/notifications', '/api/audit', '/api/risk-analysis')
        for url in urls:
            with CaptureQueriesContext(connection) as ctx:
                self.assertEqual(client.get(url).status_code, 200)
            writes = [q['sql'] for q in ctx if q['sql'].lstrip().upper().startswith(('INSERT', 'UPDATE', 'DELETE'))]
            self.assertEqual(writes, [], url)

    def test_only_admin_can_rename_own_and_other_accounts(self):
        from django.contrib.auth.models import User

        admin_client, _ = self._login_api('admin', '123')
        analyst_client, _ = self._login_api('analyst', 'Analyst@123')
        manager_client, _ = self._login_api('manager', 'Manager@123')
        viewer_client, _ = self._login_api('viewer', 'Viewer@123')

        admin_user = User.objects.get(username='admin')
        analyst_user = User.objects.get(username='analyst')

        # Non-admin roles cannot rename themselves or others (HTTP 403)
        for non_admin in (analyst_client, manager_client, viewer_client):
            self.assertEqual(
                non_admin.patch(
                    f'/api/admin/users/{analyst_user.id}',
                    data=json.dumps({'username': 'hacked', 'display_name': 'Hacked'}),
                    content_type='application/json',
                ).status_code,
                403,
            )
            self.assertEqual(
                non_admin.patch(
                    f'/api/admin/users/{admin_user.id}',
                    data=json.dumps({'username': 'hacked_admin', 'display_name': 'Hacked Admin'}),
                    content_type='application/json',
                ).status_code,
                403,
            )

        # Profile page shows rename form ONLY for Admin, and includes both RBAC matrix rows
        admin_prof_html = admin_client.get('/profile').content.decode('utf-8')
        self.assertIn('rename-self-form', admin_prof_html)
        self.assertIn('Account – Rename Own Login Account', admin_prof_html)
        self.assertIn('Account – Rename Other Portal Accounts', admin_prof_html)

        analyst_prof_html = analyst_client.get('/profile').content.decode('utf-8')
        self.assertNotIn('rename-self-form', analyst_prof_html)

        # Admin can rename another account
        r_other = admin_client.patch(
            f'/api/admin/users/{analyst_user.id}',
            data=json.dumps({'username': 'soc_lead', 'display_name': 'Jordan Updated'}),
            content_type='application/json',
        )
        self.assertEqual(r_other.status_code, 200)
        self.assertEqual(r_other.json()['user']['username'], 'soc_lead')
        self.assertEqual(r_other.json()['user']['display_name'], 'Jordan Updated')

        # Duplicate username rejected (400)
        dup_r = admin_client.patch(
            f'/api/admin/users/{admin_user.id}',
            data=json.dumps({'username': 'soc_lead'}),
            content_type='application/json',
        )
        self.assertEqual(dup_r.status_code, 400)

        # Admin can rename own account and gets a refreshed JWT token; ensure_seed_data won't recreate old 'admin'
        r_self = admin_client.patch(
            f'/api/admin/users/{admin_user.id}',
            data=json.dumps({'username': 'root_admin', 'display_name': 'Alex Super'}),
            content_type='application/json',
        )
        self.assertEqual(r_self.status_code, 200)
        self.assertIn('token', r_self.json())
        self.assertEqual(r_self.json()['user']['username'], 'root_admin')
        self.assertEqual(r_self.json()['user']['display_name'], 'Alex Super')

        # Next request triggers ensure_seed_data() and must NOT create a duplicate 'admin'
        self.assertEqual(admin_client.get('/profile').status_code, 200)
        self.assertFalse(User.objects.filter(username='admin').exists())
        self.assertTrue(AuditLog.objects.filter(action='Account Renamed').count() >= 2)

    def test_firebase_social_login_google_facebook_and_lock(self):
        from unittest.mock import patch
        from django.contrib.auth.models import User

        client = Client()

        # Login page renders Google, Facebook, and Zalo buttons
        login_html = client.get('/login').content.decode('utf-8')
        self.assertIn('btn-social-google', login_html)
        self.assertIn('btn-social-facebook', login_html)
        self.assertIn('btn-social-zalo', login_html)

        # Missing id_token returns 400
        self.assertEqual(
            client.post('/api/auth/firebase', data=json.dumps({}), content_type='application/json').status_code,
            400,
        )

        # Unconfigured Firebase Admin returns 503
        with patch('dashboard.social_auth.verify_firebase_id_token', side_effect=RuntimeError('Not configured')):
            resp_503 = client.post(
                '/api/auth/firebase',
                data=json.dumps({'id_token': 'dummy', 'provider': 'google'}),
                content_type='application/json',
            )
            self.assertEqual(resp_503.status_code, 503)

        # Valid Google Firebase ID token creates user, sets session + JWT, and writes AuditLog
        mock_google_claims = {
            'uid': 'fb_google_uid_001',
            'email': 'tuong.demo@gmail.com',
            'name': 'Tuong Demo',
            'firebase': {'sign_in_provider': 'google.com'},
        }
        with patch('dashboard.social_auth.verify_firebase_id_token', return_value=mock_google_claims):
            resp_ok = client.post(
                '/api/auth/firebase',
                data=json.dumps({'id_token': 'valid-google-token', 'provider': 'google'}),
                content_type='application/json',
            )
            self.assertEqual(resp_ok.status_code, 200)
            body = resp_ok.json()
            self.assertTrue(body['ok'])
            self.assertEqual(body['provider'], 'google')
            self.assertTrue(body['token'])
            self.assertEqual(body['user']['email'], 'tuong.demo@gmail.com')
            self.assertEqual(client.get('/overview').status_code, 200)

        self.assertTrue(AuditLog.objects.filter(action='Social Login', reviewer_username=body['user']['username']).exists())

        # Locking the social user blocks subsequent Firebase sign-in (403)
        u = User.objects.get(username=body['user']['username'])
        u.profile.is_locked = True
        u.profile.save(update_fields=['is_locked'])
        with patch('dashboard.social_auth.verify_firebase_id_token', return_value=mock_google_claims):
            resp_locked = client.post(
                '/api/auth/firebase',
                data=json.dumps({'id_token': 'valid-google-token', 'provider': 'google'}),
                content_type='application/json',
            )
            self.assertEqual(resp_locked.status_code, 403)

    def test_zalo_oauth_pkce_login_and_callback(self):
        from unittest.mock import MagicMock, patch
        from django.test import override_settings

        client = Client()

        # When unconfigured, /api/auth/zalo/login redirects with social_error=zalo_not_configured
        with override_settings(ZALO_APP_ID='', ZALO_APP_SECRET=''):
            r_unconf = client.get('/api/auth/zalo/login')
            self.assertEqual(r_unconf.status_code, 302)
            self.assertIn('zalo_not_configured', r_unconf['Location'])

        # When configured, /api/auth/zalo/login redirects to Zalo OAuth v4 with PKCE challenge & state
        with override_settings(ZALO_APP_ID='123456789', ZALO_APP_SECRET='secret_zalo_key', ZALO_CALLBACK_URL=''):
            r_start = client.get('/api/auth/zalo/login')
            self.assertEqual(r_start.status_code, 302)
            self.assertIn('oauth.zaloapp.com/v4/permission', r_start['Location'])
            self.assertIn('code_challenge=', r_start['Location'])

            state_val = client.session['zalo_oauth_state']

            mock_token_resp = MagicMock()
            mock_token_resp.json.return_value = {'access_token': 'zalo_access_tok_123'}
            mock_profile_resp = MagicMock()
            mock_profile_resp.json.return_value = {
                'id': '9988776655',
                'name': 'Nguyen Tuong Zalo',
                'picture': {'data': {'url': 'https://example.com/avatar.jpg'}},
            }

            with patch('dashboard.social_auth.requests.post', return_value=mock_token_resp), \
                 patch('dashboard.social_auth.requests.get', return_value=mock_profile_resp), \
                 patch('dashboard.social_auth.sync_zalo_user_to_firebase', return_value='mock-fb-custom-tok'):
                r_cb = client.get(f'/api/auth/zalo/callback?code=zalo_code_abc&state={state_val}')
                self.assertEqual(r_cb.status_code, 302)
                self.assertEqual(r_cb['Location'], '/overview')

            self.assertEqual(client.get('/overview').status_code, 200)
            self.assertTrue(AuditLog.objects.filter(action='Social Login', reason_note__icontains='Zalo').exists())

    def test_self_registration_defaults_to_viewer_and_logs_audit(self):
        client = Client()

        # Login links to /register, and /register renders cleanly
        self.assertIn('/register', client.get('/login').content.decode('utf-8'))
        reg_html = client.get('/register').content.decode('utf-8')
        self.assertIn('register-form', reg_html)
        self.assertIn('/login', reg_html)

        # Short password rejected (400)
        self.assertEqual(
            client.post('/api/auth/register', json.dumps({
                'display_name': 'New User', 'username': 'newuser1', 'password': '123', 'confirm_password': '123',
            }), content_type='application/json').status_code,
            400,
        )

        # Mismatched password confirmation rejected (400)
        self.assertEqual(
            client.post('/api/auth/register', json.dumps({
                'display_name': 'New User', 'username': 'newuser1', 'password': 'Password@1', 'confirm_password': 'Password@2',
            }), content_type='application/json').status_code,
            400,
        )

        # Duplicate username rejected (400)
        self.assertEqual(
            client.post('/api/auth/register', json.dumps({
                'display_name': 'Dup Analyst', 'username': 'analyst', 'password': 'Password@1', 'confirm_password': 'Password@1',
            }), content_type='application/json').status_code,
            400,
        )

        # Valid registration succeeds (201), assigns Viewer role, writes AuditLog, and enforces Viewer RBAC
        r_ok = client.post('/api/auth/register', json.dumps({
            'display_name': 'Minh Khoa',
            'username': 'minhkhoa_01',
            'email': 'minhkhoa@example.com',
            'password': 'Password@123',
            'confirm_password': 'Password@123',
        }), content_type='application/json')
        self.assertEqual(r_ok.status_code, 201)
        body = r_ok.json()
        self.assertTrue(body['ok'])
        self.assertTrue(body['token'])
        self.assertEqual(body['user']['role'], 'viewer')
        self.assertEqual(client.get('/overview').status_code, 200)
        self.assertEqual(client.get('/audit').status_code, 403)
        self.assertTrue(AuditLog.objects.filter(action='Account Registered', reviewer_username='minhkhoa_01').exists())

    def test_friendly_404_page_for_unknown_routes(self):
        # Unauthenticated visitor gets friendly 404 with Sign In / Create Account links
        guest = Client()
        r_guest = guest.get('/duong-dan-khong-ton-tai-123')
        self.assertEqual(r_guest.status_code, 404)
        guest_html = r_guest.content.decode('utf-8')
        self.assertIn('/duong-dan-khong-ton-tai-123', guest_html)
        self.assertIn('dw-404-sweep', guest_html)
        self.assertIn('/login', guest_html)
        self.assertIn('/register', guest_html)

        # Authenticated user gets friendly 404 with Overview / Alerts / Logs / Profile links
        auth_client, _ = self._login_api('analyst', 'Analyst@123')
        r_auth = auth_client.get('/missing-soc-page')
        self.assertEqual(r_auth.status_code, 404)
        auth_html = r_auth.content.decode('utf-8')
        self.assertIn('/missing-soc-page', auth_html)
        self.assertIn('/overview', auth_html)
        self.assertIn('/alerts', auth_html)

    def test_forgot_password_email_otp_flow(self):
        import re
        from django.core import mail

        client = Client()

        # Login page links to /forgot-password, and /forgot-password renders cleanly
        self.assertIn('/forgot-password', client.get('/login').content.decode('utf-8'))
        fp_html = client.get('/forgot-password').content.decode('utf-8')
        self.assertIn('fp-form-step1', fp_html)
        self.assertIn('dw-otp-input', fp_html)

        # Register an account with an email
        r_reg = client.post('/api/auth/register', json.dumps({
            'display_name': 'Reset Tester',
            'username': 'reset_tester',
            'email': 'reset.tester@example.com',
            'password': 'OldPassword@1',
            'confirm_password': 'OldPassword@1',
        }), content_type='application/json')
        self.assertEqual(r_reg.status_code, 201)
        client.get('/logout')

        # Unknown email returns 404
        self.assertEqual(
            client.post('/api/auth/forgot-password/request', json.dumps({'email': 'nobody@example.com'}), content_type='application/json').status_code,
            404,
        )

        # Valid email sends a 6-digit OTP email and logs AuditLog
        mail.outbox.clear()
        r_req = client.post(
            '/api/auth/forgot-password/request',
            json.dumps({'email': 'reset.tester@example.com'}),
            content_type='application/json',
        )
        self.assertEqual(r_req.status_code, 200)
        self.assertEqual(len(mail.outbox), 1)
        self.assertIn('reset.tester@example.com', mail.outbox[0].to)
        m = re.search(r'\b(\d{6})\b', mail.outbox[0].body)
        self.assertIsNotNone(m)
        otp_code = m.group(1)
        self.assertTrue(AuditLog.objects.filter(action='Password Reset Requested', reviewer_username='reset_tester').exists())

        # Wrong OTP rejected (400)
        wrong_code = '000000' if otp_code != '000000' else '111111'
        self.assertEqual(
            client.post('/api/auth/forgot-password/verify', json.dumps({
                'email': 'reset.tester@example.com', 'code': wrong_code,
            }), content_type='application/json').status_code,
            400,
        )

        # Correct OTP verifies (200)
        self.assertEqual(
            client.post('/api/auth/forgot-password/verify', json.dumps({
                'email': 'reset.tester@example.com', 'code': otp_code,
            }), content_type='application/json').status_code,
            200,
        )

        # Reset password succeeds (200)
        r_rst = client.post('/api/auth/forgot-password/reset', json.dumps({
            'email': 'reset.tester@example.com',
            'code': otp_code,
            'new_password': 'NewPassword@99',
            'confirm_password': 'NewPassword@99',
        }), content_type='application/json')
        self.assertEqual(r_rst.status_code, 200)
        self.assertTrue(AuditLog.objects.filter(action='Password Reset Completed', reviewer_username='reset_tester').exists())

        # Reusing the same OTP fails (400)
        self.assertEqual(
            client.post('/api/auth/forgot-password/reset', json.dumps({
                'email': 'reset.tester@example.com',
                'code': otp_code,
                'new_password': 'AnotherPassword@1',
                'confirm_password': 'AnotherPassword@1',
            }), content_type='application/json').status_code,
            400,
        )

        # Logging in with the NEW password succeeds (200), old password fails (401)
        self.assertEqual(
            client.post('/api/auth/login', json.dumps({'username': 'reset_tester', 'password': 'OldPassword@1'}), content_type='application/json').status_code,
            401,
        )
        self.assertEqual(
            client.post('/api/auth/login', json.dumps({'username': 'reset_tester', 'password': 'NewPassword@99'}), content_type='application/json').status_code,
            200,
        )


class Phase1DataAndSimulationTests(TestCase):
    def setUp(self):
        ensure_seed_data()

    def test_phase1_synthetic_population_and_four_channels(self):
        from dashboard.models import MonitoredUser

        users_count = MonitoredUser.objects.count()
        self.assertGreaterEqual(users_count, 20)
        self.assertLessEqual(users_count, 30)
        self.assertEqual(users_count, 25)

        channels = set(ActivityLog.objects.values_list('log_type', flat=True).distinct())
        self.assertEqual(channels, {'Logon', 'File', 'Device', 'Email'})

        for ev in RiskEvent.objects.all():
            self.assertTrue(0 <= ev.file_signal <= 100)
            self.assertTrue(0 <= ev.time_signal <= 100)
            self.assertTrue(0 <= ev.device_signal <= 100)
            self.assertIn('not a verdict', ev.context_summary.lower())

    def test_phase1_scenario_a_normal_baseline_stays_low(self):
        from dashboard.services import classify_risk, compute_effective_score, populate_scenario_data

        state = SystemState.get_solo()
        state.active_scenario = SystemState.SCENARIO_A
        state.save()
        populate_scenario_data(SystemState.SCENARIO_A, 42, state, seed_initial_audit=False)

        events = list(RiskEvent.objects.filter(scenario=SystemState.SCENARIO_A))
        self.assertGreaterEqual(len(events), 15)
        for ev in events:
            score = compute_effective_score(ev, state)
            self.assertTrue(10 <= score <= 35, f'{ev.event_id} score {score} outside normal range 10-35')
            risk, action = classify_risk(score, 70)
            self.assertEqual((risk, action), ('Low', 'Monitor'))
        self.assertEqual(ActivityLog.objects.filter(scenario=SystemState.SCENARIO_A, is_outside_geofence=True).count(), 0)

    def test_phase1_what_if_threshold_and_seed_reproducibility(self):
        from dashboard.scoring_engine import evaluate_what_if_threshold
        from dashboard.services import get_active_model_metric, populate_scenario_data

        state = SystemState.get_solo()
        metric = get_active_model_metric(state)
        events = list(RiskEvent.objects.select_related('monitored_user').filter(scenario=SystemState.SCENARIO_B1))

        sim60 = evaluate_what_if_threshold(events, state, metric, 60)
        sim70 = evaluate_what_if_threshold(events, state, metric, 70)
        sim80 = evaluate_what_if_threshold(events, state, metric, 80)

        self.assertGreaterEqual(sim60['high_count'], sim70['high_count'])
        self.assertGreaterEqual(sim70['high_count'], sim80['high_count'])
        ev210 = next(e for e in sim70['events'] if e['event_id'] == 'EV-210')
        self.assertEqual((ev210['user_id'], ev210['score'], ev210['risk']), ('U-015', 86, 'High'))

        # Re-seeding with same seed=42 reproduces identical scores and event set
        snapshot_before = [(e['event_id'], e['user_id'], e['score']) for e in sim70['events']]
        populate_scenario_data(SystemState.SCENARIO_B1, 42, state, seed_initial_audit=False)
        events_after = list(RiskEvent.objects.select_related('monitored_user').filter(scenario=SystemState.SCENARIO_B1))
        sim70_after = evaluate_what_if_threshold(events_after, state, metric, 70)
        snapshot_after = [(e['event_id'], e['user_id'], e['score']) for e in sim70_after['events']]
        self.assertEqual(snapshot_before, snapshot_after)

    def test_phase1_seed_data_management_command(self):
        from io import StringIO
        from django.core.management import call_command

        out = StringIO()
        call_command('seed_data', scenario='scenario_b1', seed=42, threshold=70, stdout=out)
        output = out.getvalue()
        self.assertIn('Monitored synthetic users : 25', output)
        self.assertIn('scenario_b1', output)
