'use strict';

import { test } from 'node:test';
import assert from 'node:assert/strict';
import { installNetworkHooks } from '../src/network-hooks.js';

function installXHRStub() {
  if (typeof globalThis.XMLHttpRequest === 'function') {
    return;
  }
  globalThis.XMLHttpRequest = class XMLHttpRequest {
    open(method, url) {
      this.method = method;
      this.url = url;
    }

    send() {}

    addEventListener() {}

    getResponseHeader() {
      return null;
    }
  };
}

test('network hooks preserve fetch and XHR open name and length', () => {
  installXHRStub();
  globalThis.window = globalThis;
  if (typeof window.fetch !== 'function') {
    window.fetch = async function fetch() {
      return new Response('');
    };
  }

  const fetchBefore = { name: window.fetch.name, length: window.fetch.length };
  const openBefore = {
    name: XMLHttpRequest.prototype.open.name,
    length: XMLHttpRequest.prototype.open.length
  };

  installNetworkHooks({
    report() {},
    relayInstagramJson() {}
  });

  assert.equal(window.fetch.name, fetchBefore.name);
  assert.equal(window.fetch.length, fetchBefore.length);
  assert.equal(XMLHttpRequest.prototype.open.name, openBefore.name);
  assert.equal(XMLHttpRequest.prototype.open.length, openBefore.length);
});
