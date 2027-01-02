"""Functional end-to-end test script for DataWatch / INSIGHT SECURITY (A05).

Usage:
    python test_functional.py
    python test_functional.py --base-url http://127.0.0.1:8000
"""

import argparse
import json
import sys
import urllib.error
import urllib.request


class FunctionalRunner:
    def __init__(self, base_url: str):
        self.base_url = base_url.rstrip("/")
        self.passed = 0
        self.failed = 0

    def request(self, method: str, path: str, token: str | None = None, payload: dict | None = None):
        url = f"{self.base_url}{path}"
        headers = {}
        data = None
        if token:
            headers["Authorization"] = f"Bearer {token}"
        if payload is not None:
            data = json.dumps(payload).encode("utf-8")
            headers["Content-Type"] = "application/json"

        req = urllib.request.Request(url, data=data, headers=headers, method=method)
        try:
            with urllib.request.urlopen(req, timeout=10) as resp:
                raw = resp.read().decode("utf-8", errors="replace")
                return resp.status, raw
        except urllib.error.HTTPError as exc:
            raw = exc.read().decode("utf-8", errors="replace")
            return exc.code, raw

    def login(self, username: str, password: str) -> tuple[int, dict]:
        status, raw = self.request(
            "POST",
            "/api/auth/login",
            payload={"username": username, "password": password},
        )
        return status, json.loads(raw) if raw else {}

    def check(self, tc_id: str, name: str, fn):
        try:
            detail = fn()
            self.passed += 1
            print(f"[PASS] {tc_id} - {name}: {detail}")
        except Exception as exc:
            self.failed += 1
            print(f"[FAIL] {tc_id} - {name}: {exc}")

    def run_all(self):
        tokens: dict[str, str] = {}

        def tc01_auth():
            status_unauth, _ = self.request("GET", "/api/overview")
            assert status_unauth == 401, f"Expected 401 without token, got {status_unauth}"
            creds = [
                ("admin", ["123", "Admin@123"]),
                ("analyst", ["Analyst@123"]),
                ("manager", ["Manager@123"]),
                ("viewer", ["Viewer@123"]),
            ]
            for user, pwds in creds:
                for pwd in pwds:
                    st, body = self.login(user, pwd)
                    if st == 200 and body.get("token"):
                        tokens[user] = body["token"]
                        break
                assert user in tokens, f"Login failed for {user}"
            return "4 roles JWT OK, unauthenticated blocked (401)"

        def tc02_web_pages():
            routes = [
                "/login",
                "/overview",
                "/logs",
                "/anomalies",
                "/risk-analysis",
                "/alerts",
                "/cases",
                "/timeline/U-015",
                "/monitored-users",
                "/reports",
                "/admin-panel",
            ]
            for r in routes:
                st, _ = self.request("GET", r)
                assert st in (200, 302), f"Route {r} returned {st}"
            return f"{len(routes)}/{len(routes)} web routes reachable"

        def tc03_overview_and_ev210():
            st, raw = self.request("GET", "/api/overview?threshold=70", token=tokens["analyst"])
            assert st == 200, f"Status {st}"
            data = json.loads(raw)
            events = data.get("events", [])
            assert len(events) > 0, "No risk events returned"
            ev210 = next((e for e in events if e.get("event_id") == "EV-210"), None)
            assert ev210 is not None, "EV-210 not found"
            assert ev210.get("user_id") == "U-015", f"Unexpected user_id: {ev210.get('user_id')}"
            assert ev210.get("score", 0) >= 75, f"Low score for EV-210: {ev210.get('score')}"
            return f"EV-210 (U-015) score={ev210.get('score')}/100, events={len(events)}"

        def tc04_what_if_and_users():
            counts = {}
            for th in (60, 70, 80):
                st, raw = self.request("GET", f"/api/overview?threshold={th}", token=tokens["analyst"])
                assert st == 200
                events = json.loads(raw).get("events", [])
                counts[th] = sum(1 for e in events if (e.get("score") or 0) >= th)
            assert counts[60] >= counts[70] >= counts[80], f"Unexpected threshold trend: {counts}"

            st_u, raw_u = self.request("GET", "/api/monitored-users", token=tokens["analyst"])
            assert st_u == 200
            users_data = json.loads(raw_u)
            users = users_data.get("users", users_data.get("items", []))
            assert len(users) == 25, f"Expected 25 synthetic users, got {len(users)}"
            return f"High count @60/70/80 = {counts[60]}/{counts[70]}/{counts[80]}, users=25"

        def tc05_logs_and_rbac_raw_detail():
            log_id = None
            for ch in ("Logon", "File", "Device", "Email"):
                st, raw = self.request("GET", f"/api/logs?log_type={ch}", token=tokens["analyst"])
                assert st == 200, f"Logs filter {ch} failed: {st}"
                items = json.loads(raw).get("rows", [])
                assert len(items) > 0, f"No logs for channel {ch}"
                if log_id is None:
                    log_id = items[0].get("id")

            st_ok, _ = self.request("GET", f"/api/logs/{log_id}/detail", token=tokens["analyst"])
            assert st_ok == 200, f"Analyst raw_detail failed: {st_ok}"
            st_v, _ = self.request("GET", f"/api/logs/{log_id}/detail", token=tokens["viewer"])
            assert st_v == 403, f"Viewer raw_detail should be 403, got {st_v}"
            st_a, _ = self.request("GET", f"/api/logs/{log_id}/detail", token=tokens["admin"])
            assert st_a == 403, f"Admin raw_detail should be 403 (SoD), got {st_a}"
            return f"4 channels OK; raw_detail: analyst=200, viewer=403, admin=403"

        def tc06_viewer_anonymization():
            st, raw = self.request("GET", "/api/overview?threshold=70", token=tokens["viewer"])
            assert st == 200
            events = json.loads(raw).get("events", [])
            assert events and events[0].get("user_id", "").startswith("USR-"), f"Not anonymized: {events[0].get('user_id')}"
            st_rep, _ = self.request(
                "POST",
                "/api/replay/start",
                token=tokens["viewer"],
                payload={"scenario": "scenario_a", "seed": 42},
            )
            assert st_rep == 403, f"Viewer replay should be 403, got {st_rep}"
            return f"Viewer sees {events[0].get('user_id')}, replay blocked (403)"

        def tc07_human_in_the_loop_and_mobile_sync():
            st_empty, _ = self.request(
                "POST",
                "/api/cases/EV-210/decision",
                token=tokens["analyst"],
                payload={"action": "open_review", "reason_note": "", "platform": "Mobile"},
            )
            assert st_empty == 400, f"Empty reason_note should be 400, got {st_empty}"

            note = "Functional test: verified 02:15 AM bulk finance copy + USB mount"
            st_ok, _ = self.request(
                "POST",
                "/api/cases/EV-210/decision",
                token=tokens["analyst"],
                payload={"action": "open_review", "reason_note": note, "platform": "Mobile"},
            )
            assert st_ok == 200, f"Decision failed: {st_ok}"

            st_aud, raw_aud = self.request("GET", "/api/audit", token=tokens["analyst"])
            assert st_aud == 200
            logs = json.loads(raw_aud).get("entries", [])
            assert any(l.get("platform") == "Mobile" and note in (l.get("reason_note") or "") for l in logs), (
                "Mobile decision not synced to Audit Trail"
            )

            st_mob, raw_mob = self.request("GET", "/api/mobile/overview", token=tokens["analyst"])
            assert st_mob == 200 and json.loads(raw_mob).get("review_list") is not None
            return "Empty note blocked (400), Mobile decision synced to Web Audit Trail"

        def tc08_manager_close_and_export():
            st_close, _ = self.request(
                "POST",
                "/api/cases/EV-210/decision",
                token=tokens["manager"],
                payload={"action": "close_case", "reason_note": "Manager verified & closed in QA", "platform": "Web"},
            )
            assert st_close == 200, f"Manager close_case failed: {st_close}"
            st_csv, raw_csv = self.request("GET", "/api/audit/export?format=csv", token=tokens["manager"])
            assert st_csv == 200 and len(raw_csv) > 20, f"CSV export failed: {st_csv}"
            return "Manager close_case (200) & CSV export OK"

        def tc09_spatial_geofence():
            st, raw = self.request("GET", "/api/spatial/geofence", token=tokens["analyst"])
            assert st == 200, f"Geofence failed: {st}"
            geo = json.loads(raw).get("geojson", {})
            assert geo.get("type") == "FeatureCollection", f"Invalid GeoJSON type: {geo.get('type')}"
            return f"GeoJSON FeatureCollection with {len(geo.get('features', []))} features"

        def tc10_replay_scenarios():
            st_a, _ = self.request(
                "POST",
                "/api/replay/start",
                token=tokens["analyst"],
                payload={"scenario": "scenario_a", "seed": 42, "threshold": 70},
            )
            assert st_a == 200, f"Replay scenario_a failed: {st_a}"
            _, raw_a = self.request("GET", "/api/overview?threshold=70", token=tokens["analyst"])
            events_a = json.loads(raw_a).get("events", [])
            high_a = sum(1 for e in events_a if (e.get("score") or 0) >= 70)
            assert high_a == 0, f"Scenario A should have 0 High alerts, got {high_a}"

            # Restore scenario_b1 so demo state stays clean
            st_b, _ = self.request(
                "POST",
                "/api/replay/start",
                token=tokens["analyst"],
                payload={"scenario": "scenario_b1", "seed": 42, "threshold": 70},
            )
            assert st_b == 200, f"Restore scenario_b1 failed: {st_b}"
            return "Scenario A High=0, restored Scenario B1 cleanly"

        tests = [
            ("TC-01", "Auth JWT & 401 Protection", tc01_auth),
            ("TC-02", "Web Portal 9 Modules Reachable", tc02_web_pages),
            ("TC-03", "Overview & EV-210 Explainability", tc03_overview_and_ev210),
            ("TC-04", "What-if Threshold (60/70/80) & 25 Users", tc04_what_if_and_users),
            ("TC-05", "4-Channel Logs & RBAC raw_detail", tc05_logs_and_rbac_raw_detail),
            ("TC-06", "Viewer Anonymization & Replay Lock", tc06_viewer_anonymization),
            ("TC-07", "Human-in-the-loop & Mobile->Web Sync", tc07_human_in_the_loop_and_mobile_sync),
            ("TC-08", "Manager Close Case & CSV Export", tc08_manager_close_and_export),
            ("TC-09", "PostGIS Spatial Geofence API", tc09_spatial_geofence),
            ("TC-10", "Replay Scenario A & Restore B1", tc10_replay_scenarios),
        ]

        print(f"Running DataWatch Functional Tests against {self.base_url} ...")
        print("-" * 72)
        for tc_id, name, fn in tests:
            self.check(tc_id, name, fn)
        print("-" * 72)
        print(f"Summary: {self.passed}/{self.passed + self.failed} passed, {self.failed} failed")
        return 0 if self.failed == 0 else 1


def main():
    parser = argparse.ArgumentParser(description="DataWatch Functional Test Runner")
    parser.add_argument("--base-url", default="http://127.0.0.1:8000", help="Server base URL")
    args = parser.parse_args()
    runner = FunctionalRunner(args.base_url)
    sys.exit(runner.run_all())


if __name__ == "__main__":
    main()
