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
        const preStatus = String(precheck?.subscriptionStatus || '').toUpperCase();
        const alreadyMember =
          precheck?.isSubscribed === true ||
          preStatus === 'REGISTERED' ||
          String(precheck?.statusCode || '').toUpperCase() === 'E1351';
        if (alreadyMember) {
          sessionStorage.setItem('qabd_mobile', fullMobile);
          writeSession({
            subscriberId: precheck?.subscriberId ||
              ('tel:' + fullMobile.replace(/\D/g, '').replace(/^88/, '')),
            subscriptionStatus: 'REGISTERED',
            statusCode: precheck?.statusCode || 'S1000',
            mobile: fullMobile,
            verifiedAt: Date.now(),
            source: 'check_subscription',
          });
          toast("You're already subscribed — opening your dashboard…", 'success', 1800);
          setTimeout(() => {
            try { window.location.replace(DASHBOARD_URL); }
            catch (_) { window.location.href = DASHBOARD_URL; }
          }, 400);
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
          // and refresh subscriberId.
          writeSession({
            subscriberId: data?.subscriberId || ('tel:' + fullMobile.replace(/\D/g, '').replace(/^88/, '')),
            subscriptionStatus: 'REGISTERED',
            statusCode: reqStatus || 'S1000',
            mobile: fullMobile,
            verifiedAt: Date.now(),
            source: alreadyRegistered ? 'send_otp_e1351' : 'verify_otp',
          });

          if (alreadyRegistered) {
            // User is already subscribed — skip the OTP wizard, send
            // them straight to the dashboard.
            toast('You\'re already subscribed — opening your dashboard…', 'success', 1800);
            setTimeout(() => {
              try { window.location.replace(DASHBOARD_URL); }
              catch (_) { window.location.href = DASHBOARD_URL; }
            }, 500);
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
     ============================================================ */
  function initStep2() {
    const form    = $('#otpVerifyForm');
    const input   = $('#otpInput');
    const btn     = $('#verifyOtpBtn');
    const resend  = $('#resendBtn');
    if (!form || !input || !btn) return;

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

      const otp = (input.value || '').trim();
      if (!/^\d{4,8}$/.test(otp)) {
        setError('step2Error', 'Enter the 4–8 digit PIN we sent.');
        input.focus();
        return;
      }

      const referenceNo = sessionStorage.getItem('qabd_ref') || '';
      const mobile      = sessionStorage.getItem('qabd_mobile') || '';
      if (!referenceNo && !mobile) {
        setError('step2Error', 'Session expired. Please re-enter your mobile number.');
        setTimeout(() => goToStep(1), 1200);
        return;
      }

      setBusy(btn, true);
      try {
        const data = await postJson(VERIFY_OTP_URL, { referenceNo, otp });

        // Detect "already registered" success paths:
        //   1. Clean REGISTERED response (fresh subscription just verified)
        //   2. E1351 + subscriptionStatus=REGISTERED (BDApps reports the
        //      number was already subscribed before the OTP arrived — the
        //      operator flipped it earlier, e.g. via *121*1#).
        //   3. statusCode S1000 with isSubscribed=true (some operator
        //      variants omit subscriptionStatus).
        const statusCode = String(data?.statusCode || '').toUpperCase();
        const subStatus = String(data?.subscriptionStatus || '').toUpperCase();
        const isRegistered =
          data &&
          (data.isSubscribed === true ||
           subStatus === 'REGISTERED' ||
           statusCode === 'E1351'); // already-registered → treat as success

        if (isRegistered) {
          // Persist the session payload so /dashboard.html can read it.
          // Note: BDApps sometimes returns `subscriberId: null` for
          // already-registered users. We derive a stable `tel:…` form
          // from the cached mobile so the dashboard's later
          // /check_subscription re-verify keeps working.
          const derivedSubscriber = data.subscriberId
            || (mobile ? 'tel:' + mobile.replace(/\D/g, '').replace(/^88/, '') : '');
          writeSession({
            subscriberId: derivedSubscriber,
            subscriptionStatus: 'REGISTERED',
            statusCode: data.statusCode || 'S1000',
            mobile: mobile,
            verifiedAt: Date.now(),
            source: 'verify_otp',
          });

          toast('Subscription activated! Opening dashboard…', 'success', 1800);

          // Reveal step 3 (it carries a "Open my dashboard" CTA as a
          // fallback in case the auto-redirect is blocked). Then
          // auto-navigate to /dashboard.html — that is the ONLY page
          // where the APK download anchor lives.
          goToStep(3);
          // Use a short delay so the success state animation lands.
          setTimeout(() => {
            // Prefer `replace()` so the back button doesn't return the
            // user to a half-blanked wizard form.
            try { window.location.replace(DASHBOARD_URL); }
            catch (_) { window.location.href = DASHBOARD_URL; }
          }, 700);
        } else {
          const msg = humanizeError(data, 'Incorrect PIN. Please try again.');
          setError('step2Error', msg);
          toast(msg, 'error');
          input.select();
        }
      } catch (err) {
        const msg = friendlyNetwork(err);
        setError('step2Error', msg);
        toast(msg, 'error');
      } finally {
        setBusy(btn, false);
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
     Step 3 — Lightweight "redirecting…" state
     (real destination is /dashboard.html)
     ============================================================ */
  function initStep3() {
    const btn = $('#successRedirectBtn');
    if (btn) {
      btn.addEventListener('click', (e) => {
        e.preventDefault();
        try { window.location.replace(btn.getAttribute('href') || DASHBOARD_URL); }
        catch (_) { window.location.href = DASHBOARD_URL; }
      });
    }
  }

  /* ============================================================
     Subscriber CTA
     ------------------------------------------------------------
     Inline unsubscribe removed — cancellation now lives in
     /dashboard.html as a one-click action. We DO, however, want
     returning subscribers to land straight back on their dashboard
     instead of fumbling with the OTP form again. So:
       * If a `qabd_session` already exists in this tab, reveal the
         "already subscribed" card with a button that jumps to the
         dashboard.
       * If a `qabd_mobile` is cached (user typed their number but
         left before completing OTP), call `check_subscription.php`
         to confirm REGISTERED and reveal the card.
       * Otherwise the card stays hidden — fresh visitors shouldn't
         see it.
     ============================================================ */
  function initSubscriberCta() {
    const card = $('#subscriberCta');
    if (!card) return;
    const session = readSession();
    const cachedMobile = sessionStorage.getItem('qabd_mobile') || '';

    function reveal() { card.hidden = false; }
    function hide()   { card.hidden = true; }

    // Always wire the button — even when the card is hidden we may
    // reveal it asynchronously below.
    const btn = $('#subscriberCtaBtn');
    if (btn) {
      btn.addEventListener('click', (e) => {
        e.preventDefault();
        try { window.location.replace(btn.getAttribute('href') || '/dashboard.html'); }
        catch (_) { window.location.href = '/dashboard.html'; }
      });
    }

    // Case A — already-verified session in this tab.
    if (session && session.subscriptionStatus === 'REGISTERED') {
      reveal();
      return;
    }

    // Case B — no session, but a previously-typed mobile number.
    // Verify against the server silently — if REGISTERED, we
    // auto-save a session and reveal the card; otherwise hide it.
    if (cachedMobile) {
      // Don't block the page — fire-and-forget server check.
      postJson(CHECK_SUB_URL, { user_mobile: cachedMobile })
        .then((data) => {
          const status = String(data?.subscriptionStatus || '').toUpperCase();
          if (data?.isSubscribed === true || status === 'REGISTERED') {
            writeSession({
              subscriberId: data?.subscriberId || ('tel:' + cachedMobile.replace(/\D/g, '').replace(/^88/, '')),
              subscriptionStatus: 'REGISTERED',
              statusCode: data?.statusCode || 'S1000',
              mobile: cachedMobile,
              verifiedAt: Date.now(),
              source: 'check_subscription',
            });
            reveal();
          } else {
            hide();
          }
        })
        .catch(() => { hide(); });
      return;
    }

    // Case C — nothing on file → stay hidden.
    hide();
  }

  /* ============================================================
     Network helpers
     ============================================================ */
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
    initLockedDownloadButtons();
    initStep1();
    initStep2();
    initStep3();
    initSubscriberCta();
  }

  if (document.readyState === 'loading') {
    document.addEventListener('DOMContentLoaded', boot);
  } else {
    boot();
  }
})();