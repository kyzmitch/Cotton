'use strict';

import { test } from 'node:test';
import assert from 'node:assert/strict';
import { absolutise, isAllowedScheme } from '../src/url.js';

const base = 'https://site.example/watch/1/';

test('absolutises relative and protocol-relative URLs', () => {
  assert.equal(absolutise('/media/c.mp4', base), 'https://site.example/media/c.mp4');
  assert.equal(absolutise('d.mp4', base), 'https://site.example/watch/1/d.mp4');
  assert.equal(absolutise('//cdn.example/e.mp4', base), 'https://cdn.example/e.mp4');
});

test('strips URL fragments', () => {
  assert.equal(
    absolutise('https://cdn.example/a.mp4?t=1#skip', base),
    'https://cdn.example/a.mp4?t=1'
  );
});

test('rejects non-http(s)/blob schemes', () => {
  assert.equal(absolutise('javascript:alert(1)', base), null);
  assert.equal(absolutise('file:///tmp/a.mp4', base), null);
  assert.equal(isAllowedScheme('https://cdn.example/a.mp4'), true);
  assert.equal(isAllowedScheme('blob:https://example.com/uuid'), true);
  assert.equal(isAllowedScheme('file:///tmp/a.mp4'), false);
  assert.equal(absolutise('cotton-test://media/sample.mp4', base), null);
  assert.equal(isAllowedScheme('cotton-test://media/sample.mp4'), false);
});