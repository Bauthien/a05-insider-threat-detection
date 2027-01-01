/* DataWatch Shared Frontend Engine */
window.DataWatch = (() => {
  let currentLang = localStorage.getItem('dw_lang') || 'en';
  let currentTheme = localStorage.getItem('dw_theme') === 'dark' ? 'dark' : 'light';
  let modalCallback = null;
  let modalRequireNote = false;
  let threshold = 70;
  let activeScenario = null;
  let modalCancel = null;
  const RISK_ACTIONS = { High: 'Review', Medium: 'Check', Low: 'Monitor' };

  function getTheme() {
    return currentTheme;
  }

  function applyTheme() {
    const isDark = currentTheme === 'dark';
    document.documentElement.classList.toggle('dw-dark', isDark);
    document.querySelectorAll('.dw-theme-light').forEach((el) => {
      el.classList.toggle('active', !isDark);
    });
    document.querySelectorAll('.dw-theme-dark').forEach((el) => {
      el.classList.toggle('active', isDark);
    });
  }

  let themeSwitchTimer = null;
  let langSwitchTimer = null;
  const prefersReducedMotion = () => window.matchMedia && window.matchMedia('(prefers-reduced-motion: reduce)').matches;

  function setTheme(theme, ev = null) {
    const next = theme === 'dark' ? 'dark' : 'light';
    if (next === currentTheme) return;
    currentTheme = next;
    localStorage.setItem('dw_theme', currentTheme);

    if (document.startViewTransition && !prefersReducedMotion()) {
      const btn = (ev && ev.currentTarget) || document.querySelector('.dw-theme-toggle');
      const rect = btn ? btn.getBoundingClientRect() : null;
      const x = rect ? rect.left + rect.width / 2 : window.innerWidth - 160;
      const y = rect ? rect.top + rect.height / 2 : 32;
      const endRadius = Math.hypot(
        Math.max(x, window.innerWidth - x),
        Math.max(y, window.innerHeight - y)
      );
      document.documentElement.classList.add('dw-vt-theme');
      const vt = document.startViewTransition(() => {
        applyTheme();
      });
      vt.ready.then(() => {
        document.documentElement.animate(
          { clipPath: [`circle(0px at ${x}px ${y}px)`, `circle(${endRadius}px at ${x}px ${y}px)`] },
          {
            duration: 460,
            easing: 'cubic-bezier(0.22, 1, 0.36, 1)',
            pseudoElement: '::view-transition-new(root)',
          }
        );
      }).catch(() => {});
      vt.finished.finally(() => {
        document.documentElement.classList.remove('dw-vt-theme');
      });
      return;
    }

    document.documentElement.classList.add('dw-theme-switching');
    applyTheme();
    clearTimeout(themeSwitchTimer);
    themeSwitchTimer = setTimeout(() => {
      document.documentElement.classList.remove('dw-theme-switching');
    }, 360);
  }

  function toggleTheme(ev = null) {
    setTheme(currentTheme === 'dark' ? 'light' : 'dark', ev);
  }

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

  // Plain English text in the templates is translated by exact match against DW_PHRASES_VI,
  // so pages need no per-element key. Originals are kept to switch back to English.
  const originalText = new WeakMap();
  const originalAttrs = new WeakMap();

  function phrase(text) {
    if (text === null || text === undefined) return '';
    const s = String(text);
    if (currentLang !== 'vi') return s;
    const dict = window.DW_PHRASES_VI || {};
    if (dict[s]) return dict[s];

    // Routine log summaries: "Summary text (Department)"
    const parenMatch = s.match(/^(.+?)\s*\(([^()]+)\)$/);
    if (parenMatch) {
      const left = parenMatch[1].trim();
      const right = parenMatch[2].trim();
      if (right === 'Anonymized') return `${dict[left] || left} (Ẩn danh)`;
      if (dict[left] || dict[right]) {
        return `${dict[left] || left} (${dict[right] || right})`;
      }
    }

    // Account selector options: "U-015 — Finance"
    const dashMatch = s.match(/^([A-Z]+-\w+)\s*—\s*(.+)$/);
    if (dashMatch && dict[dashMatch[2].trim()]) {
      return `${dashMatch[1]} — ${dict[dashMatch[2].trim()]}`;
    }

    // Dynamic backend toast & audit strings
    let m;
    if ((m = s.match(/^Live Replay completed under (.+?)\.?$/))) {
      return `Đã chạy phân tích xong dưới phiên ${m[1]}.`;
    }
    if ((m = s.match(/^Demo sandbox reset cleanly \((.+?)\)\.?$/))) {
      return `Đã đặt lại dữ liệu demo thành công (${m[1]}).`;
    }
    if ((m = s.match(/^Case (EV-\d+) updated to (.+?) and recorded in immutable Audit Trail \((.+?)\)\.?$/))) {
      return `Hồ sơ ${m[1]} đã chuyển sang "${term(m[2])}" và ghi bất biến vào Nhật ký kiểm toán (${m[3]}).`;
    }
    if ((m = s.match(/^Assigned (EV-\d+) to (@.+?)\.?$/))) {
      return `Đã phân công ${m[1]} cho ${m[2]}.`;
    }
    if ((m = s.match(/^Activated (.+?) \((.+?)\) under (.+?)\.?$/))) {
      return `Đã kích hoạt mô hình ${m[1]} (${m[2]}) dưới phiên ${m[3]}.`;
    }
    if ((m = s.match(/^Loaded (.+?) \(seed=(\d+), (.+?)\)\.?$/))) {
      return `Đã nạp ${dict[m[1]] || m[1]} (seed=${m[2]}, ${m[3]}).`;
    }
    if ((m = s.match(/^Updated portal account "(.+?)": (.+)\.?$/))) {
      return `Đã cập nhật tài khoản "${m[1]}": ${m[2]}.`;
    }
    if ((m = s.match(/^Created portal user "(.+?)" with role (.+?)\.?$/))) {
      return `Đã tạo tài khoản "${m[1]}" với vai trò ${term(m[2])}.`;
    }
    if ((m = s.match(/^What-if policy updated: Threshold (\d+) -> (\d+), Window (\d+)d -> (\d+)d \(no model retraining\)\.?$/))) {
      return `Cập nhật chính sách What-if: Ngưỡng ${m[1]} → ${m[2]}, Cửa sổ ${m[3]} ngày → ${m[4]} ngày (không cần huấn luyện lại mô hình).`;
    }
    if ((m = s.match(/^Executed Live Replay \((.+?)\) with window=(\d+)d, threshold=(\d+), seed=(\d+)\.?$/))) {
      return `Đã chạy phân tích kịch bản (${dict[m[1]] || m[1]}) với cửa sổ=${m[2]} ngày, ngưỡng=${m[3]}, seed=${m[4]}.`;
    }
    if ((m = s.match(/^Admin reset sandbox to (.+?) \(seed=(\d+), threshold=(\d+), window=(\d+)d\)\.?$/))) {
      return `Quản trị viên đã đặt lại dữ liệu về ${dict[m[1]] || m[1]} (seed=${m[2]}, ngưỡng=${m[3]}, cửa sổ=${m[4]} ngày).`;
    }
    if ((m = s.match(/^Assigned alert (EV-\d+) to (@.+?) for context verification\.?$/))) {
      return `Đã phân công cảnh báo ${m[1]} cho ${m[2]} để xác minh ngữ cảnh.`;
    }
    if ((m = s.match(/^Switched active scoring model from (.+?) to (.+?) \((.+?)\) across Web and Mobile\.?$/))) {
      return `Đã chuyển mô hình chấm điểm từ ${m[1]} sang ${m[2]} (${m[3]}) đồng bộ trên Web và Mobile.`;
    }
    if ((m = s.match(/^Loaded (.+?) with deterministic seed=(\d+); Admin raw log separation=(True|False)\.?$/))) {
      return `Đã nạp ${dict[m[1]] || m[1]} với seed=${m[2]}; Chặn Quản trị viên xem log thô=${m[3] === 'True' ? 'Bật' : 'Tắt'}.`;
    }
    return s;
  }

  function translateNode(node) {
    let saved = originalText.get(node);
    if (!saved || node.data !== saved.shown) saved = { source: node.data, shown: node.data };
    const key = saved.source.trim().replace(/\s+/g, ' ');
    if (!key) return;
    const translated = phrase(key);
    const next = translated === key ? saved.source : saved.source.replace(saved.source.trim(), () => translated);
    originalText.set(node, { source: saved.source, shown: next });
    if (node.data !== next) node.data = next;
  }

  function translateAttrs(el) {
    if (el.hasAttribute('data-i18n-placeholder')) return;
    const saved = originalAttrs.get(el) || {};
    ['placeholder', 'title'].forEach((name) => {
      if (!el.hasAttribute(name)) return;
      if (saved[name] === undefined) saved[name] = el.getAttribute(name);
      el.setAttribute(name, phrase(saved[name]));
    });
    originalAttrs.set(el, saved);
  }

  function translatePhrases(root) {
    if (root.nodeType === Node.TEXT_NODE) {
      const parent = root.parentElement;
      if (parent && !parent.closest('script, style, textarea, [data-i18n]')) translateNode(root);
      return;
    }
    if (root.nodeType !== Node.ELEMENT_NODE) return;
    const walker = document.createTreeWalker(root, NodeFilter.SHOW_TEXT);
    while (walker.nextNode()) translatePhrases(walker.currentNode);
    if (root.matches('input[placeholder], textarea[placeholder], [title]')) translateAttrs(root);
    root.querySelectorAll('input[placeholder], textarea[placeholder], [title]').forEach(translateAttrs);
  }

  function applyTranslations() {
    document.documentElement.lang = currentLang;
    document.querySelectorAll('[data-i18n]').forEach((el) => {
      const k = el.getAttribute('data-i18n');
      const translated = t(k, el.textContent);
      if (translated) el.textContent = translated;
    });
    const headingEl = document.querySelector('header h1[data-i18n]');
    if (headingEl && headingEl.textContent) {
      document.title = `${headingEl.textContent.trim()} — DataWatch`;
    }
    translatePhrases(document.body);
    document.querySelectorAll('[data-i18n-placeholder]').forEach((el) => {
      const k = el.getAttribute('data-i18n-placeholder');
      el.setAttribute('placeholder', t(k, el.getAttribute('placeholder') || ''));
    });
    updateClockAndFlags();
    renderRiskRanges();
    setLive();
  }

  function setLang(lang) {
    const next = lang === 'en' ? 'en' : 'vi';
    if (next === currentLang) return;
    currentLang = next;
    localStorage.setItem('dw_lang', currentLang);

    const runUpdate = () => {
      applyTranslations();
      if (typeof window.onLanguageChanged === 'function') {
        window.onLanguageChanged(currentLang);
      }
    };

    if (document.startViewTransition && !prefersReducedMotion()) {
      document.documentElement.classList.add('dw-vt-lang');
      const vt = document.startViewTransition(runUpdate);
      vt.finished.finally(() => {
        document.documentElement.classList.remove('dw-vt-lang');
        loadNotifications();
      });
      return;
    }

    document.documentElement.classList.add('dw-lang-fallback');
    runUpdate();
    loadNotifications();
    clearTimeout(langSwitchTimer);
    langSwitchTimer = setTimeout(() => {
      document.documentElement.classList.remove('dw-lang-fallback');
    }, 260);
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
      let resp = await fetch(url, Object.assign({}, options, { headers }));
      if (resp.status === 401 && token) {
        // The token expires before the session does. Drop it and let the session cookie authenticate,
        // otherwise /login and /overview would redirect to each other forever.
        localStorage.removeItem('dw_jwt_token');
        delete headers.Authorization;
        resp = await fetch(url, Object.assign({}, options, { headers }));
      }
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

  // Same wording and colours as the mobile app: "High / Review", "Medium / Check", "Low / Monitor".
  function riskLabel(risk) {
    return RISK_ACTIONS[risk] ? `${term(risk)} / ${term(RISK_ACTIONS[risk])}` : term(risk);
  }

  function riskBadgeHtml(risk, withAction = true) {
    const styles = {
      High: ['bg-red-100 text-red-800 border-red-200', 'bg-red-600'],
      Medium: ['bg-amber-100 text-amber-800 border-amber-200', 'bg-amber-500'],
      Low: ['bg-emerald-100 text-emerald-800 border-emerald-200', 'bg-emerald-600'],
    };
    const [cls, dot] = styles[risk] || styles.Low;
    return `<span class="inline-flex items-center gap-1.5 px-2.5 py-0.5 text-xs font-semibold rounded-full border whitespace-nowrap ${cls}"><span class="w-1.5 h-1.5 rounded-full ${dot}"></span>${escapeHtml(withAction ? riskLabel(risk) : term(risk))}</span>`;
  }

  // Mirrors classify_risk() in services.py; pass a threshold to preview an unsaved one.
  function riskBands(t = threshold) {
    return { high: t, medium: Math.max(30, t - 20) };
  }

  function riskOf(score, t = threshold) {
    const bands = riskBands(t);
    return score >= bands.high ? 'High' : score >= bands.medium ? 'Medium' : 'Low';
  }

  function riskTextClass(risk) {
    return { High: 'text-[#DC2626]', Medium: 'text-[#B45309]' }[risk] || 'text-[#15803D]';
  }

  function riskBarClass(risk) {
    return { High: 'bg-[#DC2626]', Medium: 'bg-[#F59E0B]' }[risk] || 'bg-[#16A34A]';
  }

  // Half-circle score dial with a tick at the alert threshold, as on the mobile Case Review screen.
  function gaugeHtml(score, risk, t = threshold) {
    const color = { High: '#DC2626', Medium: '#F59E0B' }[risk] || '#16A34A';
    const angle = Math.PI * (1 - t / 100);
    const at = (r) => [100 + r * Math.cos(angle), 100 - r * Math.sin(angle)].map((n) => n.toFixed(1));
    const [x1, y1] = at(66);
    const [x2, y2] = at(92);
    const [tx, ty] = at(103);
    const label = `${phrase('Alert threshold')} ${t}`;
    return `<svg viewBox="0 0 200 116" class="w-full max-w-[230px] mx-auto block" role="img" aria-label="${escapeHtml(`${score}/100, ${riskLabel(risk)}, ${label}`)}">
      <path d="M20 100 A80 80 0 0 1 180 100" fill="none" stroke="#E2E8F0" stroke-width="16" />
      <path class="dw-gauge-value" d="M20 100 A80 80 0 0 1 180 100" fill="none" stroke="${color}" stroke-width="16" pathLength="100" stroke-dasharray="${score} 100" />
      <line x1="${x1}" y1="${y1}" x2="${x2}" y2="${y2}" stroke="#172B4D" stroke-width="3" stroke-linecap="round"><title>${escapeHtml(label)}</title></line>
      <text x="${tx}" y="${ty}" text-anchor="middle" font-size="10" font-weight="700" fill="#475569">${t}</text>
      <text x="100" y="92" text-anchor="middle" font-size="42" font-weight="800" fill="#1E293B" data-score>${score}</text>
      <text x="100" y="110" text-anchor="middle" font-size="11" fill="#64748B">/ 100</text>
    </svg>`;
  }

  function scoreBarHtml(score, risk, t = threshold) {
    return `<span class="inline-flex items-center gap-2 whitespace-nowrap"><span class="w-6 text-right font-mono font-bold text-slate-900">${score}</span><span class="relative w-14 h-1.5 rounded-full bg-slate-200" title="${escapeHtml(phrase('Alert threshold'))} ${t}"><span class="absolute inset-y-0 left-0 rounded-full ${riskBarClass(risk)}" style="width:${score}%"></span><span class="absolute -top-0.5 w-0.5 h-2.5 bg-[#172B4D]" style="left:${t}%"></span></span></span>`;
  }

  let online = true;

  function setLive(state = online) {
    online = state;
    const el = document.getElementById('hdr-live');
    if (!el) return;
    el.dataset.state = online ? 'on' : 'off';
    el.querySelector('[data-live-text]').textContent = online
      ? `${currentLang === 'vi' ? 'Trực tuyến' : 'Live'} ${new Date().toLocaleTimeString('en-GB')}`
      : (currentLang === 'vi' ? 'Mất kết nối, đang thử lại' : 'Offline, retrying');
  }

  // Fills the band legend and level filters so their ranges always match the active threshold.
  function renderRiskRanges(t = threshold) {
    const bands = riskBands(t);
    const ranges = { High: `${bands.high}–100`, Medium: `${bands.medium}–${bands.high - 1}`, Low: `0–${bands.medium - 1}` };
    document.querySelectorAll('[data-risk-range]').forEach((el) => {
      const risk = el.dataset.riskRange;
      el.textContent = `${riskLabel(risk)} (${ranges[risk]})`;
    });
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
    return `<span class="inline-flex items-center whitespace-nowrap px-2.5 py-0.5 text-xs font-semibold rounded-full border ${cls}">${escapeHtml(term(status))}</span>`;
  }

  function classificationBadgeHtml(clsKey) {
    const styles = {
      anomaly_alert: 'bg-amber-50 text-amber-800 border-amber-200',
      suspected_risk: 'bg-orange-50 text-orange-800 border-orange-200',
      confirmed_exposure: 'bg-red-100 text-red-800 border-red-300',
      false_positive: 'bg-slate-100 text-slate-600 border-slate-200',
    };
    const c = styles[clsKey] || styles.anomaly_alert;
    return `<span class="inline-flex items-center whitespace-nowrap px-2.5 py-0.5 text-xs font-semibold rounded-md border ${c}">${escapeHtml(term(clsKey))}</span>`;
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
    return `<span class="inline-flex items-center whitespace-nowrap px-2 py-0.5 text-xs font-medium rounded border ${cls}">${escapeHtml(term(logType))}</span>`;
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
    const btn = retryFn ? `<button type="button" onclick="${retryFn}" class="ml-2 px-2.5 py-1 rounded bg-red-600 text-white font-semibold">${escapeHtml(phrase('Retry'))}</button>` : '';
    return `<tr><td colspan="${colspan}" class="py-8 text-center text-xs text-red-600">${escapeHtml(errMsg || phrase('Error loading data.'))}${btn}</td></tr>`;
  }

  function openConfirmModal({ title, message, requireNote = false, defaultNote = '', onConfirm, onCancel }) {
    const backdrop = document.getElementById('dw-confirm-modal');
    if (!backdrop) return;
    document.getElementById('dw-modal-title').textContent = title || t('common.confirm');
    document.getElementById('dw-modal-msg').textContent = message || '';
    const noteWrap = document.getElementById('dw-modal-note-wrap');
    const noteInput = document.getElementById('dw-modal-note');
    const noteErr = document.getElementById('dw-modal-err');
    modalRequireNote = requireNote;
    modalCallback = onConfirm;
    modalCancel = onCancel || null;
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
    const onCancel = modalCancel;
    modalCallback = null;
    modalCancel = null;
    if (onCancel) onCancel();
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
    modalCancel = null;
    closeConfirmModal();
    if (typeof cb === 'function') {
      await cb(note);
    }
  }

  function updateHeaderState(state) {
    if (!state) return;
    if (state.threshold) {
      threshold = state.threshold;
      renderRiskRanges();
    }
    const runEl = document.getElementById('hdr-run-id');
    const modEl = document.getElementById('hdr-model-version');
    const scenEl = document.getElementById('hdr-scenario-select');
    if (runEl && state.current_run_id) runEl.textContent = state.current_run_id;
    if (modEl && state.model_version) modEl.textContent = state.model_version;
    // Leave a scenario the user has picked but not started yet alone.
    if (state.active_scenario && state.active_scenario !== activeScenario) {
      activeScenario = state.active_scenario;
      if (scenEl) scenEl.value = activeScenario;
    }
  }

  // Polling keeps an open page in step with the mobile app and other browsers.
  let seen = null;

  function syncFromServer({ state, revision }) {
    if (!state) return;
    const settings = [state.current_run_id, state.active_scenario, state.active_model, state.threshold, state.window_days].join('|');
    const previous = seen;
    seen = { settings, revision };
    if (!previous) {
      threshold = state.threshold;
      renderRiskRanges();
      return;
    }
    if (previous.settings !== settings) {
      updateHeaderState(state);
      showToast(phrase('Settings changed on another screen. Data updated.'), 'info');
      if (typeof window.onDataWatchStateChanged === 'function') window.onDataWatchStateChanged(state);
    } else if (previous.revision !== revision) {
      const refresh = window.onDataWatchDataChanged || window.onDataWatchStateChanged;
      if (typeof refresh === 'function') refresh(state);
    }
  }

  // Call after this page changes the shared settings itself, so the next poll does not announce it.
  function markSynced() {
    seen = null;
    loadNotifications();
  }

  async function loadNotifications() {
    const badge = document.getElementById('hdr-notif-badge');
    const list = document.getElementById('hdr-notif-list');
    if (!badge || !list) return;
    const res = await apiFetch('/api/notifications');
    setLive(res.ok);
    if (!res.ok) return;
    syncFromServer(res.data);
    const count = res.data.unread_count || 0;
    badge.textContent = count;
    badge.classList.toggle('hidden', count === 0);
    const navBadge = document.getElementById('nav-alert-badge');
    if (navBadge) {
      navBadge.textContent = count;
      navBadge.classList.toggle('hidden', count === 0);
    }
    const items = res.data.notifications || [];
    if (!items.length) {
      list.innerHTML = `<p class="p-4 text-xs text-slate-400 text-center">${escapeHtml(t('common.empty'))}</p>`;
      return;
    }
    list.innerHTML = items.map((n) => `
      <a href="${escapeHtml(n.url)}" class="block px-4 py-2.5 hover:bg-slate-50 border-b border-slate-100 transition">
        <div class="flex items-center justify-between gap-2">
          <span class="font-mono text-xs font-bold text-slate-900">${escapeHtml(n.event_id)} &bull; ${escapeHtml(n.user_id)}</span>
          ${riskBadgeHtml(n.risk)}
        </div>
        <div class="flex items-center justify-between mt-1 text-[11px] text-slate-500">
          <span>${escapeHtml(term(n.pattern_label))}</span>
          <span class="font-mono">${escapeHtml(n.occurred_at)}</span>
        </div>
      </a>
    `).join('');
  }

  function toggleSidebar(open) {
    document.getElementById('dw-sidebar')?.classList.toggle('open', open);
    document.getElementById('dw-sidebar-backdrop')?.classList.toggle('open', open);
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

  function runGlobalReplay() {
    const scenEl = document.getElementById('hdr-scenario-select');
    if (!scenEl || !activeScenario || scenEl.value === activeScenario) {
      executeReplay();
      return;
    }
    openConfirmModal({
      title: phrase('Switch scenario?'),
      message: phrase('Switching scenario reloads every case for Web and Mobile. Current case decisions are cleared; the Audit Trail is kept.'),
      onConfirm: executeReplay,
      onCancel: () => { scenEl.value = activeScenario; },
    });
  }

  function runGlobalReset() {
    openConfirmModal({
      title: phrase('Reset the demo?'),
      message: phrase('This restores the original demo data for Web and Mobile. Current case decisions are cleared; the Audit Trail is kept.'),
      onConfirm: executeReset,
    });
  }

  async function executeReplay() {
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
      showToast(res.data.error || phrase('Failed to execute Live Replay.'), 'error');
      return;
    }
    updateHeaderState(res.data.state);
    markSynced();
    showToast(phrase(res.data.message || 'Live Replay completed.'), 'success');
    if (typeof window.onDataWatchStateChanged === 'function') {
      window.onDataWatchStateChanged(res.data.state);
    }
  }

  async function executeReset() {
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
    markSynced();
    showToast(phrase(res.data.message || 'Demo sandbox reset.'), 'success');
    if (typeof window.onDataWatchStateChanged === 'function') {
      window.onDataWatchStateChanged(res.data.state);
    }
  }

  document.addEventListener('DOMContentLoaded', () => {
    applyTheme();
    applyTranslations();
    const scenEl = document.getElementById('hdr-scenario-select');
    if (scenEl) activeScenario = scenEl.value;
    loadNotifications();
    setInterval(() => { if (!document.hidden) loadNotifications(); }, 5000);
    new MutationObserver((changes) => {
      if (currentLang !== 'vi') return;
      changes.forEach((c) => c.addedNodes.forEach(translatePhrases));
    }).observe(document.body, { childList: true, subtree: true });
    document.addEventListener('keydown', (e) => {
      if (e.key !== 'Escape') return;
      closeConfirmModal();
      toggleSidebar(false);
      document.getElementById('hdr-notif-dropdown')?.classList.add('hidden');
    });
    document.addEventListener('click', (e) => {
      if (!e.target.closest('#hdr-notif')) document.getElementById('hdr-notif-dropdown')?.classList.add('hidden');
    });
  });

  return {
    getTheme,
    setTheme,
    toggleTheme,
    getLang,
    setLang,
    toggleLang,
    t,
    term,
    applyTranslations,
    escapeHtml,
    showToast,
    apiFetch,
    phrase,
    riskLabel,
    riskBadgeHtml,
    riskOf,
    riskTextClass,
    riskBarClass,
    gaugeHtml,
    scoreBarHtml,
    renderRiskRanges,
    markSynced,
    toggleSidebar,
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
