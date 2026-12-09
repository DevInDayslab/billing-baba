import { Copy } from '@phosphor-icons/react';
import { useState } from 'react';
import { useParams } from 'react-router-dom';
import { useReferralCheck } from '../../api/referrals';
import { PrimaryDownload } from '../components/DownloadCta';
import { PageHero } from '../components/PageHero';

const CODE_RE = /^[A-Z0-9-]{4,20}$/;

/** Landing page for a shared referral link: /r/:code. */
export function ReferralPage() {
  const { code: raw = '' } = useParams<{ code: string }>();
  const code = raw.replace(/[\s-]+/g, '').toUpperCase();
  const wellFormed = CODE_RE.test(code);
  const check = useReferralCheck(code, wellFormed);
  // If the check itself fails (network), still show the code rather than a false "invalid".
  const valid = wellFormed && (check.isError || check.data?.valid === true);
  const loading = wellFormed && check.isLoading;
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

  if (loading) {
    return <PageHero eyebrow="Referral" title={<>Checking your invite…</>} />;
  }

  if (!valid) {
    return (
      <PageHero
        eyebrow="Referral"
        title={<>This referral link isn't valid.</>}
        lede="The code may have been typed wrong, or the referral programme is paused. Ask your friend to share the link again. You can still try Billing Baba below."
        actions={<PrimaryDownload />}
      />
    );
  }

  return (
    <PageHero
      eyebrow="You were invited"
      title={<>A friend recommends Billing Baba.</>}
      lede='Install Billing Baba, sign up, and enter this referral code when you buy your plan (in Refer & Earn, or in the "Did a friend refer you?" box at checkout).'
      actions={
        <div className="flex flex-col gap-5">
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
          <PrimaryDownload />
        </div>
      }
    />
  );
}
