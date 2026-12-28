'use strict';

import { collectMediaElements, forEachOpenShadowRoot, isMediaTagName, mediaElementUrls } from './media-element.js';

export function installDomChannel({ reportMediaElement }) {
  const observedRoots = new WeakSet();

  function reportElement(element) {
    const payload = mediaElementUrls(element);
    if (!payload) {
      return;
    }
    reportMediaElement(payload);
  }

  function scanRoot(root) {
    collectMediaElements(root).forEach(reportElement);
    forEachOpenShadowRoot(root, (shadowRoot) => {
      observeRoot(shadowRoot);
    });
  }

  function handleMutations(records) {
    try {
      for (const record of records) {
        if (record.type === 'attributes' && record.target instanceof Element) {
          if (isMediaTagName(record.target.tagName)) {
            reportElement(record.target);
          }
          continue;
        }
        for (const node of record.addedNodes) {
          if (node instanceof Element) {
            scanRoot(node);
          }
        }
      }
    } catch (_error) {
      // Observational only.
    }
  }

  function observeRoot(root) {
    if (!(root instanceof Element || root instanceof DocumentFragment)) {
      return;
    }
    if (observedRoots.has(root)) {
      scanRoot(root);
      return;
    }
    observedRoots.add(root);

    const observer = new MutationObserver(handleMutations);
    observer.observe(root, {
      attributes: true,
      attributeFilter: ['src'],
      childList: true,
      subtree: true
    });

    scanRoot(root);
  }

  function installAttachShadowHook() {
    const originalAttachShadow = Element.prototype.attachShadow;
    if (typeof originalAttachShadow !== 'function') {
      return;
    }
    Element.prototype.attachShadow = function attachShadow(init) {
      const shadowRoot = originalAttachShadow.call(this, init);
      try {
        if (!init || init.mode === 'open') {
          observeRoot(shadowRoot);
        }
      } catch (_error) {
        // Observational only.
      }
      return shadowRoot;
    };
  }

  installAttachShadowHook();
  observeRoot(document.documentElement);

  const runDeferredScan = () => scanRoot(document.documentElement);
  if (document.readyState === 'loading') {
    document.addEventListener('DOMContentLoaded', runDeferredScan, { once: true });
  } else {
    runDeferredScan();
  }
  window.addEventListener('load', runDeferredScan, { once: true });

  const mediaEvents = ['loadstart', 'loadedmetadata', 'play'];
  for (const eventName of mediaEvents) {
    document.addEventListener(eventName, (event) => {
      try {
        if (event.target instanceof Element && isMediaTagName(event.target.tagName)) {
          reportElement(event.target);
        }
      } catch (_error) {
        // Observational only.
      }
    }, true);
  }

  return { observeRoot };
}