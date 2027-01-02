import csv
import io
import json
import re
import secrets
from datetime import timedelta

from django.conf import settings
from django.contrib.auth import authenticate, login, logout
from django.contrib.auth.hashers import check_password, make_password
from django.contrib.auth.models import User
from django.core.mail import EmailMultiAlternatives
from django.core.paginator import Paginator
from django.db import connection
from django.db.models import Avg, Count, Max, Q
from django.http import HttpResponse, JsonResponse
from django.utils import timezone
from django.utils.dateparse import parse_date
from django.views.decorators.csrf import csrf_exempt
from django.views.decorators.http import require_GET, require_http_methods, require_POST

from .auth_rbac import (
    api_auth_required,
    create_jwt_token,
    get_permissions_for_role,
    get_role_label,
    get_user_profile,
)
from .models import (
    ActivityLog,
    AuditLog,
    DatasetVersion,
    FacilityZone,
    ModelMetric,
    MonitoredUser,
    PasswordResetCode,
    RiskEvent,
    SimulationRun,
    SystemState,
    UserProfile,
)
from .services import (
    ANOMALY_PATTERN_LABELS,
    build_trend_series,
    classify_risk,
    classify_risk_4tier,
    compute_effective_score,
    ensure_seed_data,
    populate_scenario_data,
    record_simulation_run,
)


def _json_body(request) -> dict:
    try:
        if not request.body:
            return {}
        return json.loads(request.body.decode('utf-8'))
    except Exception:
        return {}


def _serialize_event(ev: RiskEvent, state: SystemState, threshold: int, anonymized: bool = False) -> dict:
    score = compute_effective_score(ev, state)
    risk, recommended_action = classify_risk(score, threshold)
    tier4 = classify_risk_4tier(score, threshold)
    user_display = ev.monitored_user.anonymized_code if anonymized else ev.monitored_user.user_code
    return {
        'id': ev.event_id,
        'event_id': ev.event_id,
        'user_id': user_display,
        'real_user_id': user_display,
        'department': 'Masked Unit' if anonymized else ev.monitored_user.synthetic_department,
        'job_role': 'Masked Role' if anonymized else ev.monitored_user.synthetic_role,
        'score': score,
        'score_disclaimer': 'Illustrative score; not a verdict',
        'risk': risk,
        'risk_tier_4': tier4,
        'action': recommended_action,
        'primary_log_type': ev.primary_log_type,
        'anomaly_pattern': ev.anomaly_pattern,
        'anomaly_pattern_label': ANOMALY_PATTERN_LABELS.get(ev.anomaly_pattern, ev.anomaly_pattern),
        'occurrence_count': ev.occurrence_count,
        'first_detected_at': ev.first_detected_at.strftime('%Y-%m-%d %H:%M UTC'),
        'classification': ev.classification,
        'status_label': ev.status_label,
        'case_status': ev.case_status,
        'assigned_to': ev.assigned_to.username if ev.assigned_to else 'Unassigned',
        'spatial_deviation_km': ev.spatial_deviation_km,
        'run_id': ev.run_id,
        'model_version': ev.model_version,
        'day_bucket': ev.day_bucket,
        'days_ago': ev.days_ago,
        'occurred_at': ev.occurred_at.strftime('%Y-%m-%d %H:%M UTC'),
        'context_summary': ev.context_summary,
        'signals': [
            {'name': 'File activity', 'key': 'file', 'value': ev.file_signal, 'color': 'bg-blue-600'},
            {'name': 'Time deviation', 'key': 'time', 'value': ev.time_signal, 'color': 'bg-teal-600'},
            {'name': 'Device pattern', 'key': 'device', 'value': ev.device_signal, 'color': 'bg-slate-500'},
        ],
    }


def _serialize_state(state: SystemState) -> dict:
    return {
        'active_scenario': state.active_scenario,
        'scenario_label': state.get_active_scenario_display(),
        'active_model': state.active_model,
        'model_version': state.model_version,
        'threshold': state.threshold,
        'window_days': state.window_days,
        'seed': state.seed,
        'current_run_id': state.current_run_id,
        'total_synthetic_users': state.total_synthetic_users,
        'admin_raw_log_restricted': state.admin_raw_log_restricted,
        'updated_at': state.updated_at.strftime('%Y-%m-%d %H:%M:%S UTC') if state.updated_at else '',
    }


@csrf_exempt
@require_POST
def api_login(request):
    ensure_seed_data()
    data = _json_body(request)
    username = (data.get('username') or '').strip()
    password = data.get('password') or ''

    if not username or not password:
        return JsonResponse({'error': 'Username and password are required.'}, status=400)

    existing_user = User.objects.filter(username=username).first()
    if existing_user:
        profile = get_user_profile(existing_user)
        if (profile and profile.is_locked) or not existing_user.is_active:
            return JsonResponse(
                {'error': 'This portal account is currently locked by the System Administrator.'},
                status=403,
            )

    user = authenticate(request, username=username, password=password)
    if not user:
        return JsonResponse({'error': 'Invalid username or password.'}, status=401)

    profile = get_user_profile(user)
    if profile and profile.is_locked:
        return JsonResponse(
            {'error': 'This portal account is currently locked by the System Administrator.'},
            status=403,
        )

    login(request, user)
    token = create_jwt_token(user)
    state = SystemState.get_solo()
    perms = get_permissions_for_role(profile.role, state.admin_raw_log_restricted)

    return JsonResponse({
        'token': token,
        'token_type': 'Bearer',
        'expires_in': 7200,
        'user': {
            'id': user.id,
            'username': user.username,
            'display_name': profile.display_name or user.username,
            'role': profile.role,
            'role_label': get_role_label(profile.role),
            'department': profile.department,
        },
        'permissions': perms,
        'redirect_url': '/overview',
    })


@csrf_exempt
@require_POST
def api_register(request):
    ensure_seed_data()
    data = _json_body(request)
    username = (data.get('username') or '').strip()
    display_name = (data.get('display_name') or '').strip()[:120]
    email = (data.get('email') or '').strip().lower()
    password = data.get('password') or ''
    confirm_password = data.get('confirm_password') or ''

    if not username or not password:
        return JsonResponse({'error': 'Username and password are required.'}, status=400)
    if not re.match(r'^[A-Za-z0-9._-]{3,32}$', username):
        return JsonResponse(
            {'error': 'Username must be 3–32 characters using only letters, numbers, ".", "_", or "-".'},
            status=400,
        )
    if email and not re.match(r'^[^@\s]+@[^@\s]+\.[^@\s]+$', email):
        return JsonResponse({'error': 'Please enter a valid email address.'}, status=400)
    if len(password) < 6:
        return JsonResponse({'error': 'Password must be at least 6 characters.'}, status=400)
    if confirm_password and password != confirm_password:
        return JsonResponse({'error': 'Password and confirmation do not match.'}, status=400)
    if User.objects.filter(username__iexact=username).exists():
        return JsonResponse({'error': 'This username is already taken. Please choose another.'}, status=400)
    if email and User.objects.filter(email__iexact=email).exists():
        return JsonResponse({'error': 'An account with this email already exists.'}, status=400)

    user = User.objects.create_user(username=username, email=email, password=password)
    if display_name:
        parts = display_name.split(None, 1)
        user.first_name = parts[0][:30]
        user.last_name = parts[1][:30] if len(parts) > 1 else ''
        user.save(update_fields=['first_name', 'last_name'])

    profile = UserProfile.objects.create(
        user=user,
        role=UserProfile.ROLE_VIEWER,
        display_name=display_name or username,
        department='Self-Registered',
    )

    state = SystemState.get_solo()
    AuditLog.objects.create(
        event_id='AUTH',
        monitored_user_code='-',
        reviewer=user,
        reviewer_username=user.username,
        reviewer_role=get_role_label(profile.role),
        action='Account Registered',
        reason_note=f"Self-registered portal account (default role: Viewer). Email: {email or 'n/a'}",
        platform=AuditLog.PLATFORM_WEB,
        run_id=state.current_run_id,
        model_version=state.model_version,
        handling_seconds=1,
    )

    login(request, user, backend='django.contrib.auth.backends.ModelBackend')
    token = create_jwt_token(user)
    perms = get_permissions_for_role(profile.role, state.admin_raw_log_restricted)

    return JsonResponse({
        'ok': True,
        'token': token,
        'token_type': 'Bearer',
        'expires_in': 7200,
        'user': {
            'id': user.id,
            'username': user.username,
            'display_name': profile.display_name or user.username,
            'email': user.email,
            'role': profile.role,
            'role_label': get_role_label(profile.role),
            'department': profile.department,
        },
        'permissions': perms,
        'redirect_url': '/overview',
    }, status=201)


@csrf_exempt
@require_POST
def api_logout(request):
    logout(request)
    return JsonResponse({'ok': True, 'redirect_url': '/login'})


@require_GET
@api_auth_required
def api_auth_me(request):
    """Return the authenticated user's profile and permissions for Mobile deep-link / JWT handoff."""
    user = request.api_user
    profile = get_user_profile(user)
    return JsonResponse({
        'ok': True,
        'user': {
            'id': user.id,
            'username': user.username,
            'display_name': (profile.display_name if profile and profile.display_name else user.username),
            'email': user.email,
            'role': request.api_role,
            'role_label': get_role_label(request.api_role),
            'department': profile.department if profile else '',
        },
        'permissions': request.api_perms,
    })


def _mask_email(email: str) -> str:
    if '@' not in email:
        return email
    local, domain = email.split('@', 1)
    if len(local) <= 2:
        masked_local = local[0] + '*'
    else:
        masked_local = local[:2] + '*' * min(4, len(local) - 2)
    return f'{masked_local}@{domain}'


def _find_user_for_password_reset(identifier: str) -> User | None:
    ident = (identifier or '').strip()
    if not ident:
        return None
    if '@' in ident:
        return User.objects.filter(email__iexact=ident).order_by('id').first()
    user = User.objects.filter(username__iexact=ident).order_by('id').first()
    if user and (user.email or '').strip():
        return user
    return None


