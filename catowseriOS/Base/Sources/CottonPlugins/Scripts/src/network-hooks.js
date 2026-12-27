'use strict';

import { readBodyPrefix, shouldInspectManifest } from './reporting.js';

function observeNativeFunction(nativeFn, observer) {
  return new Proxy(nativeFn, {
    apply(target, thisArg, args) {
      return observer(target, thisArg, args);
    }
  });
}

export function installNetworkHooks({ report, relayInstagramJson }) {
  if (typeof window.fetch === 'function') {
    window.fetch = observeNativeFunction(window.fetch, (target, thisArg, args) => {
      const input = args[0];
      const requestUrl = typeof input === 'string' ? input : input && input.url;
      try {
        report({ url: requestUrl, via: 'network' });
      } catch (_error) {
        // Observational only.
      }

      const responsePromise = Reflect.apply(target, thisArg, args);
      return Promise.resolve(responsePromise).then(async (response) => {
        try {
          const contentType = response.headers.get('content-type');
          report({ url: response.url || requestUrl, contentType, via: 'network' });
          if (shouldInspectManifest(requestUrl, contentType)) {
            const bodyPrefix = await readBodyPrefix(response);
            if (bodyPrefix) {
              report({
                url: response.url || requestUrl,
                contentType,
                bodyPrefix,
                via: 'network'
              });
            }
          }
        } catch (_error) {
          // Observational only.
        }
        return response;
      });
    });
  }

  const nativeOpen = XMLHttpRequest.prototype.open;
  XMLHttpRequest.prototype.open = observeNativeFunction(nativeOpen, (target, thisArg, args) => {
    thisArg.__cottonRequestUrl = String(args[1]);
    try {
      report({ url: thisArg.__cottonRequestUrl, via: 'network' });
    } catch (_error) {
      // Observational only.
    }
    return Reflect.apply(target, thisArg, args);
  });

  const nativeSend = XMLHttpRequest.prototype.send;
  XMLHttpRequest.prototype.send = observeNativeFunction(nativeSend, (target, thisArg, args) => {
    thisArg.addEventListener('readystatechange', function onReadyState() {
      if (this.readyState !== 4) {
        return;
      }
      try {
        const responseType = this.responseType || '';
        if (responseType && responseType !== 'text' && responseType !== '') {
          return;
        }
        const contentType = this.getResponseHeader('content-type');
        relayInstagramJson(this.responseText, contentType);
        report({
          url: this.responseURL || this.__cottonRequestUrl,
          contentType,
          via: 'network'
        });
      } catch (_error) {
        // Observational only.
      }
    });
    return Reflect.apply(target, thisArg, args);
  });
}
