'use strict';

import { readBodyPrefix, shouldInspectManifest } from './reporting.js';

export function installNetworkHooks({ report, relayInstagramJson }) {
  if (typeof window.fetch === 'function') {
    const nativeFetch = window.fetch.bind(window);
    window.fetch = async function cottonFetch(input, init) {
      const requestUrl = typeof input === 'string' ? input : input.url;
      try {
        report({ url: requestUrl, via: 'network' });
      } catch (_error) {
        // Observational only.
      }

      const response = await nativeFetch(input, init);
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
    };
    Object.defineProperty(window.fetch, 'name', { value: 'fetch' });
  }

  const nativeOpen = XMLHttpRequest.prototype.open;
  XMLHttpRequest.prototype.open = function open(method, url, async, username, password) {
    this.__cottonRequestUrl = String(url);
    try {
      report({ url: this.__cottonRequestUrl, via: 'network' });
    } catch (_error) {
      // Observational only.
    }
    return nativeOpen.call(this, method, url, async, username, password);
  };

  const nativeSend = XMLHttpRequest.prototype.send;
  XMLHttpRequest.prototype.send = function send(body) {
    this.addEventListener('readystatechange', function onReadyState() {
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
    return nativeSend.call(this, body);
  };
}