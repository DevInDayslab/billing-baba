import { ArrowUpRight, Bell, Copy, DownloadSimple, ShieldCheck } from '@phosphor-icons/react';
import QRCode from 'qrcode';
import { useEffect, useState } from 'react';
import { Link, Navigate, useParams } from 'react-router-dom';
import { WINDOWS_SMARTSCREEN_NOTICE } from '../../constants/smartscreen';
import { PrimaryDownload, isDirectFile, usePlatformTarget } from '../components/DownloadCta';
import { DownloadButton } from '../components/DownloadModal';
import { PlatformIcon } from '../components/icons';
import { PageHero } from '../components/PageHero';
import { FaqList, FinalCta, PlatformGrid } from '../components/sections';
import { Btn, Reveal, SectionHead, Tile } from '../components/ui';
import { FAQS, PLATFORMS, SITE, platformBySlug } from '../data';
import { installerFileName, useWindowsRelease } from '../lib/release';
import { DesktopWindow, PhoneFrame } from '../mocks';
import { DashboardScreen, MobileDashboard } from '../mocks/Screens';

function useQr(value: string) {
  const [src, setSrc] = useState('');
  useEffect(() => {
    let live = true;
    void QRCode.toDataURL(value, { margin: 1, width: 360, color: { dark: '#15112b', light: '#ffffff' } }).then(
      (u) => live && setSrc(u),
    );
    return () => {
      live = false;
    };
  }, [value]);
  return src;
}

function formatDate(d: Date | null): string | null {
  return d ? d.toLocaleDateString('en-IN', { year: 'numeric', month: 'long', day: 'numeric' }) : null;
}

/* ───────── Hub ───────── */

export function DownloadHubPage() {
  const qr = useQr(`${SITE.url}/download`);
  return (
    <>
      <PageHero
        eyebrow="Download"
        title={
          <>
            Get Billing Baba on every device.
          </>
        }
        lede="One account, four platforms. Install on the counter PC, the Mac or your phone and your data follows you."
        actions={<PrimaryDownload />}
        visual={
          <div className="relative mx-auto w-full max-w-xl pr-[18%] pb-[8%]">
            <DesktopWindow>
              <DashboardScreen />
            </DesktopWindow>
            <div className="absolute bottom-0 right-0 w-[32%]">
              <PhoneFrame>
                <MobileDashboard />
              </PhoneFrame>
            </div>
          </div>
        }
      />

      <section className="bb-section">
        <div className="bb-container">
          <SectionHead eyebrow="Choose your platform" title="Pick the one in front of you." />
          <div className="mt-12">
            <PlatformGrid />
          </div>
        </div>
      </section>

      <section className="bb-container pb-16 lg:pb-24">
        <div className="bb-sheet grid items-center gap-10 p-6 sm:p-10 lg:grid-cols-[1fr_auto]">
          <div className="flex flex-col gap-4">
            <h2 className="bb-h2 text-balance">On your phone? Scan and go.</h2>
            <p className="bb-lede max-w-xl">
              Point your camera at the code to open this page on your phone, then pick Android or iPhone.
            </p>
          </div>
          <div className="mx-auto rounded-[1.75rem] bg-bb-paper p-4">
            {qr ? (
              <img src={qr} alt="QR code linking to the Billing Baba download page" className="size-44 rounded-xl sm:size-52" />
            ) : (
              <div className="size-44 animate-pulse rounded-xl bg-bb-paper-2 sm:size-52" />
            )}
          </div>
        </div>
      </section>

      <section className="bb-container pb-20 lg:pb-28">
        <SectionHead
          align="left"
          eyebrow="Before you install"
          title={<>Runs on what you already own.</>}
          className="mb-8 sm:mb-10"
        />
        <div className="bb-sheet overflow-hidden">
          <ul className="divide-y divide-bb-ink/[0.06]">
            {PLATFORMS.map((p) => (
              <li key={p.id}>
                <Link
                  to={`/download/${p.slug}`}
                  className="group grid grid-cols-[auto_1fr_auto] items-center gap-x-4 gap-y-1 px-5 py-5 transition-colors hover:bg-bb-v50/60 sm:grid-cols-[auto_12rem_1fr_auto] sm:gap-x-6 sm:px-8 sm:py-6"
                >
                  <Tile tone={p.tone} shadow={p.shadow} size={52} className="row-span-2 sm:row-span-1">
                    <PlatformIcon id={p.id} className="size-6" />
                  </Tile>
                  <span className="font-display text-[1.2rem] font-semibold tracking-[-0.03em] text-bb-ink">
                    {p.name}
                    <span className="mt-0.5 block font-sans text-[0.8rem] font-normal tracking-normal text-bb-mute sm:hidden">
                      {p.requirement}
                    </span>
                  </span>
                  <span className="hidden text-[1rem] text-bb-mute sm:block">{p.requirement}</span>
                  <span className="row-span-2 inline-flex items-center gap-1.5 font-display text-[0.95rem] font-semibold text-bb-v700 sm:row-span-1">
                    <span className="hidden sm:inline">Install guide</span>
                    <ArrowUpRight weight="bold" className="size-4 transition-transform group-hover:-translate-y-0.5 group-hover:translate-x-0.5" />
                  </span>
                </Link>
              </li>
            ))}
          </ul>
        </div>
      </section>

      <section className="bb-section pt-0">
        <div className="bb-container">
          <SectionHead eyebrow="FAQ" title="Before you install." />
          <div className="mx-auto mt-10 max-w-4xl">
            <FaqList items={FAQS.slice(0, 6)} />
          </div>
        </div>
      </section>
      <FinalCta />
      <div className="h-3 sm:h-5" />
    </>
  );
}

