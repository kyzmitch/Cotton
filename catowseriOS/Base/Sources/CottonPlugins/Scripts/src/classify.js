'use strict';

import { isAllowedMediaProtocol } from './url.js';

const HLS_EXTENSIONS = new Set(['m3u8']);
const DASH_EXTENSIONS = new Set(['mpd']);
const SEGMENT_EXTENSIONS = new Set(['ts', 'm4s', 'cmfv', 'cmfa', 'm4i']);
const PROGRESSIVE_EXTENSIONS = new Set([
  'mp4', 'm4v', 'mov', 'webm', 'mkv', 'mp3', 'm4a', 'aac', 'ogg'
]);

const HLS_CONTENT_TYPES = new Set([
  'application/vnd.apple.mpegurl',
  'application/x-mpegurl',
  'application/mpegurl'
]);
const DASH_CONTENT_TYPES = new Set(['application/dash+xml']);

/**
 * @typedef {{ url: string, contentType?: string|null, bodyPrefix?: string|null }} ClassifyInput
 * @typedef {{ kind: 'hls'|'dash'|'progressive'|'blob', mime: string|null }} ClassifyResult
 */

/**
 * @param {ClassifyInput} input
 * @returns {ClassifyResult|null}
 */
export function classify({ url, contentType = null, bodyPrefix = null }) {
  if (!url) {
    return null;
  }

  let parsed;
  try {
    parsed = new URL(url);
  } catch (_error) {
    return null;
  }

  if (parsed.protocol === 'blob:') {
    return { kind: 'blob', mime: null };
  }

  if (!isAllowedMediaProtocol(parsed.protocol)) {
    return null;
  }

  const normalisedType = normaliseContentType(contentType);
  const extension = extensionOf(parsed.pathname);
  const body = bodyPrefix == null ? '' : String(bodyPrefix).trimStart();

  if (SEGMENT_EXTENSIONS.has(extension)) {
    return null;
  }

  if (isHls(extension, normalisedType, body)) {
    return { kind: 'hls', mime: normalisedType || 'application/vnd.apple.mpegurl' };
  }

  if (isDash(extension, normalisedType, body)) {
    return { kind: 'dash', mime: normalisedType || 'application/dash+xml' };
  }

  if (isProgressive(extension, normalisedType)) {
    return { kind: 'progressive', mime: normalisedType || mimeFromExtension(extension) };
  }

  return null;
}

function normaliseContentType(contentType) {
  if (!contentType) {
    return null;
  }
  return String(contentType).split(';')[0].trim().toLowerCase();
}

function extensionOf(pathname) {
  const lastSegment = pathname.split('/').pop() || '';
  const dotIndex = lastSegment.lastIndexOf('.');
  if (dotIndex === -1) {
    return '';
  }
  return lastSegment.slice(dotIndex + 1).toLowerCase();
}

function isHls(extension, contentType, bodyPrefix) {
  if (HLS_EXTENSIONS.has(extension)) {
    return true;
  }
  if (contentType && HLS_CONTENT_TYPES.has(contentType)) {
    return true;
  }
  return bodyPrefix.startsWith('#EXTM3U');
}

function isDash(extension, contentType, bodyPrefix) {
  if (DASH_EXTENSIONS.has(extension)) {
    return true;
  }
  if (contentType && DASH_CONTENT_TYPES.has(contentType)) {
    return true;
  }
  return bodyPrefix.startsWith('<MPD');
}

function isProgressive(extension, contentType) {
  if (contentType) {
    if (contentType.startsWith('video/') || contentType.startsWith('audio/')) {
      return true;
    }
  }
  return PROGRESSIVE_EXTENSIONS.has(extension);
}

function mimeFromExtension(extension) {
  switch (extension) {
    case 'mp4':
    case 'm4v':
      return 'video/mp4';
    case 'webm':
      return 'video/webm';
    case 'mp3':
      return 'audio/mpeg';
    case 'm4a':
      return 'audio/mp4';
    case 'aac':
      return 'audio/aac';
    default:
      return null;
  }
}