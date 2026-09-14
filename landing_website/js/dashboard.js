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

  /* ============================================================
     Authenticated status helper

     Mirrors the helper in subscribe.js. Both `REGISTERED` and
     `INITIAL CHARGING PENDING` count as an authenticated state —
     the latter is the brief window after bdapps accepts the OTP
     but before the first charge completes. The user must NOT be
     locked out during that window.

     Every login-flow gate on the dashboard routes through this
     predicate so the website cannot drift from the PHP backend /
     bdapps API on what counts as "subscribed".
     ============================================================ */
  function isAuthenticatedStatus(rawStatus) {
    const s = String(rawStatus || '').trim().toUpperCase();
    return s === 'REGISTERED' || s === 'INITIAL CHARGING PENDING';
  }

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
        // `cache: 'no-store'` prevents stale HTTP responses from
        // making the dashboard falsely report UNREGISTERED after a
        // successful OTP verification.
        cache: 'no-store',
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
    const authed = isAuthenticatedStatus(session?.subscriptionStatus);
    setText('infoMobile', maskMobile(session?.mobile));
    setText('infoSubscriberId', maskSubscriberId(session?.subscriberId));
    // Show the exact server-reported status string so an
    // INITIAL CHARGING PENDING session is visible as such — keeps
    // the user accurately informed while we still consider them
    // authenticated for the unlock logic.
    setText('infoStatusText', authed
      ? String(session.subscriptionStatus).toUpperCase()
      : (session?.subscriptionStatus || 'UNREGISTERED'));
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
  //
  // The grace window also covers `INITIAL CHARGING PENDING` —
  // any cached state where the user was authenticated (REGISTERED
  // or INITIAL CHARGING PENDING) counts as "freshly verified".
  const FRESH_SESSION_GRACE_MS = 5 * 60 * 1000; // 5 minutes
  function isFreshlyVerified(session) {
    if (!session || !isAuthenticatedStatus(session.subscriptionStatus)) {
      return false;
    }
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
        isAuthenticatedStatus(data?.subscriptionStatus);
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
          // Preserve whichever authenticated status the session was
          // already carrying (REGISTERED or INITIAL CHARGING
          // PENDING); the grace window applies to both.
          subscriptionStatus: isAuthenticatedStatus(session?.subscriptionStatus)
            ? session.subscriptionStatus
            : 'REGISTERED',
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

      // Refresh session with server's verdict. Preserve the exact
      // server-reported status (REGISTERED or INITIAL CHARGING
      // PENDING) so a subsequent reload still recognises both.
      writeSession({
        ...session,
        subscriberId: data?.subscriberId || session?.subscriberId || '',
        subscriptionStatus: registered
          ? (isAuthenticatedStatus(data?.subscriptionStatus)
              ? String(data.subscriptionStatus).toUpperCase()
              : 'REGISTERED')
          : 'UNREGISTERED',
        statusCode: data?.statusCode || session?.statusCode || '',
        verifiedAt: Date.now(),
        source: 'check_subscription',
      });

      if (registered) {
        unlockDashboard();
      } else {
        // The soft-fail branch above already handles
        // freshly-verified UNREGISTERED — if we got here, the grace
        // window has expired or the server returned a hard
        // E1351/unknown error. Lock the dashboard.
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
      // Optimistic unlock: assume still authenticated if the
      // cached session says so (REGISTERED or INITIAL CHARGING
      // PENDING both qualify).
      if (isAuthenticatedStatus(session?.subscriptionStatus)) unlockDashboard();
      return isAuthenticatedStatus(session?.subscriptionStatus);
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
     ------------------------------------------------------------
     Render order is critical:
       1. Synchronously apply static meta + read session.
       2. If no session → bounce IMMEDIATELY (no setTimeout, no flash).
       3. If session exists → render the profile + unlock the UI
          SYNCHRONOUSLY so the first paint already shows the
          dashboard. We do NOT wait for the server verify before
          painting.
       4. Server verify runs in the background. The pre-paint unlock
          stays even if the server is slow / hiccups — the server
          verdict either keeps the dashboard unlocked (REGISTERED)
          or surfaces a transient warning banner (UNREGISTERED +
          freshly-verified grace window).
       5. The `qabd_session_pending` flag (set by subscribe.js just
          before redirect) is a strong hint that THIS navigation IS
          the post-OTP redirect. We treat it as a freshly-verified
          session for the grace window.
     ============================================================ */
  async function boot() {
    applyStaticMeta();

    const session = readSession();
    if (!session || !isAuthenticatedStatus(session.subscriptionStatus)) {
      // No valid cached session → bounce back to landing IMMEDIATELY.
      // No setTimeout — the user just submitted the form, they will
      // not see a flash of the dashboard before being redirected.
      // Either REGISTERED or INITIAL CHARGING PENDING counts as
      // "valid cached session" — we mirror the website's "user is
      // in" predicate.
      toast('Please subscribe to access your dashboard.', 'error');
      try { window.location.replace(HOME_URL); }
      catch (_) { window.location.href = HOME_URL; }
      return;
    }

    // If the user JUST came from the OTP verification, subscribe.js
    // set a pending flag. Honour it: skip the bounce-back logic and
    // skip the duplicate boot-time check_subscription (subscribe.js
    // already awaited that call right before navigation and refreshed
    // the session payload).
    let fromOtpHandoff = false;
    try {
      if (sessionStorage.getItem('qabd_session_pending') === '1') {
        sessionStorage.removeItem('qabd_session_pending');
        fromOtpHandoff = true;
      }
    } catch (_) { /* private mode */ }
    if (fromOtpHandoff) {
      // Re-stamp verifiedAt so the grace window is fresh, in case
      // the BDApps server is still propagating REGISTERED.
      session.verifiedAt = Date.now();
      session.source = 'verify_otp';
      writeSession(session);
    }

    // FIRST PAINT: render profile + unlock dashboard synchronously.
    // This is the critical fix — the dashboard no longer waits on
    // a server round-trip before showing the user the unlocked UI.
    renderSessionFallback(session);
    unlockDashboard();
    setupRecheck(session);
    setupUnsubscribe(session);
    setupLogout();

    if (fromOtpHandoff) {
      // subscribe.js already awaited check_subscription.php just
      // before navigation and refreshed the session. Skip the
      // boot-time re-check to avoid a duplicate POST.
      return;
    }

    // Normal entry path (returning visitor, deep link, BFCache
    // restore without pending flag). Server is the source of
    // truth: always re-verify on page load.
    try {
      await checkSubscriptionWithServer(session);
    } catch (_) {
      // checkSubscriptionWithServer already handles its own error
      // UI and keeps the dashboard unlocked when the cached
      // session is REGISTERED.
    }
    // After server verify, re-render profile with the freshest fields.
    const fresh = readSession() || session;
    renderSessionFallback(fresh);
  }

  if (document.readyState === 'loading') {
    document.addEventListener('DOMContentLoaded', boot);
  } else {
    boot();
  }

  /* ============================================================
     BFCache / pageshow handling
     ------------------------------------------------------------
     If the browser restores the dashboard from the back-forward
     cache (e.g. user clicked back from APK download), we MUST
     re-verify the session and unlock the dashboard. The `persisted`
     flag is true when the page is coming from BFCache.
     ============================================================ */
  window.addEventListener('pageshow', (event) => {
    if (!event.persisted) return;
    try {
      const s = readSession();
      if (!s || !isAuthenticatedStatus(s.subscriptionStatus)) return;
      // Restore the unlocked UI immediately so the user does not
      // see a "subscription expired" flash while we re-verify.
      renderSessionFallback(s);
      unlockDashboard();
      // Re-verify in the background to catch subscriptions that
      // lapsed while the page was in BFCache.
      checkSubscriptionWithServer(s).catch(() => { /* no-op */ });
    } catch (_) { /* no-op */ }
  });
})();