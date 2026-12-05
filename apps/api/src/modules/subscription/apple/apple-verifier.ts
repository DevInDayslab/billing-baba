import {
  Environment,
  type JWSRenewalInfoDecodedPayload,
  type JWSTransactionDecodedPayload,
  type ResponseBodyV2DecodedPayload,
  SignedDataVerifier,
} from '@apple/app-store-server-library';
import type { AppleConfig } from '../../../config/app_config';
import { AppError } from '../../../shared/errors/app-error';
import { APPLE_ROOT_CERTIFICATES_BASE64 } from './apple-root-certs';

/**
 * Verifies Apple-signed JWS payloads (StoreKit transactions, renewal info and
 * App Store Server Notifications V2). Abstracted so tests can inject a fake.
 */
export interface AppleVerifier {
  verifyTransaction(signed: string): Promise<JWSTransactionDecodedPayload>;
  verifyRenewalInfo(signed: string): Promise<JWSRenewalInfoDecodedPayload>;
  verifyNotification(signed: string): Promise<ResponseBodyV2DecodedPayload>;
}

function loadAppleRootCertificates(): Buffer[] {
  return APPLE_ROOT_CERTIFICATES_BASE64.map((cert) =>
    Buffer.from(cert.der, 'base64'),
  );
}

/**
 * Production and TestFlight/App Review traffic both reach the production
 * server, but sandbox transactions are signed for the Sandbox environment, so
 * each payload is tried against Production first and then Sandbox.
 */
export class AppleSignedDataVerifier implements AppleVerifier {
  private readonly verifiers: SignedDataVerifier[];

  constructor(config: AppleConfig, enableOnlineChecks = true) {
    const roots = loadAppleRootCertificates();
    this.verifiers = [
      ...(config.appAppleId
        ? [
            new SignedDataVerifier(
              roots,
              enableOnlineChecks,
              Environment.PRODUCTION,
              config.bundleId,
              config.appAppleId,
            ),
          ]
        : []),
      new SignedDataVerifier(
        roots,
        enableOnlineChecks,
        Environment.SANDBOX,
        config.bundleId,
        config.appAppleId,
      ),
    ];
  }

  private async tryEach<T>(
    run: (verifier: SignedDataVerifier) => Promise<T>,
  ): Promise<T> {
    let lastError: unknown;
    for (const verifier of this.verifiers) {
      try {
        return await run(verifier);
      } catch (error) {
        lastError = error;
      }
    }
    void lastError; // detail intentionally not echoed to clients
    throw new AppError(
      'APPLE_VERIFICATION_FAILED',
      'Apple signed data could not be verified',
      400,
    );
  }

  verifyTransaction(signed: string) {
    return this.tryEach((v) => v.verifyAndDecodeTransaction(signed));
  }

  verifyRenewalInfo(signed: string) {
    return this.tryEach((v) => v.verifyAndDecodeRenewalInfo(signed));
  }

  verifyNotification(signed: string) {
    return this.tryEach((v) => v.verifyAndDecodeNotification(signed));
  }
}
