/**
 * Tells Android players when a newer build is published: once per mount it asks GitHub for the latest
 * release and, when that is newer than this build and not dismissed, shows a hairline card with a
 * Download link (the APK, opened in the browser) and a close button that hides it until the next
 * version. It is mounted only by the level map, never during a run. Never shown on iOS or web,
 * offline, or when no build is published.
 */
import { useEffect, useState } from 'react';
import {
  Linking,
  Platform,
  Pressable,
  StyleSheet,
  Text,
  View,
} from 'react-native';
import AsyncStorage from '@react-native-async-storage/async-storage';

import app from '../app.json';

import {
  ANDROID_APK_URL,
  isNewerVersion,
  latestAndroidRelease,
  megabytes,
} from './game/releases';
import type { AndroidRelease } from './game/releases';
import { alpha, colors } from './game/theme';

const DISMISSED_KEY = 'tilt-maze/update-dismissed';

/** The newest release when it is newer than this build and not dismissed, else null. */
const useAvailableUpdate = (): [AndroidRelease | null, () => void] => {
  const [release, setRelease] = useState<AndroidRelease | null>(null);

  useEffect(() => {
    if (Platform.OS !== 'android') {
      return undefined;
    }
    let alive = true;
    Promise.all([
      latestAndroidRelease(),
      AsyncStorage.getItem(DISMISSED_KEY).catch(() => null),
    ]).then(([latest, dismissed]) => {
      if (
        alive &&
        latest &&
        isNewerVersion(latest.version, app.expo.version) &&
        latest.version !== dismissed
      ) {
        setRelease(latest);
      }
    });
    return () => {
      alive = false;
    };
  }, []);

  const dismiss = () => {
    if (release) {
      AsyncStorage.setItem(DISMISSED_KEY, release.version).catch(
        () => undefined,
      );
    }
    setRelease(null);
  };

  return [release, dismiss];
};

/** The update card, in the flow at the top of the level map. */
export const UpdateBanner = () => {
  const [release, dismiss] = useAvailableUpdate();
  if (!release) {
    return null;
  }

  return (
    <View accessibilityRole="alert" style={styles.card}>
      <View style={styles.text}>
        <Text style={styles.title}>VERSION {release.version} IS OUT</Text>
        {release.size ? (
          <Text style={styles.meta}>
            {megabytes(release.size).toUpperCase()}
          </Text>
        ) : null}
      </View>
      <Pressable
        accessibilityRole="button"
        accessibilityLabel={`Download Tilt Maze ${release.version}`}
        onPress={() => Linking.openURL(ANDROID_APK_URL).catch(() => undefined)}
        style={styles.download}>
        <Text style={styles.downloadLabel}>DOWNLOAD</Text>
      </Pressable>
      <Pressable
        accessibilityRole="button"
        accessibilityLabel="Not now"
        hitSlop={10}
        onPress={dismiss}
        style={styles.close}>
        <Text style={styles.closeLabel}>✕</Text>
      </Pressable>
    </View>
  );
};

const styles = StyleSheet.create({
  card: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: 12,
    padding: 12,
    marginBottom: 16,
    borderWidth: 1,
    borderColor: `rgba(255,255,255,${alpha.hairline})`,
  },
  text: {
    flex: 1,
    gap: 4,
  },
  title: {
    color: colors.white,
    fontSize: 10,
    fontWeight: '700',
    letterSpacing: 2.4,
  },
  meta: {
    color: colors.white,
    opacity: alpha.faint,
    fontSize: 9,
    fontWeight: '700',
    letterSpacing: 2.4,
  },
  download: {
    minHeight: 36,
    justifyContent: 'center',
    paddingHorizontal: 12,
    backgroundColor: colors.white,
  },
  downloadLabel: {
    color: colors.black,
    fontSize: 10,
    fontWeight: '700',
    letterSpacing: 2,
  },
  close: {
    width: 28,
    height: 36,
    alignItems: 'center',
    justifyContent: 'center',
  },
  closeLabel: {
    color: colors.white,
    opacity: alpha.dim,
    fontSize: 14,
  },
});