/* ───────── Per-platform page ───────── */

function WindowsDetails() {
  const release = useWindowsRelease();
  const [open, setOpen] = useState(false);
  const [copied, setCopied] = useState(false);
  if (!release.ok) return null;
  const { manifest, publishedAt } = release.release;
  const file = installerFileName(manifest.installer_url);
  return (
    <div className="mt-8 grid gap-4 lg:grid-cols-2">
      <div className="bb-card p-6">
        <div className="bb-eyebrow text-bb-mute">What’s new in v{manifest.latest_version}</div>
        {formatDate(publishedAt) && <div className="mt-1 text-sm text-bb-mute">Released {formatDate(publishedAt)}</div>}
        <p className="mt-4 whitespace-pre-wrap text-[0.98rem] leading-relaxed text-bb-ink-2">{manifest.release_notes}</p>
      </div>
      <div className="bb-card p-6">
        <div className="flex items-center gap-2 font-display text-lg font-semibold tracking-[-0.02em]">
          <ShieldCheck weight="duotone" className="size-5 text-bb-v600" /> Verify your download
        </div>
        <p className="mt-2 text-[0.92rem] text-bb-mute">{WINDOWS_SMARTSCREEN_NOTICE}</p>
        <button
          type="button"
          onClick={() => setOpen((v) => !v)}
          className="mt-4 rounded-full border border-bb-ink/15 px-4 py-2 text-sm font-semibold hover:border-bb-ink/40"
        >
          {open ? 'Hide' : 'Show'} SHA-256
        </button>
        {open && (
          <div className="mt-3 rounded-2xl bg-bb-paper p-4 font-mono text-xs">
            <div className="break-all">{manifest.sha256}</div>
            <button
              type="button"
              className="mt-3 inline-flex items-center gap-1.5 text-bb-v700"
              onClick={() => {
                void navigator.clipboard?.writeText(manifest.sha256);
                setCopied(true);
                setTimeout(() => setCopied(false), 1400);
              }}
            >
              <Copy className="size-3.5" /> {copied ? 'Copied' : 'Copy hash'}
            </button>
            <div className="mt-3 text-bb-mute">
              PowerShell: <code className="rounded bg-white px-1.5 py-0.5 text-bb-ink">Get-FileHash {file} -Algorithm SHA256</code>
            </div>
          </div>
        )}
      </div>
    </div>
  );
}

export function PlatformPage() {
  const { slug } = useParams();
  const platform = platformBySlug(slug);
  if (!platform) return <Navigate to="/download" replace />;
  return <PlatformPageInner id={platform.id} />;
}