@csrf_exempt
@require_POST
def api_forgot_password_request(request):
    ensure_seed_data()
    data = _json_body(request)
    identifier = (data.get('email') or data.get('identifier') or '').strip()
    if not identifier:
        return JsonResponse({'error': 'Please enter your registered email address.'}, status=400)

    user = _find_user_for_password_reset(identifier)
    if not user or not (user.email or '').strip():
        return JsonResponse(
            {'error': 'No account with a registered email matches that input.'},
            status=404,
        )

    profile = get_user_profile(user)
    if (profile and profile.is_locked) or not user.is_active:
        return JsonResponse(
            {'error': 'This portal account is currently locked by the System Administrator.'},
            status=403,
        )

    target_email = user.email.strip().lower()
    PasswordResetCode.objects.filter(user=user, is_used=False).update(is_used=True)

    code = f'{secrets.randbelow(1000000):06d}'
    expires_at = timezone.now() + timedelta(minutes=10)
    PasswordResetCode.objects.create(
        user=user,
        email=target_email,
        code_hash=make_password(code),
        expires_at=expires_at,
    )

    display_name = (profile.display_name if profile and profile.display_name else user.username)
    subject = f'[DataWatch] Mã xác nhận đặt lại mật khẩu: {code}'
    plain_body = (
        f'Xin chào {display_name} (@{user.username}),\n\n'
        f'Mã xác nhận đặt lại mật khẩu DataWatch của bạn là: {code}\n'
        f'Mã có hiệu lực trong 10 phút và chỉ sử dụng được một lần.\n\n'
        f'Hello {display_name},\n'
        f'Your DataWatch password reset verification code is: {code} (valid for 10 minutes).\n'
        f'If you did not request this, please ignore this email.\n'
    )
    html_body = (
        '<div style="font-family:Inter,Arial,sans-serif;max-width:520px;margin:0 auto;padding:24px;'
        'background:#F8FAFC;border-radius:16px;border:1px solid #E2E8F0;color:#0F172A;">'
        '<div style="font-weight:800;font-size:18px;color:#2563EB;margin-bottom:8px;">DataWatch Security</div>'
        f'<p style="font-size:14px;margin:0 0 12px;">Xin chào <strong>{display_name}</strong> (@{user.username}),</p>'
        '<p style="font-size:13px;color:#475569;margin:0 0 16px;">Sử dụng mã 6 số dưới đây để xác minh yêu cầu đặt lại mật khẩu của bạn (hiệu lực 10 phút):</p>'
        f'<div style="font-size:32px;font-weight:800;letter-spacing:8px;text-align:center;padding:16px;border-radius:12px;'
        f'background:#EFF6FF;border:1px solid #BFDBFE;color:#1D4ED8;margin:16px 0;">{code}</div>'
        '<p style="font-size:12px;color:#64748B;margin:16px 0 0;">If you did not request a password reset, you can safely ignore this email.</p>'
        '</div>'
    )

    smtp_configured = bool(getattr(settings, 'EMAIL_SMTP_CONFIGURED', False))
    try:
        msg = EmailMultiAlternatives(
            subject=subject,
            body=plain_body,
            from_email=getattr(settings, 'DEFAULT_FROM_EMAIL', 'no-reply@datawatch.local'),
            to=[target_email],
        )
        msg.attach_alternative(html_body, 'text/html')
        msg.send(fail_silently=False)
    except Exception as exc:
        return JsonResponse(
            {'error': f'Failed to send verification email via SMTP: {exc}'},
            status=502,
        )

    state = SystemState.get_solo()
    AuditLog.objects.create(
        event_id='AUTH',
        monitored_user_code='-',
        reviewer=user,
        reviewer_username=user.username,
        reviewer_role=get_role_label(profile.role if profile else UserProfile.ROLE_VIEWER),
        action='Password Reset Requested',
        reason_note=f"Sent 6-digit OTP to {_mask_email(target_email)} ({'SMTP' if smtp_configured else 'Sandbox Console'}).",
        platform=AuditLog.PLATFORM_WEB,
        run_id=state.current_run_id,
        model_version=state.model_version,
        handling_seconds=1,
    )

    payload = {
        'ok': True,
        'email': target_email,
        'masked_email': _mask_email(target_email),
        'expires_in_minutes': 10,
        'delivery_mode': 'smtp' if smtp_configured else 'sandbox',
        'message': f'A 6-digit verification code has been sent to {_mask_email(target_email)}.',
    }
    if not smtp_configured and getattr(settings, 'DEBUG', False):
        payload['sandbox_code'] = code
    return JsonResponse(payload)


def _validate_otp_record(identifier: str, raw_code: str) -> tuple[User | None, PasswordResetCode | None, JsonResponse | None]:
    code = re.sub(r'\s+', '', (raw_code or '').strip())
    if not re.match(r'^\d{6}$', code):
        return None, None, JsonResponse({'error': 'Please enter the exact 6-digit verification code.'}, status=400)

    user = _find_user_for_password_reset(identifier)
    if not user:
        return None, None, JsonResponse({'error': 'Invalid or expired verification code.'}, status=400)

    reset_obj = PasswordResetCode.objects.filter(user=user, is_used=False).order_by('-created_at', '-id').first()
    if not reset_obj:
        return None, None, JsonResponse({'error': 'No active verification code found. Please request a new code.'}, status=400)

    if reset_obj.expires_at < timezone.now():
        reset_obj.is_used = True
        reset_obj.save(update_fields=['is_used'])
        return None, None, JsonResponse({'error': 'Verification code has expired. Please request a new code.'}, status=400)

    if reset_obj.attempts >= 5:
        reset_obj.is_used = True
        reset_obj.save(update_fields=['is_used'])
        return None, None, JsonResponse({'error': 'Too many invalid attempts. Please request a new code.'}, status=429)

    if not check_password(code, reset_obj.code_hash):
        reset_obj.attempts += 1
        if reset_obj.attempts >= 5:
            reset_obj.is_used = True
            reset_obj.save(update_fields=['attempts', 'is_used'])
            return None, None, JsonResponse({'error': 'Too many invalid attempts. Please request a new code.'}, status=429)
        reset_obj.save(update_fields=['attempts'])
        remaining = 5 - reset_obj.attempts
        return None, None, JsonResponse(
            {'error': f'Incorrect verification code ({remaining} attempt(s) remaining).'},
            status=400,
        )

    return user, reset_obj, None


@csrf_exempt
@require_POST
def api_forgot_password_verify(request):
    data = _json_body(request)
    identifier = (data.get('email') or data.get('identifier') or '').strip()
    code = data.get('code') or ''
    user, _, err = _validate_otp_record(identifier, code)
    if err:
        return err
    return JsonResponse({
        'ok': True,
        'username': user.username,
        'message': 'Verification code confirmed. You may now set a new password.',
    })


@csrf_exempt
@require_POST
def api_forgot_password_reset(request):
    data = _json_body(request)
    identifier = (data.get('email') or data.get('identifier') or '').strip()
    code = data.get('code') or ''
    new_password = data.get('new_password') or ''
    confirm_password = data.get('confirm_password') or ''

    if len(new_password) < 6:
        return JsonResponse({'error': 'New password must be at least 6 characters.'}, status=400)
    if new_password != confirm_password:
        return JsonResponse({'error': 'New password and confirmation do not match.'}, status=400)

    user, reset_obj, err = _validate_otp_record(identifier, code)
    if err:
        return err

    profile = get_user_profile(user)
    if (profile and profile.is_locked) or not user.is_active:
        return JsonResponse(
            {'error': 'This portal account is currently locked by the System Administrator.'},
            status=403,
        )

    user.set_password(new_password)
    user.save()
    reset_obj.is_used = True
    reset_obj.save(update_fields=['is_used'])

    state = SystemState.get_solo()
    AuditLog.objects.create(
        event_id='AUTH',
        monitored_user_code='-',
        reviewer=user,
        reviewer_username=user.username,
        reviewer_role=get_role_label(profile.role if profile else UserProfile.ROLE_VIEWER),
        action='Password Reset Completed',
        reason_note=f'Password reset successfully via 6-digit email OTP ({_mask_email(reset_obj.email)}).',
        platform=AuditLog.PLATFORM_WEB,
        run_id=state.current_run_id,
        model_version=state.model_version,
        handling_seconds=1,
    )

    return JsonResponse({
        'ok': True,
        'message': 'Password reset successfully. You can now sign in with your new password.',
        'redirect_url': '/login',
    })


@csrf_exempt
@require_POST
@api_auth_required
def api_change_password(request):
    data = _json_body(request)
    current_password = data.get('current_password') or ''
    new_password = data.get('new_password') or ''
    confirm_password = data.get('confirm_password') or ''

    if not request.api_user.check_password(current_password):
        return JsonResponse({'error': 'Current password is incorrect.'}, status=400)
    if len(new_password) < 3:
        return JsonResponse({'error': 'New password must be at least 3 characters.'}, status=400)
    if new_password != confirm_password:
        return JsonResponse({'error': 'New password and confirmation do not match.'}, status=400)

    request.api_user.set_password(new_password)
    request.api_user.save()
    if request.user.is_authenticated and request.user.id == request.api_user.id:
        login(request, request.api_user)
    return JsonResponse({'ok': True, 'message': 'Password updated successfully.'})


@require_GET
@api_auth_required
def api_overview(request):
    ensure_seed_data()
    state = SystemState.get_solo()
    perms = request.api_perms

    threshold = state.threshold
    window_days = state.window_days
    if perms['can_drag_threshold']:
        try:
            if 'threshold' in request.GET:
                threshold = max(50, min(90, int(request.GET.get('threshold'))))
        except ValueError:
            pass
        try:
            if 'window' in request.GET:
                w = int(request.GET.get('window'))
                if w in (1, 5, 7):
                    window_days = w
        except ValueError:
            pass

    log_type_filter = (request.GET.get('log_type') or '').strip()
    risk_filter = (request.GET.get('risk') or '').strip()

    all_events_qs = RiskEvent.objects.select_related('monitored_user', 'assigned_to').filter(
        scenario=state.active_scenario,
        days_ago__lte=max(0, window_days - 1) if window_days == 1 else window_days,
    )
    all_serialized = [
        _serialize_event(ev, state, threshold, anonymized=perms['is_anonymized_overview'])
        for ev in all_events_qs
    ]
    all_serialized.sort(key=lambda item: (-item['score'], item['event_id']))

    filtered = list(all_serialized)
    if log_type_filter and log_type_filter != 'All':
        filtered = [e for e in filtered if e['primary_log_type'] == log_type_filter]
    if risk_filter and risk_filter != 'All':
        filtered = [e for e in filtered if e['risk'] == risk_filter]

    high_count = sum(1 for e in all_serialized if e['risk'] == 'High')
    medium_count = sum(1 for e in all_serialized if e['risk'] == 'Medium')
    low_count = sum(1 for e in all_serialized if e['risk'] == 'Low')
    alerts_count = high_count + medium_count
    open_cases_count = sum(
        1 for e in all_serialized
        if e['case_status'] in (RiskEvent.STATUS_PENDING, RiskEvent.STATUS_IN_REVIEW, RiskEvent.STATUS_ESCALATED)
    )

    logs_qs = ActivityLog.objects.filter(scenario=state.active_scenario, days_ago__lte=window_days)
    total_logs = logs_qs.count()
    anomalous_logs = logs_qs.filter(is_anomalous=True).count()
    normal_logs = max(0, total_logs - anomalous_logs)
    normal_pct = round((normal_logs / max(1, total_logs)) * 100, 1)
    anomalous_pct = round(100.0 - normal_pct, 1) if total_logs else 0.0

    tier4_counts = {'Low': 0, 'Medium': 0, 'High': 0, 'Critical': 0}
    for e in all_serialized:
        tier4_counts[e['risk_tier_4']] = tier4_counts.get(e['risk_tier_4'], 0) + 1

    high_risk_users = len({e['user_id'] for e in all_serialized if e['risk'] == 'High'})

    cat_counts = {k: 0 for k in ANOMALY_PATTERN_LABELS}
    for e in all_serialized:
        cat_counts[e['anomaly_pattern']] = cat_counts.get(e['anomaly_pattern'], 0) + e['occurrence_count']

    trend = build_trend_series(all_serialized, window_days, state.active_scenario)

    return JsonResponse({
        'state': _serialize_state(state),
        'effective_threshold': threshold,
        'effective_window_days': window_days,
        'kpi': {
            'users': state.total_synthetic_users,
            'activities_today': total_logs * 18,
            'anomalies_detected': anomalous_logs,
            'high_risk_users': high_risk_users,
            'alerts': alerts_count,
            'open_cases': open_cases_count,
            'high_count': high_count,
            'medium_count': medium_count,
            'low_count': low_count,
            'deltas': {
                'users': '+0.0%',
                'activities': '+11.4%' if state.active_scenario == SystemState.SCENARIO_B1 else '+1.2%',
                'anomalies': '+24.8%' if state.active_scenario == SystemState.SCENARIO_B1 else '-18.0%',
                'high_users': '+16.7%' if high_risk_users else '0.0%',
                'open_cases': '-8.3%',
            },
        },
        'charts': {
            'normal_vs_anomalous': {
                'normal_count': normal_logs,
                'anomalous_count': anomalous_logs,
                'normal_pct': normal_pct,
                'anomalous_pct': anomalous_pct,
            },
            'risk_distribution': [
                {'level': 'Low', 'count': low_count},
                {'level': 'Medium', 'count': medium_count},
                {'level': 'High', 'count': high_count},
            ],
            'tier4_distribution': [
                {'tier': 'Low', 'count': tier4_counts['Low']},
                {'tier': 'Medium', 'count': tier4_counts['Medium']},
                {'tier': 'High', 'count': tier4_counts['High']},
                {'tier': 'Critical', 'count': tier4_counts['Critical']},
            ],
            'anomaly_categories': [
                {'key': k, 'label': lbl, 'count': cat_counts.get(k, 0)}
                for k, lbl in ANOMALY_PATTERN_LABELS.items()
            ],
        },
        'trend': trend,
        'events': filtered,
        'selected_default': filtered[0] if filtered else (all_serialized[0] if all_serialized else None),
        'permissions': perms,
    })


