import base64
import hashlib
import json
import logging
import os
import re
import secrets
import string
from pathlib import Path
from urllib.parse import urlencode

import requests
from django.conf import settings
from django.contrib.auth import login
from django.contrib.auth.models import User
from django.http import HttpResponse, JsonResponse
from django.shortcuts import redirect
from django.views.decorators.csrf import csrf_exempt
from django.views.decorators.http import require_GET, require_POST

from .auth_rbac import (
    create_jwt_token,
    get_permissions_for_role,
    get_role_label,
)
from .models import AuditLog, SystemState, UserProfile
from .services import ensure_seed_data

logger = logging.getLogger(__name__)

ZALO_PERMISSION_URL = 'https://oauth.zaloapp.com/v4/permission'
ZALO_TOKEN_URL = 'https://oauth.zaloapp.com/v4/access_token'
ZALO_PROFILE_URL = 'https://graph.zalo.me/v2.0/me'

VALID_ROLES = {choice[0] for choice in UserProfile.ROLE_CHOICES}


def get_firebase_web_config() -> dict:
    """Return Firebase Web App config dict if minimum required keys are configured."""
    cfg = getattr(settings, 'FIREBASE_WEB_CONFIG', {}) or {}
    if cfg.get('apiKey') and cfg.get('authDomain') and cfg.get('projectId'):
        return {k: v for k, v in cfg.items() if v}
    return {}


def is_firebase_web_configured() -> bool:
    return bool(get_firebase_web_config())


def is_zalo_configured() -> bool:
    return bool(getattr(settings, 'ZALO_APP_ID', '') and getattr(settings, 'ZALO_APP_SECRET', ''))


def resolve_service_account_path() -> Path | None:
    """Locate the Firebase Admin SDK service account JSON file."""
    candidates: list[Path] = []
    raw_path = (
        getattr(settings, 'FIREBASE_SERVICE_ACCOUNT_PATH', '')
        or os.environ.get('GOOGLE_APPLICATION_CREDENTIALS', '')
    ).strip()

    base_dir = Path(settings.BASE_DIR)
    repo_root = base_dir.parent

    if raw_path:
        p = Path(raw_path)
        if p.is_absolute():
            candidates.append(p)
        else:
            candidates.append(base_dir / p)
            candidates.append(repo_root / p)

    for folder in (base_dir, repo_root):
        candidates.append(folder / 'firebase-service-account.json')
        if folder.is_dir():
            for matched in sorted(folder.glob('*firebase-adminsdk*.json')):
                candidates.append(matched)

    for candidate in candidates:
        if candidate.is_file():
            return candidate
    return None


def ensure_firebase_admin_app():
    """Lazily initialize firebase_admin using the configured service account JSON."""
    import firebase_admin
    from firebase_admin import credentials

    if firebase_admin._apps:
        return firebase_admin.get_app()

    sa_path = resolve_service_account_path()
    if not sa_path:
        raise RuntimeError(
            'Firebase Admin SDK key file not found. Download your service account JSON from '
            'Firebase Console -> Project Settings -> Service Accounts and set FIREBASE_SERVICE_ACCOUNT_PATH in .env.'
        )

    cred = credentials.Certificate(str(sa_path))
    return firebase_admin.initialize_app(cred)


def verify_firebase_id_token(id_token: str) -> dict:
    """
    Verify a Firebase client ID token (Google / Facebook / Firebase Auth).
    Uses Firebase Admin SDK when a service account JSON is present; otherwise
    verifies the RS256 signature + iss/aud/exp cryptographically via Google's
    official `google.oauth2.id_token.verify_firebase_token` against FIREBASE_PROJECT_ID.
    """
    if resolve_service_account_path():
        ensure_firebase_admin_app()
        from firebase_admin import auth as fb_auth

        return fb_auth.verify_id_token(id_token, check_revoked=False, clock_skew_seconds=60)

    project_id = (getattr(settings, 'FIREBASE_WEB_CONFIG', {}) or {}).get('projectId', '').strip()
    if not project_id:
        raise RuntimeError(
            'Firebase is not configured. Set FIREBASE_PROJECT_ID (and Web config) in .env.'
        )

    from google.auth.transport import requests as google_requests
    from google.oauth2 import id_token as google_id_token

    claims = google_id_token.verify_firebase_token(
        id_token,
        google_requests.Request(),
        audience=project_id,
        clock_skew_in_seconds=60,
    )
    if not claims:
        raise ValueError('Empty Firebase token payload.')
    if 'uid' not in claims:
        claims['uid'] = claims.get('user_id') or claims.get('sub') or ''
    return claims


