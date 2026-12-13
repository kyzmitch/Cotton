'use strict';

export function ensureCottonGlobal() {
  if (typeof window.__cotton__ !== 'undefined') {
    return window.__cotton__;
  }

  const cotton = {};
  Object.defineProperty(window, '__cotton__', {
    enumerable: false,
    configurable: false,
    writable: false,
    value: cotton
  });
  return cotton;
}

export function installInstagramContract(cotton) {
  if (cotton.ig) {
    return cotton.ig;
  }

  const ig = { enabled: false };
  Object.defineProperty(cotton, 'ig', {
    enumerable: false,
    configurable: false,
    writable: false,
    value: ig
  });
  Object.defineProperty(ig, 'setEnabled', {
    enumerable: false,
    configurable: false,
    writable: false,
    value(enabled) {
      if (enabled === ig.enabled) {
        return;
      }
      ig.enabled = enabled;
    }
  });
  return ig;
}

export function installHandledHostCheck(cotton) {
  if (cotton.isHandledHost) {
    return cotton.isHandledHost;
  }

  const isHandledHost = function isHandledHost() {
    return !window.location.hostname.includes('instagram.com');
  };
  Object.defineProperty(cotton, 'isHandledHost', {
    enumerable: false,
    configurable: false,
    writable: false,
    value: isHandledHost
  });
  return isHandledHost;
}

export function installSnifferSwitch(cotton, { onEnabledChange }) {
  let enabled = true;
  const sniffer = {};
  Object.defineProperty(cotton, 'sniffer', {
    enumerable: false,
    configurable: false,
    writable: false,
    value: sniffer
  });
  Object.defineProperty(sniffer, 'setEnabled', {
    enumerable: false,
    configurable: false,
    writable: false,
    value(nextEnabled) {
      if (nextEnabled === enabled) {
        return;
      }
      enabled = Boolean(nextEnabled);
      onEnabledChange(enabled);
    }
  });
  Object.defineProperty(sniffer, 'isEnabled', {
    enumerable: false,
    configurable: false,
    writable: false,
    value() {
      return enabled;
    }
  });
  return {
    isEnabled() {
      return enabled;
    }
  };
}