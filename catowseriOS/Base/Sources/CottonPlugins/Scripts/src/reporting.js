'use strict';

import { classify } from './classify.js';
import { absolutise } from './url.js';

const MAX_BODY_PREFIX_BYTES = 2 * 1024 * 1024;

export function createReporter(registry, context) {
  return function reportCandidate({
    url,
    contentType = null,
    bodyPrefix = null,
    via,
    poster,
    width,
    height,
    duration
  }) {
    if (!context.isActive()) {
      return;
    }

    const absolute = absolutise(url, document.baseURI);
    if (!absolute) {
      return;
    }

    const classified = classify({ url: absolute, contentType, bodyPrefix });
    if (!classified) {
      return;
    }

    registry.add({
      url: absolute,
      kind: classified.kind,
      mime: classified.mime,
      via,
      poster: poster ? absolutise(poster, document.baseURI) || undefined : undefined,
      width,
      height,
      duration,
      protected: context.isProtected()
    });
  };
}

export async function readBodyPrefix(response) {
  try {
    const lengthHeader = response.headers.get('content-length');
    if (lengthHeader && Number(lengthHeader) > MAX_BODY_PREFIX_BYTES) {
      return null;
    }
    const clone = response.clone();
    const buffer = await clone.arrayBuffer();
    if (buffer.byteLength > MAX_BODY_PREFIX_BYTES) {
      return null;
    }
    const bytes = new Uint8Array(buffer.slice(0, 256));
    return new TextDecoder('utf-8', { fatal: false }).decode(bytes);
  } catch (_error) {
    return null;
  }
}

export function shouldInspectManifest(url, contentType) {
  const lower = String(url || '').toLowerCase();
  if (lower.includes('.m3u8') || lower.includes('.mpd')) {
    return true;
  }
  const type = String(contentType || '').toLowerCase();
  return type.includes('mpegurl') || type.includes('dash+xml');
}