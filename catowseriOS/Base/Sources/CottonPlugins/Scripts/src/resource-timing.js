'use strict';

const RESOURCE_INITIATORS = new Set([
  'video',
  'audio',
  'other',
  'fetch',
  'xmlhttprequest'
]);

export function installResourceTimingChannel(report) {
  if (typeof PerformanceObserver !== 'function') {
    return null;
  }

  const observer = new PerformanceObserver((list) => {
    try {
      for (const entry of list.getEntries()) {
        if (!RESOURCE_INITIATORS.has(entry.initiatorType)) {
          continue;
        }
        report({ url: entry.name, via: 'resource' });
      }
    } catch (_error) {
      // Observational only.
    }
  });

  observer.observe({ type: 'resource', buffered: true });
  return observer;
}