@csrf_exempt
@require_POST
@api_auth_required
def api_update_threshold(request):
    if not request.api_perms['can_drag_threshold']:
        return JsonResponse({'error': 'Restricted by RBAC: Viewer role cannot modify threshold policy.'}, status=403)

    ensure_seed_data()
    data = _json_body(request)
    state = SystemState.get_solo()
    old_threshold = state.threshold
    old_window = state.window_days

    try:
        new_threshold = max(50, min(90, int(data.get('threshold', state.threshold))))
    except (ValueError, TypeError):
        return JsonResponse({'error': 'Threshold must be an integer between 50 and 90.'}, status=400)

    try:
        new_window = int(data.get('window_days', state.window_days))
        if new_window not in (1, 5, 7):
            new_window = state.window_days
    except (ValueError, TypeError):
        new_window = state.window_days

    platform = data.get('platform', AuditLog.PLATFORM_WEB)
    if platform not in (AuditLog.PLATFORM_WEB, AuditLog.PLATFORM_MOBILE):
        platform = AuditLog.PLATFORM_WEB

    state.threshold = new_threshold
    state.window_days = new_window
    state.save()

    if old_threshold != new_threshold or old_window != new_window:
        AuditLog.objects.create(
            event_id='POLICY',
            monitored_user_code='-',
            reviewer=request.api_user,
            reviewer_username=request.api_user.username,
            reviewer_role=request.api_role,
            action='Threshold Update',
            reason_note=f'What-if policy updated: Threshold {old_threshold} -> {new_threshold}, Window {old_window}d -> {new_window}d (no model retraining).',
            platform=platform,
            run_id=state.current_run_id,
            model_version=state.model_version,
            handling_seconds=60,
        )

    return JsonResponse({'ok': True, 'state': _serialize_state(state)})


@csrf_exempt
@require_POST
@api_auth_required
def api_replay_start(request):
    if not request.api_perms['can_run_replay']:
        return JsonResponse({'error': 'Restricted by RBAC: Viewer role cannot run Live Replay.'}, status=403)

    ensure_seed_data()
    data = _json_body(request)
    state = SystemState.get_solo()

    requested_scenario = data.get('scenario') or state.active_scenario
    if requested_scenario not in (SystemState.SCENARIO_A, SystemState.SCENARIO_B1):
        return JsonResponse({'error': 'Invalid scenario selected.'}, status=400)

    try:
        requested_window = int(data.get('window_days', state.window_days))
        if requested_window not in (1, 5, 7):
            requested_window = state.window_days
    except (ValueError, TypeError):
        requested_window = state.window_days

    platform = data.get('platform', AuditLog.PLATFORM_WEB)
    if platform not in (AuditLog.PLATFORM_WEB, AuditLog.PLATFORM_MOBILE):
        platform = AuditLog.PLATFORM_WEB

    scenario_changed = requested_scenario != state.active_scenario
    state.active_scenario = requested_scenario
    state.window_days = requested_window
    state.run_counter += 1
    state.current_run_id = f'RUN-2026-{state.run_counter:03d}'
    state.save()

    if scenario_changed or not RiskEvent.objects.filter(scenario=state.active_scenario).exists():
        populate_scenario_data(state.active_scenario, state.seed, state, seed_initial_audit=False)
    else:
        RiskEvent.objects.filter(scenario=state.active_scenario).update(
            run_id=state.current_run_id,
            model_version=state.model_version,
        )

    AuditLog.objects.create(
        event_id='REPLAY',
        monitored_user_code='-',
        reviewer=request.api_user,
        reviewer_username=request.api_user.username,
        reviewer_role=request.api_role,
        action='Replay Run',
        reason_note=f'Executed Live Replay ({state.get_active_scenario_display()}) with window={state.window_days}d, threshold={state.threshold}, seed={state.seed}.',
        platform=platform,
        run_id=state.current_run_id,
        model_version=state.model_version,
        handling_seconds=90,
    )
    record_simulation_run(state, triggered_by=request.api_user.username, platform=platform)

    return JsonResponse({
        'ok': True,
        'message': f'Live Replay completed under {state.current_run_id}.',
        'state': _serialize_state(state),
    })


@csrf_exempt
@require_POST
@api_auth_required
def api_replay_reset(request):
    if not request.api_perms['can_reset_demo']:
        return JsonResponse({'error': 'Restricted by RBAC: Only System Admin can reset the demo sandbox.'}, status=403)

    ensure_seed_data()
    data = _json_body(request)
    state = SystemState.get_solo()
    scenario = data.get('scenario') or SystemState.SCENARIO_B1
    if scenario not in (SystemState.SCENARIO_A, SystemState.SCENARIO_B1):
        scenario = SystemState.SCENARIO_B1
    try:
        seed = int(data.get('seed', state.seed))
    except (ValueError, TypeError):
        seed = 42

    state.active_scenario = scenario
    state.threshold = 70
    state.window_days = 5
    state.seed = seed
    state.run_counter += 1
    state.current_run_id = f'RUN-2026-{state.run_counter:03d}'
    state.save()

    populate_scenario_data(state.active_scenario, state.seed, state, seed_initial_audit=False)

    AuditLog.objects.create(
        event_id='SANDBOX',
        monitored_user_code='-',
        reviewer=request.api_user,
        reviewer_username=request.api_user.username,
        reviewer_role=request.api_role,
        action='Demo Reset',
        reason_note=f'Admin reset sandbox to {state.get_active_scenario_display()} (seed={seed}, threshold=70, window=5d).',
        platform=AuditLog.PLATFORM_WEB,
        run_id=state.current_run_id,
        model_version=state.model_version,
        handling_seconds=45,
    )

    return JsonResponse({
        'ok': True,
        'message': f'Demo sandbox reset cleanly ({state.current_run_id}).',
        'state': _serialize_state(state),
    })


@require_GET
@api_auth_required
def api_timeline(request, user_id):
    ensure_seed_data()
    state = SystemState.get_solo()
    perms = request.api_perms

    try:
        window_days = int(request.GET.get('window', state.window_days))
        if window_days not in (1, 5, 7):
            window_days = state.window_days
    except ValueError:
        window_days = state.window_days

    mu = MonitoredUser.objects.filter(
        Q(user_code__iexact=user_id) | Q(anonymized_code__iexact=user_id)
    ).first()
    if not mu:
        return JsonResponse({'error': f'Monitored user {user_id} not found.'}, status=404)

    event = RiskEvent.objects.filter(monitored_user=mu, scenario=state.active_scenario).first()
    score = compute_effective_score(event, state) if event else 25
    risk, recommended_action = classify_risk(score, state.threshold)
    tier4 = classify_risk_4tier(score, state.threshold)

    factor = {1: 0.35, 5: 1.0, 7: 1.35}.get(window_days, 1.0)
    comparison = [
        {'channel': 'Logon', 'baseline': max(1, round(mu.baseline_logon * factor)), 'current': max(1, round(mu.current_logon * factor))},
        {'channel': 'File', 'baseline': max(1, round(mu.baseline_file * factor)), 'current': max(1, round(mu.current_file * factor))},
        {'channel': 'Device', 'baseline': max(1, round(mu.baseline_device * factor)), 'current': max(0, round(mu.current_device * factor))},
        {'channel': 'Email', 'baseline': max(1, round(mu.baseline_email * factor)), 'current': max(1, round(mu.current_email * factor))},
    ]
    for item in comparison:
        base = max(1, item['baseline'])
        item['delta_pct'] = round(((item['current'] - base) / base) * 100)

    timeline_events = []
    if perms['can_view_timeline_details']:
        logs_qs = ActivityLog.objects.select_related('workstation').filter(
            monitored_user=mu,
            scenario=state.active_scenario,
            days_ago__lte=window_days,
        ).order_by('-is_anomalous', 'days_ago', 'display_time')[:18]
        for lg in logs_qs:
            timeline_events.append({
                'id': lg.id,
                'display_time': lg.display_time,
                'timestamp': lg.timestamp.strftime('%Y-%m-%d %H:%M UTC'),
                'log_type': lg.log_type,
                'activity_subtype': lg.activity_subtype,
                'resource_target': lg.resource_target if perms['can_view_raw_detail'] or not lg.sensitive_flag else '[Restricted Resource]',
                'device_code': lg.workstation.workstation_code if lg.workstation else 'WS-SYN',
                'source_ip': lg.source_ip,
                'action_summary': lg.action_summary,
                'severity': lg.severity,
                'is_anomalous': lg.is_anomalous,
                'is_outside_geofence': lg.is_outside_geofence,
                'location_label': lg.location_label,
                'sensitive_flag': lg.sensitive_flag,
            })

    display_code = mu.anonymized_code if perms['is_anonymized_overview'] else mu.user_code
    return JsonResponse({
        'user_id': display_code,
        'department': 'Masked Unit' if perms['is_anonymized_overview'] else mu.synthetic_department,
        'job_role': 'Masked Role' if perms['is_anonymized_overview'] else mu.synthetic_role,
        'window_days': window_days,
        'event_id': event.event_id if event else None,
        'score': score,
        'score_disclaimer': 'Illustrative score; not a verdict',
        'risk': risk,
        'risk_tier_4': tier4,
        'recommended_action': recommended_action,
        'case_status': event.case_status if event else 'Pending',
        'classification': event.classification if event else 'anomaly_alert',
        'run_id': state.current_run_id,
        'model_version': state.model_version,
        'context_summary': event.context_summary if event else 'No elevated anomaly signal detected in this window.',
        'comparison': comparison,
        'timeline_restricted': not perms['can_view_timeline_details'],
        'timeline_events': timeline_events,
    })