def sync_zalo_user_to_firebase(zalo_id: str, display_name: str, photo_url: str = '') -> str:
    """
    Upsert a Zalo-authenticated user in Firebase Auth under uid='zalo:<id>'
    and mint a Firebase Custom Token. Gracefully skips if Firebase Admin is not yet configured.
    """
    try:
        ensure_firebase_admin_app()
        from firebase_admin import auth as fb_auth

        fb_uid = f'zalo:{zalo_id}'
        update_kwargs = {'display_name': display_name[:120] or f'Zalo User {zalo_id[:6]}'}
        if photo_url and photo_url.startswith(('http://', 'https://')):
            update_kwargs['photo_url'] = photo_url

        try:
            fb_auth.update_user(fb_uid, **update_kwargs)
        except fb_auth.UserNotFoundError:
            fb_auth.create_user(uid=fb_uid, **update_kwargs)

        custom_token = fb_auth.create_custom_token(fb_uid, {'provider': 'zalo', 'zalo_id': str(zalo_id)})
        return custom_token.decode('utf-8') if isinstance(custom_token, bytes) else str(custom_token)
    except Exception:
        return ''


def _default_social_role() -> str:
    configured = (getattr(settings, 'SOCIAL_DEFAULT_ROLE', 'analyst') or 'analyst').strip().lower()
    return configured if configured in VALID_ROLES else UserProfile.ROLE_ANALYST


def _sanitize_username(raw: str, fallback: str) -> str:
    cleaned = re.sub(r'[^a-zA-Z0-9._-]+', '_', (raw or '').strip().lower()).strip('._-')
    base = (cleaned or fallback)[:28]
    candidate = base
    suffix = 1
    while User.objects.filter(username=candidate).exists():
        candidate = f'{base[:23]}_{suffix}'
        suffix += 1
    return candidate


def get_or_create_social_user(
    provider: str,
    provider_uid: str,
    email: str = '',
    display_name: str = '',
) -> tuple[User, UserProfile, bool]:
    """Find or provision a Django User + UserProfile for Google, Facebook, or Zalo sign-in."""
    provider_clean = re.sub(r'[^a-z0-9]+', '', (provider or 'social').lower()) or 'social'
    uid_clean = re.sub(r'[^a-zA-Z0-9_-]+', '', str(provider_uid or ''))[:32]
    email_clean = (email or '').strip().lower()
    display_clean = (display_name or '').strip()[:120]

    user = None
    if email_clean:
        user = User.objects.filter(email__iexact=email_clean).order_by('id').first()

    deterministic_username = f'{provider_clean}_{uid_clean[:18]}' if uid_clean else ''
    if not user and deterministic_username:
        user = User.objects.filter(username=deterministic_username).first()

    created = False
    if not user:
        preferred = email_clean.split('@')[0] if email_clean else deterministic_username
        username = _sanitize_username(preferred, fallback=f'{provider_clean}_user')
        user = User(username=username, email=email_clean)
        user.set_unusable_password()
        if display_clean:
            parts = display_clean.split(None, 1)
            user.first_name = parts[0][:30]
            user.last_name = parts[1][:30] if len(parts) > 1 else ''
        user.save()
        created = True

    provider_titles = {
        'google': 'Google / Firebase',
        'facebook': 'Facebook / Firebase',
        'zalo': 'Zalo OAuth + Firebase',
    }
    provider_dept = f"Social Auth ({provider_titles.get(provider_clean, provider_clean.title())})"

    profile, prof_created = UserProfile.objects.get_or_create(
        user=user,
        defaults={
            'role': _default_social_role(),
            'display_name': display_clean or user.username,
            'department': provider_dept,
        },
    )
    if not prof_created and display_clean and not profile.display_name:
        profile.display_name = display_clean
        profile.save(update_fields=['display_name'])

    return user, profile, created


