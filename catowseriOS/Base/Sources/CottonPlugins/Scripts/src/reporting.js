'use strict';

import { classify } from './classify.js';
import { absolutise } from './url.js';

const MAX_BODY_PREFIX_BYTES = 2 * 1024 * 1024;
const BODY_PREFIX_DECODE_BYTES = 256;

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
    const bytes = await readPrefixBytes(clone, BODY_PREFIX_DECODE_BYTES);
    if (!bytes) {
      return null;
    }
    return new TextDecoder('utf-8', { fatal: false }).decode(bytes);
  } catch (_error) {
    return null;
  }
}

async function readPrefixBytes(response, maxBytes) {
  if (response.body && typeof response.body.getReader === 'function') {
    const reader = response.body.getReader();
    const chunks = [];
    let total = 0;
    try {
      while (total < maxBytes) {
        const { done, value } = await reader.read();
        if (done) {
          break;
        }
        if (!value || value.byteLength === 0) {
          continue;
        }
        chunks.push(value);
        total += value.byteLength;
      }
    } finally {
      try {
        const cancellation = reader.cancel();
        if (cancellation && typeof cancellation.catch === 'function') {
          cancellation.catch(() => {});
        }
      } catch (_error) {
        // Clone is discarded either way.
      }
    }
    if (total === 0) {
      return new Uint8Array(0);
    }
    const out = new Uint8Array(Math.min(total, maxBytes));
    let offset = 0;
    for (const chunk of chunks) {
      const take = Math.min(chunk.byteLength, out.length - offset);
      out.set(chunk.subarray(0, take), offset);
      offset += take;
      if (offset >= out.length) {
        break;
      }
    }
    return out;
  }

  const buffer = await response.arrayBuffer();
  if (buffer.byteLength > MAX_BODY_PREFIX_BYTES) {
    return null;
  }
  return new Uint8Array(buffer.slice(0, maxBytes));
}

export function shouldInspectManifest(url, contentType) {
  const lower = String(url || '').toLowerCase();
  if (lower.includes('.m3u8') || lower.includes('.mpd')) {
    return true;
  }
  const type = String(contentType || '').toLowerCase();
  return type.includes('mpegurl') || type.includes('dash+xml');
}
