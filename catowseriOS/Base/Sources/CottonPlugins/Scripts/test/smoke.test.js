'use strict';

import { test } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const __filename = fileURLToPath(import.meta.url);
const __dirname = path.dirname(__filename);

test('committed __cotton__.js bundle exists', () => {
  const bundlePath = path.join(__dirname, '..', 'js', '__cotton__.js');
  const bundle = fs.readFileSync(bundlePath, 'utf8');
  assert.match(bundle, /window\.__cotton__/);
});