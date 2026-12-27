'use strict';

import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readBodyPrefix } from '../src/reporting.js';

test('readBodyPrefix stops after a short prefix when Content-Length is absent', async () => {
  let pulled = 0;
  const chunkSize = 1024 * 1024;
  const stream = new ReadableStream({
    pull(controller) {
      const chunk = new Uint8Array(chunkSize);
      chunk[0] = 0x23; // '#'
      pulled += chunk.byteLength;
      controller.enqueue(chunk);
      if (pulled >= 8 * chunkSize) {
        controller.close();
      }
    }
  });
  const response = new Response(stream);
  const prefix = await readBodyPrefix(response);
  assert.equal(typeof prefix, 'string');
  assert.ok(prefix.length <= 256);
  assert.ok(pulled < 8 * chunkSize, `pulled ${pulled} bytes from an unbounded stream`);
});
