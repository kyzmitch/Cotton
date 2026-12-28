'use strict';

const PRUNE_SELECTORS = 'script, style, noscript, template, svg';
const MAX_MARKUP_CHARS = 1_000_000;
const MARKUP_DELAY_MS = 1000;

export function scheduleMarkupSnapshot({ bridge, isActive, isTopFrame }) {
  if (!isTopFrame) {
    return;
  }

  window.addEventListener('load', () => {
    window.setTimeout(() => {
      try {
        if (!isActive()) {
          return;
        }
        if (!document.querySelector('video, audio, source')) {
          return;
        }

        const clone = document.documentElement.cloneNode(true);
        clone.querySelectorAll(PRUNE_SELECTORS).forEach((node) => node.remove());
        const htmlString = clone.outerHTML;
        if (htmlString.length > MAX_MARKUP_CHARS) {
          return;
        }

        bridge.postHtml({
          v: 1,
          pageURL: window.location.href,
          baseURI: document.baseURI,
          title: document.title,
          htmlString
        });
      } catch (_error) {
        // Observational only.
      }
    }, MARKUP_DELAY_MS);
  }, { once: true });
}