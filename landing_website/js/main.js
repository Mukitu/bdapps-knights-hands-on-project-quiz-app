/* ============================================================
   Quiz App BD — Landing Site main.js
   Handles:
     • Scroll-aware sticky header
     • Mobile nav toggle
     • Smooth-scroll for in-page anchors
     • Year stamp in footer
     • Reduced-motion detection
   ============================================================ */

(function () {
  'use strict';

  const $ = (sel, root = document) => root.querySelector(sel);
  const $$ = (sel, root = document) => Array.from(root.querySelectorAll(sel));

  const prefersReducedMotion =
    window.matchMedia &&
    window.matchMedia('(prefers-reduced-motion: reduce)').matches;

  /* ------------------------------------------------------------
     Footer year — keep it current
     ------------------------------------------------------------ */
  function stampYear() {
    const el = $('#year');
    if (el) el.textContent = String(new Date().getFullYear());
  }

  /* ------------------------------------------------------------
     Scroll-aware header
     ------------------------------------------------------------ */
  function initScrollHeader() {
    const header = $('#siteHeader');
    if (!header) return;

    const onScroll = () => {
      // 8px threshold so tiny scrolls don't flicker the shadow
      header.classList.toggle('is-scrolled', window.scrollY > 8);
    };
    onScroll();
    window.addEventListener('scroll', onScroll, { passive: true });
  }

  /* ------------------------------------------------------------
     Mobile nav toggle
     ------------------------------------------------------------ */
  function initNavToggle() {
    const toggle = $('#navToggle');
    const nav = $('#primaryNav');
    if (!toggle || !nav) return;

    function close() {
      toggle.setAttribute('aria-expanded', 'false');
      nav.classList.remove('is-open');
    }
    function open() {
      toggle.setAttribute('aria-expanded', 'true');
      nav.classList.add('is-open');
    }

    toggle.addEventListener('click', () => {
      const isOpen = toggle.getAttribute('aria-expanded') === 'true';
      if (isOpen) close();
      else open();
    });

    // Close on link click (single-page feel)
    nav.addEventListener('click', (e) => {
      if (e.target.tagName === 'A') close();
    });

    // Close on resize to desktop
    const mq = window.matchMedia('(min-width: 921px)');
    const onResize = () => { if (mq.matches) close(); };
    if (mq.addEventListener) mq.addEventListener('change', onResize);
    else if (mq.addListener) mq.addListener(onResize);

    // Close on Escape
    document.addEventListener('keydown', (e) => {
      if (e.key === 'Escape') close();
    });
  }

  /* ------------------------------------------------------------
     Smooth scroll (native already smooth via CSS, but ensure
     focus is moved for a11y when jumping to a section)
     ------------------------------------------------------------ */
  function initSmoothScroll() {
    $$('a[href^="#"]').forEach((a) => {
      a.addEventListener('click', (e) => {
        const id = a.getAttribute('href');
        if (!id || id === '#') return;
        const target = document.querySelector(id);
        if (!target) return;
        e.preventDefault();
        const headerH = ($('#siteHeader')?.offsetHeight) || 72;
        const y = target.getBoundingClientRect().top + window.scrollY - headerH + 1;
        window.scrollTo({
          top: y,
          behavior: prefersReducedMotion ? 'auto' : 'smooth',
        });
        // Move focus for keyboard users
        target.setAttribute('tabindex', '-1');
        target.focus({ preventScroll: true });
      });
    });
  }

  /* ------------------------------------------------------------
     FAQ chevron rotate is handled in CSS via [open] state.
     Optional enhancement: only allow one open at a time.
     ------------------------------------------------------------ */
  function initFAQAccordion() {
    const items = $$('.faq-item');
    if (items.length === 0) return;

    items.forEach((item) => {
      item.addEventListener('toggle', () => {
        if (!item.open) return;
        items.forEach((other) => {
          if (other !== item && other.open) other.open = false;
        });
      });
    });
  }

  /* ------------------------------------------------------------
     IntersectionObserver-based reveal (lightweight fade-up)
     Respects prefers-reduced-motion.
     ------------------------------------------------------------ */
  function initReveal() {
    if (prefersReducedMotion || !('IntersectionObserver' in window)) return;

    const targets = $$('.section, .feature-card, .category-card, .stat-card, .float-card, .contact-item');
    targets.forEach((el) => {
      el.style.opacity = '0';
      el.style.transform = 'translateY(14px)';
      el.style.transition = 'opacity 600ms cubic-bezier(0.22,1,0.36,1), transform 600ms cubic-bezier(0.22,1,0.36,1)';
    });

    const io = new IntersectionObserver((entries) => {
      entries.forEach((entry) => {
        if (entry.isIntersecting) {
          entry.target.style.opacity = '1';
          entry.target.style.transform = 'translateY(0)';
          io.unobserve(entry.target);
        }
      });
    }, { threshold: 0.08, rootMargin: '0px 0px -40px 0px' });

    targets.forEach((el) => io.observe(el));
  }

  /* ------------------------------------------------------------
     Boot
     ------------------------------------------------------------ */
  function boot() {
    stampYear();
    initScrollHeader();
    initNavToggle();
    initSmoothScroll();
    initFAQAccordion();
    initReveal();
  }

  if (document.readyState === 'loading') {
    document.addEventListener('DOMContentLoaded', boot);
  } else {
    boot();
  }
})();