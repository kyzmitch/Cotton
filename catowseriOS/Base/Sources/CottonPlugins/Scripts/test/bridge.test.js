'use strict';

import { test } from 'node:test';
import assert from 'node:assert/strict';
import { createBridge } from '../src/bridge.js';

test('serialises envelopes as JSON strings and swallows handler errors', () => {
  const posted = [];
  const webkit = {
    messageHandlers: {
      cottonHandler: {
        postMessage(payload) {
          posted.push(payload);
          if (payload.mediaSources) {
            throw new Error('native bridge down');
          }
        }
      }
    }
  };

  const bridge = createBridge(webkit);
  bridge.postMediaSources({ v: 1, sources: [] });
  bridge.postHtml({ v: 1, htmlString: '<video></video>' });
  bridge.log('hello');

  assert.equal(posted.length, 3);
  assert.equal(typeof posted[0].mediaSources, 'string');
  assert.equal(typeof posted[1].html, 'string');
  assert.equal(posted[2].log, 'hello');
});

test('missing handler is a no-op', () => {
  const bridge = createBridge({});
  assert.doesNotThrow(() => {
    bridge.log('ignored');
    bridge.postMediaSources({ v: 1, sources: [] });
  });
});