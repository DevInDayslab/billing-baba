import type { FastifyPluginAsync } from 'fastify';
import type { AppConfig } from '../../config/app_config';
import { AppError } from '../../shared/errors/app-error';
import {
  buildWebhookUrl,
  buttonToText,
  isValidTwilioSignature,
  parseInboundMessage,
  parseStatusCallback,
} from './twilio-webhook';
import type { WhatsAppStore } from './whatsapp.repository';

/** Twilio treats an empty TwiML response as "no automatic reply". */
const EMPTY_TWIML =
  '<?xml version="1.0" encoding="UTF-8"?><Response></Response>';

type Deps = {
  config: Pick<AppConfig, 'twilioAuthToken' | 'publicApiUrl'>;
  store: WhatsAppStore;
  /** Called once for each new inbound message (e.g. to show "typing…"). Must not throw. */
  onInbound?: (message: { messageSid: string; phoneE164: string }) => void;
};

/**
 * Twilio WhatsApp webhooks. Mounted at `/webhooks/whatsapp` only when
 * WHATSAPP_ASSISTANT_MODE is not `off`.
 *
 *   POST /twilio          incoming message
 *   POST /twilio/status   delivery status callback
 *
 * Both verify X-Twilio-Signature, do the minimum synchronously (store + enqueue)
 * and return quickly; all real work happens in the worker.
 */
export function createWhatsAppWebhookRoutes(deps: Deps): FastifyPluginAsync {
  return async (app) => {
    // Twilio posts application/x-www-form-urlencoded.
    app.addContentTypeParser(
      'application/x-www-form-urlencoded',
      { parseAs: 'string' },
      (_request, body, done) => {
        try {
          const params: Record<string, string> = {};
          for (const [key, value] of new URLSearchParams(body as string)) {
            params[key] = value;
          }
          done(null, params);
        } catch (error) {
          done(error as Error);
        }
      },
    );

    function verify(request: {
      url: string;
      headers: Record<string, unknown>;
      body: unknown;
    }): Record<string, string> {
      const authToken = deps.config.twilioAuthToken;
      if (!authToken || !deps.config.publicApiUrl) {
        throw new AppError(
          'WHATSAPP_NOT_CONFIGURED',
          'WhatsApp webhook is not configured',
          503,
        );
      }
      const params = (request.body ?? {}) as Record<string, string>;
      const signature = request.headers['x-twilio-signature'];
      const ok = isValidTwilioSignature({
        authToken,
        signature: typeof signature === 'string' ? signature : undefined,
        url: buildWebhookUrl(deps.config.publicApiUrl, request.url),
        params,
      });
      if (!ok) {
        throw new AppError('INVALID_SIGNATURE', 'Invalid signature', 403);
      }
      return params;
    }

    app.post('/twilio', async (request, reply) => {
      const params = verify(request);
      const message = parseInboundMessage(params);
      if (!message) {
        throw new AppError('INVALID_PAYLOAD', 'Unusable WhatsApp payload', 400);
      }

      // A tapped button/list item arrives as an id: store the equivalent typed answer.
      const tapped = buttonToText(message.buttonPayload);
      if (tapped) message.body = tapped;

      // Duplicate deliveries (Twilio retries) are acknowledged without re-queueing.
      const isNew = await deps.store.recordInbound(message);
      if (isNew) deps.onInbound?.(message);
      request.log.info(
        { messageSid: message.messageSid, isNew, media: message.numMedia },
        'whatsapp inbound',
      );

      return reply.type('text/xml').send(EMPTY_TWIML);
    });

    app.post('/twilio/status', async (request, reply) => {
      const params = verify(request);
      const status = parseStatusCallback(params);
      if (status) {
        await deps.store.updateStatus(
          status.messageSid,
          status.status,
          status.errorCode,
        );
      }
      return reply.status(204).send();
    });
  };
}