@require_GET
@api_auth_required
def api_cases_list(request):
    ensure_seed_data()
    state = SystemState.get_solo()
    perms = request.api_perms

    status_filter = (request.GET.get('status') or '').strip()
    risk_filter = (request.GET.get('risk') or '').strip()
    assignee_filter = (request.GET.get('assignee') or '').strip()
    q = (request.GET.get('q') or '').strip().lower()

    qs = RiskEvent.objects.select_related('monitored_user', 'assigned_to').filter(scenario=state.active_scenario)
    items = []
    for ev in qs:
        row = _serialize_event(ev, state, state.threshold, anonymized=perms['is_anonymized_overview'])
        if status_filter and status_filter != 'All':
            if status_filter == 'Verifying':
                if row['case_status'] not in ('In Review', 'Monitoring', 'Escalated'):
                    continue
            elif row['case_status'] != status_filter:
                continue
        if risk_filter and risk_filter != 'All' and row['risk'] != risk_filter:
            continue
        if assignee_filter and assignee_filter != 'All' and row['assigned_to'] != assignee_filter:
            continue
        if q and q not in row['event_id'].lower() and q not in row['user_id'].lower() and q not in row['department'].lower():
            continue
        items.append(row)

    items.sort(key=lambda x: (-x['score'], x['event_id']))
    return JsonResponse({
        'cases': items,
        'state': _serialize_state(state),
        'permissions': perms,
    })


@require_GET
@api_auth_required
def api_case_detail(request, event_id):
    ensure_seed_data()
    state = SystemState.get_solo()
    perms = request.api_perms

    ev = RiskEvent.objects.select_related('monitored_user', 'assigned_to').filter(event_id__iexact=event_id).first()
    if not ev:
        return JsonResponse({'error': f'Case {event_id} not found.'}, status=404)

    serialized = _serialize_event(ev, state, state.threshold, anonymized=perms['is_anonymized_overview'])

    related_logs = []
    for lg in ActivityLog.objects.select_related('workstation').filter(
        monitored_user=ev.monitored_user, scenario=ev.scenario
    ).order_by('-is_anomalous', '-timestamp')[:8]:
        related_logs.append({
            'id': lg.id,
            'display_time': lg.display_time,
            'timestamp': lg.timestamp.strftime('%Y-%m-%d %H:%M UTC'),
            'log_type': lg.log_type,
            'activity_subtype': lg.activity_subtype,
            'severity': lg.severity,
            'is_anomalous': lg.is_anomalous,
            'is_outside_geofence': lg.is_outside_geofence,
            'device_code': lg.workstation.workstation_code if lg.workstation else 'WS-SYN',
            'source_ip': '***.***.***.***' if perms['is_anonymized_overview'] else lg.source_ip,
            'resource_target': (
                '[Masked Resource]'
                if perms['is_anonymized_overview'] or (lg.sensitive_flag and not perms['can_view_raw_detail'])
                else lg.resource_target
            ),
            'summary': 'Anonymized behavioral event indicator' if perms['is_anonymized_overview'] else lg.action_summary,
        })

    history_qs = AuditLog.objects.filter(event_id__iexact=ev.event_id).order_by('-timestamp')
    history = [
        {
            'id': h.id,
            'timestamp': h.timestamp.strftime('%Y-%m-%d %H:%M:%S UTC'),
            'reviewer': h.reviewer_username,
            'reviewer_role': get_role_label(h.reviewer_role),
            'action': h.action,
            'reason_note': h.reason_note,
            'platform': h.platform,
            'run_id': h.run_id,
            'model_version': h.model_version,
        }
        for h in history_qs
    ]

    return JsonResponse({
        'case': serialized,
        'related_events': related_logs,
        'history': history,
        'permissions': perms,
    })


@csrf_exempt
@require_POST
@api_auth_required
def api_case_decision(request, event_id):
    ensure_seed_data()
    state = SystemState.get_solo()
    perms = request.api_perms
    data = _json_body(request)

    action = (data.get('action') or '').strip().lower()
    reason_note = (data.get('reason_note') or '').strip()
    platform = (data.get('platform') or AuditLog.PLATFORM_WEB).strip()
    if platform not in (AuditLog.PLATFORM_WEB, AuditLog.PLATFORM_MOBILE):
        platform = AuditLog.PLATFORM_WEB

    ev = RiskEvent.objects.select_related('monitored_user').filter(event_id__iexact=event_id).first()
    if not ev:
        return JsonResponse({'error': f'Case {event_id} not found.'}, status=404)

    action_map = {
        'open_review': (RiskEvent.STATUS_IN_REVIEW, 'Open Review', RiskEvent.CLASS_SUSPECTED),
        'confirm_suspicious': (RiskEvent.STATUS_IN_REVIEW, 'Confirm Suspicious', RiskEvent.CLASS_SUSPECTED),
        'keep_monitoring': (RiskEvent.STATUS_MONITORING, 'Keep Monitoring', RiskEvent.CLASS_ANOMALY),
        'monitor': (RiskEvent.STATUS_MONITORING, 'Keep Monitoring', RiskEvent.CLASS_ANOMALY),
        'escalate': (RiskEvent.STATUS_ESCALATED, 'Escalate Case', RiskEvent.CLASS_SUSPECTED),
        'mark_false_positive': (RiskEvent.STATUS_DISMISSED, 'Mark False Positive', RiskEvent.CLASS_FALSE_POSITIVE),
        'dismiss_alert': (RiskEvent.STATUS_DISMISSED, 'Dismiss Alert', RiskEvent.CLASS_FALSE_POSITIVE),
        'close_case': (RiskEvent.STATUS_CLOSED, 'Close Case', None),
    }
    if action not in action_map:
        return JsonResponse({'error': 'Invalid decision action specified.'}, status=400)

    if action == 'close_case':
        if not perms['can_close_case']:
            return JsonResponse(
                {'error': 'Restricted by RBAC: Only Security Manager can formally close a case.'},
                status=403,
            )
    else:
        if not perms['can_decide_review_monitor']:
            return JsonResponse(
                {'error': 'Restricted by RBAC: Only Security Analyst or Security Manager can update alert/case decisions.'},
                status=403,
            )

    if not reason_note:
        return JsonResponse(
            {'error': 'Decision note / Reason is mandatory and cannot be empty.'},
            status=400,
        )

    new_status, audit_action, default_classif = action_map[action]
    requested_classif = (data.get('classification') or '').strip()
    valid_classifs = {c[0] for c in RiskEvent.CLASSIFICATION_CHOICES}

    ev.case_status = new_status
    if requested_classif in valid_classifs:
        ev.classification = requested_classif
    elif default_classif:
        ev.classification = default_classif
    ev.assigned_to = request.api_user
    ev.run_id = state.current_run_id
    ev.model_version = state.model_version
    ev.save()

    audit = AuditLog.objects.create(
        event_id=ev.event_id,
        monitored_user_code=ev.monitored_user.user_code,
        reviewer=request.api_user,
        reviewer_username=request.api_user.username,
        reviewer_role=request.api_role,
        action=audit_action,
        reason_note=reason_note,
        platform=platform,
        run_id=state.current_run_id,
        model_version=state.model_version,
        handling_seconds=360 if platform == AuditLog.PLATFORM_WEB else 210,
    )

    return JsonResponse({
        'ok': True,
        'message': f'Case {ev.event_id} updated to {new_status} and recorded in immutable Audit Trail ({platform}).',
        'case': _serialize_event(ev, state, state.threshold, anonymized=perms['is_anonymized_overview']),
        'audit_entry': {
            'id': audit.id,
            'timestamp': audit.timestamp.strftime('%Y-%m-%d %H:%M:%S UTC'),
            'event_id': audit.event_id,
            'user_id': audit.monitored_user_code,
            'reviewer': audit.reviewer_username,
            'action': audit.action,
            'reason_note': audit.reason_note,
            'platform': audit.platform,
            'run_id': audit.run_id,
            'model_version': audit.model_version,
        },
    })


@csrf_exempt
@require_POST
@api_auth_required
def api_case_assign(request, event_id):
    ensure_seed_data()
    if not request.api_perms['can_decide_review_monitor']:
        return JsonResponse({'error': 'Restricted by RBAC: Only Security Analyst or Security Manager can assign alerts.'}, status=403)

    ev = RiskEvent.objects.select_related('monitored_user').filter(event_id__iexact=event_id).first()
    if not ev:
        return JsonResponse({'error': f'Alert {event_id} not found.'}, status=404)

    data = _json_body(request)
    assignee_username = (data.get('assignee') or '').strip()
    target_user = User.objects.filter(username=assignee_username).first()
    if not target_user:
        return JsonResponse({'error': 'Selected assignee account not found.'}, status=404)

    state = SystemState.get_solo()
    ev.assigned_to = target_user
    if ev.case_status == RiskEvent.STATUS_PENDING:
        ev.case_status = RiskEvent.STATUS_IN_REVIEW
    ev.save()

    AuditLog.objects.create(
        event_id=ev.event_id,
        monitored_user_code=ev.monitored_user.user_code,
        reviewer=request.api_user,
        reviewer_username=request.api_user.username,
        reviewer_role=request.api_role,
        action='Assign Handler',
        reason_note=f'Assigned alert {ev.event_id} to @{target_user.username} for context verification.',
        platform=AuditLog.PLATFORM_WEB,
        run_id=state.current_run_id,
        model_version=state.model_version,
        handling_seconds=90,
    )
    return JsonResponse({
        'ok': True,
        'message': f'Assigned {ev.event_id} to @{target_user.username}.',
        'case': _serialize_event(ev, state, state.threshold, anonymized=request.api_perms['is_anonymized_overview']),
    })


