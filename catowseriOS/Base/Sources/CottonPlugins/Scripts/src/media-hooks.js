'use strict';

export function installMediaHooks(report) {
  const srcDescriptor = Object.getOwnPropertyDescriptor(HTMLMediaElement.prototype, 'src');
  if (srcDescriptor?.set) {
    Object.defineProperty(HTMLMediaElement.prototype, 'src', {
      configurable: true,
      enumerable: srcDescriptor.enumerable,
      get: srcDescriptor.get,
      set src(value) {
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
  Element.prototype.setAttribute = new Proxy(originalSetAttribute, {
    apply(target, thisArg, args) {
      const result = Reflect.apply(target, thisArg, args);
      try {
        if (String(args[0]).toLowerCase() === 'src') {
          const tag = thisArg.tagName?.toLowerCase();
          if (tag === 'video' || tag === 'audio' || tag === 'source') {
            report({ url: String(args[1]), via: 'media-hook' });
          }
        }
      } catch (_error) {
        // Observational only.
      }
      return result;
    }
  });

  if (typeof Audio === 'function') {
    const OriginalAudio = Audio;
    // eslint-disable-next-line no-global-assign
    window.Audio = new Proxy(OriginalAudio, {
      construct(target, args, newTarget) {
        const instance = Reflect.construct(target, args, newTarget);
        try {
          if (args.length > 0 && args[0] !== undefined) {
            report({ url: String(args[0]), via: 'media-hook' });
          }
        } catch (_error) {
          // Observational only.
        }
        return instance;
      }
    });
  }
}
