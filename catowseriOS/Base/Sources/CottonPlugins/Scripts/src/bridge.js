'use strict';

/**
 * Captures the native handler once and sends serialised JSON-string messages.
 * @param {typeof webkit} webkitGlobal
 * @returns {{ postMediaSources: Function, postHtml: Function, log: Function }}
 */
export function createBridge(webkitGlobal) {
  const postMessage = webkitGlobal?.messageHandlers?.cottonHandler?.postMessage?.bind(
    webkitGlobal.messageHandlers.cottonHandler
  );

  function sendEnvelope(key, value) {
    if (!postMessage) {
      return;
    }
    try {
      postMessage({ [key]: JSON.stringify(value) });
    } catch (_error) {
      // Swallow errors so page scripts never see bridge failures.
    }
  }

  return {
    postMediaSources(envelope) {
      sendEnvelope('mediaSources', envelope);
    },
    postHtml(payload) {
      sendEnvelope('html', payload);
    },
    log(message) {
      if (!postMessage) {
        return;
      }
      try {
        postMessage({ log: String(message) });
      } catch (_error) {
        // Side channel only.
      }
    }
  };
}