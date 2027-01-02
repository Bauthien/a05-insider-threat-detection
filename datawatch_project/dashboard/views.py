import json

from django.conf import settings
from django.contrib.auth import logout
from django.contrib.auth.models import User
from django.shortcuts import redirect, render

from .auth_rbac import (
    create_jwt_token,
    get_permissions_for_role,
    get_role_label,
    get_user_profile,
    render_403,
    web_login_required,
)
from .models import AuditLog, ModelMetric, MonitoredUser, RiskEvent, SystemState, UserProfile, Workstation
from .services import DEMO_ACCOUNTS, ensure_seed_data
from .social_auth import get_firebase_web_config, is_firebase_web_configured, is_zalo_configured


def _base_context(request, active_nav: str, page_title: str, i18n_title_key: str = '') -> dict:
    ensure_seed_data()
    state = SystemState.get_solo()
    profile = get_user_profile(request.user)
    role = profile.role if profile else UserProfile.ROLE_VIEWER
    perms = get_permissions_for_role(role, state.admin_raw_log_restricted)
    display = (profile.display_name if profile and profile.display_name else request.user.username)
    initials = ''.join([part[0].upper() for part in display.split()[:2]]) or 'DW'
    return {
        'active_nav': active_nav,
        'page_title': page_title,
        'i18n_title_key': i18n_title_key or f'nav.{active_nav}',
        'state': state,
        'profile': profile,
        'user_initials': initials,
        'role': role,
        'role_label': get_role_label(role),
        'perms': perms,
        'scenario_choices': SystemState.SCENARIO_CHOICES,
    }


def login_page(request):
    ensure_seed_data()
    mobile_callback = (request.GET.get('mobile_callback') or '').strip()
    if not mobile_callback.startswith('datawatch://auth'):
        mobile_callback = ''
    mobile_provider = (request.GET.get('mobile_provider') or '').strip().lower()
    if mobile_provider not in ('google', 'facebook'):
        mobile_provider = ''
    if request.user.is_authenticated and not mobile_callback:
        profile = get_user_profile(request.user)
        if not (profile and profile.is_locked):
            return redirect('/overview')
    locked_notice = request.GET.get('locked') == '1'
    quick_accounts = []
    for u, p, r, name, dept in DEMO_ACCOUNTS:
        prof = UserProfile.objects.select_related('user').filter(role=r).order_by('id').first()
        actual_username = prof.user.username if prof else u
        actual_name = (prof.display_name or actual_username) if prof else name
        quick_accounts.append({
            'username': actual_username,
            'password': p,
            'role': r,
            'role_label': get_role_label(r),
            'display_name': actual_name,
            'department': prof.department if prof else dept,
        })
    firebase_cfg = get_firebase_web_config()
    return render(
        request,
        'dashboard/login.html',
        {
            'locked_notice': locked_notice,
            'quick_accounts': quick_accounts,
            'firebase_web_config_json': json.dumps(firebase_cfg),
            'firebase_enabled': is_firebase_web_configured(),
            'zalo_enabled': is_zalo_configured(),
            'zalo_verify_token': getattr(settings, 'ZALO_VERIFY_TOKEN', ''),
            'social_error': (request.GET.get('social_error') or '').strip(),
            'mobile_callback': mobile_callback,
            'mobile_provider': mobile_provider,
        },
    )


def logout_page(request):
    logout(request)
    return redirect('/login')


def register_page(request):
    ensure_seed_data()
    if request.user.is_authenticated:
        profile = get_user_profile(request.user)
        if not (profile and profile.is_locked):
            return redirect('/overview')
    firebase_cfg = get_firebase_web_config()
    return render(
        request,
        'dashboard/register.html',
        {
            'firebase_web_config_json': json.dumps(firebase_cfg),
            'firebase_enabled': is_firebase_web_configured(),
            'zalo_enabled': is_zalo_configured(),
            'zalo_verify_token': getattr(settings, 'ZALO_VERIFY_TOKEN', ''),
        },
    )


def forgot_password_page(request):
    ensure_seed_data()
    return render(
        request,
        'dashboard/forgot_password.html',
        {
            'smtp_configured': bool(getattr(settings, 'EMAIL_SMTP_CONFIGURED', False)),
        },
    )


