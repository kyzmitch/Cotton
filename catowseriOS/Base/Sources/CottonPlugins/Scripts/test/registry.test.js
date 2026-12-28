'use strict';

import { test } from 'node:test';
import assert from 'node:assert/strict';
import {
  SourceRegistry,
  MAX_SOURCES_PER_DOCUMENT,
  MAX_SOURCES_PER_MESSAGE,
  DEBOUNCE_MS
} from '../src/registry.js';

function createHarness() {
  const messages = [];
  let now = 0;
  const timers = [];

  const schedule = (fn, delay) => {
    const id = {
      fn,
      at: now + delay,
      cancelled: false
    };
    timers.push(id);
    return id;
  };

  const runDueTimers = () => {
    const due = timers.filter((timer) => !timer.cancelled && timer.at <= now);
    for (const timer of due) {
      timer.cancelled = true;
      timer.fn();
    }
  };

  const registry = new SourceRegistry({
    bridge: {
      postMediaSources(envelope) {
        messages.push(envelope);
      }
    },
    page: () => ({ url: 'https://site.example/watch/1', title: 'Watch' }),
    frame: () => ({ url: 'https://site.example/embed', isTop: false }),
    now: () => now,
    schedule
  });

  return {
    registry,
    messages,
    advance(ms) {
      now += ms;
      runDueTimers();
    }
  };
}

test('merges via for duplicate URLs and debounces flush', () => {
  const { registry, messages, advance } = createHarness();

  registry.add({ url: 'https://cdn.example/a.mp4', kind: 'progressive', via: 'dom' });
  registry.add({ url: 'https://cdn.example/a.mp4', kind: 'progressive', via: 'resource' });
  assert.equal(messages.length, 0);

  advance(DEBOUNCE_MS);
  assert.equal(messages.length, 1);
  assert.equal(messages[0].sources.length, 1);
  assert.equal(messages[0].sources[0].via, 'dom+resource');
  assert.equal(messages[0].v, 1);
});

test('later sighting updates metadata and flushes merged via', () => {
  const { registry, messages, advance } = createHarness();

  registry.add({ url: 'https://cdn.example/a.mp4', kind: 'progressive', via: 'dom' });
  advance(DEBOUNCE_MS);
  assert.equal(messages.length, 1);
  assert.equal(messages[0].sources[0].via, 'dom');

  registry.add({
    url: 'https://cdn.example/a.mp4',
    kind: 'progressive',
    via: 'resource',
    poster: 'https://cdn.example/poster.jpg',
    duration: 12
  });
  advance(DEBOUNCE_MS);

  assert.equal(messages.length, 2);
  assert.equal(messages[1].sources[0].via, 'dom+resource');
  assert.equal(messages[1].sources[0].poster, 'https://cdn.example/poster.jpg');
  assert.equal(messages[1].sources[0].duration, 12);
});

test('caps distinct URLs and splits oversized batches', () => {
  const { registry, messages, advance } = createHarness();

  for (let index = 0; index < MAX_SOURCES_PER_DOCUMENT + 10; index += 1) {
    registry.add({
      url: `https://cdn.example/file-${index}.mp4`,
      kind: 'progressive',
      via: 'dom'
    });
  }

  advance(DEBOUNCE_MS);

  const reported = messages.flatMap((message) => message.sources);
  assert.equal(reported.length, MAX_SOURCES_PER_DOCUMENT);
  assert.ok(messages.every((message) => message.sources.length <= MAX_SOURCES_PER_MESSAGE));
  assert.ok(messages.length >= 4);
});