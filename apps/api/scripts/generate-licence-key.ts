/**
 * Generates an Ed25519 key pair for the offline licence token.
 *
 *   bun run scripts/generate-licence-key.ts
 *
 * - Put the private key (one line, `\n` escaped) in LICENCE_SIGNING_PRIVATE_KEY
 *   and the key id in LICENCE_SIGNING_KEY_ID on the API.
 * - Put the key id and the raw public key bytes in
 *   apps/client/lib/features/licensing/domain/licence_public_keys.dart.
 * Never commit the private key.
 */
import { generateKeyPairSync } from 'node:crypto';

const { privateKey, publicKey } = generateKeyPairSync('ed25519');
const privatePem = privateKey.export({
  type: 'pkcs8',
  format: 'pem',
}) as string;
const publicDer = publicKey.export({ type: 'spki', format: 'der' });
// SPKI DER for Ed25519 is a fixed 12-byte prefix followed by the 32 raw key bytes.
const rawPublic = Array.from(publicDer.subarray(publicDer.length - 32));
const today = new Date().toISOString().slice(0, 10).replaceAll('-', '');
const keyId = `lk-${today}`;

console.log(`LICENCE_SIGNING_KEY_ID=${keyId}`);
console.log(
  `LICENCE_SIGNING_PRIVATE_KEY=${privatePem.trim().replaceAll('\n', '\\n')}`,
);
console.log('');
console.log('Dart (licence_public_keys.dart):');
console.log(`  '${keyId}': <int>[${rawPublic.join(', ')}],`);