def custom_404_page(request, exception=None):
    is_auth = bool(request.user and request.user.is_authenticated)
    profile = get_user_profile(request.user) if is_auth else None
    role_label = get_role_label(profile.role) if profile else ''
    display_name = (profile.display_name or request.user.username) if (is_auth and profile) else ''
    return render(
        request,
        'dashboard/404.html',
        {
            'requested_path': request.path,
            'is_authenticated': is_auth,
            'display_name': display_name,
            'role_label': role_label,
        },
        status=404,
    )


@web_login_required
def root_redirect(request):
    return redirect('/overview')


@web_login_required
def overview_page(request):
    ctx = _base_context(request, 'overview', 'Security Overview — Insider Risk Monitoring', 'page.overview.title')
    ctx['window_choices'] = [(1, '24h'), (5, '5 days'), (7, '7 days')]
    return render(request, 'dashboard/overview.html', ctx)


@web_login_required
def logs_page(request):
    ctx = _base_context(request, 'logs', 'Activity Monitoring & Log Explorer', 'page.logs.title')
    users = list(MonitoredUser.objects.all().order_by('user_code').values_list('user_code', flat=True))
    devices = list(Workstation.objects.all().order_by('workstation_code').values_list('workstation_code', flat=True))
    departments = sorted(set(MonitoredUser.objects.values_list('synthetic_department', flat=True)))
    ctx.update({
        'monitored_users': users,
        'devices': devices,
        'departments': departments,
        'preselect_user': request.GET.get('user_id', 'All'),
        'preselect_type': request.GET.get('log_type', 'All'),
        'preselect_q': request.GET.get('q', ''),
    })
    return render(request, 'dashboard/logs.html', ctx)


@web_login_required
def anomalies_page(request):
    ctx = _base_context(request, 'anomalies', 'Anomaly Detection', 'page.anomalies.title')
    return render(request, 'dashboard/anomalies.html', ctx)


@web_login_required
def risk_analysis_page(request):
    ctx = _base_context(request, 'risk_analysis', 'Account Risk Analysis', 'page.risk_analysis.title')
    return render(request, 'dashboard/risk_analysis.html', ctx)


@web_login_required
def alerts_page(request):
    ctx = _base_context(request, 'alerts', 'Security Alerts Management', 'page.alerts.title')
    handlers = list(
        User.objects.filter(profile__role__in=[UserProfile.ROLE_ANALYST, UserProfile.ROLE_MANAGER])
        .order_by('username')
        .values_list('username', flat=True)
    )
    ctx.update({'handlers': handlers, 'handlers_json': json.dumps(handlers)})
    return render(request, 'dashboard/alerts.html', ctx)


@web_login_required
def timeline_page(request, user_id=None):
    ctx = _base_context(request, 'cases', 'Risk Timeline – User Behavior Profile', 'page.timeline.title')
    users = list(MonitoredUser.objects.all().order_by('user_code'))
    selected_code = user_id or (users[0].user_code if users else 'U-015')
    if ctx['perms']['is_anonymized_overview']:
        user_options = [{'code': u.anonymized_code, 'label': f'{u.anonymized_code} (Anonymized)'} for u in users]
        matched = MonitoredUser.objects.filter(user_code__iexact=selected_code).first()
        if matched:
            selected_code = matched.anonymized_code
    else:
        user_options = [{'code': u.user_code, 'label': f'{u.user_code} — {u.synthetic_department}'} for u in users]

    ctx.update({
        'user_options': user_options,
        'selected_user_id': selected_code,
    })
    return render(request, 'dashboard/timeline.html', ctx)


@web_login_required
def cases_page(request):
    ctx = _base_context(request, 'cases', 'Incident Investigation & Case Queue', 'page.cases.title')
    staff_users = (
        User.objects.select_related('profile')
        .filter(
            profile__role__in=[
                UserProfile.ROLE_ANALYST,
                UserProfile.ROLE_MANAGER,
                UserProfile.ROLE_ADMIN,
            ]
        )
        .exclude(username__startswith='google_')
        .exclude(username__startswith='facebook_')
        .exclude(username__startswith='zalo_')
        .order_by('username')
    )
    assignees = [
        {
            'username': u.username,
            'label': (u.profile.display_name or u.username) if hasattr(u, 'profile') else u.username,
        }
        for u in staff_users
    ]
    ctx.update({
        'assignees': assignees,
        'preselect_event': request.GET.get('event_id', ''),
        # Same starters as the mobile app's Case Review screen.
        'note_hints': ['Verified with:', 'Business reason:', 'Still unclear:', 'Next step:'],
    })
    return render(request, 'dashboard/cases.html', ctx)


