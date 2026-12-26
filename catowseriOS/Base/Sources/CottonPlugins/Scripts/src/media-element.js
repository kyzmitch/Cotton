'use strict';

import { absolutise } from './url.js';

const MEDIA_TAGS = new Set(['video', 'audio', 'source']);

export function isMediaTagName(tagName) {
  return MEDIA_TAGS.has(String(tagName || '').toLowerCase());
}

function queryScope(root) {
  if (root instanceof Element || root instanceof Document || root instanceof DocumentFragment) {
    return root;
  }
  return null;
}

/**
 * Visit every open shadow root under `root`, including nested hosts.
 * @param {ParentNode} root
 * @param {(shadowRoot: ShadowRoot) => void} callback
 */
export function forEachOpenShadowRoot(root, callback) {
  const scope = queryScope(root);
  if (!scope) {
    return;
  }
  if (root instanceof Element && root.shadowRoot) {
    callback(root.shadowRoot);
    forEachOpenShadowRoot(root.shadowRoot, callback);
  }
  if (typeof scope.querySelectorAll !== 'function') {
    return;
  }
  scope.querySelectorAll('*').forEach((element) => {
    if (element.shadowRoot) {
      callback(element.shadowRoot);
      forEachOpenShadowRoot(element.shadowRoot, callback);
    }
  });
}

export function collectMediaElements(root) {
  const elements = [];
  const scope = queryScope(root);
  if (!scope) {
    return elements;
  }
  if (root instanceof Element && isMediaTagName(root.tagName)) {
    elements.push(root);
  }
  if (typeof scope.querySelectorAll === 'function') {
    scope.querySelectorAll('video, audio, source').forEach((element) => {
      elements.push(element);
    });
  }
  forEachOpenShadowRoot(root, (shadowRoot) => {
    collectMediaElements(shadowRoot).forEach((element) => {
      elements.push(element);
    });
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
  if (!element || !isMediaTagName(element.tagName)) {
    return null;
  }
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
