'use strict';

const ALLOWED_SCHEMES = new Set(['http:', 'https:', 'blob:', 'cotton-test:']);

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
    if (!ALLOWED_SCHEMES.has(resolved.protocol)) {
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
    return ALLOWED_SCHEMES.has(new URL(url).protocol);
  } catch (_error) {
    return false;
  }
}