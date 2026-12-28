'use strict';

import { createBridge } from './bridge.js';
import { installDomChannel } from './dom-channel.js';
import { installMediaHooks } from './media-hooks.js';
import { installNetworkHooks } from './network-hooks.js';
import { installResourceTimingChannel } from './resource-timing.js';
import { scheduleMarkupSnapshot } from './markup.js';
import { SourceRegistry } from './registry.js';
import { createReporter } from './reporting.js';
import {
  ensureCottonGlobal,
  installHandledHostCheck,
  installInstagramContract,
  installSnifferSwitch
} from './runtime.js';

export function installSniffer() {
  const cotton = ensureCottonGlobal();
  if (cotton.sniffer?.__installed) {
    return;
  }

  installInstagramContract(cotton);
  const isHandledHost = installHandledHostCheck(cotton);

  const bridge = createBridge(window.webkit);
  let channelsActive = true;
  let documentProtected = false;

  const context = {
    isActive() {
      return channelsActive && isHandledHost();
    },
    isProtected() {
      return documentProtected;
    }
  };

  const registry = new SourceRegistry({
    bridge,
    page: () => ({ url: window.location.href, title: document.title }),
    frame: () => ({
      url: window.location.href,
      isTop: window.top === window
    })
  });

  installSnifferSwitch(cotton, {
    onEnabledChange(enabled) {
      channelsActive = enabled;
      if (!enabled) {
        registry.reset();
      }
    }
  });

  const report = createReporter(registry, context);
  const reportMediaElement = (payload) => {
    report({
      url: payload.url,
      via: 'dom',
      poster: payload.posterURL,
      width: payload.width,
      height: payload.height,
      duration: payload.duration
    });
  };

  function startChannels() {
    if (navigator.requestMediaKeySystemAccess) {
      const nativeRequest = navigator.requestMediaKeySystemAccess.bind(navigator);
      navigator.requestMediaKeySystemAccess = function requestMediaKeySystemAccess(keySystem, supportedConfigurations) {
        documentProtected = true;
        registry.markAllProtected();
        return nativeRequest(keySystem, supportedConfigurations);
      };
    }

    installDomChannel({ reportMediaElement });
    installMediaHooks((candidate) => report({ ...candidate }));
    installNetworkHooks({
      report: (candidate) => report({ ...candidate }),
      relayInstagramJson(responseText, contentType) {
        if (!contentType || !contentType.toLowerCase().includes('json')) {
          return;
        }
        if (typeof cotton.ig.httpResponsHandler !== 'function') {
          return;
        }
        try {
          const json = JSON.parse(responseText);
          cotton.ig.httpResponsHandler(json);
        } catch (_error) {
          // Instagram relay only.
        }
      }
    });
    installResourceTimingChannel((candidate) => report({ ...candidate }));
    scheduleMarkupSnapshot({
      bridge,
      isActive: () => context.isActive(),
      isTopFrame: window.top === window
    });
  }

  Object.defineProperty(cotton.sniffer, '__installed', {
    value: true,
    enumerable: false
  });

  if (isHandledHost()) {
    startChannels();
  }
}