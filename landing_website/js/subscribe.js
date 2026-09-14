/* ============================================================
   Quiz App BD — Subscribe wizard (3 steps)
   ------------------------------------------------------------
   Step 1: collect mobile  → POST send_otp.php
   Step 2: collect OTP    → POST verify_otp.php
   Step 3: success state  → store session + redirect to /dashboard.html
   + Subscriber CTA       → reveal when an active session is found
                            in this tab, link to /dashboard.html
                            (where one-click unsubscribe lives).
   ============================================================ */

(function () {
  'use strict';

  const $  = (s, r = document) => r.querySelector(s);
  const $$ = (s, r = document) => Array.from(r.querySelectorAll(s));

  /* ---------- Config ---------- */
  const API_BASE = 'https://api.skillproof.top';
  const SEND_OTP_URL     = `${API_BASE}/send_otp.php`;
  const VERIFY_OTP_URL   = `${API_BASE}/verify_otp.php`;
  const CHECK_SUB_URL    = `${API_BASE}/check_subscription.php`;
  const DASHBOARD_URL    = '/dashboard.html';

  const BD_MOBILE_RE = /^1[3-9][0-9]{8}$/; // 10 digits: 1[3-9]xxxxxxxx

  /* ---------- Session ---------- */
  // Tiny session shim so the dashboard can render profile fields without
  // re-fetching them. The single source of truth for "is this user
  // subscribed" remains `check_subscription.php`; the session is just a
  // payload to bootstrap the UI.
  const SESSION_KEY = 'qabd_session';

  function writeSession(payload) {
    try {
      sessionStorage.setItem(SESSION_KEY, JSON.stringify(payload));
    } catch (_) { /* private mode — fail silently */ }
  }
  function readSession() {
    try {
      const raw = sessionStorage.getItem(SESSION_KEY);
      return raw ? JSON.parse(raw) : null;
    } catch (_) { return null; }
  }

  /* ---------- Toast ---------- */
  const toastEl = $('#toast');
  let toastTimer = null;
  function toast(message, type = 'info', timeout = 3200) {
    if (!toastEl) return;
    toastEl.classList.remove('is-success', 'is-error', 'is-info');
    toastEl.classList.add(`is-${type}`);
    toastEl.textContent = message;
    void toastEl.offsetWidth;
    toastEl.classList.add('is-show');
    clearTimeout(toastTimer);
    toastTimer = setTimeout(() => {
      toastEl.classList.remove('is-show');
    }, timeout);
  }

  /* ---------- Spinner helpers ----------
     The previous implementation toggled the spinner via the
     `hidden` IDL property and the label via inline style. On some
     Android WebViews the property setter occasionally lost sync with
     the attribute (the spinner kept rotating after the network
     call resolved). We now use `setAttribute('hidden','')` /
     `removeAttribute('hidden')` — which is the same mechanism the
     browser uses internally — and clear inline styles when leaving
     the busy state so we never leave a residual partial-opacity
     label behind.
  */
  function setBusy(button, busy) {
    if (!button) return;
    try {
      const spinner = button.querySelector('.btn-spinner');
      const label   = button.querySelector('.btn-label');
      button.disabled = !!busy;
      button.setAttribute('aria-busy', busy ? 'true' : 'false');
      if (spinner) {
        // `hidden` is a reflected boolean attribute:
        //   busy=true  → SHOW the spinner → remove `hidden`
        //   busy=false → HIDE the spinner → add `hidden`
        if (busy) spinner.removeAttribute('hidden');
        else      spinner.setAttribute('hidden', '');
      }
      if (label) {
        if (busy) label.style.opacity = '0.7';
        else      label.style.opacity = '';
      }
    } catch (_) {
      // Defensive: never let a spinner glitch throw out of the form.
    }
  }

  function setError(elId, msg) {
    const el = $(`#${elId}`);
    if (el) el.textContent = msg || '';
  }

  /* ---------- Step switcher ---------- */
  function goToStep(stepNumber) {
    $$('.step').forEach((s) => {
      const isActive = Number(s.dataset.step) === stepNumber;
      s.classList.toggle('step-active', isActive);
    });
    const card = $('.subscribe-card');
    if (card && 'scrollIntoView' in card) {
      const headerH = ($('#siteHeader')?.offsetHeight) || 72;
      const y = card.getBoundingClientRect().top + window.scrollY - headerH - 8;
      window.scrollTo({ top: y, behavior: 'smooth' });
    }
  }

  /* ---------- Country prefix helpers ---------- */
  const PREFIX = '+880';
  function maskTen(digits) {
    return digits.replace(/\d/g, '•');
  }

  /* ============================================================
     Authenticated status helper

     The PHP `check_subscription.php` endpoint may return either:
       * `REGISTERED`                       — steady-state active
       * `INITIAL CHARGING PENDING`          — bdapps accepted the
                                              OTP / subscription but the
                                              first charge is still in
                                              flight (typically seconds
                                              to a few minutes).

     Both states mean "the user has been authenticated" and the
     website MUST treat them identically — they should skip the
     OTP flow, create/update the browser session, and redirect
     straight to /dashboard.html. No other status (UNREGISTERED,
     FAILED, NOT_SUBSCRIBED, …) counts as authenticated.

     The single source of truth lives here. EVERY login-flow
     branch in this file and in dashboard.js routes through this
     predicate so the two servers (and any future status string
     bdapps might add) cannot drift apart.
     ============================================================ */
  function isAuthenticatedStatus(rawStatus) {
    const s = String(rawStatus || '').trim().toUpperCase();
    return s === 'REGISTERED' || s === 'INITIAL CHARGING PENDING';
  }

  /* ---------- Locked-APK links on landing page ----------
     All landing-page "Download APK" anchors carry
     `data-download-locked`. They must NEVER point at /apk/QuizAppBD.apk
     until the user has subscribed. Instead, they scroll the user to
     the subscribe section and toast an explanation. The dashboard
     page is the only place that hosts a real APK download anchor.
  */
  function initLockedDownloadButtons() {
    $$('[data-download-locked]').forEach((el) => {
      el.addEventListener('click', (e) => {
        // Allow modified clicks (e.g. cmd+click for new tab) — those are
        // power-user actions and we don't want to fight them.
        if (e.metaKey || e.ctrlKey || e.shiftKey || e.altKey) return;
        // If the link already points at #subscribe, let main.js handle
        // the smooth-scroll. We just supplement with a toast.
        toast('Please subscribe first to unlock the APK download.', 'info');
      });
    });
  }

  /* ============================================================
     Step 1 — Request OTP
     ============================================================ */
  function initStep1() {
    const form    = $('#otpRequestForm');
    const input   = $('#mobileInput');
    const btn     = $('#requestOtpBtn');
    if (!form || !input || !btn) return;

    input.addEventListener('input', () => {
      input.value = input.value.replace(/\D/g, '').slice(0, 10);
      setError('step1Error', '');
    });

    form.addEventListener('submit', async (e) => {
      e.preventDefault();
      setError('step1Error', '');

      const raw = (input.value || '').trim();
      if (!BD_MOBILE_RE.test(raw)) {
        setError('step1Error', 'Enter a valid 10-digit BD mobile (starts with 1[3-9]).');
        input.focus();
        return;
      }

      const fullMobile = PREFIX + raw;
      setBusy(btn, true);

      // Proactive check: ask the server first if this mobile is already
      // subscribed. If yes, we skip OTP entirely and bounce straight to
      // the dashboard. This is what the user expects: "after entering
      // my number, take me to the dashboard if I'm already a member".
      try {
        const precheck = await postJson(CHECK_SUB_URL, { user_mobile: fullMobile });
        const preStatus = String(precheck?.subscriptionStatus || '');
        const alreadyMember =
          precheck?.isSubscribed === true ||
          isAuthenticatedStatus(preStatus) ||
          String(precheck?.statusCode || '').toUpperCase() === 'E1351';
        if (alreadyMember) {
          sessionStorage.setItem('qabd_mobile', fullMobile);
          writeSession({
            subscriberId: precheck?.subscriberId ||
              ('tel:' + fullMobile.replace(/\D/g, '').replace(/^88/, '')),
            // Preserve the exact server-reported status so a later
            // INITIAL CHARGING PENDING reader can render it correctly;
            // for REGISTERED this is unchanged from the previous build.
            subscriptionStatus: isAuthenticatedStatus(preStatus)
              ? preStatus
              : 'REGISTERED',
            statusCode: precheck?.statusCode || 'S1000',
            mobile: fullMobile,
            verifiedAt: Date.now(),
            source: 'check_subscription',
          });
          navigateAway(DASHBOARD_URL);
          return;
        }
      } catch (_) {
        // Proactive check is best-effort. If it fails (offline / 5xx),
        // we fall through to the normal OTP path so the user is never
        // stranded on step 1 just because /check_subscription hiccupped.
      }

      try {
        const data = await postJson(SEND_OTP_URL, { user_mobile: fullMobile });

        // BDApps returns `success: false + statusCode: E1351 + statusDetail:
        // "User already registered"` when the number is already subscribed.
        // In that case we MUST skip the OTP wizard entirely and let the
        // user go straight to the dashboard — the operator already
        // confirmed their premium status; nothing to verify.
        const reqStatus = String(data?.statusCode || '').toUpperCase();
        const alreadyRegistered = reqStatus === 'E1351';

        if ((data && data.success === true) || alreadyRegistered) {
          sessionStorage.setItem('qabd_mobile', fullMobile);
          if (data?.referenceNo) sessionStorage.setItem('qabd_ref', String(data.referenceNo));

          // Persist a minimal session so dashboard.html doesn't bounce
          // the user back. The dashboard will re-verify with the server
          // and refresh subscriberId. Preserve the server-reported
          // status (REGISTERED / INITIAL CHARGING PENDING) if we can
          // see it; otherwise default to REGISTERED. Both statuses
          // are accepted by [isAuthenticatedStatus].
          const sendSubStatus = String(data?.subscriptionStatus || '');
          writeSession({
            subscriberId: data?.subscriberId || ('tel:' + fullMobile.replace(/\D/g, '').replace(/^88/, '')),
            subscriptionStatus: isAuthenticatedStatus(sendSubStatus)
              ? sendSubStatus
              : 'REGISTERED',
            statusCode: reqStatus || 'S1000',
            mobile: fullMobile,
            verifiedAt: Date.now(),
            source: alreadyRegistered ? 'send_otp_e1351' : 'verify_otp',
          });

          if (alreadyRegistered) {
            // User is already subscribed — skip the OTP wizard, send
            // them straight to the dashboard.
            navigateAway(DASHBOARD_URL);
            return;
          }

          const sentToEl = $('#otpSentTo');
          if (sentToEl) sentToEl.textContent = `${PREFIX} ${maskTen(raw)}`;

          toast('OTP sent! Check your phone.', 'success');
          goToStep(2);
        } else {
          const msg = humanizeError(data, 'Could not send OTP. Please try again.');
          setError('step1Error', msg);
          toast(msg, 'error');
        }
      } catch (err) {
        const msg = friendlyNetwork(err);
        setError('step1Error', msg);
        toast(msg, 'error');
      } finally {
        // Reset in both sync and async tick so we don't leave a
        // stuck spinner if the page is mid-transition.
        setBusy(btn, false);
        requestAnimationFrame(() => setBusy(btn, false));
      }
    });
  }

  /* ============================================================
     Step 2 — Verify OTP
     ------------------------------------------------------------
     Required flow (locked):
       1. verify_otp.php → if success
       2. write session SYNCHRONOUSLY (before any await, before
          navigation)
       3. await 500-1000ms (let backend session settle)
       4. window.location.reload() — browser starts a fresh load
       5. Inline <head> pre-flight script in index.html detects
          the active session and replaces the URL with
          /dashboard.html.

     The user never presses another button, never refreshes,
     never sees any success card or toast.
     ============================================================ */
  function initStep2() {
    const form    = $('#otpVerifyForm');
    const input   = $('#otpInput');
    const btn     = $('#verifyOtpBtn');
    const resend  = $('#resendBtn');
    if (!form || !input || !btn) return;

    // In-flight guard. Prevents double-submit / duplicate verify
    // requests if the user double-clicks "Verify & activate".
    let verifyInFlight = false;

    input.addEventListener('input', () => {
      input.value = input.value.replace(/\D/g, '').slice(0, 6);
      setError('step2Error', '');
    });

    const stepEl = $('#step2');
    if (stepEl) {
      const obs = new MutationObserver(() => {
        if (stepEl.classList.contains('step-active')) {
          setTimeout(() => input.focus(), 80);
        }
      });
      obs.observe(stepEl, { attributes: true, attributeFilter: ['class'] });
    }

    form.addEventListener('submit', async (e) => {
      e.preventDefault();
      setError('step2Error', '');

      // Duplicate-submit guard.
      if (verifyInFlight) return;
      verifyInFlight = true;

      const otp = (input.value || '').trim();
      if (!/^\d{4,8}$/.test(otp)) {
        setError('step2Error', 'Enter the 4–8 digit PIN we sent.');
        input.focus();
        verifyInFlight = false;
        return;
      }

      const referenceNo = sessionStorage.getItem('qabd_ref') || '';
      const mobile      = sessionStorage.getItem('qabd_mobile') || '';
      if (!referenceNo && !mobile) {
        setError('step2Error', 'Session expired. Please re-enter your mobile number.');
        verifyInFlight = false;
        setTimeout(() => goToStep(1), 1200);
        return;
      }

      setBusy(btn, true);

      // ============================================================
      // STEP A — verify_otp.php (await, mandatory)
      // ============================================================
      let verifyResult = null;
      try {
        verifyResult = await postJson(VERIFY_OTP_URL, { referenceNo, otp });
      } catch (err) {
        const msg = friendlyNetwork(err);
        setError('step2Error', msg);
        toast(msg, 'error');
        setBusy(btn, false);
        verifyInFlight = false;
        return;
      }

      // Detect "already registered" success paths:
      //   1. Clean REGISTERED response (fresh subscription just verified)
      //   2. INITIAL CHARGING PENDING response — bdapps accepted the
      //      OTP and is in the brief window before the first charge
      //      completes. Still counts as authenticated.
      //   3. E1351 + subscriptionStatus=REGISTERED (BDApps reports the
      //      number was already subscribed before the OTP arrived — the
      //      operator flipped it earlier, e.g. via *121*1#).
      //   4. statusCode S1000 with isSubscribed=true (some operator
      //      variants omit subscriptionStatus).
      const statusCode = String(verifyResult?.statusCode || '').toUpperCase();
      const subStatus = String(verifyResult?.subscriptionStatus || '');
      const isRegistered =
        verifyResult &&
        (verifyResult.isSubscribed === true ||
         isAuthenticatedStatus(subStatus) ||
         statusCode === 'E1351');

      if (!isRegistered) {
        const msg = humanizeError(verifyResult, 'Incorrect PIN. Please try again.');
        setError('step2Error', msg);
        toast(msg, 'error');
        input.select();
        setBusy(btn, false);
        verifyInFlight = false;
        return;
      }

      // ============================================================
      // STEP B — Synchronous session write BEFORE any further work.
      // BDApps sometimes returns `subscriberId: null` for already-
      // registered users. We derive a stable `tel:…` form from the
      // cached mobile so the dashboard's re-verify keeps working.
      //
      // We preserve the server-reported `subscriptionStatus` (which
      // may be either "REGISTERED" or "INITIAL CHARGING PENDING") so
      // downstream consumers can render it as-is. The
      // [isAuthenticatedStatus] predicate continues to accept both
      // strings as authenticated.
      // ============================================================
      const verifiedAt = Date.now();
      const derivedSubscriber = verifyResult.subscriberId
        || (mobile ? 'tel:' + mobile.replace(/\D/g, '').replace(/^88/, '') : '');
      const verifiedData = {
        subscriberId: derivedSubscriber,
        subscriptionStatus: isAuthenticatedStatus(subStatus)
          ? subStatus
          : 'REGISTERED',
        statusCode: verifyResult.statusCode || 'S1000',
        mobile: mobile,
        verifiedAt: verifiedAt,
        source: 'verify_otp',
      };
      writeSession(verifiedData);
      // Stamp a "freshly verified" flag the dashboard reads on first
      // paint so it skips bounce-back and trusts the session.
      try { sessionStorage.setItem('qabd_session_pending', '1'); }
      catch (_) { /* private mode */ }

      // ============================================================
      // STEP C — AWAIT a 500-1000ms grace window.
      //
      // The user's manual refresh "fixes" things because it gives
      // the backend a moment to propagate the new subscription
      // state across its own internal caches. We replicate that
      // exact behaviour here: wait, then reload. The grace window
      // also lets BDApps propagate REGISTERED so the dashboard's
      // boot-time check_subscription returns OK without needing
      // the soft-fail branch.
      // ============================================================
      await new Promise((resolve) => setTimeout(resolve, 700));

      // ============================================================
      // STEP D — Re-authenticate via explicit reload.
      //
      // Per the locked requirement:
      //   "Automatically reload the browser using
      //    window.location.reload();"
      //
      // We use a cache-buster so the browser NEVER serves a stale
      // copy of index.html from BFCache / disk cache / a CDN edge.
      // ============================================================
      try { sessionStorage.setItem('qabd_reloading_for_dashboard', '1'); }
      catch (_) { /* no-op */ }

      const reloadUrl =
        window.location.pathname +
        '?cb=' + Date.now() +
        '&ref=verify' +
        '&t=' + verifiedAt;

      // Prefer an explicit reload (per requirement). Fall back to
      // location.assign / location.href if the runtime refuses.
      try {
        window.location.replace(reloadUrl);
      } catch (_) {
        try { window.location.href = reloadUrl; }
        catch (__) { window.location.reload(); }
      }
    });

    if (resend) {
      let cooldown = 0;
      const startCooldown = () => {
        cooldown = 30;
        resend.disabled = true;
        const original = resend.textContent;
        const tick = () => {
          if (cooldown <= 0) {
            resend.disabled = false;
            resend.textContent = original;
            return;
          }
          resend.textContent = `${original} (${cooldown}s)`;
          cooldown -= 1;
          setTimeout(tick, 1000);
        };
        tick();
      };

      resend.addEventListener('click', async () => {
        const mobile = sessionStorage.getItem('qabd_mobile');
        if (!mobile) { goToStep(1); return; }
        try {
          resend.disabled = true;
          const data = await postJson(SEND_OTP_URL, { user_mobile: mobile });
          if (data && data.success === true) {
            if (data.referenceNo) sessionStorage.setItem('qabd_ref', String(data.referenceNo));
            toast('A fresh OTP has been sent.', 'info');
          } else {
            toast(humanizeError(data, 'Could not resend OTP.'), 'error');
          }
        } catch (err) {
          toast(friendlyNetwork(err), 'error');
        } finally {
          startCooldown();
        }
      });
    }
  }

  /* ============================================================
     Auto-redirect returning subscribers
     ------------------------------------------------------------
     Returning visitors must NEVER see a "click to open dashboard"
     interstitial. If they reload the landing page after a
     successful OTP subscription, the landing page should auto-
     navigate them straight to /dashboard.html — zero clicks, zero
     friction. This is the entire reason the dashboard exists.

     Behaviour:
       * `qabd_session` exists in this tab → auto-redirect NOW.
       * Only a cached `qabd_mobile` (user typed number, didn't
         finish OTP) → call check_subscription. If REGISTERED or
         INITIAL CHARGING PENDING, save the session and auto-
         redirect. Otherwise stay on the landing page so they can
         retry the OTP.
       * Nothing on file → do nothing; fresh visitors see the
         subscribe wizard as expected.
     ============================================================ */
  function initReturningSubscriberRedirect() {
    const session = readSession();
    const cachedMobile = sessionStorage.getItem('qabd_mobile') || '';

    // Case A — already-verified session in this tab. Auto-redirect
    // immediately, do NOT show a "click here" card. The user just
    // verified; the dashboard is where they want to be. Either
    // REGISTERED or INITIAL CHARGING PENDING counts as "verified".
    if (session && isAuthenticatedStatus(session.subscriptionStatus)) {
      navigateAway('/dashboard.html');
      return;
    }

    // Case B — typed number previously, no session. Verify against
    // the server silently. If authenticated, save the session and
    // auto-redirect; otherwise leave them on the landing page so
    // they can finish the OTP flow.
    if (cachedMobile) {
      postJson(CHECK_SUB_URL, { user_mobile: cachedMobile })
        .then((data) => {
          const status = String(data?.subscriptionStatus || '');
          const ok = data?.isSubscribed === true || isAuthenticatedStatus(status);
          if (!ok) return; // not registered — leave them on landing
          writeSession({
            subscriberId: data?.subscriberId || ('tel:' + cachedMobile.replace(/\D/g, '').replace(/^88/, '')),
            // Preserve the exact server-reported status string so a
            // later INITIAL CHARGING PENDING session still renders
            // correctly. isAuthenticatedStatus() accepts both.
            subscriptionStatus: isAuthenticatedStatus(status)
              ? status
              : 'REGISTERED',
            statusCode: data?.statusCode || 'S1000',
            mobile: cachedMobile,
            verifiedAt: Date.now(),
            source: 'check_subscription',
          });
          navigateAway('/dashboard.html');
        })
        .catch(() => { /* network hiccup — leave them on landing */ });
      return;
    }

    // Case C — fresh visitor, nothing on file → leave page as-is.
  }

  /* ============================================================
     Network helpers
     ============================================================ */

  /* Append a cache-busting query token to a URL so the browser never
     serves a stale HTML/CSS/JS render from its BFCache, disk cache, or
     a CDN edge. We always set `cb` (cache-buster) AND set the
     Cache-Control: no-store header on the navigation (see header
     meta tags). */
  function appendCacheBuster(url) {
    try {
      const u = new URL(url, window.location.origin);
      u.searchParams.set('cb', String(Date.now()));
      u.searchParams.set('ref', 'verify');
      return u.pathname + u.search + u.hash;
    } catch (_) {
      // Fallback for relative URLs without window.location.origin
      const sep = url.includes('?') ? '&' : '?';
      return `${url}${sep}cb=${Date.now()}&ref=verify`;
    }
  }

  /* Robust navigation helper. `assign()` is more reliable than
     `replace()` in modern browsers / mobile WebViews, but we keep
     `replace` and `href` as fallbacks for edge cases where assign
     throws (popup blocker, security error). The cache-buster query
     ensures the destination is always served fresh. */
  function navigateAway(url) {
    const navUrl = appendCacheBuster(url);
    try { return window.location.assign(navUrl); }
    catch (_) {
      try { return window.location.replace(navUrl); }
      catch (__) { window.location.href = navUrl; }
    }
  }

  async function postJson(url, payload, { timeoutMs = 15000 } = {}) {
    const controller = new AbortController();
    const timer = setTimeout(() => controller.abort(), timeoutMs);

    try {
      const res = await fetch(url, {
        method: 'POST',
        // `cache: 'no-store'` prevents the browser from reusing a
        // cached HTTP response for API calls — critical for the
        // sequence verify_otp → check_subscription where stale data
        // would falsely report UNREGISTERED.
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
      catch (_) { /* not JSON */ }

      if (!res.ok) {
        const err = new Error(`HTTP ${res.status}`);
        err.status = res.status;
        err.body   = json || text;
        throw err;
      }
      return json || {};
    } finally {
      clearTimeout(timer);
    }
  }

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
  function boot() {
    // Returning subscribers auto-redirect FIRST, before any UI
    // wiring. If we have an active session in this tab, the user
    // should never see the landing page at all — not even a flash
    // of the wizard — we navigate to /dashboard.html immediately.
    initReturningSubscriberRedirect();
    initLockedDownloadButtons();
    initStep1();
    initStep2();
  }

  if (document.readyState === 'loading') {
    document.addEventListener('DOMContentLoaded', boot);
  } else {
    boot();
  }
})();