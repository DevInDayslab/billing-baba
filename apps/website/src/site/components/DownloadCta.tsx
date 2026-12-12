import { DownloadSimple } from '@phosphor-icons/react';
import { PLATFORMS, platformLink, type PlatformId } from '../data';
import { usePlatform } from '../lib/os';
import { useWindowsRelease } from '../lib/release';
import { DownloadButton } from './DownloadModal';
import { Btn } from './ui';

/** Resolves the right place to send someone who wants a given platform. */
export function usePlatformTarget(id: PlatformId) {
  const release = useWindowsRelease();
  const platform = PLATFORMS.find((p) => p.id === id)!;
  const page = `/download/${platform.slug}`;
  if (id === 'windows') {
    if (release.ok) {
      return {
        platform,
        href: release.release.manifest.installer_url,
        internal: false,
        ready: true,
        version: release.release.manifest.latest_version,
        page,
      };
    }
    return { platform, href: page, internal: true, ready: false, version: null as string | null, page };
  }
  if (id === 'macos') {
    if (release.ok && release.release.manifest.mac_installer_url) {
      return { platform, href: release.release.manifest.mac_installer_url, internal: false, ready: true, version: release.release.manifest.latest_version, page };
    }
    return { platform, href: page, internal: true, ready: false, version: null as string | null, page };
  }
  const link = platformLink(id);
  return {
    platform,
    href: link ?? page,
    internal: !link,
    ready: Boolean(link),
    version: null as string | null,
    page,
  };
}

/** Windows/macOS installers are direct files: they get the progress modal. Store links open normally. */
export const isDirectFile = (id: PlatformId, t: { ready: boolean; internal: boolean }) =>
  t.ready && !t.internal && (id === 'windows' || id === 'macos');

/** The headline download button: detects the visitor's OS and goes straight to the right build. */
export function PrimaryDownload({
  variant = 'violet',
  size = 'lg',
  forcePlatform,
  className,
  short,
  label: customLabel,
}: {
  variant?: 'violet' | 'ink' | 'white' | 'marigold';
  size?: 'md' | 'lg';
  forcePlatform?: PlatformId;
  className?: string;
  /** Just "Download": the button still opens the build for the visitor's OS. */
  short?: boolean;
  /** Replaces the default wording. */
  label?: string;
}) {
  const detected = usePlatform();
  const id = forcePlatform ?? detected;
  const t = usePlatformTarget(id);
  const label =
    customLabel ?? (short ? 'Download' : t.platform.id === 'ios' ? 'Download for iPhone' : `Download for ${t.platform.name}`);
  const icon = <DownloadSimple weight="bold" className="size-5" />;
  if (isDirectFile(id, t)) {
    return (
      <DownloadButton href={t.href} name={`Billing Baba for ${t.platform.name}`} variant={variant} size={size} icon={icon} className={className}>
        {label}
      </DownloadButton>
    );
  }
  return t.internal ? (
    <Btn to={t.href} variant={variant} size={size} icon={icon} arrow={false} className={className}>
      {label}
    </Btn>
  ) : (
    <Btn href={t.href} variant={variant} size={size} icon={icon} arrow={false} className={className}>
      {label}
    </Btn>
  );
}
