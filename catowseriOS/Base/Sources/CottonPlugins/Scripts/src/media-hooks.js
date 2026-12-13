'use strict';

export function installMediaHooks(report) {
  const srcDescriptor = Object.getOwnPropertyDescriptor(HTMLMediaElement.prototype, 'src');
  if (srcDescriptor?.set) {
    Object.defineProperty(HTMLMediaElement.prototype, 'src', {
      configurable: true,
      enumerable: srcDescriptor.enumerable,
      get: srcDescriptor.get,
      set(value) {
        srcDescriptor.set.call(this, value);
        try {
          report({ url: String(value), via: 'media-hook' });
        } catch (_error) {
          // Observational only.
        }
      }
    });
  }

  const originalSetAttribute = Element.prototype.setAttribute;
  Element.prototype.setAttribute = function setAttribute(name, value) {
    originalSetAttribute.call(this, name, value);
    try {
      if (String(name).toLowerCase() === 'src') {
        const tag = this.tagName?.toLowerCase();
        if (tag === 'video' || tag === 'audio' || tag === 'source') {
          report({ url: String(value), via: 'media-hook' });
        }
      }
    } catch (_error) {
      // Observational only.
    }
  };

  if (typeof Audio === 'function') {
    const OriginalAudio = Audio;
    // eslint-disable-next-line no-global-assign
    window.Audio = function CottonAudio(url) {
      const instance = url === undefined
        ? new OriginalAudio()
        : new OriginalAudio(url);
      try {
        if (url !== undefined) {
          report({ url: String(url), via: 'media-hook' });
        }
      } catch (_error) {
        // Observational only.
      }
      return instance;
    };
    window.Audio.prototype = OriginalAudio.prototype;
  }
}