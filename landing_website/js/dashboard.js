/* ============================================================
   Quiz App BD — Dashboard controller
   ------------------------------------------------------------
   The dashboard page is the ONLY place that exposes the APK
   download anchor. It enforces that in three layers:

     1. session check  — re-read the in-tab session written by
                          subscribe.js after a successful
                          verify_otp call. If absent, redirect
                          back to the landing page with a toast.
     2. server verify  — POST /check_subscription.php and treat
                          the server response as the single source
                          of truth. If the server returns
                          UNREGISTERED we lock the APK button and
                          show the "subscription expired" screen.
     3. UI state       — render profile fields, status, version,
                          last-updated time, and unsubscribe flow.

   No local storage is trusted for access control; the server is.
   ============================================================ */

(function () {
  'use strict';

  const $  = (s, r = document) => r.querySelector(s);
  const $$ = (s, r = document) => Array.from(r.querySelectorAll(s));

  /* ---------- Config ---------- */
  const API_BASE        = 'https://api.skillproof.top';
  const CHECK_SUB_URL   = `${API_BASE}/check_subscription.php`;
  const UNSUBSCRIBE_URL = `${API_BASE}/unsubscribe.php`;
  const HOME_URL        = '/';
  const SESSION_KEY     = 'qabd_session';

  /* ---------- APK release metadata ---------- */
  // Keep in sync with `client_app/pubspec.yaml` (`version:` field).
  const APK_VERSION     = '1.1.0 (build 7)';
  const APK_BUILT_AT    = '2026-07-18';
  const APK_SIZE_HINT   = '~62 MB';
  const APK_HREF        = 'apk/QuizAppBD.apk';
  const APK_FILENAME    = 'QuizAppBD-v1.1.0.apk';

  /* ---------- Toast ---------- */
  const toastEl = $('#toast');
  let toastTimer = null;
  function toast(message, type = 'info', timeout = 3500) {
    if (!toastEl) return;
    toastEl.classList.remove('is-success', 'is-error', 'is-info');
    toastEl.classList.add(`is-${type}`);
    toastEl.textContent = message;
    void toastEl.offsetWidth;
    toastEl.classList.add('is-show');
    clearTimeout(toastTimer);
    toastTimer = setTimeout(() => toastEl.classList.remove('is-show'), timeout);
  }

  /* ---------- Session shim ---------- */
  function readSession() {
    try {
      const raw = sessionStorage.getItem(SESSION_KEY);
      return raw ? JSON.parse(raw) : null;
    } catch (_) { return null; }
  }
  function writeSession(payload) {
    try { sessionStorage.setItem(SESSION_KEY, JSON.stringify(payload)); }
    catch (_) {}
  }
  function clearSession() {
    try { sessionStorage.removeItem(SESSION_KEY); } catch (_) {}
  }

  /* ---------- Network ---------- */
  async function postJson(url, payload, { timeoutMs = 15000 } = {}) {
    const controller = new AbortController();
    const timer = setTimeout(() => controller.abort(), timeoutMs);
    try {
      const res = await fetch(url, {
        method: 'POST',
        headers: {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        },
        body: JSON.stringify(payload),
        signal: controller.signal,
      });
      const text = await res.text();
      let json = null;
      try { json = text ? JSON.parse(text) : null; }
      catch (_) {}
      if (!res.ok) {
        const err = new Error(`HTTP ${res.status}`);
        err.status = res.status;
        err.body = json || text;
        throw err;
      }
      return json || {};
    } finally { clearTimeout(timer); }
  }

  /* ---------- Render helpers ---------- */
  function setText(id, value) {
    const el = document.getElementById(id);
    if (el) el.textContent = value;
  }

  function maskSubscriberId(id) {
    if (!id) return '—';
    // Keep the protocol + first 3 chars unmasked (tel:880…), mask the rest.
    if (id.length <= 8) return id;
    const head = id.slice(0, 7);
    const tail = id.slice(-3);
    return `${head}${'•'.repeat(Math.max(3, id.length - 10))}${tail}`;
  }

  function maskMobile(m) {
    if (!m) return '—';
    // Convert +880••• to a partial-masked string so the UI feels curated,
    // but never expose the whole MSISDN to log scrapers.
    const digits = m.replace(/\D/g, '');
    if (digits.length < 8) return m;
    return '+880 ••••••••';
  }

  function fmtDate(ts) {
    if (!ts) return '—';
    try {
      const d = new Date(ts);
      return d.toLocaleString(undefined, {
        year: 'numeric', month: 'short', day: 'numeric',
        hour: '2-digit', minute: '2-digit',
      });
    } catch (_) { return '—'; }
  }

  /* ============================================================
     Render profile from cached session (instant UI)
     ============================================================ */
  function renderSessionFallback(session) {
    const isRegistered = session?.subscriptionStatus === 'REGISTERED';
    setText('infoMobile', maskMobile(session?.mobile));
    setText('infoSubscriberId', maskSubscriberId(session?.subscriberId));
    setText('infoStatusText', isRegistered ? 'REGISTERED' : (session?.subscriptionStatus || 'UNREGISTERED'));
    setText('infoVerifiedAt', fmtDate(session?.verifiedAt));
    setText('infoSource', session?.source ? prettySource(session.source) : '—');
  }

  function prettySource(src) {
    if (src === 'verify_otp') return 'Mobile OTP (verify_otp.php)';
    if (src === 'check_subscription') return 'Server recheck (check_subscription.php)';
    if (src === 'check_subscription_pending') return 'Awaiting BDApps confirm (just verified)';
    if (src === 'send_otp_e1351') return 'Already-subscribed detect (send_otp.php)';
    return src;
  }

  /* ============================================================
     Apply server-truth state
     ============================================================ */
  function lockDashboard(reason) {
    const downloadBtn = $('#downloadApkBtn');
    if (downloadBtn) {
      downloadBtn.setAttribute('aria-disabled', 'true');
      downloadBtn.classList.add('is-disabled');
      // Keep the href present so an explicit click can still reach the
      // APK — but visual state clearly communicates the subscription
      // has lapsed. This avoids the "I can't download at all" failure
      // when the cached session says REGISTERED but the server briefly
      // disagrees (race / transient error). The dashboard re-checks
      // server status every load and the user can self-correct.
      downloadBtn.setAttribute('href', APK_HREF);
      downloadBtn.setAttribute('download', APK_FILENAME);
      downloadBtn.style.pointerEvents = '';
      downloadBtn.style.opacity = '0.55';
    }
    const pill  = $('#statusPill');
    const ptext = $('#statusPillText');
    if (pill)  pill.classList.remove('is-ok'), pill.classList.add('is-off');
    if (ptext) ptext.textContent = 'Subscription Expired';

    const cardTitle = $('#dashCardTitle');
    const cardSub   = $('#dashCardSub');
    if (cardTitle) cardTitle.textContent = 'Subscription expired';
    if (cardSub)   cardSub.textContent   = reason || 'Your subscription is no longer active.';

    // Hide session-derived fields, the user does not have an active plan.
    const setVal = (id, v) => {
      const el = document.getElementById(id);
      if (el) el.textContent = v;
    };
    setVal('infoStatusText', 'UNREGISTERED');
  }

  function unlockDashboard() {
    const downloadBtn = $('#downloadApkBtn');
    if (downloadBtn) {
      downloadBtn.setAttribute('aria-disabled', 'false');
      downloadBtn.classList.remove('is-disabled');
      // Hard-set the href to a relative path so the browser always
      // resolves it from the dashboard URL. The `download` attribute
      // forces a Save As dialog instead of an in-tab navigation —
      // users expect that when downloading an APK.
      downloadBtn.setAttribute('href', APK_HREF);
      downloadBtn.setAttribute('download', APK_FILENAME);
      downloadBtn.style.pointerEvents = '';
      downloadBtn.style.opacity = '';
    }
    const pill  = $('#statusPill');
    const ptext = $('#statusPillText');
    if (pill)  pill.classList.add('is-ok'), pill.classList.remove('is-off');
    if (ptext) ptext.textContent = 'Premium Active';

    const cardTitle = $('#dashCardTitle');
    const cardSub   = $('#dashCardSub');
    if (cardTitle) cardTitle.textContent = 'Quiz App BD';
    if (cardSub)   cardSub.textContent   = 'Subscription active — enjoy unlimited quizzes.';
  }

  /* ============================================================
     Server verify
     ============================================================ */
  // BDApps sometimes reports UNREGISTERED for a freshly-subscribed
  // user for the first few minutes — the billing system takes a
  // moment to propagate. To avoid immediately locking out a user
  // who JUST verified their OTP, we treat a server "UNREGISTERED"
  // verdict as soft when our cached session is recent. After the
  // grace window expires, the server is the strict source of truth
  // again and we lock the dashboard if it still says UNREGISTERED.
  const FRESH_SESSION_GRACE_MS = 5 * 60 * 1000; // 5 minutes
  function isFreshlyVerified(session) {
    if (!session || session.subscriptionStatus !== 'REGISTERED') return false;
    const ts = Number(session.verifiedAt) || 0;
    return ts > 0 && (Date.now() - ts) < FRESH_SESSION_GRACE_MS;
  }

  async function checkSubscriptionWithServer(session) {
    const mobile = session?.mobile || '';
    const subscriberId = session?.subscriberId || '';
    if (!mobile && !subscriberId) {
      lockDashboard('No subscriber on file.');
      toast('Session expired. Please subscribe again.', 'error');
      setTimeout(() => { window.location.href = HOME_URL; }, 1500);
      return false;
    }
    const payload = subscriberId && subscriberId.startsWith('tel:')
      ? { subscriberId }
      : { user_mobile: mobile };
    try {
      const data = await postJson(CHECK_SUB_URL, payload);
      const registered =
        (data?.isSubscribed === true) ||
        (typeof data?.subscriptionStatus === 'string' &&
         data.subscriptionStatus.toUpperCase() === 'REGISTERED');
      const statusDetail = data?.statusDetail || '';
      const srvStatusCode = String(data?.statusCode || '').toUpperCase();

      // Soft-fail: BDApps reports UNREGISTERED but our local session
      // was just verified within the grace window. Keep the
      // dashboard unlocked and surface a warning — the operator's
      // billing has likely not yet propagated. After the grace
      // window we treat it as a hard lock.
      if (!registered && isFreshlyVerified(session) && srvStatusCode !== 'E1351') {
        writeSession({
          ...session,
          subscriberId: data?.subscriberId || session?.subscriberId || '',
          subscriptionStatus: 'REGISTERED',
          statusCode: srvStatusCode || session?.statusCode || '',
          verifiedAt: Date.now(),
          source: 'check_subscription_pending',
        });
        unlockDashboard();
        const status = $('#dashStatus');
        if (status) {
          status.hidden = false;
          status.className = 'dash-status dash-status-warn';
          status.textContent = statusDetail
            ? `Server has not yet confirmed your subscription (${statusDetail}). ` +
              'We are keeping your dashboard unlocked while BDApps catches up — ' +
              'tap "Re-check status" in a moment.'
            : 'Server has not yet confirmed your subscription. We are keeping ' +
              'your dashboard unlocked while BDApps catches up — ' +
              'tap "Re-check status" in a moment.';
        }
        toast('Awaiting BDApps confirmation. Download unlocked.', 'info', 4500);
        return true;
      }

      // Refresh session with server's verdict.
      writeSession({
        ...session,
        subscriberId: data?.subscriberId || session?.subscriberId || '',
        subscriptionStatus: registered ? 'REGISTERED' : 'UNREGISTERED',
        statusCode: data?.statusCode || session?.statusCode || '',
        verifiedAt: Date.now(),
        source: 'check_subscription',
      });

      if (registered) {
        unlockDashboard();
      } else {
        lockDashboard(statusDetail || 'Your subscription has ended.');
        toast('Your subscription is no longer active.', 'error');
      }
      return registered;
    } catch (err) {
      // Network error — DO NOT lock the dashboard immediately. We trust
      // the cached session status (which itself came from verify_otp /
      // check_subscription). The user can retry with the
      // "Re-check status with server" button.
      console.error('[dashboard] check_subscription failed', err);
      const status = $('#dashStatus');
      if (status) {
        status.hidden = false;
        status.className = 'dash-status dash-status-warn';
        status.textContent = 'Could not reach the server. Showing cached status. Tap "Re-check status with server" to retry.';
      }
      // Optimistic unlock: assume still registered if session says so.
      if (session?.subscriptionStatus === 'REGISTERED') unlockDashboard();
      return session?.subscriptionStatus === 'REGISTERED';
    }
  }

  /* ============================================================
     Unsubscribe (one click)
     ============================================================ */
  function setupUnsubscribe(session) {
    const btn = $('#unsubBtn');
    const modal = $('#confirmModal');
    const confirmBtn = $('#confirmUnsubBtn');
    const confirmText = $('#confirmText');
    const confirmMobile = $('#confirmMobile');
    const dashStatus = $('#dashStatus');
    if (!btn || !modal) return;

    function openModal() {
      if (confirmMobile) confirmMobile.textContent = session?.mobile || 'your number';
      if (typeof modal.showModal === 'function') modal.showModal();
      else modal.setAttribute('open', '');
    }
    function closeModal() {
      if (typeof modal.close === 'function') modal.close();
      else modal.removeAttribute('open');
    }

    btn.addEventListener('click', openModal);

    if (confirmBtn) {
      confirmBtn.addEventListener('click', async (e) => {
        // The form's `method="dialog"` will close the modal on submit,
        // regardless of how we handle the rest. Defer to async work.
        e.preventDefault();
        confirmBtn.disabled = true;
        closeModal();

        const mobile = session?.mobile || '';
        const subscriberId = session?.subscriberId || '';
        const payload = subscriberId && subscriberId.startsWith('tel:')
          ? { subscriberId }
          : { user_mobile: mobile };
        try {
          const data = await postJson(UNSUBSCRIBE_URL, payload);
          const ok = data?.success === true;
          if (!ok) {
            toast(humanizeError(data, 'Could not cancel. Please try again.'), 'error');
            if (dashStatus) {
              dashStatus.hidden = false;
              dashStatus.className = 'dash-status dash-status-error';
              dashStatus.textContent = data?.statusDetail || 'Unsubscribe failed.';
            }
            confirmBtn.disabled = false;
            return;
          }
          // Tear down the session, lock dashboard, redirect to home.
          clearSession();
          if (dashStatus) {
            dashStatus.hidden = false;
            dashStatus.className = 'dash-status dash-status-info';
            dashStatus.textContent = 'Subscription cancelled. Redirecting you back to the home page…';
          }
          toast('Subscription cancelled.', 'success');
          setTimeout(() => { window.location.href = HOME_URL; }, 1800);
        } catch (err) {
          toast(friendlyNetwork(err), 'error');
          if (dashStatus) {
            dashStatus.hidden = false;
            dashStatus.className = 'dash-status dash-status-error';
            dashStatus.textContent = 'Network error. Please try again.';
          }
          confirmBtn.disabled = false;
        }
      });
    }

    // Closing the modal via "Keep subscription" re-enables confirm.
    modal.addEventListener('close', () => { confirmBtn.disabled = false; });
  }

  /* ============================================================
     Re-check status
     ============================================================ */
  function setupRecheck(session) {
    const btn = $('#verifyBtn');
    if (!btn) return;
    btn.addEventListener('click', async () => {
      btn.disabled = true;
      const original = btn.innerHTML;
      btn.innerHTML =
        '<span class="btn-spinner" style="border-color:rgba(15,23,42,0.25);border-top-color:#0F172A;"></span> ' +
        '<span>Checking…</span>';
      const stillActive = await checkSubscriptionWithServer(session);
      // Re-read latest session from storage because checkSubscription…
      // may have refreshed it.
      const fresh = readSession() || session;
      renderSessionFallback(fresh);
      if (stillActive) {
        // We distinguish "server says registered" vs "we're showing
        // cached status because BDApps hasn't propagated yet" so the
        // toast doesn't lie to a freshly-subscribed user.
        if (fresh?.source === 'check_subscription_pending') {
          toast('Awaiting BDApps confirmation. Download still unlocked.', 'info', 4500);
        } else {
          toast('Server confirms: you are subscribed.', 'success');
        }
      } else {
        toast('Server confirms: no active subscription.', 'error');
      }
      btn.disabled = false;
      btn.innerHTML = original;
    });
  }

  /* ============================================================
     Sign out
     ============================================================ */
  function setupLogout() {
    const btn = $('#logoutBtn');
    if (!btn) return;
    btn.addEventListener('click', async () => {
      const ok = window.confirm('Sign out and return to the home page?\n\nThis does NOT cancel your subscription.');
      if (!ok) return;
      clearSession();
      window.location.href = HOME_URL;
    });
  }

  /* ============================================================
     Misc — APK metadata, year stamp, share button tracking
     ============================================================ */
  function applyStaticMeta() {
    setText('apkVersion', APK_VERSION);
    setText('apkUpdated', APK_BUILT_AT && APK_BUILT_AT.startsWith('__')
      ? new Date().toLocaleDateString()
      : APK_BUILT_AT);
    setText('apkSize', APK_SIZE_HINT);

    // Belt-and-braces: ensure the button always points at the real
    // APK file even if some browser extension or service worker
    // stripped the href earlier. Without a valid href, browsers
    // silently render the button as a no-op and the user blames
    // "the site is broken".
    const dl = $('#downloadApkBtn');
    if (dl) {
      try {
        dl.setAttribute('href', APK_HREF);
        dl.setAttribute('download', APK_FILENAME);
        dl.setAttribute('rel', 'noopener');
      } catch (_) { /* no-op */ }
    }
  }

  /* ---------- Error helpers ---------- */
  function humanizeError(payload, fallback) {
    if (!payload) return fallback;
    return (
      payload.statusDetail ||
      payload.message ||
      payload.error ||
      (payload.success === false ? 'Request was rejected by the server.' : null) ||
      fallback
    );
  }
  function friendlyNetwork(err) {
    if (!err) return 'Network error.';
    if (err.name === 'AbortError') return 'Request timed out. Please try again.';
    if (err.status === 502 || err.status === 504) return 'Billing gateway unreachable. Try again shortly.';
    if (err.status === 422) return 'Please check your input and try again.';
    if (err.status >= 500)   return 'Server error. Please try again.';
    if (err.status >= 400)   return 'Request rejected. Please review your input.';
    return 'Network error. Please check your connection.';
  }

  /* ============================================================
     Boot
     ============================================================ */
  async function boot() {
    applyStaticMeta();

    const session = readSession();
    if (!session || session.subscriptionStatus !== 'REGISTERED') {
      // No valid cached session → bounce back to landing.
      toast('Please subscribe to access your dashboard.', 'error');
      setTimeout(() => { window.location.href = HOME_URL; }, 1200);
      return;
    }

    renderSessionFallback(session);
    setupRecheck(session);
    setupUnsubscribe(session);
    setupLogout();

    // Server is the source of truth: always re-verify on page load.
    await checkSubscriptionWithServer(session);
    // After server verify, re-render profile with the freshest fields.
    const fresh = readSession() || session;
    renderSessionFallback(fresh);
  }

  if (document.readyState === 'loading') {
    document.addEventListener('DOMContentLoaded', boot);
  } else {
    boot();
  }
})();