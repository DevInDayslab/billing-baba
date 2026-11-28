import { useEffect, useState } from 'react';
import { fetchLatestWindowsRelease, type WindowsReleaseResult } from '../../lib/windows-release';
import { getSnapshotManifestUrl, loadWindowsReleaseSnapshot } from '../../lib/windows-release-snapshot';

/** Latest Windows release: starts from the build-time snapshot, refreshes from the manifest. */
export function useWindowsRelease(): WindowsReleaseResult {
  const [result, setResult] = useState<WindowsReleaseResult>(() => loadWindowsReleaseSnapshot());
  const manifestUrl = getSnapshotManifestUrl();

  useEffect(() => {
    if (!manifestUrl) return;
    let cancelled = false;
    void fetchLatestWindowsRelease(manifestUrl).then((next) => {
      if (!cancelled && next.ok) setResult(next);
    });
    return () => {
      cancelled = true;
    };
  }, [manifestUrl]);

  return result;
}

export function installerFileName(url: string): string {
  try {
    const parts = new URL(url).pathname.split('/');
    return parts[parts.length - 1] || 'BillingBabaSetup.exe';
  } catch {
    return 'BillingBabaSetup.exe';
  }
}
