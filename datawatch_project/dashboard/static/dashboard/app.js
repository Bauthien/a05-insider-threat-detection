/* INSIGHT SECURITY / DataWatch Shared Frontend Engine */
window.DataWatch = (() => {
  let currentLang = localStorage.getItem('dw_lang') || 'vi';
  let modalCallback = null;
  let modalRequireNote = false;

  function getLang() {
    return currentLang;
  }

  function t(key, fallback = '') {
    const dict = (window.DW_I18N && window.DW_I18N[currentLang]) || {};
    const enDict = (window.DW_I18N && window.DW_I18N.en) || {};
    return dict[key] || enDict[key] || fallback || key;
  }

  function term(val) {
    if (val === null || val === undefined) return '';
    const s = String(val);
    if (currentLang === 'vi' && window.DW_TERMS_VI && window.DW_TERMS_VI[s]) {
      return window.DW_TERMS_VI[s];
    }
    if (window.DW_TERMS_EN && window.DW_TERMS_EN[s]) {
      return window.DW_TERMS_EN[s];
    }
    return s;
  }

  function updateClockAndFlags() {
    document.querySelectorAll('.dw-flag-vn').forEach((el) => {
      el.classList.toggle('active', currentLang === 'vi');
    });
    document.querySelectorAll('.dw-flag-us').forEach((el) => {
      el.classList.toggle('active', currentLang === 'en');
    });
    const dateEl = document.getElementById('hdr-current-date');
    if (dateEl) {
      const now = new Date();
      dateEl.textContent = now.toLocaleDateString(currentLang === 'vi' ? 'vi-VN' : 'en-US', {
        weekday: 'short',
        year: 'numeric',
        month: 'short',
        day: '2-digit',
      });
    }
  }

  function applyTranslations() {
    document.documentElement.lang = currentLang;
    document.querySelectorAll('[data-i18n]').forEach((el) => {
      const k = el.getAttribute('data-i18n');
      const translated = t(k, el.textContent);
      if (translated) el.textContent = translated;
    });
    document.querySelectorAll('[data-i18n-placeholder]').forEach((el) => {
      const k = el.getAttribute('data-i18n-placeholder');
      el.setAttribute('placeholder', t(k, el.getAttribute('placeholder') || ''));
    });
    updateClockAndFlags();
  }

  function setLang(lang) {
    currentLang = lang === 'en' ? 'en' : 'vi';
    localStorage.setItem('dw_lang', currentLang);
    applyTranslations();
    if (typeof window.onLanguageChanged === 'function') {
      window.onLanguageChanged(currentLang);
    }
  }

  function toggleLang() {
    setLang(currentLang === 'vi' ? 'en' : 'vi');
  }

  function escapeHtml(str) {
    if (str === null || str === undefined) return '';
    return String(str)
      .replace(/&/g, '&amp;')
      .replace(/</g, '&lt;')
      .replace(/>/g, '&gt;')
      .replace(/"/g, '&quot;')
      .replace(/'/g, '&#039;');
  }

  function showToast(message, type = 'info') {
    const container = document.getElementById('dw-toast-container');
    if (!container) return;
    const styles = {
      success: 'bg-emerald-50 text-emerald-900 border-emerald-200',
      error: 'bg-red-50 text-red-900 border-red-200',
      warning: 'bg-amber-50 text-amber-900 border-amber-200',
      info: 'bg-slate-900 text-white border-slate-700',
    };
    const el = document.createElement('div');
    el.className = `dw-toast ${styles[type] || styles.info}`;
    el.textContent = message;
    container.appendChild(el);
    setTimeout(() => {
      el.style.opacity = '0';
      el.style.transition = 'opacity 0.25s ease';
      setTimeout(() => el.remove(), 260);
    }, 3600);
  }

  async function apiFetch(url, options = {}) {
    const headers = Object.assign({ 'Content-Type': 'application/json' }, options.headers || {});
    const token = localStorage.getItem('dw_jwt_token');
    if (token && !headers.Authorization) {
      headers.Authorization = `Bearer ${token}`;
    }
    try {
      const resp = await fetch(url, Object.assign({}, options, { headers }));
      let data = {};
      try {
        data = await resp.json();
      } catch (_) {
        data = {};
      }
      if (resp.status === 401 && !url.includes('/api/auth/login')) {
        window.location.href = '/login';
      }
      return { ok: resp.ok, status: resp.status, data };
    } catch (err) {
      return { ok: false, status: 0, data: { error: err.message || 'Network connection error' } };
    }
  }

  function riskBadgeHtml(risk) {
    const label = escapeHtml(term(risk));
    if (risk === 'Critical') {
      return `<span class="inline-flex items-center gap-1.5 px-2.5 py-0.5 text-xs font-semibold rounded-full bg-red-100 text-red-800 border border-red-200"><span class="w-1.5 h-1.5 rounded-full bg-red-600"></span>${label}</span>`;
    }
    if (risk === 'High') {
      return `<span class="inline-flex items-center gap-1.5 px-2.5 py-0.5 text-xs font-semibold rounded-full bg-orange-100 text-orange-800 border border-orange-200"><span class="w-1.5 h-1.5 rounded-full bg-orange-600"></span>${label}</span>`;
    }
    if (risk === 'Medium') {
      return `<span class="inline-flex items-center gap-1.5 px-2.5 py-0.5 text-xs font-semibold rounded-full bg-amber-100 text-amber-800 border border-amber-200"><span class="w-1.5 h-1.5 rounded-full bg-amber-500"></span>${label}</span>`;
    }
    return `<span class="inline-flex items-center gap-1.5 px-2.5 py-0.5 text-xs font-semibold rounded-full bg-emerald-100 text-emerald-800 border border-emerald-200"><span class="w-1.5 h-1.5 rounded-full bg-emerald-600"></span>${label}</span>`;
  }

  function caseStatusBadgeHtml(status) {
    const map = {
      Pending: 'bg-slate-100 text-slate-700 border-slate-300',
      'In Review': 'bg-blue-100 text-blue-800 border-blue-200',
      Monitoring: 'bg-amber-100 text-amber-800 border-amber-200',
      Escalated: 'bg-purple-100 text-purple-800 border-purple-200',
      Closed: 'bg-emerald-100 text-emerald-800 border-emerald-200',
      Dismissed: 'bg-slate-100 text-slate-500 border-slate-200',
    };
    const cls = map[status] || map.Pending;
    return `<span class="inline-flex items-center px-2.5 py-0.5 text-xs font-semibold rounded-full border ${cls}">${escapeHtml(term(status))}</span>`;
  }

  function classificationBadgeHtml(clsKey) {
    const styles = {
      anomaly_alert: 'bg-amber-50 text-amber-800 border-amber-200',
      suspected_risk: 'bg-orange-50 text-orange-800 border-orange-200',
      confirmed_exposure: 'bg-red-100 text-red-800 border-red-300',
      false_positive: 'bg-slate-100 text-slate-600 border-slate-200',
    };
    const c = styles[clsKey] || styles.anomaly_alert;
    return `<span class="inline-flex items-center px-2.5 py-0.5 text-xs font-semibold rounded-md border ${c}">${escapeHtml(term(clsKey))}</span>`;
  }

  function logTypeBadgeHtml(logType) {
    const map = {
      Logon: 'bg-indigo-50 text-indigo-700 border-indigo-200',
      File: 'bg-sky-50 text-sky-700 border-sky-200',
      'File Access': 'bg-sky-50 text-sky-700 border-sky-200',
      'File Copy': 'bg-blue-50 text-blue-800 border-blue-200',
      Device: 'bg-orange-50 text-orange-700 border-orange-200',
      'Device Connect': 'bg-orange-50 text-orange-700 border-orange-200',
      Email: 'bg-violet-50 text-violet-700 border-violet-200',
      'Email Activity': 'bg-violet-50 text-violet-700 border-violet-200',
    };
    const cls = map[logType] || 'bg-slate-50 text-slate-700 border-slate-200';
    return `<span class="inline-flex items-center px-2 py-0.5 text-xs font-medium rounded border ${cls}">${escapeHtml(term(logType))}</span>`;
  }

  function platformBadgeHtml(platform) {
    if (platform === 'Mobile') {
      return '<span class="inline-flex items-center gap-1 px-2.5 py-0.5 text-xs font-semibold rounded-full bg-purple-100 text-purple-800 border border-purple-200">Mobile</span>';
    }
    return '<span class="inline-flex items-center gap-1 px-2.5 py-0.5 text-xs font-semibold rounded-full bg-blue-100 text-blue-800 border border-blue-200">Web</span>';
  }

  function loadingRowHtml(colspan = 6) {
    return `<tr><td colspan="${colspan}" class="py-10 text-center text-xs text-slate-400"><span class="inline-block w-4 h-4 border-2 border-blue-600 border-t-transparent rounded-full animate-spin mr-2 align-middle"></span>${escapeHtml(t('common.loading'))}</td></tr>`;
  }

  function emptyRowHtml(colspan = 6, customMsg = '') {
    return `<tr><td colspan="${colspan}" class="py-10 text-center text-xs text-slate-500">${escapeHtml(customMsg || t('common.empty'))}</td></tr>`;
  }

  function errorRowHtml(colspan = 6, errMsg = '', retryFn = '') {
    const btn = retryFn ? `<button type="button" onclick="${retryFn}" class="ml-2 px-2.5 py-1 rounded bg-red-600 text-white font-semibold">Retry</button>` : '';
    return `<tr><td colspan="${colspan}" class="py-8 text-center text-xs text-red-600">${escapeHtml(errMsg || 'Error loading data.')}${btn}</td></tr>`;
  }

  function openConfirmModal({ title, message, requireNote = false, defaultNote = '', onConfirm }) {
    const backdrop = document.getElementById('dw-confirm-modal');
    if (!backdrop) return;
    document.getElementById('dw-modal-title').textContent = title || t('common.confirm');
    document.getElementById('dw-modal-msg').textContent = message || '';
    const noteWrap = document.getElementById('dw-modal-note-wrap');
    const noteInput = document.getElementById('dw-modal-note');
    const noteErr = document.getElementById('dw-modal-err');
    modalRequireNote = requireNote;
    modalCallback = onConfirm;
    noteErr.classList.add('hidden');
    if (requireNote) {
      noteWrap.classList.remove('hidden');
      noteInput.value = defaultNote;
    } else {
      noteWrap.classList.add('hidden');
      noteInput.value = '';
    }
    backdrop.classList.add('open');
  }

  function closeConfirmModal() {
    const backdrop = document.getElementById('dw-confirm-modal');
    if (backdrop) backdrop.classList.remove('open');
    modalCallback = null;
  }

  async function submitConfirmModal() {
    const noteInput = document.getElementById('dw-modal-note');
    const noteErr = document.getElementById('dw-modal-err');
    const note = noteInput ? noteInput.value.trim() : '';
    if (modalRequireNote && !note) {
      noteErr.textContent = currentLang === 'vi'
        ? 'Vui lòng nhập ghi chú lý do bắt buộc trước khi xác nhận.'
        : 'Decision note / Reason is mandatory before confirming.';
      noteErr.classList.remove('hidden');
      noteInput.focus();
      return;
    }
    const cb = modalCallback;
    closeConfirmModal();
    if (typeof cb === 'function') {
      await cb(note);
    }
  }

  function updateHeaderState(state) {
    if (!state) return;
    const runEl = document.getElementById('hdr-run-id');
    const modEl = document.getElementById('hdr-model-version');
    const scenEl = document.getElementById('hdr-scenario-select');
    if (runEl && state.current_run_id) runEl.textContent = state.current_run_id;
    if (modEl && state.model_version) modEl.textContent = state.model_version;
    if (scenEl && state.active_scenario) scenEl.value = state.active_scenario;
  }

  async function loadNotifications() {
    const badge = document.getElementById('hdr-notif-badge');
    const list = document.getElementById('hdr-notif-list');
    if (!badge || !list) return;
    const res = await apiFetch('/api/notifications');
    if (!res.ok) return;
    const count = res.data.unread_count || 0;
    badge.textContent = count;
    badge.classList.toggle('hidden', count === 0);
    const items = res.data.notifications || [];
    if (!items.length) {
      list.innerHTML = `<p class="p-4 text-xs text-slate-400 text-center">${escapeHtml(t('common.empty'))}</p>`;
      return;
    }
    list.innerHTML = items.map((n) => `
      <a href="${escapeHtml(n.url)}" class="block px-4 py-2.5 hover:bg-slate-50 border-b border-slate-100 transition">
        <div class="flex items-center justify-between gap-2">
          <span class="font-mono text-xs font-bold text-slate-900">${escapeHtml(n.event_id)} &bull; ${escapeHtml(n.user_id)}</span>
          ${riskBadgeHtml(n.risk_tier_4)}
        </div>
        <div class="flex items-center justify-between mt-1 text-[11px] text-slate-500">
          <span>${escapeHtml(term(n.pattern_label))}</span>
          <span class="font-mono">${escapeHtml(n.occurred_at)}</span>
        </div>
      </a>
    `).join('');
  }

  function handleGlobalSearch(e) {
    e.preventDefault();
    const q = (document.getElementById('hdr-global-search')?.value || '').trim();
    if (!q) return;
    if (/^EV-\d+/i.test(q)) {
      window.location.href = `/cases?event_id=${encodeURIComponent(q.toUpperCase())}`;
    } else if (/^(U-\d+|USR-)/i.test(q)) {
      window.location.href = `/timeline/${encodeURIComponent(q.toUpperCase())}`;
    } else {
      window.location.href = `/logs?q=${encodeURIComponent(q)}`;
    }
  }

  async function runGlobalReplay() {
    const btn = document.getElementById('hdr-start-btn');
    const scenEl = document.getElementById('hdr-scenario-select');
    const scenario = scenEl ? scenEl.value : undefined;
    if (btn) btn.disabled = true;
    const res = await apiFetch('/api/replay/start', {
      method: 'POST',
      body: JSON.stringify({ scenario }),
    });
    if (btn) btn.disabled = false;
    if (!res.ok) {
      showToast(res.data.error || 'Failed to execute Live Replay.', 'error');
      return;
    }
    updateHeaderState(res.data.state);
    loadNotifications();
    showToast(res.data.message || 'Live Replay completed.', 'success');
    if (typeof window.onDataWatchStateChanged === 'function') {
      window.onDataWatchStateChanged(res.data.state);
    }
  }

  async function runGlobalReset() {
    const btn = document.getElementById('hdr-reset-btn');
    const scenEl = document.getElementById('hdr-scenario-select');
    const scenario = scenEl ? scenEl.value : 'scenario_b1';
    if (btn) btn.disabled = true;
    const res = await apiFetch('/api/replay/reset', {
      method: 'POST',
      body: JSON.stringify({ scenario }),
    });
    if (btn) btn.disabled = false;
    if (!res.ok) {
      showToast(res.data.error || 'Failed to reset demo sandbox.', 'error');
      return;
    }
    updateHeaderState(res.data.state);
    loadNotifications();
    showToast(res.data.message || 'Demo sandbox reset.', 'success');
    if (typeof window.onDataWatchStateChanged === 'function') {
      window.onDataWatchStateChanged(res.data.state);
    }
  }

  document.addEventListener('DOMContentLoaded', () => {
    applyTranslations();
    loadNotifications();
  });

  return {
    getLang,
    setLang,
    toggleLang,
    t,
    term,
    applyTranslations,
    escapeHtml,
    showToast,
    apiFetch,
    riskBadgeHtml,
    caseStatusBadgeHtml,
    classificationBadgeHtml,
    logTypeBadgeHtml,
    platformBadgeHtml,
    loadingRowHtml,
    emptyRowHtml,
    errorRowHtml,
    openConfirmModal,
    closeConfirmModal,
    submitConfirmModal,
    updateHeaderState,
    loadNotifications,
    handleGlobalSearch,
    runGlobalReplay,
    runGlobalReset,
  };
})();
