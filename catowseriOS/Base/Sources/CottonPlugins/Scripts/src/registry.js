'use strict';

export const MAX_SOURCES_PER_DOCUMENT = 200;
export const MAX_SOURCES_PER_MESSAGE = 50;
export const DEBOUNCE_MS = 250;

/**
 * Tracks discovered sources, merges `via`, and batches native messages.
 */
export class SourceRegistry {
  /**
   * @param {{ bridge: { postMediaSources: Function }, page: () => ({ url: string, title: string }), frame: () => ({ url: string, isTop: boolean }) }} options
   */
  constructor({ bridge, page, frame, now = () => Date.now(), schedule = (fn, ms) => setTimeout(fn, ms) }) {
    this.bridge = bridge;
    this.page = page;
    this.frame = frame;
    this.now = now;
    this.schedule = schedule;
    this.entries = new Map();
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
      for (const key of ['kind', 'mime', 'poster', 'width', 'height', 'duration']) {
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
      const sources = batchKeys
        .map((key) => this.entries.get(key))
        .filter(Boolean)
        .map((entry) => ({
          url: entry.url,
          kind: entry.kind,
          mime: entry.mime ?? null,
          poster: entry.poster,
          via: entry.via.join('+'),
          width: entry.width,
          height: entry.height,
          duration: entry.duration,
          protected: entry.protected === true
        }));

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
}

function mergeVia(existingVia, newVia) {
  const values = Array.isArray(existingVia) ? [...existingVia] : [existingVia];
  if (!values.includes(newVia)) {
    values.push(newVia);
  }
  return values;
}