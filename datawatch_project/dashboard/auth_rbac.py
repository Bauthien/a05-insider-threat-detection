import base64
import hashlib
import hmac
import json
import time
from functools import wraps

from django.conf import settings
from django.contrib.auth.models import User
from django.http import JsonResponse
from django.shortcuts import redirect, render

from .models import SystemState, UserProfile


def _b64url_encode(data: bytes) -> str:
    return base64.urlsafe_b64encode(data).rstrip(b'=').decode('ascii')


def _b64url_decode(data: str) -> bytes:
    padding = '=' * (-len(data) % 4)
    return base64.urlsafe_b64decode(data + padding)


def create_jwt_token(user: User, expires_in: int | None = None) -> str:
    exp_seconds = expires_in or getattr(settings, 'JWT_EXPIRY_SECONDS', 7200)
    now = int(time.time())
    role = get_user_role(user)
    header = {'alg': 'HS256', 'typ': 'JWT'}
    payload = {
        'sub': str(user.id),
        'username': user.username,
        'role': role,
        'iat': now,
        'exp': now + exp_seconds,
    }
    header_b64 = _b64url_encode(json.dumps(header, separators=(',', ':')).encode('utf-8'))
    payload_b64 = _b64url_encode(json.dumps(payload, separators=(',', ':')).encode('utf-8'))
    signing_input = f'{header_b64}.{payload_b64}'.encode('ascii')
    sig = hmac.new(settings.SECRET_KEY.encode('utf-8'), signing_input, hashlib.sha256).digest()
    return f'{header_b64}.{payload_b64}.{_b64url_encode(sig)}'


def decode_jwt_token(token: str) -> dict | None:
    try:
        parts = token.strip().split('.')
        if len(parts) != 3:
            return None
        header_b64, payload_b64, sig_b64 = parts
        signing_input = f'{header_b64}.{payload_b64}'.encode('ascii')
        expected_sig = hmac.new(settings.SECRET_KEY.encode('utf-8'), signing_input, hashlib.sha256).digest()
        actual_sig = _b64url_decode(sig_b64)
        if not hmac.compare_digest(expected_sig, actual_sig):
            return None
        payload = json.loads(_b64url_decode(payload_b64).decode('utf-8'))
        if payload.get('exp', 0) < int(time.time()):
            return None
        return payload
    except Exception:
        return None


def get_user_profile(user: User) -> UserProfile | None:
    if not user or not user.is_authenticated:
        return None
    profile, _ = UserProfile.objects.get_or_create(
        user=user,
        defaults={
            'role': UserProfile.ROLE_ADMIN if user.is_superuser else UserProfile.ROLE_VIEWER,
            'display_name': user.get_full_name() or user.username.title(),
        },
    )
    return profile


def get_user_role(user: User) -> str:
    profile = get_user_profile(user)
    return profile.role if profile else UserProfile.ROLE_VIEWER


def get_role_label(role: str) -> str:
    return dict(UserProfile.ROLE_CHOICES).get(role, role.title())


def get_permissions_for_role(role: str, admin_raw_log_restricted: bool = True) -> dict:
    is_admin = role == UserProfile.ROLE_ADMIN
    is_analyst = role == UserProfile.ROLE_ANALYST
    is_manager = role == UserProfile.ROLE_MANAGER
    is_viewer = role == UserProfile.ROLE_VIEWER

    return {
        'role': role,
        'role_label': get_role_label(role),
        'can_profile': True,
        'can_view_overview': True,
        'is_anonymized_overview': is_viewer,
        'can_run_replay': is_admin or is_analyst or is_manager,
        'can_drag_threshold': is_admin or is_analyst or is_manager,
        'can_reset_demo': is_admin,
        'can_view_timeline': True,
        'can_view_timeline_details': is_admin or is_analyst or is_manager,
        'can_view_cases': True,
        'can_decide_review_monitor': is_analyst or is_manager,
        'can_close_case': is_manager,
        'can_view_log_metadata': is_admin or is_analyst or is_manager,
        'can_view_log_counts_only': is_viewer,
        'can_view_raw_detail': is_analyst or is_manager or (is_admin and not admin_raw_log_restricted),
        'can_view_audit': is_admin or is_analyst or is_manager,
        'can_view_all_audit': is_admin or is_manager,
        'can_view_own_audit_only': is_analyst,
        'can_export_audit': is_admin or is_manager,
        'can_view_admin_panel': is_admin or is_analyst or is_manager,
        'can_edit_admin_panel': is_admin,
        'can_view_model_lab': is_admin or is_analyst or is_manager,
        'can_edit_model_lab': is_admin,
        'can_manage_users': is_admin,
        'can_rename_own_account': is_admin,
        'can_rename_other_accounts': is_admin,
        'can_control_sandbox': is_admin,
    }


def resolve_api_user(request) -> User | None:
    auth_header = request.META.get('HTTP_AUTHORIZATION', '')
    if auth_header.startswith('Bearer '):
        token = auth_header[7:].strip()
        payload = decode_jwt_token(token)
        if not payload:
            return None
        try:
            user = User.objects.get(pk=int(payload['sub']), is_active=True)
            profile = get_user_profile(user)
            if profile and profile.is_locked:
                return None
            return user
        except (User.DoesNotExist, ValueError, KeyError):
            return None

    if request.user and request.user.is_authenticated:
        profile = get_user_profile(request.user)
        if profile and profile.is_locked:
            return None
        return request.user
    return None


def web_login_required(view_func):
    @wraps(view_func)
    def _wrapped(request, *args, **kwargs):
        if not request.user.is_authenticated:
            return redirect('/login')
        profile = get_user_profile(request.user)
        if profile and profile.is_locked:
            from django.contrib.auth import logout
            logout(request)
            return redirect('/login?locked=1')
        return view_func(request, *args, **kwargs)

    return _wrapped


def api_auth_required(view_func):
    @wraps(view_func)
    def _wrapped(request, *args, **kwargs):
        user = resolve_api_user(request)
        if not user:
            return JsonResponse(
                {'error': 'Authentication required. Please sign in or provide a valid JWT Bearer token.'},
                status=401,
            )
        request.api_user = user
        state = SystemState.get_solo()
        request.api_role = get_user_role(user)
        request.api_perms = get_permissions_for_role(request.api_role, state.admin_raw_log_restricted)
        return view_func(request, *args, **kwargs)

    return _wrapped


def render_403(
    request,
    title='Access Restricted by RBAC',
    message='Your role does not have permission to access this resource.',
    i18n_title_key='page.403.title',
):
    state = SystemState.get_solo()
    is_auth = bool(request.user and request.user.is_authenticated)
    profile = get_user_profile(request.user) if is_auth else None
    role = profile.role if profile else (UserProfile.ROLE_VIEWER if is_auth else 'anonymous')
    perms = get_permissions_for_role(role, state.admin_raw_log_restricted) if is_auth else {}
    display = (profile.display_name if profile and profile.display_name else (request.user.username if is_auth else 'Guest'))
    initials = ''.join([part[0].upper() for part in display.split()[:2]]) or 'DW'
    return render(
        request,
        'dashboard/403.html',
        {
            'page_title': title,
            'i18n_title_key': i18n_title_key,
            'error_title': title,
            'error_message': message,
            'state': state,
            'profile': profile,
            'user_initials': initials,
            'role': role,
            'role_label': get_role_label(role) if is_auth else '',
            'perms': perms,
            'scenario_choices': SystemState.SCENARIO_CHOICES,
            'active_nav': '',
        },
        status=403,
    )

