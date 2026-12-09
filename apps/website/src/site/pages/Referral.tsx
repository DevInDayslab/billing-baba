import { Copy } from '@phosphor-icons/react';
import { useState } from 'react';
import { useParams } from 'react-router-dom';
import { PrimaryDownload } from '../components/DownloadCta';
import { PageHero } from '../components/PageHero';

const CODE_RE = /^[A-Z0-9-]{4,20}$/;

/** Landing page for a shared referral link: /r/:code. */
export function ReferralPage() {
  const { code: raw = '' } = useParams<{ code: string }>();
  const code = raw.trim().toUpperCase();
  const valid = CODE_RE.test(code);
  const [copied, setCopied] = useState(false);

  async function copy() {
    try {
      await navigator.clipboard.writeText(code);
      setCopied(true);
      setTimeout(() => setCopied(false), 2000);
    } catch {
      /* clipboard blocked: the code is still shown on screen */
    }
  }

  return (
    <PageHero
      eyebrow="You were invited"
      title={<>A friend recommends Billing Baba.</>}
      lede={
        valid
          ? 'Install Billing Baba, sign up, and enter this referral code when you buy your plan (in Refer & Earn, or in the "Did a friend refer you?" box at checkout).'
          : 'This referral link looks incomplete. Ask your friend to share it again, or install Billing Baba below.'
      }
      actions={
        <div className="flex flex-col gap-5">
          {valid && (
            <div className="flex flex-wrap items-center gap-3">
              <span className="rounded-xl border px-5 py-3 font-mono text-2xl tracking-widest" data-testid="referral-code">
                {code}
              </span>
              <button
                type="button"
                onClick={copy}
                className="inline-flex h-11 items-center gap-2 rounded-full border px-5 font-semibold"
              >
                <Copy className="size-4" /> {copied ? 'Copied' : 'Copy code'}
              </button>
            </div>
          )}
          <PrimaryDownload />
        </div>
      }
    />
  );
}