def _safe_mobile_callback(raw: str) -> str:
    val = (raw or '').strip()
    if val.startswith('datawatch://auth') and len(val) <= 200 and '\n' not in val and '\r' not in val:
        return val
    return ''


def _append_query(url: str, params: dict) -> str:
    sep = '&' if '?' in url else '?'
    return f'{url}{sep}{urlencode(params)}'


@require_GET
def api_social_status(request):
    """Report which social login providers are configured so Mobile matches Web behavior."""
    return JsonResponse({
        'firebase_enabled': is_firebase_web_configured(),
        'zalo_enabled': is_zalo_configured(),
    })


def _record_social_audit(
    user: User,
    profile: UserProfile,
    provider_label: str,
    detail: str,
    platform: str = AuditLog.PLATFORM_WEB,
) -> None:
    state = SystemState.get_solo()
    AuditLog.objects.create(
        event_id='AUTH',
        monitored_user_code='-',
        reviewer=user,
        reviewer_username=user.username,
        reviewer_role=get_role_label(profile.role),
        action='Social Login',
        reason_note=f'Signed in via {provider_label}. {detail}'.strip(),
        platform=platform if platform in (AuditLog.PLATFORM_WEB, AuditLog.PLATFORM_MOBILE) else AuditLog.PLATFORM_WEB,
        run_id=state.current_run_id,
        model_version=state.model_version,
        handling_seconds=1,
    )


def _json_body(request) -> dict:
    try:
        if not request.body:
            return {}
        return json.loads(request.body.decode('utf-8'))
    except Exception:
        return {}


@csrf_exempt
@require_POST
def api_firebase_login(request):
    """Verify Firebase Auth ID token (Google / Facebook), create/match RBAC account, and issue session + JWT."""
    ensure_seed_data()
    data = _json_body(request)
    id_token = (data.get('id_token') or '').strip()
    requested_provider = (data.get('provider') or '').strip().lower()

    if not id_token:
        return JsonResponse({'error': 'Firebase id_token is required.'}, status=400)

    try:
        decoded = verify_firebase_id_token(id_token)
    except RuntimeError as exc:
        return JsonResponse({'error': str(exc), 'code': 'firebase_admin_not_configured'}, status=503)
    except Exception as exc:
        return JsonResponse({'error': f'Invalid or expired Firebase token: {exc}'}, status=401)

    uid = str(decoded.get('uid') or decoded.get('sub') or '').strip()
    if not uid:
        return JsonResponse({'error': 'Firebase token missing user identifier (uid).'}, status=401)

    fb_info = decoded.get('firebase') or {}
    sign_in_provider = str(fb_info.get('sign_in_provider') or '').lower()
    if 'google' in sign_in_provider:
        provider = 'google'
    elif 'facebook' in sign_in_provider:
        provider = 'facebook'
    elif requested_provider in ('google', 'facebook'):
        provider = requested_provider
    else:
        provider = 'firebase'

    email = str(decoded.get('email') or '').strip()
    display_name = str(
        decoded.get('name') or (email.split('@')[0] if email else f'{provider.title()} User')
    ).strip()

    user, profile, created = get_or_create_social_user(
        provider=provider,
        provider_uid=uid,
        email=email,
        display_name=display_name,
    )

    if profile.is_locked or not user.is_active:
        return JsonResponse(
            {'error': 'This portal account is currently locked by the System Administrator.'},
            status=403,
        )

    login(request, user, backend='django.contrib.auth.backends.ModelBackend')
    token = create_jwt_token(user)
    state = SystemState.get_solo()
    perms = get_permissions_for_role(profile.role, state.admin_raw_log_restricted)

    provider_label = {'google': 'Google (Firebase)', 'facebook': 'Facebook (Firebase)'}.get(provider, 'Firebase Auth')
    platform = (data.get('platform') or AuditLog.PLATFORM_WEB).strip()
    _record_social_audit(
        user,
        profile,
        provider_label,
        f"Email: {email or 'n/a'} | UID: {uid[:16]} | New account: {'Yes' if created else 'No'}",
        platform=platform,
    )

    return JsonResponse({
        'ok': True,
        'token': token,
        'token_type': 'Bearer',
        'expires_in': getattr(settings, 'JWT_EXPIRY_SECONDS', 7200),
        'provider': provider,
        'created': created,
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
    })


