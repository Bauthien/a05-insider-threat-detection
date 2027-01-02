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

    const busyVT = document.documentElement.classList.contains('dw-vt-theme')
      || document.documentElement.classList.contains('dw-vt-lang');

    if (document.startViewTransition && !prefersReducedMotion() && !busyVT) {
      document.documentElement.classList.add('dw-vt-lang');
      try {
        const vt = document.startViewTransition(runUpdate);
        vt.finished.finally(() => {
          document.documentElement.classList.remove('dw-vt-lang');
          loadNotifications();
        });
        return;
      } catch (_) {
        document.documentElement.classList.remove('dw-vt-lang');
      }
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
    const icons = {
      success: '<svg viewBox="0 0 24 24"><path d="m5 12.5 4.5 4.5 9.5-9.5"/></svg>',
      error: '<svg viewBox="0 0 24 24"><path d="M6 6l12 12M18 6L6 18"/></svg>',
      warning: '<svg viewBox="0 0 24 24"><path d="M12 8v5m0 4h.01"/></svg>',
      info: '<svg viewBox="0 0 24 24"><path d="M12 16v-4m0-4h.01"/></svg>',
    };
    const LIFE = 4200;
    const el = document.createElement('div');
    el.className = 'dw-toast';
    el.dataset.type = icons[type] ? type : 'info';
    el.setAttribute('role', 'status');
    el.innerHTML = `
      <span class="dw-toast-icon" aria-hidden="true">${icons[type] || icons.info}</span>
      <span class="flex-1 min-w-0 break-words">${escapeHtml(message)}</span>
      <button type="button" class="dw-toast-close" aria-label="Dismiss">
        <svg class="w-3 h-3" fill="none" stroke="currentColor" stroke-width="2.4" viewBox="0 0 24 24"><path stroke-linecap="round" d="M6 6l12 12M18 6L6 18"/></svg>
      </button>
      <span class="dw-toast-bar" aria-hidden="true"><i style="animation-duration:${LIFE}ms"></i></span>
    `;
    let remaining = LIFE;
    let startedAt = Date.now();
    let timerId = null;
    let dismissed = false;

    const dismiss = (dir = 0) => {
      if (dismissed) return;
      dismissed = true;
      clearTimeout(timerId);
      el.style.pointerEvents = 'none';
      if (!prefersReducedMotion() && el.animate) {
        const anim = dir
          ? el.animate(
              [{ transform: `translateX(${el._dx || 0}px)`, opacity: 1 }, { transform: `translateX(${dir * 320}px) rotate(${dir * 5}deg)`, opacity: 0 }],
              { duration: 220, easing: 'cubic-bezier(.2,.7,.3,1)', fill: 'forwards' }
            )
          : el.animate(
              [{ transform: 'translateY(0) scale(1)', opacity: 1 }, { transform: 'translateY(12px) scale(0.94)', opacity: 0 }],
              { duration: 220, easing: 'ease', fill: 'forwards' }
            );
        anim.onfinish = () => el.remove();
      } else {
        el.remove();
      }
    };

    const startTimer = () => {
      clearTimeout(timerId);
      startedAt = Date.now();
      timerId = setTimeout(() => dismiss(0), remaining);
    };

    el.querySelector('.dw-toast-close').addEventListener('click', () => dismiss(0));
    container.addEventListener('mouseenter', () => {
      clearTimeout(timerId);
      remaining = Math.max(400, remaining - (Date.now() - startedAt));
    });
    container.addEventListener('mouseleave', () => {
      if (!dismissed) startTimer();
    });

    // Lucian #435 horizontal swipe-to-dismiss
    let dragging = false;
    let x0 = 0;
    el.addEventListener('pointerdown', (e) => {
      if (e.button !== 0 || e.target.closest('button')) return;
      dragging = true;
      x0 = e.clientX;
      el._dx = 0;
      el.classList.add('is-dragging');
      try { el.setPointerCapture(e.pointerId); } catch (_) {}
    });
    el.addEventListener('pointermove', (e) => {
      if (!dragging) return;
      el._dx = e.clientX - x0;
      el.style.transform = `translateX(${el._dx}px)`;
      el.style.opacity = String(Math.max(0.35, 1 - Math.abs(el._dx) / 260));
    });
    const endSwipe = () => {
      if (!dragging) return;
      dragging = false;
      el.classList.remove('is-dragging');
      if (Math.abs(el._dx || 0) > 85) {
        dismiss(el._dx > 0 ? 1 : -1);
      } else {
        el.style.transform = '';
        el.style.opacity = '';
        el._dx = 0;
      }
    };
    el.addEventListener('pointerup', endSwipe);
    el.addEventListener('pointercancel', endSwipe);

    // Keep max 4 visible toasts cleanly
    while (container.children.length >= 4) {
      container.firstElementChild?.remove();
    }
    container.appendChild(el);
    startTimer();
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
    const widths = ['68%', '82%', '54%', '74%', '60%', '48%', '70%', '52%'];
    const rows = [0, 1, 2, 3].map(() => {
      const cells = Array.from({ length: colspan }, (_, idx) => {
        const w = widths[(idx * 3 + 1) % widths.length];
        return `<td class="py-3.5 px-3"><span class="dw-skel h-3.5" style="width:${w}"></span></td>`;
      }).join('');
      return `<tr aria-hidden="true">${cells}</tr>`;
    }).join('');
    return `${rows}<tr class="sr-only"><td colspan="${colspan}">${escapeHtml(t('common.loading'))}</td></tr>`;
  }

  function emptyRowHtml(colspan = 6, customMsg = '') {
    return `<tr><td colspan="${colspan}" class="py-12 text-center">
      <div class="inline-flex flex-col items-center gap-2 max-w-xs mx-auto">
        <span class="w-11 h-11 rounded-2xl bg-[#F4F7FB] border border-[#E6ECF5] text-slate-400 flex items-center justify-center">
          <svg class="w-5 h-5" fill="none" stroke="currentColor" stroke-width="1.8" viewBox="0 0 24 24"><path stroke-linecap="round" stroke-linejoin="round" d="M20 13V6a2 2 0 00-2-2H6a2 2 0 00-2 2v7m16 0v5a2 2 0 01-2 2H6a2 2 0 01-2-2v-5m16 0h-3.586a1 1 0 00-.707.293l-1.414 1.414a1 1 0 01-.707.293h-3.172a1 1 0 01-.707-.293L8.293 13.293A1 1 0 007.586 13H4"/></svg>
        </span>
        <p class="text-xs font-semibold text-slate-500">${escapeHtml(customMsg || t('common.empty'))}</p>
      </div>
    </td></tr>`;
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

  let lastNotifCount = null;

  async function loadNotifications() {
    const badge = document.getElementById('hdr-notif-badge');
    const list = document.getElementById('hdr-notif-list');
    if (!badge || !list) return;
    const res = await apiFetch('/api/notifications');
    setLive(res.ok);
    if (!res.ok) return;
    syncFromServer(res.data);
    const count = res.data.unread_count || 0;
    const increased = lastNotifCount !== null && count > lastNotifCount;
    lastNotifCount = count;
    badge.textContent = count;
    badge.classList.toggle('hidden', count === 0);
    if (increased && !prefersReducedMotion()) {
      const bellSvg = document.querySelector('#hdr-notif button svg');
      if (bellSvg) {
        bellSvg.classList.remove('dw-bell-shake');
        void bellSvg.offsetWidth;
        bellSvg.classList.add('dw-bell-shake');
      }
      badge.classList.remove('dw-badge-pop');
      void badge.offsetWidth;
      badge.classList.add('dw-badge-pop');
    }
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

  // Lucian #417 Collapsible Sidebar Rail
  function toggleSidebarRail() {
    const collapsed = document.documentElement.classList.toggle('dw-sidebar-rail');
    localStorage.setItem('dw_sidebar_rail', collapsed ? '1' : '0');
  }

  // Lucian #008 One-Click Copy with SVG Check Morph
  async function copyText(text, btnEl = null) {
    if (!text) return;
    try {
      await navigator.clipboard.writeText(text);
    } catch (_) {
      const ta = document.createElement('textarea');
      ta.value = text;
      ta.style.position = 'fixed';
      ta.style.opacity = '0';
      document.body.appendChild(ta);
      ta.select();
      try { document.execCommand('copy'); } catch (__) {}
      ta.remove();
    }
    if (btnEl) {
      if (!btnEl._origHtml) btnEl._origHtml = btnEl.innerHTML;
      btnEl.classList.add('copied');
      btnEl.innerHTML = '<svg class="w-3.5 h-3.5" fill="none" stroke="currentColor" stroke-width="2.6" viewBox="0 0 24 24"><path stroke-linecap="round" stroke-linejoin="round" d="M5 13l4 4L19 7"/></svg>';
      clearTimeout(btnEl._copyTimer);
      btnEl._copyTimer = setTimeout(() => {
        btnEl.classList.remove('copied');
        btnEl.innerHTML = btnEl._origHtml;
      }, 1400);
    }
    showToast(currentLang === 'vi' ? `Đã sao chép: ${text}` : `Copied: ${text}`, 'success');
  }

  // Lucian #098 Smooth Numeric Roll / Count-Up Helper
  function animateNumber(el, targetValue, duration = 420) {
    if (!el) return;
    const target = Number(targetValue);
    if (!Number.isFinite(target)) {
      el.textContent = String(targetValue ?? '');
      return;
    }
    if (prefersReducedMotion()) {
      el.textContent = target.toLocaleString('en-US');
      return;
    }
    const prev = Number(String(el.dataset.numVal ?? el.textContent).replace(/[^\d.-]/g, ''));
    const start = Number.isFinite(prev) ? prev : 0;
    el.dataset.numVal = String(target);
    if (start === target) {
      el.textContent = target.toLocaleString('en-US');
      return;
    }
    if (el._numRaf) cancelAnimationFrame(el._numRaf);
    const t0 = performance.now();
    const tick = (now) => {
      const p = Math.min(1, (now - t0) / duration);
      const eased = 1 - Math.pow(1 - p, 3);
      const val = Math.round(start + (target - start) * eased);
      el.textContent = val.toLocaleString('en-US');
      if (p < 1) el._numRaf = requestAnimationFrame(tick);
      else el.textContent = target.toLocaleString('en-US');
    };
    el._numRaf = requestAnimationFrame(tick);
  }

  // Lucian #046/#429/#471 Command Palette Engine
  let cmdActiveIdx = 0;
  let cmdFiltered = [];

  function getCommandItems() {
    const vi = currentLang === 'vi';
    const navItems = [
      { id: 'overview', label: vi ? 'Tổng quan giám sát (Overview)' : 'Overview Dashboard', sub: '/overview', type: 'nav', url: '/overview' },
      { id: 'logs', label: vi ? 'Giám sát hoạt động (Activity Logs)' : 'Activity Monitoring Logs', sub: '/logs', type: 'nav', url: '/logs' },
      { id: 'anomalies', label: vi ? 'Phát hiện bất thường (Anomalies)' : 'Anomaly Detection', sub: '/anomalies', type: 'nav', url: '/anomalies' },
      { id: 'risk', label: vi ? 'Phân tích rủi ro (Risk Analysis)' : 'Risk Analysis', sub: '/risk-analysis', type: 'nav', url: '/risk-analysis' },
      { id: 'alerts', label: vi ? 'Cảnh báo bảo mật (Security Alerts)' : 'Security Alerts', sub: '/alerts', type: 'nav', url: '/alerts' },
      { id: 'cases', label: vi ? 'Điều tra sự cố (Cases & Investigation)' : 'Incident Investigation', sub: '/cases', type: 'nav', url: '/cases' },
      { id: 'users', label: vi ? 'Quản lý người dùng giám sát' : 'Monitored User Management', sub: '/monitored-users', type: 'nav', url: '/monitored-users' },
      { id: 'reports', label: vi ? 'Báo cáo & Xuất dữ liệu' : 'Reports & Export', sub: '/reports', type: 'nav', url: '/reports' },
      { id: 'audit', label: vi ? 'Nhật ký kiểm toán (Audit Trail)' : 'Immutable Audit Trail', sub: '/audit', type: 'nav', url: '/audit' },
      { id: 'profile', label: vi ? 'Hồ sơ cá nhân & JWT Token' : 'My Profile & Session', sub: '/profile', type: 'nav', url: '/profile' },
    ];
    if (document.querySelector('a[href="/admin-panel"]')) {
      navItems.push({ id: 'admin', label: vi ? 'Cài đặt hệ thống & Model Lab' : 'System Settings & Model Lab', sub: '/admin-panel', type: 'nav', url: '/admin-panel' });
    }
    const actionItems = [
      { id: 'act-theme', label: vi ? 'Chuyển chế độ Sáng / Tối' : 'Toggle Light / Dark Mode', sub: vi ? 'Giao diện' : 'Theme', type: 'act', run: () => toggleTheme() },
      { id: 'act-lang', label: vi ? 'Chuyển ngôn ngữ Tiếng Việt / English' : 'Switch Language (EN / VI)', sub: vi ? 'Ngôn ngữ' : 'Language', type: 'act', run: () => toggleLang() },
      { id: 'act-rail', label: vi ? 'Thu gọn / Mở rộng thanh điều hướng' : 'Toggle Collapsible Sidebar Rail', sub: 'Sidebar', type: 'act', run: () => toggleSidebarRail() },
      { id: 'act-tour', label: vi ? 'Bắt đầu hướng dẫn nhanh giao diện' : 'Start Interactive Spotlight Tour', sub: vi ? 'Hướng dẫn' : 'Tour', type: 'act', run: () => startTour() },
    ];
    if (document.getElementById('hdr-start-btn')) {
      actionItems.push({ id: 'act-replay', label: vi ? 'Chạy phân tích kịch bản (Start / Analyze)' : 'Run Start / Analyze Replay', sub: 'Replay', type: 'act', run: () => runGlobalReplay() });
    }
    return [...navItems, ...actionItems];
  }

  function highlightMatch(text, q) {
    const safe = escapeHtml(text);
    if (!q) return safe;
    const escapedQ = q.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
    return safe.replace(new RegExp(`(${escapedQ})`, 'ig'), '<mark>$1</mark>');
  }

  function renderCommandList() {
    const list = document.getElementById('dw-cmd-list');
    const input = document.getElementById('hdr-global-search');
    if (!list || !input) return;
    const q = input.value.trim();
    const ql = q.toLowerCase();
    const vi = currentLang === 'vi';
    const base = getCommandItems().filter((it) => !ql || it.label.toLowerCase().includes(ql) || it.sub.toLowerCase().includes(ql));
    const dynamic = [];
    if (q) {
      if (/^EV-\d+/i.test(q)) {
        dynamic.push({ id: 'q-ev', label: `${vi ? 'Mở hồ sơ sự cố' : 'Open Case'} ${q.toUpperCase()}`, sub: '/cases', type: 'jump', url: `/cases?event_id=${encodeURIComponent(q.toUpperCase())}` });
      } else if (/^(U-\d+|USR-)/i.test(q)) {
        dynamic.push({ id: 'q-user', label: `${vi ? 'Xem dòng thời gian tài khoản' : 'View Timeline for'} ${q.toUpperCase()}`, sub: '/timeline', type: 'jump', url: `/timeline/${encodeURIComponent(q.toUpperCase())}` });
      }
      dynamic.push({ id: 'q-logs', label: `${vi ? 'Tìm trong nhật ký hoạt động' : 'Search Activity Logs'}: ${q}`, sub: '/logs', type: 'jump', url: `/logs?q=${encodeURIComponent(q)}` });
    }
    const hintEl = document.getElementById('dw-cmd-hint');
    if (hintEl) {
      hintEl.innerHTML = vi
        ? '<strong class="font-mono text-slate-600">↑↓</strong> Điều hướng &bull; <strong class="font-mono text-slate-600">↵</strong> Mở'
        : '<strong class="font-mono text-slate-600">↑↓</strong> Navigate &bull; <strong class="font-mono text-slate-600">↵</strong> Open';
    }
    const brandEl = document.getElementById('dw-cmd-brand');
    if (brandEl) {
      brandEl.textContent = vi ? 'Bảng lệnh nhanh DataWatch' : 'DataWatch Command Palette';
    }
    cmdFiltered = [...dynamic, ...base];
    if (cmdActiveIdx >= cmdFiltered.length) cmdActiveIdx = 0;
    list.innerHTML = cmdFiltered.map((it, idx) => `
      <button type="button" class="dw-cmd-item ${idx === cmdActiveIdx ? 'active' : ''}" data-cmd-idx="${idx}">
        <span class="truncate">${highlightMatch(it.label, q)}</span>
        <span class="text-[11px] font-mono text-slate-400 shrink-0">${escapeHtml(it.sub)}</span>
      </button>
    `).join('');
    list.querySelectorAll('.dw-cmd-item').forEach((btn) => {
      btn.addEventListener('click', () => runCommandItem(Number(btn.dataset.cmdIdx)));
      btn.addEventListener('mouseenter', () => {
        cmdActiveIdx = Number(btn.dataset.cmdIdx);
        list.querySelectorAll('.dw-cmd-item').forEach((b, i) => b.classList.toggle('active', i === cmdActiveIdx));
      });
    });
  }

  function runCommandItem(idx) {
    const item = cmdFiltered[idx];
    if (!item) return;
    closeCommandPalette();
    if (item.url) window.location.href = item.url;
    else if (typeof item.run === 'function') item.run();
  }

  function animateCmdKTrigger() {
    const btn = document.getElementById('dw-cmdk-trigger');
    const mod = document.getElementById('dw-key-mod');
    const key = document.getElementById('dw-key-k');
    if (!btn || prefersReducedMotion()) return;
    const rp = document.createElement('span');
    rp.className = 'dw-cmdk-ripple';
    rp.style.left = '82%';
    rp.style.top = '50%';
    btn.appendChild(rp);
    setTimeout(() => rp.remove(), 700);
    btn.classList.add('is-hit');
    mod?.classList.add('is-down');
    key?.classList.add('is-down');
    setTimeout(() => {
      btn.classList.remove('is-hit');
      mod?.classList.remove('is-down');
      key?.classList.remove('is-down');
    }, 240);
  }

  function openCommandPalette() {
    const backdrop = document.getElementById('dw-cmd-backdrop');
    const input = document.getElementById('hdr-global-search');
    if (!backdrop) return;
    animateCmdKTrigger();
    backdrop.classList.add('open');
    cmdActiveIdx = 0;
    renderCommandList();
    setTimeout(() => {
      if (input) {
        input.focus();
        input.select();
      }
    }, 40);
  }

  function closeCommandPalette() {
    document.getElementById('dw-cmd-backdrop')?.classList.remove('open');
  }

  function submitCommandPalette(e) {
    e.preventDefault();
    if (cmdFiltered.length) {
      runCommandItem(cmdActiveIdx);
    } else {
      handleGlobalSearch(e);
    }
  }

  // Lucian #450 Floating Back-to-Top Progress Ring (auto-suppresses when drawers or unsaved bars are open)
  function updateBackToTop() {
    const btn = document.getElementById('dw-btt-btn');
    if (!btn) return;
    const scrollTop = window.scrollY || document.documentElement.scrollTop || 0;
    const docHeight = Math.max(1, document.documentElement.scrollHeight - window.innerHeight);
    const ratio = Math.max(0, Math.min(1, scrollTop / docHeight));
    btn.style.setProperty('--p', ratio.toFixed(3));
    const hasBlockingOverlay = !!document.querySelector('.dw-drawer-backdrop.open, .dw-unsaved-bar.visible, .dw-modal-backdrop.open');
    btn.classList.toggle('is-suppressed', hasBlockingOverlay);
    btn.classList.toggle('visible', scrollTop > 260 && !hasBlockingOverlay);
  }

  function scrollToTop() {
    const btn = document.getElementById('dw-btt-btn');
    if (btn && !prefersReducedMotion()) {
      btn.classList.remove('is-fly');
      void btn.offsetWidth;
      btn.classList.add('is-fly');
      setTimeout(() => btn.classList.remove('is-fly'), 660);
    }
    window.scrollTo({ top: 0, behavior: prefersReducedMotion() ? 'auto' : 'smooth' });
  }

  // Lucian #197 Guided Spotlight Onboarding Tour
  let tourSteps = [];
  let tourIdx = -1;
  let tourHole = null;
  let tourRaf = 0;

  function buildTourSteps() {
    const vi = currentLang === 'vi';
    const candidates = [
      {
        sel: '#dw-cmdk-trigger',
        title: vi ? 'Tìm kiếm & Lệnh nhanh (Ctrl+K)' : 'Quick Search & Command Palette (Ctrl+K)',
        desc: vi ? 'Nhấn Ctrl+K (hoặc ⌘K) bất cứ lúc nào để nhảy nhanh tới User ID, Mã sự cố EV-xxx, Nhật ký hoặc thao tác nhanh.' : 'Press Ctrl+K (or ⌘K) anytime to jump straight to any User ID, Case EV-xxx, page, or quick action.',
      },
      {
        sel: '#dw-rail-toggle-btn',
        title: vi ? 'Thu gọn thanh điều hướng (Sidebar Rail)' : 'Collapsible Sidebar Rail',
        desc: vi ? 'Bấm nút mũi tên để thu gọn thanh menu thành dải biểu tượng gọn gàng, tăng không gian xem bảng dữ liệu và biểu đồ.' : 'Click this toggle to collapse the sidebar into a compact icon rail, giving you extra room for tables and charts.',
      },
      {
        sel: '#whatif-card',
        title: vi ? 'Mô phỏng ngưỡng What-if thời gian thực' : 'Real-Time What-if Threshold Simulation',
        desc: vi ? 'Kéo thanh trượt để xem trước tác động thay đổi ngưỡng cảnh báo (50–90) mà không cần huấn luyện lại mô hình AI.' : 'Drag the threshold slider to preview risk impact (50–90) in real time without retraining the scoring model.',
      },
      {
        sel: '#hdr-start-btn',
        title: vi ? 'Chạy phân tích & Đồng bộ Web–Mobile' : 'Live Replay & Web–Mobile Sync',
        desc: vi ? 'Chọn kịch bản demo và bấm Start / Analyze để đồng bộ dữ liệu phân tích giữa Web Portal và ứng dụng Flutter Mobile.' : 'Pick a scenario and click Start / Analyze to sync live detection results across Web Portal and Flutter Mobile.',
      },
      {
        sel: '.dw-theme-toggle',
        title: vi ? 'Chế độ Sáng / Tối & Song ngữ VI/EN' : 'Light / Dark Theme & Bilingual VI/EN',
        desc: vi ? 'Chuyển đổi mượt mà giữa giao diện Sáng Enterprise và Graphite Carbon Tối cùng song ngữ Việt–Anh ngay tức thì.' : 'Switch seamlessly between Enterprise Light and Graphite Carbon Dark themes, plus instant Vietnamese / English translation.',
      },
    ];
    return candidates.filter((c) => {
      const el = document.querySelector(c.sel);
      if (!el) return false;
      const r = el.getBoundingClientRect();
      return r.width > 0 && r.height > 0;
    });
  }

  function paintTourHole(h) {
    const svg = document.getElementById('dw-tour-svg');
    const path = document.getElementById('dw-tour-path');
    const ring = document.getElementById('dw-tour-ring');
    if (!svg || !path || !ring) return;
    const W = window.innerWidth;
    const H = window.innerHeight;
    svg.setAttribute('viewBox', `0 0 ${W} ${H}`);
    const r = Math.min(14, h.w / 2, h.h / 2);
    const d = `M0 0H${W}V${H}H0Z M${h.x + r} ${h.y}H${h.x + h.w - r}Q${h.x + h.w} ${h.y} ${h.x + h.w} ${h.y + r}V${h.y + h.h - r}Q${h.x + h.w} ${h.y + h.h} ${h.x + h.w - r} ${h.y + h.h}H${h.x + r}Q${h.x} ${h.y + h.h} ${h.x} ${h.y + h.h - r}V${h.y + r}Q${h.x} ${h.y} ${h.x + r} ${h.y}Z`;
    path.setAttribute('d', d);
    ring.style.transform = `translate(${h.x.toFixed(1)}px, ${h.y.toFixed(1)}px)`;
    ring.style.width = `${h.w.toFixed(1)}px`;
    ring.style.height = `${h.h.toFixed(1)}px`;
    ring.style.borderRadius = `${r}px`;
  }

  function goTourStep(i) {
    if (!tourSteps[i]) return;
    tourIdx = i;
    const step = tourSteps[i];
    const target = document.querySelector(step.sel);
    if (!target) { endTour(); return; }

    // Set tooltip text first so offsetHeight is accurate before positioning
    const vi = currentLang === 'vi';
    document.getElementById('dw-tour-step-lbl').textContent = `${i + 1} / ${tourSteps.length}`;
    document.getElementById('dw-tour-title').textContent = step.title;
    document.getElementById('dw-tour-desc').textContent = step.desc;
    document.getElementById('dw-tour-skip').textContent = vi ? 'Bỏ qua' : 'Skip';
    const prevBtn = document.getElementById('dw-tour-prev');
    const nextBtn = document.getElementById('dw-tour-next');
    prevBtn.textContent = vi ? 'Trước' : 'Back';
    prevBtn.classList.toggle('hidden', i === 0);
    nextBtn.textContent = i === tourSteps.length - 1 ? (vi ? 'Hoàn tất' : 'Done') : (vi ? 'Tiếp theo' : 'Next');
    const dotsEl = document.getElementById('dw-tour-dots');
    dotsEl.innerHTML = tourSteps.map((_, idx) => `<i class="${idx === i ? 'on' : ''}"></i>`).join('');

    const initRect = target.getBoundingClientRect();
    const needsScroll = initRect.top < 80 || initRect.bottom > window.innerHeight - 180;
    if (needsScroll) {
      target.scrollIntoView({ behavior: prefersReducedMotion() ? 'auto' : 'smooth', block: 'center' });
    }
    setTimeout(() => {
      if (tourIdx !== i) return;
      const r = target.getBoundingClientRect();
      const pad = 6;
      const W = window.innerWidth;
      const H = window.innerHeight;
      const to = {
        x: Math.max(4, r.left - pad),
        y: Math.max(4, r.top - pad),
        w: Math.min(W - 8, r.width + pad * 2),
        h: Math.min(H - 8, r.height + pad * 2),
      };
      const from = tourHole || { x: to.x + to.w / 2, y: to.y + to.h / 2, w: 0, h: 0 };
      cancelAnimationFrame(tourRaf);
      const t0 = performance.now();
      const anim = (now) => {
        const k = prefersReducedMotion() ? 1 : Math.min(1, (now - t0) / 380);
        const c = 1.2;
        const e = 1 + (c + 1) * Math.pow(k - 1, 3) + c * Math.pow(k - 1, 2);
        tourHole = {
          x: from.x + (to.x - from.x) * e,
          y: from.y + (to.y - from.y) * e,
          w: Math.max(0, from.w + (to.w - from.w) * e),
          h: Math.max(0, from.h + (to.h - from.h) * e),
        };
        paintTourHole(tourHole);
        if (k < 1) tourRaf = requestAnimationFrame(anim);
      };
      tourRaf = requestAnimationFrame(anim);

      const tip = document.getElementById('dw-tour-tip');
      const tipW = tip.offsetWidth || 300;
      const tipH = tip.offsetHeight || 165;
      const margin = 14;
      let left = Math.max(margin, Math.min(W - tipW - margin, to.x + to.w / 2 - tipW / 2));
      let top;
      const spaceBelow = H - (to.y + to.h + margin);
      const spaceAbove = to.y - margin;
      if (spaceBelow >= tipH) {
        top = to.y + to.h + 12;
      } else if (spaceAbove >= tipH) {
        top = to.y - tipH - 12;
      } else {
        top = Math.max(margin, Math.min(H - tipH - margin, H / 2 - tipH / 2));
      }
      tip.style.left = `${Math.round(left)}px`;
      tip.style.top = `${Math.round(top)}px`;
    }, needsScroll && !prefersReducedMotion() ? 320 : 30);
  }

  function startTour() {
    tourSteps = buildTourSteps();
    if (!tourSteps.length) return;
    tourHole = null;
    document.getElementById('dw-tour-root')?.classList.add('open');
    goTourStep(0);
  }

  function stepTour(delta) {
    const next = tourIdx + delta;
    if (next < 0) return;
    if (next >= tourSteps.length) { endTour(); return; }
    goTourStep(next);
  }

  function endTour() {
    cancelAnimationFrame(tourRaf);
    tourIdx = -1;
    document.getElementById('dw-tour-root')?.classList.remove('open');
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
    const plat = (navigator.userAgentData && navigator.userAgentData.platform) || navigator.platform || navigator.userAgent || '';
    const isMac = /mac|iphone|ipad|ipod/i.test(plat);
    const modKey = document.getElementById('dw-key-mod');
    if (modKey && isMac) {
      modKey.classList.remove('is-wide');
      modKey.firstElementChild.textContent = '⌘';
    }

    // Command Palette input live filtering
    const cmdInput = document.getElementById('hdr-global-search');
    if (cmdInput) {
      cmdInput.addEventListener('input', () => {
        cmdActiveIdx = 0;
        renderCommandList();
      });
      cmdInput.addEventListener('keydown', (e) => {
        if (e.key === 'ArrowDown') {
          e.preventDefault();
          cmdActiveIdx = (cmdActiveIdx + 1) % Math.max(1, cmdFiltered.length);
          renderCommandList();
        } else if (e.key === 'ArrowUp') {
          e.preventDefault();
          cmdActiveIdx = (cmdActiveIdx - 1 + Math.max(1, cmdFiltered.length)) % Math.max(1, cmdFiltered.length);
          renderCommandList();
        }
      });
    }

    // Lucian #450 Back-to-top scroll tracking
    window.addEventListener('scroll', updateBackToTop, { passive: true });
    updateBackToTop();

    // Lucian #228 Cursor-lit subtle glow border on .dw-card
    if (!prefersReducedMotion()) {
      let activeGlowCard = null;
      document.addEventListener('pointermove', (e) => {
        const card = e.target.closest ? e.target.closest('.dw-card') : null;
        if (activeGlowCard && activeGlowCard !== card) {
          activeGlowCard.style.setProperty('--go', '0');
        }
        activeGlowCard = card;
        if (!card) return;
        card.classList.add('dw-glow-ready');
        const rect = card.getBoundingClientRect();
        card.style.setProperty('--gx', `${(e.clientX - rect.left).toFixed(1)}px`);
        card.style.setProperty('--gy', `${(e.clientY - rect.top).toFixed(1)}px`);
        card.style.setProperty('--go', '1');
      }, { passive: true });
    }

    document.addEventListener('keydown', (e) => {
      // Lucian #471 Keycap breathe while Ctrl/Cmd is held
      if ((e.key === 'Control' || e.key === 'Meta') && !e.repeat) {
        document.getElementById('dw-key-mod')?.classList.add('is-down');
        document.getElementById('dw-key-k')?.classList.add('is-ask');
      }
      if ((e.ctrlKey || e.metaKey) && (e.key === 'k' || e.key === 'K') && !e.altKey && !e.shiftKey) {
        e.preventDefault();
        if (document.getElementById('dw-cmd-backdrop')?.classList.contains('open')) {
          closeCommandPalette();
        } else {
          openCommandPalette();
        }
        return;
      }
      if (tourIdx >= 0) {
        if (e.key === 'Escape') { e.preventDefault(); endTour(); return; }
        if (e.key === 'ArrowRight') { e.preventDefault(); stepTour(1); return; }
        if (e.key === 'ArrowLeft') { e.preventDefault(); stepTour(-1); return; }
      }
      if (e.key !== 'Escape') return;
      closeCommandPalette();
      closeConfirmModal();
      toggleSidebar(false);
      document.getElementById('hdr-notif-dropdown')?.classList.add('hidden');
    });

    document.addEventListener('keyup', (e) => {
      if (e.key === 'Control' || e.key === 'Meta') {
        document.getElementById('dw-key-mod')?.classList.remove('is-down');
        document.getElementById('dw-key-k')?.classList.remove('is-ask');
      }
    });

    window.addEventListener('resize', () => {
      if (tourIdx >= 0) goTourStep(tourIdx);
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
    toggleSidebarRail,
    copyText,
    animateNumber,
    openCommandPalette,
    closeCommandPalette,
    submitCommandPalette,
    updateBackToTop,
    scrollToTop,
    startTour,
    stepTour,
    endTour,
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
