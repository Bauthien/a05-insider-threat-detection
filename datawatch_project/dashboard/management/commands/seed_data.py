"""
Django management command: python manage.py seed_data

Member 1 (Data & Simulation) CLI utility to deterministically seed PostgreSQL or SQLite
with 25 synthetic accounts, 4-channel behavioral logs (Logon, File, Device, Email),
Scenario A (Normal Baseline) or Scenario B1 (CERT Insider Pattern), and optional JSON export.
"""

from __future__ import annotations

import json
from pathlib import Path

from django.core.management.base import BaseCommand
from django.db.models import Count

from dashboard.models import ActivityLog, MonitoredUser, RiskEvent, SystemState
from dashboard.scoring_engine import DISCLAIMER_TEXT, evaluate_what_if_threshold
from dashboard.services import ensure_seed_data, get_active_model_metric, populate_scenario_data


class Command(BaseCommand):
    help = 'Deterministically seed DataWatch synthetic dataset (25 users, 4 log channels, Scenario A / B1).'

    def add_arguments(self, parser):
        parser.add_argument(
            '--scenario',
            type=str,
            choices=[SystemState.SCENARIO_A, SystemState.SCENARIO_B1],
            default=SystemState.SCENARIO_B1,
            help='Scenario to load: scenario_a (Normal Baseline) or scenario_b1 (CERT Insider Pattern).',
        )
        parser.add_argument(
            '--seed',
            type=int,
            default=42,
            help='Deterministic random seed for 100%% reproducibility (default: 42).',
        )
        parser.add_argument(
            '--threshold',
            type=int,
            default=70,
            help='Initial What-if alert threshold between 50 and 90 (default: 70).',
        )
        parser.add_argument(
            '--export-json',
            type=str,
            default='',
            help='Optional output path to export a JSON snapshot of seeded users, events, and threshold summary.',
        )

    def handle(self, *args, **options):
        scenario = options['scenario']
        seed = int(options['seed'])
        threshold = max(50, min(90, int(options['threshold'])))
        export_path = (options['export_json'] or '').strip()

        ensure_seed_data()
        state = SystemState.get_solo()
        state.active_scenario = scenario
        state.seed = seed
        state.threshold = threshold
        state.run_counter += 1
        state.current_run_id = f'RUN-2026-{state.run_counter:03d}'
        state.save()

        populate_scenario_data(scenario, seed, state, seed_initial_audit=True)

        users_count = MonitoredUser.objects.count()
        events = list(RiskEvent.objects.select_related('monitored_user').filter(scenario=scenario))
        logs_by_type = {
            row['log_type']: row['total']
            for row in ActivityLog.objects.filter(scenario=scenario)
            .values('log_type')
            .annotate(total=Count('id'))
        }
        metric = get_active_model_metric(state)
        sim = evaluate_what_if_threshold(events, state, metric, threshold)

        self.stdout.write(self.style.SUCCESS(f'Seeded DataWatch ({scenario}, seed={seed}, run_id={state.current_run_id})'))
        self.stdout.write(f'  Monitored synthetic users : {users_count}')
        self.stdout.write(f'  Activity logs (4 channels): {sum(logs_by_type.values())} -> {logs_by_type}')
        self.stdout.write(
            f'  Risk events @ threshold={threshold}: '
            f"High={sim['high_count']}, Medium={sim['medium_count']}, Low={sim['low_count']} "
            f"(Alert volume={sim['alert_volume']})"
        )

        if export_path:
            payload = {
                'scenario': scenario,
                'seed': seed,
                'run_id': state.current_run_id,
                'model_version': state.model_version,
                'disclaimer': DISCLAIMER_TEXT,
                'users_count': users_count,
                'logs_by_type': logs_by_type,
                'what_if_summary': sim,
            }
            out = Path(export_path)
            out.write_text(json.dumps(payload, indent=2), encoding='utf-8')
            self.stdout.write(self.style.SUCCESS(f'  Exported JSON snapshot -> {out.resolve()}'))
