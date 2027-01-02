"""
DataWatch Phase 1 Scoring & Explainability Engine (Member 1 - Data & Simulation).

Provides deterministic, interpretable anomaly scoring (0-100), normalized 3-channel
explainability signals (File activity, Time deviation, Device pattern), and What-if
threshold simulation without retraining. Designed so Phase 2 ML models (Statistical
Baseline, Isolation Forest, Autoencoder) plug in cleanly without changing API contracts.
"""

from __future__ import annotations

from dataclasses import dataclass
from typing import Iterable

from .models import ModelMetric, RiskEvent, SystemState

DISCLAIMER_TEXT = 'Illustrative score; not a verdict'


@dataclass(frozen=True)
class ExplainabilityResult:
    file_signal: int
    time_signal: int
    device_signal: int
    composite_score: int
    summary_en: str


def _clamp_score(value: float, low: int = 5, high: int = 99) -> int:
    return max(low, min(high, int(round(value))))


def compute_explainability_signals(
    *,
    baseline_file: int,
    current_file: int,
    baseline_logon: int,
    current_logon: int,
    baseline_device: int,
    current_device: int,
    off_hours_events: int = 0,
    spatial_deviation_km: float = 0.0,
    is_normal_scenario: bool = False,
) -> ExplainabilityResult:
    """
    Compute 3 normalized explainability signals (0-100) and a weighted composite
    anomaly score from behavioral deviation against a user's personal baseline.
    """
    file_ratio = current_file / max(1, baseline_file)
    logon_ratio = current_logon / max(1, baseline_logon)
    device_ratio = current_device / max(1, baseline_device)

    if is_normal_scenario:
        file_sig = _clamp_score(12 + max(0.0, file_ratio - 0.85) * 35, 8, 34)
        time_sig = _clamp_score(10 + max(0.0, logon_ratio - 0.85) * 30 + off_hours_events * 6, 8, 32)
        dev_sig = _clamp_score(8 + max(0.0, device_ratio - 0.85) * 20, 6, 26)
        composite = _clamp_score(0.42 * file_sig + 0.36 * time_sig + 0.22 * dev_sig, 10, 35)
        summary = (
            'Activity remains aligned with personal 30-day baseline during standard business hours '
            '(08:00-17:30) inside authorized campus zones. '
            f'{DISCLAIMER_TEXT}.'
        )
        return ExplainabilityResult(
            file_signal=file_sig,
            time_signal=time_sig,
            device_signal=dev_sig,
            composite_score=composite,
            summary_en=summary,
        )

    file_sig = _clamp_score(22 + max(0.0, file_ratio - 1.0) * 22, 18, 95)
    time_sig = _clamp_score(
        18 + max(0.0, logon_ratio - 1.0) * 24 + off_hours_events * 16 + min(22.0, spatial_deviation_km * 1.4),
        15,
        94,
    )
    dev_sig = _clamp_score(14 + max(0.0, device_ratio - 1.0) * 14, 12, 92)
    composite = _clamp_score(0.42 * file_sig + 0.35 * time_sig + 0.23 * dev_sig, 15, 95)

    reasons = []
    if file_sig >= 65:
        reasons.append(f'elevated file volume ({file_ratio:.1f}x personal baseline)')
    if time_sig >= 60:
        reasons.append('off-hours activity outside standard 08:00-17:30 shift')
    if dev_sig >= 50:
        reasons.append('unusual removable device pattern')
    if spatial_deviation_km >= 5.0:
        reasons.append(f'remote relay {spatial_deviation_km:.1f} km outside authorized geofence')

    if reasons:
        summary = (
            f"Behavioral deviation flagged due to {', '.join(reasons)}. "
            f'Recommended for human context verification; {DISCLAIMER_TEXT.lower()}.'
        )
    else:
        summary = (
            'Minor variance relative to historical baseline with no high-risk exfiltration indicators. '
            f'{DISCLAIMER_TEXT}.'
        )

    return ExplainabilityResult(
        file_signal=file_sig,
        time_signal=time_sig,
        device_signal=dev_sig,
        composite_score=composite,
        summary_en=summary,
    )


def score_event_for_model(event: RiskEvent, state: SystemState, metric: ModelMetric | None) -> int:
    """
    Compute the effective 0-100 anomaly score for the active model.
    Keeps canonical demo anchor EV-210 at 86/100 under Demo Rule v1 (Scenario B1)
    while reflecting distinct weighting profiles for each model key.
    """
    if (
        event.event_id == 'EV-210'
        and state.active_model == SystemState.MODEL_DEMO_RULE
        and state.active_scenario == SystemState.SCENARIO_B1
    ):
        return 86

    offset = metric.score_offset if metric else 0
    if state.active_scenario == SystemState.SCENARIO_A:
        # Normal baseline scenario always stays in Low/Monitor range (10-35/100)
        return _clamp_score(event.base_score + round(offset * 0.5), 10, 35)

    # Model-specific interpretable adjustments on top of base_score
    if state.active_model == SystemState.MODEL_STAT_BASELINE:
        signal_avg = (event.file_signal + event.time_signal + event.device_signal) / 3.0
        blended = 0.75 * event.base_score + 0.25 * signal_avg + offset
        return _clamp_score(blended, 8, 97)

    if state.active_model == SystemState.MODEL_ISOLATION_FOREST:
        geo_boost = 2.0 if event.spatial_deviation_km >= 5.0 else 0.0
        return _clamp_score(event.base_score + offset + geo_boost, 8, 98)

    if state.active_model == SystemState.MODEL_AUTOENCODER:
        burst_boost = 2.0 if (event.file_signal >= 70 and event.time_signal >= 65) else 0.0
        return _clamp_score(event.base_score + offset + burst_boost, 8, 99)

    return _clamp_score(event.base_score + offset, 5, 99)


def classify_risk_band(score: int, threshold: int) -> tuple[str, str]:
    """3-band dynamic What-if classification (High / Medium / Low) for DSS policy simulation."""
    medium_floor = max(30, threshold - 20)
    if score >= threshold:
        return 'High', 'Review'
    if score >= medium_floor:
        return 'Medium', 'Check'
    return 'Low', 'Monitor'


def evaluate_what_if_threshold(
    events: Iterable[RiskEvent],
    state: SystemState,
    metric: ModelMetric | None,
    threshold: int,
) -> dict:
    """
    Re-classify all events under a new What-if threshold (50-90) without retraining.
    Returns counts and alert load summary for Web/Mobile/CLI verification.
    """
    threshold = max(50, min(90, int(threshold)))
    counts = {'High': 0, 'Medium': 0, 'Low': 0}
    items = []
    for ev in events:
        score = score_event_for_model(ev, state, metric)
        risk, action = classify_risk_band(score, threshold)
        counts[risk] += 1
        items.append({
            'event_id': ev.event_id,
            'user_id': ev.monitored_user.user_code,
            'score': score,
            'risk': risk,
            'action': action,
        })
    items.sort(key=lambda x: (-x['score'], x['event_id']))
    return {
        'threshold': threshold,
        'high_count': counts['High'],
        'medium_count': counts['Medium'],
        'low_count': counts['Low'],
        'alert_volume': counts['High'] + counts['Medium'],
        'events': items,
    }