@require_GET
@api_auth_required
def api_logs_list(request):
    ensure_seed_data()
    state = SystemState.get_solo()
    perms = request.api_perms

    qs = ActivityLog.objects.select_related('monitored_user', 'risk_event', 'workstation').filter(scenario=state.active_scenario)

    counts_raw = qs.values('log_type').annotate(total=Count('id'))
    counts_by_type = {'Logon': 0, 'File': 0, 'Device': 0, 'Email': 0}
    for row in counts_raw:
        counts_by_type[row['log_type']] = row['total']

    subtype_counts = {r['activity_subtype']: r['total'] for r in qs.values('activity_subtype').annotate(total=Count('id'))}
    total_all = qs.count()
    anomalous_total = qs.filter(is_anomalous=True).count()

    if perms['can_view_log_counts_only']:
        return JsonResponse({
            'restricted': True,
            'restriction_message': 'Restricted by RBAC: Viewer role can inspect aggregate channel counts only. Individual log records and sensitive raw payloads require Security Analyst or Security Manager access.',
            'counts_by_type': counts_by_type,
            'subtype_counts': subtype_counts,
            'total_logs': total_all,
            'anomalous_total': anomalous_total,
            'can_view_raw_detail': False,
            'page': 1,
            'num_pages': 1,
            'rows': [],
        })

    user_filter = (request.GET.get('user_id') or '').strip()
    log_type = (request.GET.get('log_type') or '').strip()
    subtype = (request.GET.get('subtype') or '').strip()
    device = (request.GET.get('device') or '').strip()
    department = (request.GET.get('department') or '').strip()
    result_status = (request.GET.get('result_status') or '').strip()
    anomalous_only = (request.GET.get('anomalous_only') or '').lower() in ('1', 'true', 'yes', 'on')
    q = (request.GET.get('q') or '').strip()
    date_from = parse_date(request.GET.get('date_from') or '')
    date_to = parse_date(request.GET.get('date_to') or '')

    if user_filter and user_filter != 'All':
        qs = qs.filter(monitored_user__user_code__iexact=user_filter)
    if log_type and log_type != 'All':
        qs = qs.filter(log_type=log_type)
    if subtype and subtype != 'All':
        qs = qs.filter(activity_subtype=subtype)
    if device and device != 'All':
        qs = qs.filter(workstation__workstation_code__iexact=device)
    if department and department != 'All':
        qs = qs.filter(monitored_user__synthetic_department__iexact=department)
    if result_status and result_status != 'All':
        qs = qs.filter(result_status__iexact=result_status)
    if anomalous_only:
        qs = qs.filter(is_anomalous=True)
    if q:
        qs = qs.filter(
            Q(action_summary__icontains=q)
            | Q(monitored_user__user_code__icontains=q)
            | Q(risk_event__event_id__icontains=q)
            | Q(source_ip__icontains=q)
            | Q(workstation__workstation_code__icontains=q)
        )
    if date_from:
        qs = qs.filter(timestamp__date__gte=date_from)
    if date_to:
        qs = qs.filter(timestamp__date__lte=date_to)

    sort_by = (request.GET.get('sort_by') or 'timestamp').strip()
    sort_dir = (request.GET.get('sort_dir') or 'desc').strip().lower()
    sort_fields = {
        'timestamp': 'timestamp',
        'user_id': 'monitored_user__user_code',
        'log_type': 'activity_subtype',
        'score': 'event_risk_score',
        'device': 'workstation__workstation_code',
    }
    order_col = sort_fields.get(sort_by, 'timestamp')
    qs = qs.order_by(order_col if sort_dir == 'asc' else f'-{order_col}', '-id')

    try:
        page_num = max(1, int(request.GET.get('page', 1)))
    except ValueError:
        page_num = 1
    try:
        page_size = max(5, min(50, int(request.GET.get('page_size', 12))))
    except ValueError:
        page_size = 12

    paginator = Paginator(qs, page_size)
    page_obj = paginator.get_page(page_num)

    rows = [
        {
            'id': lg.id,
            'timestamp': lg.timestamp.strftime('%Y-%m-%d %H:%M UTC'),
            'display_time': lg.display_time,
            'user_id': lg.monitored_user.user_code,
            'department': lg.monitored_user.synthetic_department,
            'event_id': lg.risk_event.event_id if lg.risk_event else '-',
            'log_type': lg.log_type,
            'activity_subtype': lg.activity_subtype,
            'resource_target': (
                '[Sensitive – RBAC Protected]'
                if (lg.sensitive_flag and not perms['can_view_raw_detail'])
                else lg.resource_target
            ),
            'device_code': lg.workstation.workstation_code if lg.workstation else 'WS-SYN',
            'source_ip': lg.source_ip,
            'result_status': lg.result_status,
            'event_risk_score': lg.event_risk_score,
            'risk': classify_risk(lg.event_risk_score, state.threshold)[0],
            'risk_tier_4': classify_risk_4tier(lg.event_risk_score, state.threshold),
            'action_summary': lg.action_summary,
            'severity': lg.severity,
            'is_anomalous': lg.is_anomalous,
            'is_outside_geofence': lg.is_outside_geofence,
            'sensitive_flag': lg.sensitive_flag,
        }
        for lg in page_obj.object_list
    ]

    return JsonResponse({
        'restricted': False,
        'can_view_raw_detail': perms['can_view_raw_detail'],
        'counts_by_type': counts_by_type,
        'subtype_counts': subtype_counts,
        'total_logs': total_all,
        'filtered_total': paginator.count,
        'anomalous_total': anomalous_total,
        'page': page_obj.number,
        'num_pages': paginator.num_pages,
        'has_next': page_obj.has_next(),
        'has_prev': page_obj.has_previous(),
        'rows': rows,
    })


@require_GET
@api_auth_required
def api_log_raw_detail(request, log_id):
    ensure_seed_data()
    perms = request.api_perms

    if not perms['can_view_raw_detail']:
        reason = (
            'Separation of duties policy is enabled: System Admin manages infrastructure and RBAC but cannot inspect sensitive investigative raw_detail payloads.'
            if request.api_role == UserProfile.ROLE_ADMIN
            else 'Viewer role is blocked from viewing sensitive raw_detail records under RBAC enforcement.'
        )
        return JsonResponse(
            {
                'error': 'Restricted by RBAC',
                'code': 'RBAC_RAW_LOG_RESTRICTED',
                'message': reason,
            },
            status=403,
        )

    lg = ActivityLog.objects.select_related('monitored_user', 'risk_event', 'workstation').filter(pk=log_id).first()
    if not lg:
        return JsonResponse({'error': 'Log entry not found.'}, status=404)

    return JsonResponse({
        'id': lg.id,
        'timestamp': lg.timestamp.strftime('%Y-%m-%d %H:%M:%S UTC'),
        'display_time': lg.display_time,
        'user_id': lg.monitored_user.user_code,
        'department': lg.monitored_user.synthetic_department,
        'event_id': lg.risk_event.event_id if lg.risk_event else '-',
        'log_type': lg.log_type,
        'activity_subtype': lg.activity_subtype,
        'device_code': lg.workstation.workstation_code if lg.workstation else 'WS-SYN',
        'source_ip': lg.source_ip,
        'location_label': lg.location_label,
        'is_outside_geofence': lg.is_outside_geofence,
        'action_summary': lg.action_summary,
        'severity': lg.severity,
        'is_anomalous': lg.is_anomalous,
        'sensitive_flag': lg.sensitive_flag,
        'raw_detail': lg.raw_detail,
        'notice': 'Synthetic evidence payload (CERT/Sandbox) – for context verification only.',
    })


@require_GET
@api_auth_required
def api_anomalies(request):
    """Page 3: Anomaly Detection module endpoint."""
    ensure_seed_data()
    state = SystemState.get_solo()
    perms = request.api_perms
    anon = perms['is_anonymized_overview']

    pattern_filter = (request.GET.get('pattern') or '').strip()
    tier_filter = (request.GET.get('tier') or '').strip()
    status_filter = (request.GET.get('status') or '').strip()
    q = (request.GET.get('q') or '').strip().lower()

    all_events = [
        _serialize_event(ev, state, state.threshold, anonymized=anon)
        for ev in RiskEvent.objects.select_related('monitored_user', 'assigned_to').filter(scenario=state.active_scenario)
    ]

    total_anomalies = len(all_events)
    new_anomalies = sum(1 for e in all_events if e['case_status'] == 'Pending')
    high_risk = sum(1 for e in all_events if e['risk'] == 'High')
    resolved = sum(1 for e in all_events if e['case_status'] in ('Closed', 'Dismissed'))

    filtered = []
    for e in all_events:
        if pattern_filter and pattern_filter != 'All' and e['anomaly_pattern'] != pattern_filter:
            continue
        if tier_filter and tier_filter != 'All' and e['risk'] != tier_filter:
            continue
        if status_filter and status_filter != 'All' and e['case_status'] != status_filter:
            continue
        if q and q not in e['user_id'].lower() and q not in e['event_id'].lower() and q not in e['anomaly_pattern_label'].lower():
            continue
        filtered.append(e)

    filtered.sort(key=lambda x: (-x['score'], -x['occurrence_count']))
    return JsonResponse({
        'kpi': {
            'total_anomalies': total_anomalies,
            'new_anomalies': new_anomalies,
            'high_risk_anomalies': high_risk,
            'resolved_anomalies': resolved,
        },
        'patterns': [{'key': k, 'label': v} for k, v in ANOMALY_PATTERN_LABELS.items()],
        'anomalies': filtered,
        'state': _serialize_state(state),
    })


