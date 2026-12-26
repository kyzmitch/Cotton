'use strict';

import { test } from 'node:test';
import assert from 'node:assert/strict';
import { classify } from '../src/classify.js';

test('classifies progressive, hls, dash, segment, and non-media URLs by extension', () => {
  assert.deepEqual(classify({ url: 'https://cdn.example/a.mp4' }), {
    kind: 'progressive',
    mime: 'video/mp4'
  });
  assert.deepEqual(classify({ url: 'https://cdn.example/b.m3u8' }), {
    kind: 'hls',
    mime: 'application/vnd.apple.mpegurl'
  });
  assert.deepEqual(classify({ url: 'https://cdn.example/c.mpd' }), {
    kind: 'dash',
    mime: 'application/dash+xml'
  });
  assert.equal(classify({ url: 'https://cdn.example/d.ts' }), null);
  assert.equal(classify({ url: 'https://cdn.example/e.jpg' }), null);
});

test('content type overrides extension-less URLs', () => {
  assert.deepEqual(
    classify({
      url: 'https://api.example/play?id=1',
      contentType: 'application/vnd.apple.mpegurl'
    }),
    { kind: 'hls', mime: 'application/vnd.apple.mpegurl' }
  );
});

test('body prefix detects manifests', () => {
  assert.deepEqual(
    classify({
      url: 'https://api.example/play',
      bodyPrefix: '#EXTM3U\n#EXT-X-VERSION:3\n'
    }),
    { kind: 'hls', mime: 'application/vnd.apple.mpegurl' }
  );
  assert.deepEqual(
    classify({
      url: 'https://api.example/play',
      bodyPrefix: '<MPD xmlns="urn:mpeg:dash:schema:mpd:2011">'
    }),
    { kind: 'dash', mime: 'application/dash+xml' }
  );
});

test('classifies blob URLs without inspecting content', () => {
  assert.deepEqual(
    classify({ url: 'blob:https://example.com/uuid' }),
    { kind: 'blob', mime: null }
  );
});

test('classifies progressive AAC by extension and content type', () => {
  assert.deepEqual(classify({ url: 'https://cdn.example/track.aac' }), {
    kind: 'progressive',
    mime: 'audio/aac'
  });
  assert.deepEqual(
    classify({
      url: 'https://cdn.example/track',
      contentType: 'audio/aac'
    }),
    { kind: 'progressive', mime: 'audio/aac' }
  );
});

test('rejects unsupported schemes and empty input', () => {
  assert.equal(classify({ url: 'file:///movie.mp4' }), null);
  assert.equal(classify({ url: 'ftp://cdn.example/a.mp4' }), null);
  assert.equal(classify({ url: 'cotton-test://media/sample.mp4' }), null);
  assert.equal(classify({ url: '' }), null);
});