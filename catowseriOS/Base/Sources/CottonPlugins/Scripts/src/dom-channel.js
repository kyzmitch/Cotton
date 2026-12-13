'use strict';

import { collectMediaElements, mediaElementUrls } from './media-element.js';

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
    if (root instanceof Element && root.shadowRoot) {
      observeRoot(root.shadowRoot);
    }
  }

  function handleMutations(records) {
    try {
      for (const record of records) {
        if (record.type === 'attributes' && record.target instanceof Element) {
          reportElement(record.target);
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

  observeRoot(document.documentElement);

  const runDeferredScan = () => observeRoot(document.documentElement);
  if (document.readyState === 'loading') {
    document.addEventListener('DOMContentLoaded', runDeferredScan, { once: true });
  } else {
    runDeferredScan();
  }

  const mediaEvents = ['loadstart', 'loadedmetadata', 'play'];
  for (const eventName of mediaEvents) {
    document.addEventListener(eventName, (event) => {
      try {
        if (event.target instanceof Element) {
          reportElement(event.target);
        }
      } catch (_error) {
        // Observational only.
      }
    }, true);
  }

  return { observeRoot };
}