@require_GET
@api_auth_required
def api_risk_analysis(request):
    """Page 4: Risk Analysis module endpoint (4-tier scale, dept risk, Top 10 ranking)."""
    ensure_seed_data()
    state = SystemState.get_solo()
    perms = request.api_perms
    anon = perms['is_anonymized_overview']

    users = list(MonitoredUser.objects.all())
    events_by_user = {}
    for ev in RiskEvent.objects.select_related('monitored_user').filter(scenario=state.active_scenario):
        events_by_user.setdefault(ev.monitored_user_id, []).append(ev)

    anom_counts = {
        r['monitored_user_id']: r['cnt']
        for r in ActivityLog.objects.filter(scenario=state.active_scenario, is_anomalous=True)
        .values('monitored_user_id').annotate(cnt=Count('id'))
    }
    latest_susp = {}
    for lg in ActivityLog.objects.filter(scenario=state.active_scenario, is_anomalous=True).order_by('-timestamp'):
        if lg.monitored_user_id not in latest_susp:
            latest_susp[lg.monitored_user_id] = lg.action_summary

    ranking = []
    dept_buckets = {}
    tier_counts = {'Low': 0, 'Medium': 0, 'High': 0, 'Critical': 0}

    for mu in users:
        u_events = events_by_user.get(mu.id, [])
        top_ev = max(u_events, key=lambda x: compute_effective_score(x, state)) if u_events else None
        score = compute_effective_score(top_ev, state) if top_ev else 18
        risk, _ = classify_risk(score, state.threshold)
        tier4 = classify_risk_4tier(score, state.threshold)
        tier_counts[tier4] = tier_counts.get(tier4, 0) + 1

        dept = 'Masked Unit' if anon else mu.synthetic_department
        b = dept_buckets.setdefault(dept, {'department': dept, 'total_score': 0, 'user_count': 0, 'high_crit_count': 0})
        b['total_score'] += score
        b['user_count'] += 1
        if tier4 in ('High', 'Critical'):
            b['high_crit_count'] += 1

        ranking.append({
            'user_id': mu.anonymized_code if anon else mu.user_code,
            'department': dept,
            'job_role': 'Masked Role' if anon else mu.synthetic_role,
            'anomaly_count': anom_counts.get(mu.id, top_ev.occurrence_count if top_ev else 0),
            'score': score,
            'risk': risk,
            'risk_tier_4': tier4,
            'event_id': top_ev.event_id if top_ev else '-',
            'latest_suspicious': (
                'Anonymized behavioral deviation indicator'
                if anon
                else latest_susp.get(mu.id, 'Routine activity within expected personal baseline')
            ),
            'explanation': top_ev.context_summary if top_ev else 'Activity matches 30-day baseline.',
        })

    ranking.sort(key=lambda x: (-x['score'], -x['anomaly_count']))
    dept_stats = [
        {
            'department': d['department'],
            'avg_score': round(d['total_score'] / max(1, d['user_count']), 1),
            'user_count': d['user_count'],
            'high_crit_count': d['high_crit_count'],
        }
        for d in dept_buckets.values()
    ]
    dept_stats.sort(key=lambda x: -x['avg_score'])

    risk_trend = [
        {'label': 'W-4', 'avg_score': 31, 'critical_users': 1},
        {'label': 'W-3', 'avg_score': 36, 'critical_users': 1},
        {'label': 'W-2', 'avg_score': 44, 'critical_users': 2},
        {'label': 'W-1', 'avg_score': 51, 'critical_users': 2},
        {'label': 'Current', 'avg_score': round(sum(r['score'] for r in ranking) / max(1, len(ranking)), 1), 'critical_users': tier_counts['Critical']},
    ]

    return JsonResponse({
        'tier_counts': tier_counts,
        'department_risk': dept_stats,
        'risk_trend': risk_trend,
        'top_10': ranking[:10],
        'ranking': ranking,
        'state': _serialize_state(state),
    })


@require_GET
@api_auth_required
def api_monitored_users(request):
    """Page 7: Internal Monitored User Management directory."""
    ensure_seed_data()
    state = SystemState.get_solo()
    perms = request.api_perms
    anon = perms['is_anonymized_overview']

    dept_filter = (request.GET.get('department') or '').strip()
    status_filter = (request.GET.get('status') or '').strip()
    q = (request.GET.get('q') or '').strip().lower()

    events_by_user = {}
    for ev in RiskEvent.objects.filter(scenario=state.active_scenario):
        events_by_user.setdefault(ev.monitored_user_id, []).append(ev)

    anom_counts = {
        r['monitored_user_id']: r['cnt']
        for r in ActivityLog.objects.filter(scenario=state.active_scenario, is_anomalous=True)
        .values('monitored_user_id').annotate(cnt=Count('id'))
    }
    last_seen_map = {
        r['monitored_user_id']: r['last_ts']
        for r in ActivityLog.objects.filter(scenario=state.active_scenario)
        .values('monitored_user_id').annotate(last_ts=Max('timestamp'))
    }

    rows = []
    for mu in MonitoredUser.objects.select_related('home_zone').all():
        u_events = events_by_user.get(mu.id, [])
        top_ev = max(u_events, key=lambda x: compute_effective_score(x, state)) if u_events else None
        score = compute_effective_score(top_ev, state) if top_ev else 18
        risk, _ = classify_risk(score, state.threshold)
        tier4 = classify_risk_4tier(score, state.threshold)

        if top_ev and top_ev.case_status in ('In Review', 'Escalated'):
            mon_status = 'Under Review'
        elif risk in ('High', 'Medium') or (top_ev and top_ev.case_status == 'Monitoring'):
            mon_status = 'Under Watch'
        else:
            mon_status = 'Normal'

        u_code = mu.anonymized_code if anon else mu.user_code
        dept = 'Masked Unit' if anon else mu.synthetic_department
        role_title = 'Masked Role' if anon else mu.synthetic_role
        last_ts = last_seen_map.get(mu.id)

        if dept_filter and dept_filter != 'All' and dept.lower() != dept_filter.lower():
            continue
        if status_filter and status_filter != 'All' and mon_status != status_filter:
            continue
        if q and q not in u_code.lower() and q not in dept.lower() and q not in role_title.lower():
            continue

        rows.append({
            'user_id': u_code,
            'department': dept,
            'job_role': role_title,
            'home_zone': mu.home_zone.zone_code if mu.home_zone else '-',
            'monitoring_status': mon_status,
            'anomaly_count': anom_counts.get(mu.id, 0),
            'score': score,
            'risk': risk,
            'risk_tier_4': tier4,
            'last_activity': last_ts.strftime('%Y-%m-%d %H:%M UTC') if last_ts else 'N/A',
            'latest_event_id': top_ev.event_id if top_ev else '',
        })

    rows.sort(key=lambda x: (-x['score'], x['user_id']))
    departments = sorted({u.synthetic_department for u in MonitoredUser.objects.all()}) if not anon else ['Masked Unit']
    return JsonResponse({
        'users': rows,
        'departments': departments,
        'total_population': state.total_synthetic_users,
        'state': _serialize_state(state),
    })


@require_GET
@api_auth_required
def api_reports_summary(request):
    """Page 8: Statistical Reports & Department Risk Comparisons."""
    ensure_seed_data()
    state = SystemState.get_solo()
    perms = request.api_perms
    anon = perms['is_anonymized_overview']
    period = (request.GET.get('period') or '30d').strip()

    events = [
        _serialize_event(ev, state, state.threshold, anonymized=anon)
        for ev in RiskEvent.objects.select_related('monitored_user').filter(scenario=state.active_scenario)
    ]

    tier4 = {'Low': 0, 'Medium': 0, 'High': 0, 'Critical': 0}
    status_breakdown = {'Pending': 0, 'In Review': 0, 'Monitoring': 0, 'Escalated': 0, 'Closed': 0, 'Dismissed': 0}
    dept_map = {}

    for e in events:
        tier4[e['risk_tier_4']] = tier4.get(e['risk_tier_4'], 0) + 1
        status_breakdown[e['case_status']] = status_breakdown.get(e['case_status'], 0) + 1
        d = dept_map.setdefault(e['department'], {'department': e['department'], 'events': 0, 'anomalies': 0, 'max_score': 0, 'sum_score': 0})
        d['events'] += 1
        d['anomalies'] += e['occurrence_count']
        d['max_score'] = max(d['max_score'], e['score'])
        d['sum_score'] += e['score']

    dept_comparison = [
        {
            'department': v['department'],
            'events': v['events'],
            'anomalies': v['anomalies'],
            'avg_score': round(v['sum_score'] / max(1, v['events']), 1),
            'max_score': v['max_score'],
        }
        for v in dept_map.values()
    ]
    dept_comparison.sort(key=lambda x: -x['avg_score'])

    scale = 1.0 if period == '30d' else (0.35 if period == '7d' else 2.6)
    monthly_trend = [
        {'label': 'Aug', 'total_activities': round(18200 * scale), 'anomalies': max(2, round(14 * scale))},
        {'label': 'Sep', 'total_activities': round(19400 * scale), 'anomalies': max(2, round(18 * scale))},
        {'label': 'Oct', 'total_activities': round(20150 * scale), 'anomalies': max(3, round(21 * scale))},
        {'label': 'Nov', 'total_activities': round(21800 * scale), 'anomalies': max(4, round(27 * scale))},
        {'label': 'Dec', 'total_activities': round(22940 * scale), 'anomalies': sum(e['occurrence_count'] for e in events)},
    ]

    return JsonResponse({
        'period': period,
        'summary': {
            'total_events': len(events),
            'total_anomaly_occurrences': sum(e['occurrence_count'] for e in events),
            'critical_high_events': sum(1 for e in events if e['risk'] == 'High'),
            'resolved_rate_pct': round(
                ((status_breakdown['Closed'] + status_breakdown['Dismissed']) / max(1, len(events))) * 100, 1
            ),
        },
        'tier4_distribution': tier4,
        'status_breakdown': status_breakdown,
        'department_comparison': dept_comparison,
        'monthly_trend': monthly_trend,
        'can_export': perms['can_export_audit'] or perms['role'] == UserProfile.ROLE_ANALYST,
        'state': _serialize_state(state),
    })


@require_GET
@api_auth_required
def api_notifications(request):
    """Sanitized Header Notification Bell feed (never exposes raw_detail)."""
    ensure_seed_data()
    state = SystemState.get_solo()
    anon = request.api_perms['is_anonymized_overview']

    pending_qs = RiskEvent.objects.select_related('monitored_user').filter(
        scenario=state.active_scenario,
        case_status__in=[RiskEvent.STATUS_PENDING, RiskEvent.STATUS_ESCALATED],
    ).order_by('-base_score')[:6]

    items = []
    for ev in pending_qs:
        sc = compute_effective_score(ev, state)
        t4 = classify_risk_4tier(sc, state.threshold)
        u_code = ev.monitored_user.anonymized_code if anon else ev.monitored_user.user_code
        items.append({
            'event_id': ev.event_id,
            'user_id': u_code,
            'score': sc,
            'risk': classify_risk(sc, state.threshold)[0],
            'risk_tier_4': t4,
            'pattern_label': ANOMALY_PATTERN_LABELS.get(ev.anomaly_pattern, ev.primary_log_type),
            'occurred_at': ev.occurred_at.strftime('%H:%M UTC'),
            'url': f'/cases?event_id={ev.event_id}',
        })

    return JsonResponse({
        'unread_count': len(items),
        'notifications': items,
        'state': _serialize_state(state),
        # Changes whenever anyone (Web or Mobile) records an action; clients poll it to stay in sync.
        'revision': AuditLog.objects.order_by('-id').values_list('id', flat=True).first() or 0,
    })


def _filtered_audit_queryset(request):
    qs = AuditLog.objects.all()
    if request.api_perms['can_view_own_audit_only']:
        qs = qs.filter(reviewer=request.api_user)

    platform = (request.GET.get('platform') or '').strip()
    reviewer = (request.GET.get('reviewer') or '').strip()
    event_id = (request.GET.get('event_id') or '').strip()
    action = (request.GET.get('action') or '').strip()
    date_from = parse_date(request.GET.get('date_from') or '')
    date_to = parse_date(request.GET.get('date_to') or '')

    if platform and platform != 'All':
        qs = qs.filter(platform=platform)
    if reviewer and reviewer != 'All':
        qs = qs.filter(reviewer_username=reviewer)
    if event_id:
        qs = qs.filter(Q(event_id__icontains=event_id) | Q(monitored_user_code__icontains=event_id))
    if action and action != 'All':
        qs = qs.filter(action=action)
    if date_from:
        qs = qs.filter(timestamp__date__gte=date_from)
    if date_to:
        qs = qs.filter(timestamp__date__lte=date_to)
    return qs


