'use strict';

import { absolutise } from './url.js';

const MEDIA_TAGS = new Set(['video', 'audio', 'source']);

export function isMediaTagName(tagName) {
  return MEDIA_TAGS.has(String(tagName || '').toLowerCase());
}

export function collectMediaElements(root) {
  const elements = [];
  if (!(root instanceof Element)) {
    return elements;
  }
  if (isMediaTagName(root.tagName)) {
    elements.push(root);
  }
  root.querySelectorAll('video, audio, source').forEach((element) => {
    elements.push(element);
  });
  return elements;
}

/**
 * @returns {{ rawUrl: string, poster?: string, width?: number, height?: number, duration?: number }}
 */
export function readMediaElement(element) {
  const tag = element.tagName.toLowerCase();
  let rawUrl = '';

  if (element.currentSrc) {
    rawUrl = element.currentSrc;
  } else if (element.getAttribute('src')) {
    rawUrl = element.getAttribute('src');
  } else if (tag === 'video' || tag === 'audio') {
    const sourceChild = element.querySelector('source[src]');
    rawUrl = sourceChild?.getAttribute('src') || '';
  }

  const poster = element.getAttribute('poster') || undefined;
  const width = element.videoWidth > 0 ? element.videoWidth : undefined;
  const height = element.videoHeight > 0 ? element.videoHeight : undefined;
  const duration = Number.isFinite(element.duration) && element.duration > 0
    ? element.duration
    : undefined;

  return { rawUrl, poster, width, height, duration };
}

export function mediaElementUrls(element, baseURI = document.baseURI) {
  const { rawUrl, poster, width, height, duration } = readMediaElement(element);
  if (!rawUrl) {
    return null;
  }
  const url = absolutise(rawUrl, baseURI);
  if (!url) {
    return null;
  }
  const posterURL = poster ? absolutise(poster, baseURI) : undefined;
  return { url, posterURL, width, height, duration };
}