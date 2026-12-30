"use strict";

(() => {
  const header = document.querySelector(".site-header");
  const scroller = document.querySelector(".page-scroll");
  const reducedMotion = matchMedia("(prefers-reduced-motion: reduce)");
  let frame = 0;

  function cancelScroll() {
    cancelAnimationFrame(frame);
    frame = 0;
  }

  function positionOf(section) {
    const top = scroller.scrollTop + section.getBoundingClientRect().top - scroller.getBoundingClientRect().top;
    return Math.max(0, Math.min(top, scroller.scrollHeight - scroller.clientHeight));
  }

  function sectionFromHash(hash) {
    const section = document.getElementById(hash.slice(1));
    return section?.matches("main > section") ? section : null;
  }

  function scrollToSection(section) {
    cancelScroll();
    const start = scroller.scrollTop;
    const distance = positionOf(section) - start;
    if (reducedMotion.matches || Math.abs(distance) < 1) {
      scroller.scrollTop = positionOf(section);
      return;
    }

    const duration = Math.min(700, 320 + Math.abs(distance) * 0.15);
    const started = performance.now();
    function advance(now) {
      const progress = Math.max(0, Math.min(1, (now - started) / duration));
      if (progress === 1 || reducedMotion.matches) {
        scroller.scrollTop = positionOf(section);
        frame = 0;
        return;
      }
      scroller.scrollTop = start + distance * (1 - (1 - progress) ** 3);
      frame = requestAnimationFrame(advance);
    }
    frame = requestAnimationFrame(advance);
  }

  header.addEventListener("click", event => {
    if (event.defaultPrevented || event.button !== 0 || event.metaKey || event.ctrlKey || event.shiftKey || event.altKey) return;
    const link = event.target.closest('a[href^="#"]');
    if (!link) return;
    const section = sectionFromHash(link.hash);
    if (!section) return;

    event.preventDefault();
    if (location.hash !== link.hash) {
      if (!sectionFromHash(location.hash)) {
        history.replaceState({ scrollTop: scroller.scrollTop }, "");
      }
      history.pushState(null, "", link.hash);
    }
    section.focus({ preventScroll: true });
    scrollToSection(section);
  });

  window.addEventListener("popstate", event => {
    cancelScroll();
    const section = sectionFromHash(location.hash);
    const savedTop = event.state?.scrollTop;
    if (!section && !Number.isFinite(savedTop)) return;

    // Apply the anchor after the browser restores the previous scroll offset.
    frame = requestAnimationFrame(() => {
      section?.focus({ preventScroll: true });
      scroller.scrollTop = section ? positionOf(section) : savedTop;
      frame = 0;
    });
  });
  window.addEventListener("pageshow", () => {
    const section = sectionFromHash(location.hash);
    if (section) scroller.scrollTop = positionOf(section);
  });
  document.addEventListener("pointerdown", cancelScroll, { passive: true });
  document.addEventListener("wheel", cancelScroll, { passive: true });
  document.addEventListener("keydown", event => {
    if (["ArrowDown", "ArrowUp", "PageDown", "PageUp", "Home", "End", " ", "Escape"].includes(event.key)) cancelScroll();
  });
})();