def _pkce_pair() -> tuple[str, str]:
    alphabet = string.ascii_letters + string.digits
    verifier = ''.join(secrets.choice(alphabet) for _ in range(43))
    digest = hashlib.sha256(verifier.encode('ascii')).digest()
    challenge = base64.urlsafe_b64encode(digest).rstrip(b'=').decode('ascii')
    return verifier, challenge


@require_GET
def api_zalo_login(request):
    """Initiate Zalo OAuth v4 authorization with PKCE."""
    ensure_seed_data()
    mobile_cb = _safe_mobile_callback(request.GET.get('mobile_callback', ''))
    if not is_zalo_configured():
        if mobile_cb:
            return redirect(_append_query(mobile_cb, {'error': 'zalo_not_configured'}))
        return redirect('/login?social_error=zalo_not_configured')

    verifier, challenge = _pkce_pair()
    state_token = secrets.token_urlsafe(24)
    callback_url = getattr(settings, 'ZALO_CALLBACK_URL', '') or request.build_absolute_uri('/api/auth/zalo/callback')

    request.session['zalo_oauth_state'] = state_token
    request.session['zalo_code_verifier'] = verifier
    request.session['zalo_callback_url'] = callback_url
    if mobile_cb:
        request.session['zalo_mobile_callback'] = mobile_cb
    else:
        request.session.pop('zalo_mobile_callback', None)

    params = urlencode({
        'app_id': settings.ZALO_APP_ID,
        'redirect_uri': callback_url,
        'code_challenge': challenge,
        'state': state_token,
    })
    return redirect(f'{ZALO_PERMISSION_URL}?{params}')


