import { useEffect, useState } from 'react';
import { Link } from 'react-router-dom';
import { WINDOWS_SMARTSCREEN_NOTICE } from '../../constants/smartscreen';
import {
  fetchLatestWindowsRelease,
  type WindowsReleaseResult,
} from '../../lib/windows-release';
import {
  getSnapshotManifestUrl,
  loadWindowsReleaseSnapshot,
} from '../../lib/windows-release-snapshot';
import { Button } from '@/components/ui/button';
import { cn } from '@/lib/utils';

type Props = {
  compact?: boolean;
};

function isWindows(): boolean {
  if (typeof navigator === 'undefined') return true;
  return /Windows/i.test(navigator.userAgent);
}

function formatPublished(date: Date | null): string | null {
  if (!date) return null;
  return date.toLocaleDateString(undefined, {
    year: 'numeric',
    month: 'long',
    day: 'numeric',
  });
}

function installerFileName(url: string): string {
  try {
    const parts = new URL(url).pathname.split('/');
    return parts[parts.length - 1] || 'BillingBabaSetup.exe';
  } catch {
    return 'BillingBabaSetup.exe';
  }
}

export function DownloadButton({ compact = false }: Props) {
  const [result, setResult] = useState<WindowsReleaseResult>(() =>
    loadWindowsReleaseSnapshot(),
  );
  const [verifyOpen, setVerifyOpen] = useState(false);
  const manifestUrl = getSnapshotManifestUrl();

  useEffect(() => {
    if (!manifestUrl) return;
    let cancelled = false;
    void fetchLatestWindowsRelease(manifestUrl).then((next) => {
      if (!cancelled && next.ok) {
        setResult(next);
      }
    });
    return () => {
      cancelled = true;
    };
  }, [manifestUrl]);

  const windows = isWindows();

  if (!result.ok) {
    return (
      <div
        className={cn(
          'rounded-xl border border-border bg-card p-6 text-center shadow-soft',
          compact && 'p-4',
        )}
      >
        <p className="text-sm text-muted-foreground">
          Windows download is coming soon.{' '}
          <Link to="/contact" className="font-medium text-primary underline-offset-4 hover:underline">
            Contact us
          </Link>{' '}
          for early access.
        </p>
      </div>
    );
  }

  const { manifest, publishedAt } = result.release;
  const publishedLabel = formatPublished(publishedAt);
  const fileName = installerFileName(manifest.installer_url);

  if (compact) {
    return (
      <Button asChild size="lg" className="w-full sm:w-auto">
        <a href={manifest.installer_url} rel="noopener noreferrer">
          Download for Windows v{manifest.latest_version}
        </a>
      </Button>
    );
  }

  return (
    <div className="flex flex-col gap-6">
      <div className="flex flex-col gap-4 sm:flex-row sm:items-start">
        <Button asChild size="xl" className="w-full sm:w-auto">
          <a href={manifest.installer_url} rel="noopener noreferrer">
            Download for Windows v{manifest.latest_version}
          </a>
        </Button>
        <div className="flex flex-1 flex-col gap-1 text-sm text-muted-foreground">
          {publishedLabel ? <p className="m-0">Released {publishedLabel}</p> : null}
          {!windows ? (
            <p className="m-0">
              macOS and Linux builds are not available yet. This installer is for Windows only.
            </p>
          ) : null}
        </div>
      </div>

      <div className="rounded-xl border border-border bg-card p-5 shadow-soft">
        <h2 className="text-h3 text-foreground">Release notes</h2>
        <p className="mt-3 whitespace-pre-wrap text-sm leading-relaxed text-muted-foreground">
          {manifest.release_notes}
        </p>
      </div>

      <p className="text-xs leading-relaxed text-muted-foreground">{WINDOWS_SMARTSCREEN_NOTICE}</p>

      <div className="max-w-2xl">
        <Button
          type="button"
          variant="outline"
          size="sm"
          className="border-border"
          onClick={() => setVerifyOpen((v) => !v)}
        >
          {verifyOpen ? 'Hide' : 'Verify download'} (SHA256)
        </Button>
        {verifyOpen ? (
          <div className="mt-3 rounded-lg border border-border bg-paper-deep p-4 font-mono text-xs text-foreground">
            <div className="break-all">{manifest.sha256}</div>
            <div className="mt-3 text-muted-foreground">
              PowerShell:{' '}
              <code className="rounded bg-muted px-1.5 py-0.5 text-[0.8rem] text-foreground">
                Get-FileHash {fileName} -Algorithm SHA256
              </code>
            </div>
          </div>
        ) : null}
      </div>
    </div>
  );
}