@web_login_required
def monitored_users_page(request):
    ctx = _base_context(request, 'monitored_users', 'Monitored Internal Accounts', 'page.monitored_users.title')
    return render(request, 'dashboard/monitored_users.html', ctx)


@web_login_required
def reports_page(request):
    ctx = _base_context(request, 'reports', 'Reports & Security Statistics', 'page.reports.title')
    return render(request, 'dashboard/reports.html', ctx)


@web_login_required
def audit_page(request):
    ctx = _base_context(request, 'reports', 'Audit Trail & Accountability Reports', 'page.audit.title')
    if not ctx['perms']['can_view_audit']:
        return render_403(
            request,
            title='Audit Trail Restricted by RBAC',
            message='The Viewer / Observer role is not authorized to access Audit Trail records or export audit reports.',
            i18n_title_key='page.403.audit',
        )
    reviewers = list(AuditLog.objects.values_list('reviewer_username', flat=True).distinct().order_by('reviewer_username'))
    actions = list(AuditLog.objects.values_list('action', flat=True).distinct().order_by('action'))
    ctx.update({
        'reviewers': reviewers,
        'actions': actions,
    })
    return render(request, 'dashboard/audit.html', ctx)


@web_login_required
def admin_panel_page(request):
    ctx = _base_context(request, 'admin_panel', 'System Settings, Model Lab & RBAC', 'page.admin_panel.title')
    if not ctx['perms']['can_view_admin_panel']:
        return render_403(
            request,
            title='Model Lab & Settings Restricted by RBAC',
            message='The Viewer / Observer role is not authorized to access Model Lab or System Administration.',
            i18n_title_key='page.403.admin',
        )
    default_tab = 'users' if ctx['perms']['can_edit_admin_panel'] else 'models'
    ctx.update({
        'default_tab': default_tab,
        'role_choices': UserProfile.ROLE_CHOICES,
        'model_metrics': ModelMetric.objects.all(),
        'events_for_mobile_sim': RiskEvent.objects.select_related('monitored_user').filter(
            scenario=ctx['state'].active_scenario
        ).order_by('-base_score')[:6],
    })
    return render(request, 'dashboard/admin_panel.html', ctx)


@web_login_required
def profile_page(request):
    ctx = _base_context(request, 'profile', 'Account Profile & Security', 'page.profile.title')
    jwt_token = create_jwt_token(request.user)
    matrix_rows = [
        ('Personal Profile & Password', ctx['perms']['can_profile']),
        ('Account – Rename Own Login Account', ctx['perms']['can_rename_own_account']),
        ('Account – Rename Other Portal Accounts', ctx['perms']['can_rename_other_accounts']),
        ('Overview Dashboard (KPIs, Trend, Events)', ctx['perms']['can_view_overview']),
        ('Run Live Replay & What-if Threshold', ctx['perms']['can_run_replay']),
        ('Reset Demo Sandbox', ctx['perms']['can_reset_demo']),
        ('Risk Timeline Detailed Milestones', ctx['perms']['can_view_timeline_details']),
        ('User Cases – Open Review / Keep Monitoring', ctx['perms']['can_decide_review_monitor']),
        ('User Cases – Close Case Formally', ctx['perms']['can_close_case']),
        ('Log Explorer – View Individual Metadata Rows', ctx['perms']['can_view_log_metadata']),
        ('Log Explorer – Inspect Sensitive raw_detail', ctx['perms']['can_view_raw_detail']),
        ('Audit Trail – View Decision History', ctx['perms']['can_view_audit']),
        ('Audit Trail – Export CSV / JSON', ctx['perms']['can_export_audit']),
        ('Model Lab (Read / Write)', ctx['perms']['can_view_model_lab']),
        ('System Admin (Users, Roles, Sandbox)', ctx['perms']['can_edit_admin_panel']),
    ]
    ctx.update({
        'jwt_token': jwt_token,
        'matrix_rows': matrix_rows,
    })
    return render(request, 'dashboard/profile.html', ctx)
