'use strict';

const { test } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');

test('committed __cotton__.js bundle exists', () => {
  const bundlePath = path.join(__dirname, '..', 'js', '__cotton__.js');
  const bundle = fs.readFileSync(bundlePath, 'utf8');
  assert.match(bundle, /window\.__cotton__/);
});