@require_GET
@api_auth_required
def api_audit_list(request):
    ensure_seed_data()
    if not request.api_perms['can_view_audit']:
        return JsonResponse(
            {'error': 'Restricted by RBAC: Viewer role cannot access the Audit Trail.'},
            status=403,
        )

    qs = _filtered_audit_queryset(request)
    entries = [
        {
            'id': row.id,
            'timestamp': row.timestamp.strftime('%Y-%m-%d %H:%M:%S UTC'),
            'event_id': row.event_id,
            'user_id': row.monitored_user_code,
            'reviewer': row.reviewer_username,
            'reviewer_role': get_role_label(row.reviewer_role),
            'action': row.action,
            'reason_note': row.reason_note,
            'platform': row.platform,
            'run_id': row.run_id,
            'model_version': row.model_version,
            'handling_seconds': row.handling_seconds,
        }
        for row in qs[:200]
    ]

    avg_sec = qs.aggregate(avg=Avg('handling_seconds'))['avg'] or 0
    return JsonResponse({
        'scoped_own_only': request.api_perms['can_view_own_audit_only'],
        'can_export': request.api_perms['can_export_audit'],
        'summary': {
            'total_records': qs.count(),
            'web_count': qs.filter(platform=AuditLog.PLATFORM_WEB).count(),
            'mobile_count': qs.filter(platform=AuditLog.PLATFORM_MOBILE).count(),
            'avg_handling_minutes': round(avg_sec / 60.0, 1),
            'unique_runs': qs.values('run_id').distinct().count(),
        },
        'entries': entries,
    })


@require_GET
@api_auth_required
def api_audit_export(request):
    ensure_seed_data()
    if not request.api_perms['can_export_audit']:
        return JsonResponse(
            {'error': 'Restricted by RBAC: Only Security Manager and System Admin can export Audit Trail reports.'},
            status=403,
        )

    fmt = (request.GET.get('format') or 'csv').lower()
    qs = _filtered_audit_queryset(request)

    if fmt == 'json':
        payload = [
            {
                'timestamp': r.timestamp.isoformat(),
                'event_id': r.event_id,
                'user_id': r.monitored_user_code,
                'reviewer': r.reviewer_username,
                'reviewer_role': r.reviewer_role,
                'action': r.action,
                'reason_note': r.reason_note,
                'platform': r.platform,
                'run_id': r.run_id,
                'model_version': r.model_version,
            }
            for r in qs
        ]
        response = HttpResponse(json.dumps(payload, indent=2), content_type='application/json')
        response['Content-Disposition'] = 'attachment; filename="datawatch_audit_trail.json"'
        return response

    buf = io.StringIO()
    writer = csv.writer(buf)
    writer.writerow(['Timestamp', 'Event ID', 'User ID', 'Reviewer', 'Role', 'Action', 'Reason Note', 'Platform', 'Run ID', 'Model Version'])
    for r in qs:
        writer.writerow([
            r.timestamp.strftime('%Y-%m-%d %H:%M:%S UTC'),
            r.event_id,
            r.monitored_user_code,
            r.reviewer_username,
            r.reviewer_role,
            r.action,
            r.reason_note,
            r.platform,
            r.run_id,
            r.model_version,
        ])
    response = HttpResponse(buf.getvalue(), content_type='text/csv')
    response['Content-Disposition'] = 'attachment; filename="datawatch_audit_trail.csv"'
    return response


@csrf_exempt
@require_http_methods(['GET', 'POST'])
@api_auth_required
def api_admin_users(request):
    ensure_seed_data()
    if not request.api_perms['can_manage_users']:
        return JsonResponse({'error': 'Restricted by RBAC: System Admin privileges required.'}, status=403)

    if request.method == 'GET':
        users_out = []
        for u in User.objects.all().order_by('id'):
            prof = get_user_profile(u)
            users_out.append({
                'id': u.id,
                'username': u.username,
                'display_name': prof.display_name or u.username,
                'role': prof.role,
                'role_label': get_role_label(prof.role),
                'department': prof.department,
                'is_locked': prof.is_locked or not u.is_active,
                'last_login': u.last_login.strftime('%Y-%m-%d %H:%M UTC') if u.last_login else 'Never',
            })
        return JsonResponse({'users': users_out})

    data = _json_body(request)
    username = (data.get('username') or '').strip()
    password = data.get('password') or ''
    display_name = (data.get('display_name') or username).strip()
    department = (data.get('department') or 'Security Operations').strip()
    role = (data.get('role') or UserProfile.ROLE_VIEWER).strip()

    valid_roles = {c[0] for c in UserProfile.ROLE_CHOICES}
    if not username or len(password) < 3:
        return JsonResponse({'error': 'Username is required and password must be at least 3 characters.'}, status=400)
    if role not in valid_roles:
        return JsonResponse({'error': 'Invalid role specified.'}, status=400)
    if User.objects.filter(username=username).exists():
        return JsonResponse({'error': f'Username "{username}" already exists.'}, status=400)

    user = User.objects.create_user(username=username, password=password)
    prof = UserProfile.objects.create(
        user=user,
        role=role,
        display_name=display_name,
        department=department,
        is_locked=False,
    )
    state = SystemState.get_solo()
    AuditLog.objects.create(
        event_id='ADMIN',
        monitored_user_code='-',
        reviewer=request.api_user,
        reviewer_username=request.api_user.username,
        reviewer_role=request.api_role,
        action='User Created',
        reason_note=f'Created portal user "{username}" with role {get_role_label(role)}.',
        platform=AuditLog.PLATFORM_WEB,
        run_id=state.current_run_id,
        model_version=state.model_version,
        handling_seconds=60,
    )
    return JsonResponse({
        'ok': True,
        'user': {
            'id': user.id,
            'username': user.username,
            'display_name': prof.display_name,
            'role': prof.role,
            'role_label': get_role_label(prof.role),
            'department': prof.department,
            'is_locked': prof.is_locked,
            'last_login': 'Never',
        },
    }, status=201)


@csrf_exempt
@require_http_methods(['PATCH', 'POST'])
@api_auth_required
def api_admin_user_update(request, user_id):
    ensure_seed_data()
    if not request.api_perms['can_manage_users']:
        return JsonResponse({'error': 'Restricted by RBAC: System Admin privileges required.'}, status=403)

    target = User.objects.filter(pk=user_id).first()
    if not target:
        return JsonResponse({'error': 'User not found.'}, status=404)

    prof = get_user_profile(target)
    data = _json_body(request)
    changes = []
    is_self = target.id == request.api_user.id
    renamed = False

    if 'username' in data or 'display_name' in data:
        required_perm = 'can_rename_own_account' if is_self else 'can_rename_other_accounts'
        if not request.api_perms.get(required_perm):
            return JsonResponse(
                {'error': 'Restricted by RBAC: Only System Admin is authorized to rename accounts.'},
                status=403,
            )

    if 'username' in data:
        new_username = (data.get('username') or '').strip()
        if len(new_username) < 2 or len(new_username) > 150:
            return JsonResponse({'error': 'Username must be between 2 and 150 characters.'}, status=400)
        if not all(ch.isalnum() or ch in '._@-' for ch in new_username):
            return JsonResponse(
                {'error': 'Username may only contain letters, numbers, and . _ @ - characters.'},
                status=400,
            )
        if User.objects.filter(username__iexact=new_username).exclude(pk=target.id).exists():
            return JsonResponse({'error': f'Username "{new_username}" is already taken.'}, status=400)
        if target.username != new_username:
            changes.append(f'Username @{target.username} -> @{new_username}')
            target.username = new_username
            renamed = True

    if 'display_name' in data:
        new_display = (data.get('display_name') or '').strip()
        if not new_display or len(new_display) > 120:
            return JsonResponse({'error': 'Display name is required (max 120 characters).'}, status=400)
        if prof.display_name != new_display:
            old_display = prof.display_name or target.username
            changes.append(f'Display Name "{old_display}" -> "{new_display}"')
            prof.display_name = new_display
            renamed = True

    if 'role' in data:
        new_role = data['role']
        valid_roles = {c[0] for c in UserProfile.ROLE_CHOICES}
        if new_role not in valid_roles:
            return JsonResponse({'error': 'Invalid role specified.'}, status=400)
        if is_self and new_role != UserProfile.ROLE_ADMIN:
            return JsonResponse({'error': 'You cannot remove your own Admin role while signed in.'}, status=400)
        if prof.role != new_role:
            changes.append(f'Role {prof.role} -> {new_role}')
            prof.role = new_role

    if 'is_locked' in data:
        locked = bool(data['is_locked'])
        if is_self and locked:
            return JsonResponse({'error': 'You cannot lock your own currently active Admin account.'}, status=400)
        if prof.is_locked != locked:
            changes.append('Account Locked' if locked else 'Account Unlocked')
            prof.is_locked = locked

    if renamed:
        target.save(update_fields=['username'])
    prof.save()
    if changes:
        state = SystemState.get_solo()
        actor_username = target.username if is_self else request.api_user.username
        AuditLog.objects.create(
            event_id='ADMIN',
            monitored_user_code='-',
            reviewer=request.api_user,
            reviewer_username=actor_username,
            reviewer_role=request.api_role,
            action='Account Renamed' if renamed and 'role' not in data and 'is_locked' not in data else 'RBAC Updated',
            reason_note=f'Updated portal account "{target.username}": {", ".join(changes)}.',
            platform=AuditLog.PLATFORM_WEB,
            run_id=state.current_run_id,
            model_version=state.model_version,
            handling_seconds=45,
        )

    payload = {
        'ok': True,
        'user': {
            'id': target.id,
            'username': target.username,
            'display_name': prof.display_name or target.username,
            'role': prof.role,
            'role_label': get_role_label(prof.role),
            'department': prof.department,
            'is_locked': prof.is_locked,
        },
    }
    if is_self and renamed:
        payload['token'] = create_jwt_token(target)
    return JsonResponse(payload)


@require_GET
@api_auth_required
def api_admin_models(request):
    ensure_seed_data()
    if not request.api_perms['can_view_model_lab']:
        return JsonResponse({'error': 'Restricted by RBAC: Viewer role cannot access Model Lab.'}, status=403)

    state = SystemState.get_solo()
    models_list = [
        {
            'model_key': m.model_key,
            'display_name': m.display_name,
            'version': m.version,
            'description': m.description,
            'pr_auc': m.pr_auc,
            'event_recall': m.event_recall,
            'false_alerts_per_user_day': m.false_alerts_per_user_day,
            'avg_latency_ms': m.avg_latency_ms,
            'is_active': m.model_key == state.active_model,
        }
        for m in ModelMetric.objects.all()
    ]
    return JsonResponse({
        'active_model': state.active_model,
        'model_version': state.model_version,
        'can_edit': request.api_perms['can_edit_model_lab'],
        'models': models_list,
    })


