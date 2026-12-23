/* eslint-disable camelcase, import/extensions -- GitHub's field names; node --test needs the .ts extension */
/**
 * Android release lookup: parsing GitHub's tiltmaze-latest release answer, version comparison, size labels and
 * the fetch wrapper. Run with `yarn test` (node --test).
 */
import { test } from 'node:test';
import assert from 'node:assert/strict';

// node --test needs the explicit .ts extension.

import {
  isNewerVersion,
  latestAndroidRelease,
  megabytes,
  parseRelease,
} from './releases.ts';

const BODY = {
  name: 'Tilt Maze (latest: 1.2.0)',
  published_at: '2026-12-22T10:00:00Z',
  body: 'Faster levels',
  assets: [{ name: 'tiltmaze.apk', size: 38_400_000 }],
};

/** A fetch stub that answers with the given status and JSON body. */
function stubFetch(status: number, body: unknown): typeof fetch {
  return (async () => ({
    ok: status >= 200 && status < 300,
    status,
    json: async () => body,
  })) as unknown as typeof fetch;
}

test('parseRelease reads a valid release and takes the version from the name', () => {
  assert.deepEqual(parseRelease(BODY), {
    version: '1.2.0',
    publishedAt: '2026-12-22T10:00:00Z',
    size: 38_400_000,
    notes: 'Faster levels',
  });
  assert.equal(
    parseRelease({ ...BODY, name: 'Tilt Maze 1.3.0 for Android' })?.version,
    '1.3.0',
  );
});

test('parseRelease returns null when the name has no version', () => {
  assert.equal(parseRelease({ ...BODY, name: 'Tilt Maze latest' }), null);
});

test('parseRelease returns null without the apk asset', () => {
  assert.equal(
    parseRelease({ ...BODY, assets: [{ name: 'other.zip', size: 1 }] }),
    null,
  );
  assert.equal(parseRelease({ ...BODY, assets: undefined }), null);
});

test('parseRelease returns null for a bad body', () => {
  assert.equal(parseRelease(null), null);
  assert.equal(parseRelease('nope'), null);
  assert.equal(parseRelease({ ...BODY, name: 5 }), null);
  assert.equal(parseRelease({ ...BODY, published_at: undefined }), null);
});

test('isNewerVersion compares dotted numbers', () => {
  assert.equal(isNewerVersion('1.2.10', '1.2.9'), true);
  assert.equal(isNewerVersion('1.2.9', '1.2.10'), false);
  assert.equal(isNewerVersion('1.2.0', '1.2.0'), false);
  assert.equal(isNewerVersion('1.2', '1.2.0'), false);
  assert.equal(isNewerVersion('1.2.1', '1.2'), true);
  assert.equal(isNewerVersion('2', '1.9.9'), true);
});

test('megabytes rounds to whole megabytes', () => {
  assert.equal(megabytes(38_400_000), '38 MB');
  assert.equal(megabytes(500_000), '1 MB');
});

test('latestAndroidRelease returns the parsed release on success', async () => {
  assert.equal(
    (await latestAndroidRelease(stubFetch(200, BODY)))?.version,
    '1.2.0',
  );
});

test('latestAndroidRelease returns null on 404', async () => {
  assert.equal(
    await latestAndroidRelease(stubFetch(404, { message: 'Not Found' })),
    null,
  );
});

test('latestAndroidRelease returns null when fetch throws', async () => {
  const boom = (async () => {
    throw new Error('offline');
  }) as unknown as typeof fetch;
  assert.equal(await latestAndroidRelease(boom), null);
});