@require_GET
def api_zalo_callback(request):
    """Handle Zalo OAuth v4 callback, exchange PKCE token, sync to Firebase Auth, and log into DataWatch."""
    ensure_seed_data()
    mobile_cb = _safe_mobile_callback(request.session.pop('zalo_mobile_callback', ''))

    def _error_redirect(code_str: str):
        if mobile_cb:
            return redirect(_append_query(mobile_cb, {'error': code_str}))
        return redirect(f"/login?{urlencode({'social_error': code_str})}")

    if not is_zalo_configured():
        return _error_redirect('zalo_not_configured')

    if request.GET.get('error'):
        return _error_redirect('zalo_cancelled')

    code = (request.GET.get('code') or '').strip()
    incoming_state = (request.GET.get('state') or '').strip()
    expected_state = request.session.pop('zalo_oauth_state', '')
    code_verifier = request.session.pop('zalo_code_verifier', '')
    request.session.pop('zalo_callback_url', None)

    if not code or not incoming_state or incoming_state != expected_state:
        return _error_redirect('zalo_state_mismatch')

    try:
        token_resp = requests.post(
            ZALO_TOKEN_URL,
            headers={
                'Content-Type': 'application/x-www-form-urlencoded',
                'secret_key': settings.ZALO_APP_SECRET,
            },
            data={
                'app_id': settings.ZALO_APP_ID,
                'code': code,
                'code_verifier': code_verifier,
                'grant_type': 'authorization_code',
            },
            timeout=12,
        )
        token_payload = token_resp.json()
        access_token = (token_payload.get('access_token') or '').strip()
        if not access_token:
            return _error_redirect('zalo_token_failed')

        profile_resp = requests.get(
            ZALO_PROFILE_URL,
            params={'fields': 'id,name,picture'},
            headers={'access_token': access_token},
            timeout=12,
        )
        zalo_profile = profile_resp.json()
        if not zalo_profile.get('id'):
            for fallback_fields in ('id,name', 'id'):
                retry_resp = requests.get(
                    ZALO_PROFILE_URL,
                    params={'fields': fallback_fields},
                    headers={'access_token': access_token},
                    timeout=12,
                )
                retry_profile = retry_resp.json()
                if retry_profile.get('id'):
                    zalo_profile = retry_profile
                    break

        zalo_id = str(zalo_profile.get('id') or '').strip()
        zalo_name = str(zalo_profile.get('name') or '').strip()
        photo_url = ''
        pic = zalo_profile.get('picture')
        if isinstance(pic, dict):
            photo_url = str((pic.get('data') or {}).get('url') or '')
        if not zalo_id:
            err_code = zalo_profile.get('error')
            err_msg = str(zalo_profile.get('message') or '').strip()
            logger.warning(
                '[Zalo OAuth] Graph /me failed: status=%s body=%s',
                profile_resp.status_code,
                zalo_profile,
            )
            if err_code == -501 or 'not inside Vietnam' in err_msg:
                return _error_redirect('zalo_ip_outside_vn')
            if err_code is not None or err_msg:
                return _error_redirect(f'zalo_profile_failed: ({err_code}) {err_msg}')
            return _error_redirect('zalo_profile_failed')
    except Exception:
        return _error_redirect('zalo_network_error')

    fb_custom_token = sync_zalo_user_to_firebase(zalo_id, zalo_name, photo_url)

    user, profile, created = get_or_create_social_user(
        provider='zalo',
        provider_uid=zalo_id,
        email='',
        display_name=zalo_name or f'Zalo {zalo_id[-6:]}',
    )

    if profile.is_locked or not user.is_active:
        if mobile_cb:
            return redirect(_append_query(mobile_cb, {'error': 'account_locked'}))
        return redirect('/login?locked=1')

    login(request, user, backend='django.contrib.auth.backends.ModelBackend')
    fb_note = 'Synced to Firebase Auth' if fb_custom_token else 'Django session (Firebase Admin optional)'
    _record_social_audit(
        user,
        profile,
        'Zalo OAuth v4',
        f"Zalo ID: {zalo_id[:16]} | {fb_note} | New account: {'Yes' if created else 'No'}",
        platform=AuditLog.PLATFORM_MOBILE if mobile_cb else AuditLog.PLATFORM_WEB,
    )

    if mobile_cb:
        token = create_jwt_token(user)
        return redirect(_append_query(mobile_cb, {'token': token, 'provider': 'zalo'}))
    return redirect('/overview')


@require_GET
def zalo_site_verification_file(request, token: str):
    """Serve Zalo Developer domain ownership HTML verification file when ZALO_VERIFY_TOKEN matches."""
    expected = getattr(settings, 'ZALO_VERIFY_TOKEN', '').strip()
    if not expected or token != expected:
        return HttpResponse('Not Found', status=404, content_type='text/plain')
    html = (
        '<!DOCTYPE html>\n'
        '<html lang="en">\n'
        '<head>\n'
        f'  <meta property="zalo-platform-site-verification" content="{expected}" />\n'
        f'  <meta name="zalo-platform-site-verification" content="{expected}" />\n'
        '</head>\n'
        '<body>\n'
        'There Is No Limit To The Power Of Attribution.\n'
        '</body>\n'
        '</html>\n'
    )
    return HttpResponse(html, content_type='text/html; charset=utf-8')