@csrf_exempt
@require_POST
@api_auth_required
def api_admin_model_activate(request):
    ensure_seed_data()
    if not request.api_perms['can_edit_model_lab']:
        return JsonResponse({'error': 'Restricted by RBAC: Only System Admin can switch the active ML model.'}, status=403)

    data = _json_body(request)
    model_key = (data.get('model_key') or '').strip()
    metric = ModelMetric.objects.filter(model_key=model_key).first()
    if not metric:
        return JsonResponse({'error': 'Model version not found.'}, status=404)

    state = SystemState.get_solo()
    old_version = state.model_version
    state.active_model = metric.model_key
    state.model_version = metric.version
    state.run_counter += 1
    state.current_run_id = f'RUN-2026-{state.run_counter:03d}'
    state.save()

    RiskEvent.objects.filter(scenario=state.active_scenario).update(
        model_version=state.model_version,
        run_id=state.current_run_id,
    )

    AuditLog.objects.create(
        event_id='MODEL',
        monitored_user_code='-',
        reviewer=request.api_user,
        reviewer_username=request.api_user.username,
        reviewer_role=request.api_role,
        action='Model Switch',
        reason_note=f'Switched active scoring model from {old_version} to {metric.display_name} ({metric.version}) across Web and Mobile.',
        platform=AuditLog.PLATFORM_WEB,
        run_id=state.current_run_id,
        model_version=state.model_version,
        handling_seconds=60,
    )
    record_simulation_run(state, triggered_by=request.api_user.username, platform='Web')

    return JsonResponse({
        'ok': True,
        'message': f'Activated {metric.display_name} ({metric.version}) under {state.current_run_id}.',
        'state': _serialize_state(state),
    })


@csrf_exempt
@require_POST
@api_auth_required
def api_admin_sandbox(request):
    ensure_seed_data()
    if not request.api_perms['can_control_sandbox']:
        return JsonResponse({'error': 'Restricted by RBAC: Only System Admin can configure Demo Sandbox Controls.'}, status=403)

    data = _json_body(request)
    state = SystemState.get_solo()

    scenario = data.get('scenario') or state.active_scenario
    if scenario not in (SystemState.SCENARIO_A, SystemState.SCENARIO_B1):
        return JsonResponse({'error': 'Invalid scenario key.'}, status=400)

    try:
        seed = int(data.get('seed', state.seed))
    except (ValueError, TypeError):
        return JsonResponse({'error': 'Seed must be a valid integer.'}, status=400)

    if 'admin_raw_log_restricted' in data:
        state.admin_raw_log_restricted = bool(data['admin_raw_log_restricted'])

    state.active_scenario = scenario
    state.seed = seed
    state.run_counter += 1
    state.current_run_id = f'RUN-2026-{state.run_counter:03d}'
    state.save()

    populate_scenario_data(state.active_scenario, state.seed, state, seed_initial_audit=False)

    AuditLog.objects.create(
        event_id='SANDBOX',
        monitored_user_code='-',
        reviewer=request.api_user,
        reviewer_username=request.api_user.username,
        reviewer_role=request.api_role,
        action='Sandbox Load',
        reason_note=f'Loaded {state.get_active_scenario_display()} with deterministic seed={seed}; Admin raw log separation={state.admin_raw_log_restricted}.',
        platform=AuditLog.PLATFORM_WEB,
        run_id=state.current_run_id,
        model_version=state.model_version,
        handling_seconds=60,
    )

    return JsonResponse({
        'ok': True,
        'message': f'Loaded {state.get_active_scenario_display()} (seed={seed}, {state.current_run_id}).',
        'state': _serialize_state(state),
    })


@require_GET
@api_auth_required
def api_mobile_overview(request):
    ensure_seed_data()
    state = SystemState.get_solo()
    perms = request.api_perms

    events = [
        _serialize_event(ev, state, state.threshold, anonymized=perms['is_anonymized_overview'])
        for ev in RiskEvent.objects.select_related('monitored_user', 'assigned_to').filter(scenario=state.active_scenario)
    ]
    events.sort(key=lambda x: (-x['score'], x['event_id']))

    return JsonResponse({
        'platform': 'Mobile',
        'badge': 'DEMO CASE',
        'disclaimer': 'Illustrative score; not a verdict',
        'run_id': state.current_run_id,
        'model_version': state.model_version,
        'threshold': state.threshold,
        'signals_to_review': sum(1 for e in events if e['risk'] == 'High'),
        'activity_timeline': [
            {'time': '08:10', 'label': 'Login'},
            {'time': '09:12', 'label': 'Activity'},
            {'time': '10:40', 'label': 'Review signal'},
        ],
        'review_list': events,
    })


@require_GET
@api_auth_required
def api_spatial_geofence(request):
    ensure_seed_data()
    state = SystemState.get_solo()
    perms = request.api_perms
    anon = perms['is_anonymized_overview']

    zone_features = []
    if connection.vendor == 'postgresql':
        with connection.cursor() as cur:
            cur.execute("""
                SELECT zone_code, zone_name, zone_type, security_tier,
                       ST_AsGeoJSON(geom) AS geojson,
                       ROUND(ST_Area(geom::geography)::numeric, 0) AS area_m2
                FROM dashboard_facilityzone
                WHERE geom IS NOT NULL
                ORDER BY zone_code;
            """)
            for z_code, z_name, z_type, tier, gj, area_m2 in cur.fetchall():
                zone_features.append({
                    'type': 'Feature',
                    'geometry': json.loads(gj) if gj else None,
                    'properties': {
                        'feature_kind': 'facility_zone',
                        'zone_code': z_code,
                        'zone_name': z_name,
                        'zone_type': z_type,
                        'security_tier': tier,
                        'area_sq_meters': float(area_m2 or 0),
                    },
                })
    else:
        for z in FacilityZone.objects.all():
            zone_features.append({
                'type': 'Feature',
                'geometry': {'type': 'Point', 'coordinates': [z.center_lon, z.center_lat]},
                'properties': {
                    'feature_kind': 'facility_zone',
                    'zone_code': z.zone_code,
                    'zone_name': z.zone_name,
                    'zone_type': z.zone_type,
                    'security_tier': z.security_tier,
                },
            })

    anomaly_features = []
    if connection.vendor == 'postgresql':
        with connection.cursor() as cur:
            cur.execute("""
                SELECT log_id, user_code, anonymized_code, event_id, display_time,
                       log_type, severity, is_outside_geofence, location_label,
                       home_zone_code, distance_from_home_km, geojson_point::text
                FROM vw_postgis_geofence_anomalies
                WHERE scenario = %s AND (is_outside_geofence = TRUE OR is_anomalous = TRUE)
                ORDER BY is_outside_geofence DESC, distance_from_home_km DESC
                LIMIT 30;
            """, [state.active_scenario])
            for (
                log_id, u_code, a_code, ev_id, d_time,
                l_type, sev, out_geo, loc_lbl, hz_code, dist_km, gj_pt,
            ) in cur.fetchall():
                anomaly_features.append({
                    'type': 'Feature',
                    'geometry': json.loads(gj_pt) if gj_pt else None,
                    'properties': {
                        'feature_kind': 'activity_event',
                        'log_id': log_id,
                        'user_id': a_code if anon else u_code,
                        'event_id': ev_id or '-',
                        'display_time': d_time,
                        'log_type': l_type,
                        'severity': sev,
                        'is_outside_geofence': out_geo,
                        'location_label': 'Anonymized Location' if anon else loc_lbl,
                        'home_zone_code': hz_code,
                        'distance_from_home_km': float(dist_km or 0.0),
                    },
                })
    else:
        for lg in ActivityLog.objects.select_related('monitored_user', 'risk_event').filter(
            scenario=state.active_scenario, is_anomalous=True
        )[:30]:
            anomaly_features.append({
                'type': 'Feature',
                'geometry': {'type': 'Point', 'coordinates': [lg.longitude, lg.latitude]},
                'properties': {
                    'feature_kind': 'activity_event',
                    'log_id': lg.id,
                    'user_id': lg.monitored_user.anonymized_code if anon else lg.monitored_user.user_code,
                    'event_id': lg.risk_event.event_id if lg.risk_event else '-',
                    'display_time': lg.display_time,
                    'log_type': lg.log_type,
                    'severity': lg.severity,
                    'is_outside_geofence': lg.is_outside_geofence,
                    'location_label': 'Anonymized Location' if anon else lg.location_label,
                },
            })

    datasets = [
        {
            'version_code': d.version_code,
            'name': d.name,
            'source_format': d.source_format,
            'record_count': d.record_count,
            'is_anonymized': d.is_anonymized,
            'quality_checks_passed': d.quality_checks.filter(status='PASSED').count(),
        }
        for d in DatasetVersion.objects.all()
    ]

    recent_runs = [
        {
            'run_id': r.run_id,
            'scenario': r.scenario,
            'model_version': r.model_version,
            'seed': r.seed,
            'threshold': r.threshold,
            'high_risk_count': r.high_risk_count,
            'execution_ms': r.execution_ms,
            'platform': r.platform,
        }
        for r in SimulationRun.objects.all()[:8]
    ]

    return JsonResponse({
        'database_engine': connection.vendor,
        'srid': 4326,
        'run_id': state.current_run_id,
        'model_version': state.model_version,
        'datasets': datasets,
        'simulation_runs': recent_runs,
        'geojson': {
            'type': 'FeatureCollection',
            'features': zone_features + anomaly_features,
        },
    })


@require_GET
@api_auth_required
def api_event_timeline_alias(request, event_id):
    """Compatibility alias for GET /api/events/<id>/timeline from team API contract."""
    ensure_seed_data()
    ev = RiskEvent.objects.select_related('monitored_user').filter(
        Q(event_id__iexact=event_id) | Q(monitored_user__user_code__iexact=event_id)
    ).first()
    target_user = ev.monitored_user.user_code if ev else event_id
    return api_timeline(request, target_user)


@csrf_exempt
@require_POST
@api_auth_required
def api_demo_replay_alias(request):
    """Compatibility alias for POST /api/demo/replay ({scenario, reset}) from team API contract."""
    data = _json_body(request)
    if data.get('reset'):
        return api_replay_reset(request)
    scen_map = {
        'A_normal': SystemState.SCENARIO_A,
        'B_cert_anomaly': SystemState.SCENARIO_B1,
    }
    if data.get('scenario') in scen_map:
        data['scenario'] = scen_map[data['scenario']]
        request._body = json.dumps(data).encode('utf-8')
    return api_replay_start(request)

