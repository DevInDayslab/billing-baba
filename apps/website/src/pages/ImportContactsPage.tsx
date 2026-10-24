import { useEffect } from 'react';
import { useParams } from 'react-router-dom';
import { ApiRequestError } from '../api/client';
import { usePartyContactImportPublic } from '../api/party-contact-import';
import { ErrorState } from '../components/ErrorState';
import { LoadingState } from '../components/LoadingState';
import { DOWNLOAD_URL, tryOpenImportContactsApp } from '../services/deep-link';

export function ImportContactsPage() {
  const { token } = useParams<{ token: string }>();
  const query = usePartyContactImportPublic(token);

  const sessionReady =
    Boolean(token) &&
    !query.isLoading &&
    !query.error &&
    query.data != null &&
    query.data.status !== 'expired' &&
    query.data.status !== 'cancelled';

  useEffect(() => {
    if (!sessionReady || !token) return;
    const timer = window.setTimeout(() => tryOpenImportContactsApp(token), 800);
    return () => window.clearTimeout(timer);
  }, [sessionReady, token]);

  if (!token) {
    return (
      <ErrorState
        title="Invalid import link"
        description="Open the full link from the Billing Baba desktop app or the message we sent on WhatsApp/SMS."
      />
    );
  }

  if (query.isLoading) {
    return <LoadingState />;
  }

  if (query.error) {
    const error = query.error;
    if (error instanceof ApiRequestError) {
      if (error.status === 404) {
        return (
          <ErrorState
            title="Link not found"
            description="This import link is invalid or has been removed. Start a new import from the Billing Baba desktop app."
          />
        );
      }
      if (error.status === 410) {
        return (
          <ErrorState
            title="Link expired"
            description="Start a new import from the Billing Baba desktop app."
          />
        );
      }
    }
    return (
      <ErrorState
        title="Unable to open import"
        description="We couldn't load this import session. Check your connection and try again."
      />
    );
  }

  const data = query.data;
  if (!data) {
    return <LoadingState />;
  }

  if (data.status === 'expired' || data.status === 'cancelled') {
    return (
      <ErrorState
        title="Link expired"
        description="Start a new import from the Billing Baba desktop app."
      />
    );
  }

  return (
    <div className="rounded-2xl border border-slate-200 bg-white p-8 text-center shadow-sm">
      <div className="mx-auto mb-4 flex h-12 w-12 items-center justify-center rounded-full bg-slate-100 text-lg font-semibold text-slate-700">
        ↗
      </div>
      <h1 className="text-2xl font-bold text-slate-900">Import contacts</h1>
      <p className="mt-2 text-sm text-slate-600">
        Import phone contacts as parties for{' '}
        <strong className="font-semibold text-slate-800">{data.company_name}</strong>.
      </p>
      <p className="mt-4 text-sm text-slate-600">
        Opening Billing Baba on your phone… If the app doesn&apos;t open automatically,
        use the button below.
      </p>
      <div className="mt-6 flex flex-col gap-3">
        <button
          type="button"
          onClick={() => tryOpenImportContactsApp(token)}
          className="rounded-xl bg-slate-900 px-4 py-3 text-sm font-semibold text-white hover:bg-slate-800"
        >
          Open Billing Baba
        </button>
        <a
          href={DOWNLOAD_URL}
          className="rounded-xl border border-slate-300 px-4 py-3 text-sm font-semibold text-slate-700 hover:bg-slate-50"
        >
          Download Billing Baba
        </a>
      </div>
      <p className="mt-6 text-xs text-slate-500">
        Sign in with the same account and company as on desktop, then pick contacts
        to send back to your computer.
      </p>
    </div>
  );
}