function PlatformPageInner({ id }: { id: (typeof PLATFORMS)[number]['id'] }) {
  const t = usePlatformTarget(id);
  const p = t.platform;
  const mobile = p.kind === 'Mobile';
  const others = PLATFORMS.filter((x) => x.id !== p.id);

  return (
    <>
      <PageHero
        eyebrow={`${p.kind} app`}
        title={
          <>
            Billing Baba for {p.name}.
          </>
        }
        lede={p.blurb}
        actions={
          t.ready ? (
            <>
              {isDirectFile(id, t) ? (
                <DownloadButton href={t.href} name={`Billing Baba for ${p.name}`} size="lg" icon={<DownloadSimple weight="bold" className="size-5" />}>
                  {p.cta}
                  {t.version ? ` · v${t.version}` : ''}
                </DownloadButton>
              ) : (
                <Btn href={t.href} size="lg" arrow={false} icon={<DownloadSimple weight="bold" className="size-5" />}>
                  {p.cta}
                  {t.version ? ` · v${t.version}` : ''}
                </Btn>
              )}
              <span className="text-sm text-bb-mute">{p.requirement}</span>
            </>
          ) : (
            <>
              <Btn
                href={`mailto:${SITE.supportEmail}?subject=${encodeURIComponent(`Notify me: Billing Baba for ${p.name}`)}`}
                size="lg"
                variant="ink"
                icon={<Bell weight="bold" className="size-5" />}
              >
                Notify me when it’s live
              </Btn>
              <span className="text-sm text-bb-mute">{p.requirement}</span>
            </>
          )
        }
        visual={
          mobile ? (
            <div className="mx-auto w-[min(15rem,60%)]">
              <PhoneFrame>
                <MobileDashboard />
              </PhoneFrame>
            </div>
          ) : (
            <div className="mx-auto w-full max-w-xl">
              <DesktopWindow>
                <DashboardScreen />
              </DesktopWindow>
            </div>
          )
        }
      />

      <section className="bb-section">
        <div className="bb-container">
          <SectionHead eyebrow="Install guide" title={<>Three steps to your first bill.</>} />
          <ol className="mt-12 grid gap-4 lg:grid-cols-3">
            {p.steps.map((s, i) => (
              <Reveal as="li" key={s} delay={i * 0.07}>
                <div className="bb-card relative h-full overflow-hidden p-7">
                  <span className="bb-num absolute -right-1 -top-5 select-none text-[7rem] font-bold leading-none text-bb-v100/80">
                    {i + 1}
                  </span>
                  <p className="relative mt-16 font-display text-[1.25rem] font-semibold leading-snug tracking-[-0.03em]">{s}</p>
                </div>
              </Reveal>
            ))}
          </ol>
          {id === 'windows' && <WindowsDetails />}
          {!t.ready && id !== 'windows' && (
            <div className="bb-card mt-8 flex flex-col gap-2 p-6">
              <div className="font-display text-lg font-semibold tracking-[-0.02em]">Not live here yet</div>
              <p className="text-bb-mute">
                The {p.name} app is on its way. Email{' '}
                <a className="font-semibold text-bb-v700 underline-offset-4 hover:underline" href={`mailto:${SITE.supportEmail}`}>
                  {SITE.supportEmail}
                </a>{' '}
                and we will tell you the moment it ships, or start on another platform below.
              </p>
            </div>
          )}
          {id === 'windows' && !t.ready && (
            <div className="bb-card mt-8 p-6 text-bb-mute">
              The Windows installer link is being prepared. Please check back shortly or{' '}
              <Link to="/contact" className="font-semibold text-bb-v700 underline-offset-4 hover:underline">
                contact us
              </Link>{' '}
              for early access.
            </div>
          )}
        </div>
      </section>

      <section className="bb-container pb-16 lg:pb-24">
        <h2 className="bb-h3 mb-6">Also available on</h2>
        <div className="grid gap-3 sm:grid-cols-3">
          {others.map((o) => (
            <Link
              key={o.id}
              to={`/download/${o.slug}`}
              className="bb-card flex items-center gap-4 p-4 transition-transform hover:-translate-y-0.5"
            >
              <Tile tone={o.tone} shadow={o.shadow} size={48}>
                <PlatformIcon id={o.id} className="size-6" />
              </Tile>
              <span>
                <span className="block font-display text-lg font-semibold tracking-[-0.03em]">{o.name}</span>
                <span className="text-sm text-bb-mute">{o.kind}</span>
              </span>
            </Link>
          ))}
        </div>
      </section>
      <FinalCta />
      <div className="h-3 sm:h-5" />
    </>
  );
}
