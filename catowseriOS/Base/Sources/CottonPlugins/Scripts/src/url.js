'use strict';

const PRODUCTION_SCHEMES = new Set(['http:', 'https:', 'blob:']);

function isCottonTestDocument() {
  try {
    if (typeof location !== 'undefined' && location.protocol === 'cotton-test:') {
      return true;
    }
    if (typeof document !== 'undefined' && String(document.baseURI || '').startsWith('cotton-test:')) {
      return true;
    }
  } catch (_error) {
    return false;
  }
  return false;
}

/**
 * Production pages may only report `http`, `https`, and `blob`.
 * The WKWebView fixture harness serves media on `cotton-test:`.
 * @param {string} protocol
 * @returns {boolean}
 */
export function isAllowedMediaProtocol(protocol) {
  if (PRODUCTION_SCHEMES.has(protocol)) {
    return true;
  }
  return protocol === 'cotton-test:' && isCottonTestDocument();
}

/**
 * Resolve `url` against `baseURL`, strip the fragment, and reject unsupported schemes.
 * @returns {string|null}
 */
export function absolutise(url, baseURL) {
  if (url == null || url === '') {
    return null;
  }
  try {
    const resolved = new URL(String(url), baseURL);
    if (!isAllowedMediaProtocol(resolved.protocol)) {
      return null;
    }
    resolved.hash = '';
    return resolved.href;
  } catch (_error) {
    return null;
  }
}

export function isAllowedScheme(url) {
  try {
    return isAllowedMediaProtocol(new URL(url).protocol);
  } catch (_error) {
    return false;
  }
}
