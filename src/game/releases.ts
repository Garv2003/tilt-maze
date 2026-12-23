/**
 * The Android app's public builds. Signed APKs are published to the shared public Garv2003/releases
 * repository: the `tiltmaze-latest` release always holds the newest tiltmaze.apk, and the releases API
 * says which version that is (the first x.y.z in the release name) so the app can offer an update.
 */

/** The public repository that holds the Android builds. */
export const ANDROID_REPO = 'Garv2003/releases';

/** File name of the APK attached to every release. */
export const APK_NAME = 'tiltmaze.apk';

/** Tag of the release that always holds the newest APK. */
export const LATEST_TAG = 'tiltmaze-latest';

/** Always the newest APK. */
export const ANDROID_APK_URL = `https://github.com/${ANDROID_REPO}/releases/download/${LATEST_TAG}/${APK_NAME}`;

/** The newest published Android build. */
export type AndroidRelease = {
  version: string;
  publishedAt: string;
  size: number | null;
  notes: string;
};

/** Reads GitHub's answer for the latest tag, taking the version from the release name; null when there is no usable build yet. */
export function parseRelease(body: unknown): AndroidRelease | null {
  if (!body || typeof body !== 'object') return null;
  const r = body as {
    name?: unknown;
    published_at?: unknown;
    body?: unknown;
    assets?: unknown;
  };
  if (typeof r.name !== 'string' || typeof r.published_at !== 'string')
    return null;
  const version = /\d+\.\d+\.\d+/.exec(r.name)?.[0];
  if (!version) return null;
  const assets = Array.isArray(r.assets)
    ? (r.assets as { name?: unknown; size?: unknown }[])
    : [];
  const apk = assets.find(a => a.name === APK_NAME);
  if (!apk) return null;
  return {
    version,
    publishedAt: r.published_at,
    size: typeof apk.size === 'number' ? apk.size : null,
    notes: typeof r.body === 'string' ? r.body : '',
  };
}

/** The newest Android build, or null when none is published or GitHub can't be reached. */
export async function latestAndroidRelease(
  fetchFn: typeof fetch = fetch,
): Promise<AndroidRelease | null> {
  try {
    const res = await fetchFn(
      `https://api.github.com/repos/${ANDROID_REPO}/releases/tags/${LATEST_TAG}`,
      {
        headers: { Accept: 'application/vnd.github+json' },
      },
    );
    return res.ok ? parseRelease(await res.json()) : null;
  } catch {
    return null;
  }
}

/** Whether version `next` is newer than `current` (dotted numbers, such as 1.2.10 against 1.2.9). */
export function isNewerVersion(next: string, current: string): boolean {
  const a = next.split('.').map(n => Number.parseInt(n, 10) || 0);
  const b = current.split('.').map(n => Number.parseInt(n, 10) || 0);
  for (let i = 0; i < Math.max(a.length, b.length); i++) {
    const d = (a[i] ?? 0) - (b[i] ?? 0);
    if (d !== 0) return d > 0;
  }
  return false;
}

/** A byte count as megabytes, such as "38 MB". */
export function megabytes(bytes: number): string {
  return `${Math.round(bytes / 1_000_000)} MB`;
}
