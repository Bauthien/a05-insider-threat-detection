from django.contrib import admin
from django.urls import path, re_path

from dashboard import api_views, social_auth, views

urlpatterns = [
    path('admin/', admin.site.urls),

    # Web Portal Routes (9 Unified INSIGHT SECURITY + DataWatch Modules + Profile)
    path('', views.root_redirect, name='root'),
    path('zalo_verifier<str:token>.html', social_auth.zalo_site_verification_file, name='zalo_verify_file'),
    path('login', views.login_page, name='login'),
    path('login/', views.login_page),
    path('register', views.register_page, name='register'),
    path('register/', views.register_page),
    path('forgot-password', views.forgot_password_page, name='forgot_password'),
    path('forgot-password/', views.forgot_password_page),
    path('logout', views.logout_page, name='logout'),
    path('logout/', views.logout_page),
    path('404', views.custom_404_page, name='page_404'),
    path('404/', views.custom_404_page),

    # 1. Overview
    path('overview', views.overview_page, name='overview'),
    path('overview/', views.overview_page),

    # 2. Activity Monitoring / Log Explorer
    path('logs', views.logs_page, name='logs'),
    path('logs/', views.logs_page),
    path('activity', views.logs_page, name='activity'),
    path('activity/', views.logs_page),

    # 3. Anomaly Detection
    path('anomalies', views.anomalies_page, name='anomalies'),
    path('anomalies/', views.anomalies_page),

    # 4. Risk Analysis
    path('risk-analysis', views.risk_analysis_page, name='risk_analysis'),
    path('risk-analysis/', views.risk_analysis_page),

    # 5. Security Alerts
    path('alerts', views.alerts_page, name='alerts'),
    path('alerts/', views.alerts_page),

    # 6. Incident Investigation & Risk Timeline
    path('cases', views.cases_page, name='cases'),
    path('cases/', views.cases_page),
    path('timeline', views.timeline_page, name='timeline_default'),
    path('timeline/', views.timeline_page),
    path('timeline/<str:user_id>', views.timeline_page, name='timeline_user'),
    path('timeline/<str:user_id>/', views.timeline_page),

    # 7. Monitored User Management
    path('monitored-users', views.monitored_users_page, name='monitored_users'),
    path('monitored-users/', views.monitored_users_page),

    # 8. Reports & Audit Trail
    path('reports', views.reports_page, name='reports'),
    path('reports/', views.reports_page),
    path('audit', views.audit_page, name='audit'),
    path('audit/', views.audit_page),

    # 9. Settings, Model Lab & Profile
    path('admin-panel', views.admin_panel_page, name='admin_panel'),
    path('admin-panel/', views.admin_panel_page),
    path('settings', views.admin_panel_page, name='settings_page'),
    path('settings/', views.admin_panel_page),
    path('profile', views.profile_page, name='profile'),
    path('profile/', views.profile_page),

    # Shared REST API (Web + Flutter Mobile Sync)
    path('api/auth/login', api_views.api_login, name='api_login'),
    path('api/auth/login/', api_views.api_login),
    path('api/auth/me', api_views.api_auth_me, name='api_auth_me'),
    path('api/auth/me/', api_views.api_auth_me),
    path('api/auth/social/status', social_auth.api_social_status, name='api_social_status'),
    path('api/auth/social/status/', social_auth.api_social_status),
    path('api/auth/register', api_views.api_register, name='api_register'),
    path('api/auth/register/', api_views.api_register),
    path('api/auth/forgot-password/request', api_views.api_forgot_password_request, name='api_forgot_password_request'),
    path('api/auth/forgot-password/request/', api_views.api_forgot_password_request),
    path('api/auth/forgot-password/verify', api_views.api_forgot_password_verify, name='api_forgot_password_verify'),
    path('api/auth/forgot-password/verify/', api_views.api_forgot_password_verify),
    path('api/auth/forgot-password/reset', api_views.api_forgot_password_reset, name='api_forgot_password_reset'),
    path('api/auth/forgot-password/reset/', api_views.api_forgot_password_reset),
    path('api/auth/firebase', social_auth.api_firebase_login, name='api_firebase_login'),
    path('api/auth/firebase/', social_auth.api_firebase_login),
    path('api/auth/zalo/login', social_auth.api_zalo_login, name='api_zalo_login'),
    path('api/auth/zalo/login/', social_auth.api_zalo_login),
    path('api/auth/zalo/callback', social_auth.api_zalo_callback, name='api_zalo_callback'),
    path('api/auth/zalo/callback/', social_auth.api_zalo_callback),
    path('api/auth/logout', api_views.api_logout, name='api_logout'),
    path('api/auth/logout/', api_views.api_logout),
    path('api/auth/change-password', api_views.api_change_password, name='api_change_password'),
    path('api/auth/change-password/', api_views.api_change_password),

    path('api/overview', api_views.api_overview, name='api_overview'),
    path('api/overview/', api_views.api_overview),
    path('api/threshold', api_views.api_update_threshold, name='api_threshold'),
    path('api/threshold/', api_views.api_update_threshold),
    path('api/replay/start', api_views.api_replay_start, name='api_replay_start'),
    path('api/replay/start/', api_views.api_replay_start),
    path('api/replay/reset', api_views.api_replay_reset, name='api_replay_reset'),
    path('api/replay/reset/', api_views.api_replay_reset),

    path('api/anomalies', api_views.api_anomalies, name='api_anomalies'),
    path('api/anomalies/', api_views.api_anomalies),
    path('api/risk-analysis', api_views.api_risk_analysis, name='api_risk_analysis'),
    path('api/risk-analysis/', api_views.api_risk_analysis),
    path('api/monitored-users', api_views.api_monitored_users, name='api_monitored_users'),
    path('api/monitored-users/', api_views.api_monitored_users),
    path('api/reports', api_views.api_reports_summary, name='api_reports_summary'),
    path('api/reports/', api_views.api_reports_summary),
    path('api/notifications', api_views.api_notifications, name='api_notifications'),
    path('api/notifications/', api_views.api_notifications),

    path('api/timeline/<str:user_id>', api_views.api_timeline, name='api_timeline'),
    path('api/timeline/<str:user_id>/', api_views.api_timeline),

    path('api/cases', api_views.api_cases_list, name='api_cases_list'),
    path('api/cases/', api_views.api_cases_list),
    path('api/cases/<str:event_id>', api_views.api_case_detail, name='api_case_detail'),
    path('api/cases/<str:event_id>/', api_views.api_case_detail),
    path('api/cases/<str:event_id>/decision', api_views.api_case_decision, name='api_case_decision'),
    path('api/cases/<str:event_id>/decision/', api_views.api_case_decision),
    path('api/cases/<str:event_id>/assign', api_views.api_case_assign, name='api_case_assign'),
    path('api/cases/<str:event_id>/assign/', api_views.api_case_assign),

    path('api/logs', api_views.api_logs_list, name='api_logs_list'),
    path('api/logs/', api_views.api_logs_list),
    path('api/logs/<int:log_id>/detail', api_views.api_log_raw_detail, name='api_log_raw_detail'),
    path('api/logs/<int:log_id>/detail/', api_views.api_log_raw_detail),

    path('api/audit', api_views.api_audit_list, name='api_audit_list'),
    path('api/audit/', api_views.api_audit_list),
    path('api/audit/export', api_views.api_audit_export, name='api_audit_export'),
    path('api/audit/export/', api_views.api_audit_export),

    path('api/admin/users', api_views.api_admin_users, name='api_admin_users'),
    path('api/admin/users/', api_views.api_admin_users),
    path('api/admin/users/<int:user_id>', api_views.api_admin_user_update, name='api_admin_user_update'),
    path('api/admin/users/<int:user_id>/', api_views.api_admin_user_update),
    path('api/admin/models', api_views.api_admin_models, name='api_admin_models'),
    path('api/admin/models/', api_views.api_admin_models),
    path('api/admin/models/activate', api_views.api_admin_model_activate, name='api_admin_model_activate'),
    path('api/admin/models/activate/', api_views.api_admin_model_activate),
    path('api/admin/sandbox', api_views.api_admin_sandbox, name='api_admin_sandbox'),
    path('api/admin/sandbox/', api_views.api_admin_sandbox),

    path('api/mobile/overview', api_views.api_mobile_overview, name='api_mobile_overview'),
    path('api/mobile/overview/', api_views.api_mobile_overview),
    path('api/spatial/geofence', api_views.api_spatial_geofence, name='api_spatial_geofence'),
    path('api/spatial/geofence/', api_views.api_spatial_geofence),

    # Team API Contract Aliases (backward-compatible with initial assignment sheet)
    path('api/dashboard/summary', api_views.api_overview, name='api_dashboard_summary'),
    path('api/dashboard/summary/', api_views.api_overview),
    path('api/events', api_views.api_cases_list, name='api_events_alias'),
    path('api/events/', api_views.api_cases_list),
    path('api/events/<str:event_id>/timeline', api_views.api_event_timeline_alias, name='api_event_timeline_alias'),
    path('api/events/<str:event_id>/timeline/', api_views.api_event_timeline_alias),
    path('api/events/<str:event_id>/decision', api_views.api_case_decision, name='api_event_decision_alias'),
    path('api/events/<str:event_id>/decision/', api_views.api_case_decision),
    path('api/demo/replay', api_views.api_demo_replay_alias, name='api_demo_replay_alias'),
    path('api/demo/replay/', api_views.api_demo_replay_alias),

    # Friendly custom 404 fallback for unmatched web routes (works in both DEBUG=True and DEBUG=False)
    re_path(r'^(?!static/|admin/|api/).+$', views.custom_404_page, name='catchall_404'),
]

handler404 = 'dashboard.views.custom_404_page'
