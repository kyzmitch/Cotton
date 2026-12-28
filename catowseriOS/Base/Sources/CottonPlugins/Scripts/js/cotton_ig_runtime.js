"use strict";
(() => {
  function ensureCottonGlobal() {
    if (typeof window.__cotton__ !== "undefined") {
      return window.__cotton__;
    }

    const cotton = {};
    Object.defineProperty(window, "__cotton__", {
      enumerable: false,
      configurable: false,
      writable: false,
      value: cotton
    });
    return cotton;
  }

  function installInstagramContract(cotton) {
    if (cotton.ig) {
      return cotton.ig;
    }

    const ig = { enabled: false };
    Object.defineProperty(cotton, "ig", {
      enumerable: false,
      configurable: false,
      writable: false,
      value: ig
    });
    Object.defineProperty(ig, "setEnabled", {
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

  function installHandledHostCheck(cotton) {
    if (cotton.isHandledHost) {
      return cotton.isHandledHost;
    }

    const isHandledHost = function isHandledHost() {
      return !window.location.hostname.includes("instagram.com");
    };
    Object.defineProperty(cotton, "isHandledHost", {
      enumerable: false,
      configurable: false,
      writable: false,
      value: isHandledHost
    });
    return isHandledHost;
  }

  const cotton = ensureCottonGlobal();
  installInstagramContract(cotton);
  installHandledHostCheck(cotton);
})();
