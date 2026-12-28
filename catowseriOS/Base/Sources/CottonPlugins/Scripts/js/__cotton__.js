"use strict";
(() => {
  // src/bridge.js
  function createBridge(webkitGlobal) {
    var _a, _b, _c;
    const postMessage = (_c = (_b = (_a = webkitGlobal == null ? void 0 : webkitGlobal.messageHandlers) == null ? void 0 : _a.cottonHandler) == null ? void 0 : _b.postMessage) == null ? void 0 : _c.bind(
      webkitGlobal.messageHandlers.cottonHandler
    );
    function sendEnvelope(key, value) {
      if (!postMessage) {
        return;
      }
      try {
        postMessage({ [key]: JSON.stringify(value) });
      } catch (_error) {
      }
    }
    return {
      postMediaSources(envelope) {
        sendEnvelope("mediaSources", envelope);
      },
      postHtml(payload) {
        sendEnvelope("html", payload);
      },
      log(message) {
        if (!postMessage) {
          return;
        }
        try {
          postMessage({ log: String(message) });
        } catch (_error) {
        }
      }
    };
  }

  // src/url.js
  var PRODUCTION_SCHEMES = /* @__PURE__ */ new Set(["http:", "https:", "blob:"]);
  function isCottonTestDocument() {
    try {
      if (typeof location !== "undefined" && location.protocol === "cotton-test:") {
        return true;
      }
      if (typeof document !== "undefined" && String(document.baseURI || "").startsWith("cotton-test:")) {
        return true;
      }
    } catch (_error) {
      return false;
    }
    return false;
  }
  function isAllowedMediaProtocol(protocol) {
    if (PRODUCTION_SCHEMES.has(protocol)) {
      return true;
    }
    return protocol === "cotton-test:" && isCottonTestDocument();
  }
  function absolutise(url, baseURL) {
    if (url == null || url === "") {
      return null;
    }
    try {
      const resolved = new URL(String(url), baseURL);
      if (!isAllowedMediaProtocol(resolved.protocol)) {
        return null;
      }
      resolved.hash = "";
      return resolved.href;
    } catch (_error) {
      return null;
    }
  }

  // src/media-element.js
  var MEDIA_TAGS = /* @__PURE__ */ new Set(["video", "audio", "source"]);
  function isMediaTagName(tagName) {
    return MEDIA_TAGS.has(String(tagName || "").toLowerCase());
  }
  function queryScope(root) {
    if (root instanceof Element || root instanceof Document || root instanceof DocumentFragment) {
      return root;
    }
    return null;
  }
  function forEachOpenShadowRoot(root, callback) {
    const scope = queryScope(root);
    if (!scope) {
      return;
    }
    if (root instanceof Element && root.shadowRoot) {
      callback(root.shadowRoot);
      forEachOpenShadowRoot(root.shadowRoot, callback);
    }
    if (typeof scope.querySelectorAll !== "function") {
      return;
    }
    scope.querySelectorAll("*").forEach((element) => {
      if (element.shadowRoot) {
        callback(element.shadowRoot);
        forEachOpenShadowRoot(element.shadowRoot, callback);
      }
    });
  }
  function collectMediaElements(root) {
    const elements = [];
    const scope = queryScope(root);
    if (!scope) {
      return elements;
    }
    if (root instanceof Element && isMediaTagName(root.tagName)) {
      elements.push(root);
    }
    if (typeof scope.querySelectorAll === "function") {
      scope.querySelectorAll("video, audio, source").forEach((element) => {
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
  function readMediaElement(element) {
    const tag = element.tagName.toLowerCase();
    let rawUrl = "";
    if (element.currentSrc) {
      rawUrl = element.currentSrc;
    } else if (element.getAttribute("src")) {
      rawUrl = element.getAttribute("src");
    } else if (tag === "video" || tag === "audio") {
      const sourceChild = element.querySelector("source[src]");
      rawUrl = (sourceChild == null ? void 0 : sourceChild.getAttribute("src")) || "";
    }
    const poster = element.getAttribute("poster") || void 0;
    const width = element.videoWidth > 0 ? element.videoWidth : void 0;
    const height = element.videoHeight > 0 ? element.videoHeight : void 0;
    const duration = Number.isFinite(element.duration) && element.duration > 0 ? element.duration : void 0;
    return { rawUrl, poster, width, height, duration };
  }
  function mediaElementUrls(element, baseURI = document.baseURI) {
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
    const posterURL = poster ? absolutise(poster, baseURI) : void 0;
    return { url, posterURL, width, height, duration };
  }

  // src/dom-channel.js
  function installDomChannel({ reportMediaElement }) {
    const observedRoots = /* @__PURE__ */ new WeakSet();
    function reportElement(element) {
      const payload = mediaElementUrls(element);
      if (!payload) {
        return;
      }
      reportMediaElement(payload);
    }
    function scanRoot(root) {
      collectMediaElements(root).forEach(reportElement);
      forEachOpenShadowRoot(root, (shadowRoot) => {
        observeRoot(shadowRoot);
      });
    }
    function handleMutations(records) {
      try {
        for (const record of records) {
          if (record.type === "attributes" && record.target instanceof Element) {
            if (isMediaTagName(record.target.tagName)) {
              reportElement(record.target);
            }
            continue;
          }
          for (const node of record.addedNodes) {
            if (node instanceof Element) {
              scanRoot(node);
            }
          }
        }
      } catch (_error) {
      }
    }
    function observeRoot(root) {
      if (!(root instanceof Element || root instanceof DocumentFragment)) {
        return;
      }
      if (observedRoots.has(root)) {
        scanRoot(root);
        return;
      }
      observedRoots.add(root);
      const observer = new MutationObserver(handleMutations);
      observer.observe(root, {
        attributes: true,
        attributeFilter: ["src"],
        childList: true,
        subtree: true
      });
      scanRoot(root);
    }
    function installAttachShadowHook() {
      const originalAttachShadow = Element.prototype.attachShadow;
      if (typeof originalAttachShadow !== "function") {
        return;
      }
      Element.prototype.attachShadow = function attachShadow(init) {
        const shadowRoot = originalAttachShadow.call(this, init);
        try {
          if (!init || init.mode === "open") {
            observeRoot(shadowRoot);
          }
        } catch (_error) {
        }
        return shadowRoot;
      };
    }
    installAttachShadowHook();
    observeRoot(document.documentElement);
    const runDeferredScan = () => scanRoot(document.documentElement);
    if (document.readyState === "loading") {
      document.addEventListener("DOMContentLoaded", runDeferredScan, { once: true });
    } else {
      runDeferredScan();
    }
    window.addEventListener("load", runDeferredScan, { once: true });
    const mediaEvents = ["loadstart", "loadedmetadata", "play"];
    for (const eventName of mediaEvents) {
      document.addEventListener(eventName, (event) => {
        try {
          if (event.target instanceof Element && isMediaTagName(event.target.tagName)) {
            reportElement(event.target);
          }
        } catch (_error) {
        }
      }, true);
    }
    return { observeRoot };
  }

  // src/media-hooks.js
  function installMediaHooks(report) {
    const srcDescriptor = Object.getOwnPropertyDescriptor(HTMLMediaElement.prototype, "src");
    if (srcDescriptor == null ? void 0 : srcDescriptor.set) {
      Object.defineProperty(HTMLMediaElement.prototype, "src", {
        configurable: true,
        enumerable: srcDescriptor.enumerable,
        get: srcDescriptor.get,
        set src(value) {
          srcDescriptor.set.call(this, value);
          try {
            report({ url: String(value), via: "media-hook" });
          } catch (_error) {
          }
        }
      });
    }
    const originalSetAttribute = Element.prototype.setAttribute;
    Element.prototype.setAttribute = new Proxy(originalSetAttribute, {
      apply(target, thisArg, args) {
        var _a;
        const result = Reflect.apply(target, thisArg, args);
        try {
          if (String(args[0]).toLowerCase() === "src") {
            const tag = (_a = thisArg.tagName) == null ? void 0 : _a.toLowerCase();
            if (tag === "video" || tag === "audio" || tag === "source") {
              report({ url: String(args[1]), via: "media-hook" });
            }
          }
        } catch (_error) {
        }
        return result;
      }
    });
    if (typeof Audio === "function") {
      const OriginalAudio = Audio;
      window.Audio = new Proxy(OriginalAudio, {
        construct(target, args, newTarget) {
          const instance = Reflect.construct(target, args, newTarget);
          try {
            if (args.length > 0 && args[0] !== void 0) {
              report({ url: String(args[0]), via: "media-hook" });
            }
          } catch (_error) {
          }
          return instance;
        }
      });
    }
  }

  // src/classify.js
  var HLS_EXTENSIONS = /* @__PURE__ */ new Set(["m3u8"]);
  var DASH_EXTENSIONS = /* @__PURE__ */ new Set(["mpd"]);
  var SEGMENT_EXTENSIONS = /* @__PURE__ */ new Set(["ts", "m4s", "cmfv", "cmfa", "m4i"]);
  var PROGRESSIVE_EXTENSIONS = /* @__PURE__ */ new Set([
    "mp4",
    "m4v",
    "mov",
    "webm",
    "mkv",
    "mp3",
    "m4a",
    "aac",
    "ogg"
  ]);
  var HLS_CONTENT_TYPES = /* @__PURE__ */ new Set([
    "application/vnd.apple.mpegurl",
    "application/x-mpegurl",
    "application/mpegurl"
  ]);
  var DASH_CONTENT_TYPES = /* @__PURE__ */ new Set(["application/dash+xml"]);
  function classify({ url, contentType = null, bodyPrefix = null }) {
    if (!url) {
      return null;
    }
    let parsed;
    try {
      parsed = new URL(url);
    } catch (_error) {
      return null;
    }
    if (parsed.protocol === "blob:") {
      return { kind: "blob", mime: null };
    }
    if (!isAllowedMediaProtocol(parsed.protocol)) {
      return null;
    }
    const normalisedType = normaliseContentType(contentType);
    const extension = extensionOf(parsed.pathname);
    const body = bodyPrefix == null ? "" : String(bodyPrefix).trimStart();
    if (SEGMENT_EXTENSIONS.has(extension)) {
      return null;
    }
    if (isHls(extension, normalisedType, body)) {
      return { kind: "hls", mime: normalisedType || "application/vnd.apple.mpegurl" };
    }
    if (isDash(extension, normalisedType, body)) {
      return { kind: "dash", mime: normalisedType || "application/dash+xml" };
    }
    if (isProgressive(extension, normalisedType)) {
      return { kind: "progressive", mime: normalisedType || mimeFromExtension(extension) };
    }
    return null;
  }
  function normaliseContentType(contentType) {
    if (!contentType) {
      return null;
    }
    return String(contentType).split(";")[0].trim().toLowerCase();
  }
  function extensionOf(pathname) {
    const lastSegment = pathname.split("/").pop() || "";
    const dotIndex = lastSegment.lastIndexOf(".");
    if (dotIndex === -1) {
      return "";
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
    return bodyPrefix.startsWith("#EXTM3U");
  }
  function isDash(extension, contentType, bodyPrefix) {
    if (DASH_EXTENSIONS.has(extension)) {
      return true;
    }
    if (contentType && DASH_CONTENT_TYPES.has(contentType)) {
      return true;
    }
    return bodyPrefix.startsWith("<MPD");
  }
  function isProgressive(extension, contentType) {
    if (contentType) {
      if (contentType.startsWith("video/") || contentType.startsWith("audio/")) {
        return true;
      }
    }
    return PROGRESSIVE_EXTENSIONS.has(extension);
  }
  function mimeFromExtension(extension) {
    switch (extension) {
      case "mp4":
      case "m4v":
        return "video/mp4";
      case "webm":
        return "video/webm";
      case "mp3":
        return "audio/mpeg";
      case "m4a":
        return "audio/mp4";
      case "aac":
        return "audio/aac";
      default:
        return null;
    }
  }

  // src/reporting.js
  var MAX_BODY_PREFIX_BYTES = 2 * 1024 * 1024;
  var BODY_PREFIX_DECODE_BYTES = 256;
  function createReporter(registry, context) {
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
        poster: poster ? absolutise(poster, document.baseURI) || void 0 : void 0,
        width,
        height,
        duration,
        protected: context.isProtected()
      });
    };
  }
  async function readBodyPrefix(response) {
    try {
      const lengthHeader = response.headers.get("content-length");
      if (lengthHeader && Number(lengthHeader) > MAX_BODY_PREFIX_BYTES) {
        return null;
      }
      const clone = response.clone();
      const bytes = await readPrefixBytes(clone, BODY_PREFIX_DECODE_BYTES);
      if (!bytes) {
        return null;
      }
      return new TextDecoder("utf-8", { fatal: false }).decode(bytes);
    } catch (_error) {
      return null;
    }
  }
  async function readPrefixBytes(response, maxBytes) {
    if (response.body && typeof response.body.getReader === "function") {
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
          if (cancellation && typeof cancellation.catch === "function") {
            cancellation.catch(() => {
            });
          }
        } catch (_error) {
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
  function shouldInspectManifest(url, contentType) {
    const lower = String(url || "").toLowerCase();
    if (lower.includes(".m3u8") || lower.includes(".mpd")) {
      return true;
    }
    const type = String(contentType || "").toLowerCase();
    return type.includes("mpegurl") || type.includes("dash+xml");
  }

  // src/network-hooks.js
  function observeNativeFunction(nativeFn, observer) {
    return new Proxy(nativeFn, {
      apply(target, thisArg, args) {
        return observer(target, thisArg, args);
      }
    });
  }
  function installNetworkHooks({ report, relayInstagramJson }) {
    if (typeof window.fetch === "function") {
      window.fetch = observeNativeFunction(window.fetch, (target, thisArg, args) => {
        const input = args[0];
        const requestUrl = typeof input === "string" ? input : input && input.url;
        try {
          report({ url: requestUrl, via: "network" });
        } catch (_error) {
        }
        const responsePromise = Reflect.apply(target, thisArg, args);
        return Promise.resolve(responsePromise).then(async (response) => {
          try {
            const contentType = response.headers.get("content-type");
            report({ url: response.url || requestUrl, contentType, via: "network" });
            if (shouldInspectManifest(requestUrl, contentType)) {
              const bodyPrefix = await readBodyPrefix(response);
              if (bodyPrefix) {
                report({
                  url: response.url || requestUrl,
                  contentType,
                  bodyPrefix,
                  via: "network"
                });
              }
            }
          } catch (_error) {
          }
          return response;
        });
      });
    }
    const nativeOpen = XMLHttpRequest.prototype.open;
    XMLHttpRequest.prototype.open = observeNativeFunction(nativeOpen, (target, thisArg, args) => {
      thisArg.__cottonRequestUrl = String(args[1]);
      try {
        report({ url: thisArg.__cottonRequestUrl, via: "network" });
      } catch (_error) {
      }
      return Reflect.apply(target, thisArg, args);
    });
    const nativeSend = XMLHttpRequest.prototype.send;
    XMLHttpRequest.prototype.send = observeNativeFunction(nativeSend, (target, thisArg, args) => {
      thisArg.addEventListener("readystatechange", function onReadyState() {
        if (this.readyState !== 4) {
          return;
        }
        try {
          const responseType = this.responseType || "";
          if (responseType && responseType !== "text" && responseType !== "") {
            return;
          }
          const contentType = this.getResponseHeader("content-type");
          relayInstagramJson(this.responseText, contentType);
          report({
            url: this.responseURL || this.__cottonRequestUrl,
            contentType,
            via: "network"
          });
        } catch (_error) {
        }
      });
      return Reflect.apply(target, thisArg, args);
    });
  }

  // src/resource-timing.js
  var RESOURCE_INITIATORS = /* @__PURE__ */ new Set([
    "video",
    "audio",
    "other",
    "fetch",
    "xmlhttprequest"
  ]);
  function installResourceTimingChannel(report) {
    if (typeof PerformanceObserver !== "function") {
      return null;
    }
    const observer = new PerformanceObserver((list) => {
      try {
        for (const entry of list.getEntries()) {
          if (!RESOURCE_INITIATORS.has(entry.initiatorType)) {
            continue;
          }
          report({ url: entry.name, via: "resource" });
        }
      } catch (_error) {
      }
    });
    observer.observe({ type: "resource", buffered: true });
    return observer;
  }

  // src/markup.js
  var PRUNE_SELECTORS = "script, style, noscript, template, svg";
  var MAX_MARKUP_CHARS = 1e6;
  var MARKUP_DELAY_MS = 1e3;
  function scheduleMarkupSnapshot({ bridge, isActive, isTopFrame }) {
    if (!isTopFrame) {
      return;
    }
    window.addEventListener("load", () => {
      window.setTimeout(() => {
        try {
          if (!isActive()) {
            return;
          }
          if (!document.querySelector("video, audio, source")) {
            return;
          }
          const clone = document.documentElement.cloneNode(true);
          clone.querySelectorAll(PRUNE_SELECTORS).forEach((node) => node.remove());
          const htmlString = clone.outerHTML;
          if (htmlString.length > MAX_MARKUP_CHARS) {
            return;
          }
          bridge.postHtml({
            v: 1,
            pageURL: window.location.href,
            baseURI: document.baseURI,
            title: document.title,
            htmlString
          });
        } catch (_error) {
        }
      }, MARKUP_DELAY_MS);
    }, { once: true });
  }

  // src/registry.js
  var MAX_SOURCES_PER_DOCUMENT = 200;
  var MAX_SOURCES_PER_MESSAGE = 50;
  var DEBOUNCE_MS = 250;
  var SourceRegistry = class {
    /**
     * @param {{ bridge: { postMediaSources: Function }, page: () => ({ url: string, title: string }), frame: () => ({ url: string, isTop: boolean }) }} options
     */
    constructor({ bridge, page, frame, now = () => Date.now(), schedule = (fn, ms) => setTimeout(fn, ms) }) {
      this.bridge = bridge;
      this.page = page;
      this.frame = frame;
      this.now = now;
      this.schedule = schedule;
      this.entries = /* @__PURE__ */ new Map();
      this.flushTimer = null;
      this.pendingKeys = [];
    }
    reset() {
      this.entries.clear();
      this.pendingKeys = [];
      if (this.flushTimer != null) {
        clearTimeout(this.flushTimer);
        this.flushTimer = null;
      }
    }
    markAllProtected() {
      for (const [url, entry] of this.entries.entries()) {
        entry.protected = true;
        if (!this.pendingKeys.includes(url)) {
          this.pendingKeys.push(url);
        }
      }
      this.scheduleFlush();
    }
    /**
     * @param {{ url: string, kind: string, mime?: string|null, via: string, poster?: string, width?: number, height?: number, duration?: number, protected?: boolean }} source
     */
    add(source) {
      const existing = this.entries.get(source.url);
      if (existing) {
        const mergedVia = mergeVia(existing.via, source.via);
        let changed = mergedVia.length !== existing.via.length;
        existing.via = mergedVia;
        if (source.protected === true && existing.protected !== true) {
          existing.protected = true;
          changed = true;
        }
        for (const key of ["kind", "mime", "poster", "width", "height", "duration"]) {
          if (source[key] != null && source[key] !== existing[key]) {
            existing[key] = source[key];
            changed = true;
          }
        }
        if (changed) {
          if (!this.pendingKeys.includes(source.url)) {
            this.pendingKeys.push(source.url);
          }
          this.scheduleFlush();
        }
        return;
      }
      if (this.entries.size >= MAX_SOURCES_PER_DOCUMENT) {
        return;
      }
      this.entries.set(source.url, {
        ...source,
        via: [source.via]
      });
      this.pendingKeys.push(source.url);
      this.scheduleFlush();
    }
    scheduleFlush() {
      if (this.flushTimer != null) {
        return;
      }
      this.flushTimer = this.schedule(() => {
        this.flushTimer = null;
        this.flush();
      }, DEBOUNCE_MS);
    }
    flush() {
      while (this.pendingKeys.length > 0) {
        const batchKeys = this.pendingKeys.splice(0, MAX_SOURCES_PER_MESSAGE);
        const sources = batchKeys.map((key) => this.entries.get(key)).filter(Boolean).map((entry) => {
          var _a;
          return {
            url: entry.url,
            kind: entry.kind,
            mime: (_a = entry.mime) != null ? _a : null,
            poster: entry.poster,
            via: entry.via.join("+"),
            width: entry.width,
            height: entry.height,
            duration: entry.duration,
            protected: entry.protected === true
          };
        });
        if (sources.length === 0) {
          continue;
        }
        const page = this.page();
        const frame = this.frame();
        this.bridge.postMediaSources({
          v: 1,
          page: { url: page.url, title: page.title },
          frame: { url: frame.url, isTop: frame.isTop },
          sources
        });
      }
    }
  };
  function mergeVia(existingVia, newVia) {
    const values = Array.isArray(existingVia) ? [...existingVia] : [existingVia];
    if (!values.includes(newVia)) {
      values.push(newVia);
    }
    return values;
  }

  // src/runtime.js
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
    const isHandledHost = function isHandledHost2() {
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
  function installSnifferSwitch(cotton, { onEnabledChange }) {
    let enabled = true;
    const sniffer = {};
    Object.defineProperty(cotton, "sniffer", {
      enumerable: false,
      configurable: false,
      writable: false,
      value: sniffer
    });
    Object.defineProperty(sniffer, "setEnabled", {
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
    Object.defineProperty(sniffer, "isEnabled", {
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

  // src/install.js
  function installSniffer() {
    var _a;
    const cotton = ensureCottonGlobal();
    if ((_a = cotton.sniffer) == null ? void 0 : _a.__installed) {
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
        via: "dom",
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
          if (!contentType || !contentType.toLowerCase().includes("json")) {
            return;
          }
          if (typeof cotton.ig.httpResponsHandler !== "function") {
            return;
          }
          try {
            const json = JSON.parse(responseText);
            cotton.ig.httpResponsHandler(json);
          } catch (_error) {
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
    Object.defineProperty(cotton.sniffer, "__installed", {
      value: true,
      enumerable: false
    });
    if (isHandledHost()) {
      startChannels();
    }
  }

  // src/index.js
  installSniffer();
})();
