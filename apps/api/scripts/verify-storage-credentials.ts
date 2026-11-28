/**
 * Verifies Railway/S3 credentials used by the API can read and write the bucket.
 *
 * Usage (production):
 *   railway service billing-baba-api
 *   railway run -- bun scripts/verify-storage-credentials.ts
 */
import {
  ListObjectsV2Command,
  PutObjectCommand,
  S3Client,
} from '@aws-sdk/client-s3';
import { RailwayS3Provider } from '../src/providers/storage/railway-s3-provider';

function requireEnv(name: string): string {
  const value = process.env[name]?.trim();
  if (!value) {
    throw new Error(`Missing ${name}`);
  }
  return value;
}

async function main(): Promise<void> {
  const endpoint = requireEnv('S3_ENDPOINT');
  const bucket = requireEnv('S3_BUCKET');
  const accessKeyId = requireEnv('S3_ACCESS_KEY_ID');
  const secretAccessKey = requireEnv('S3_SECRET_ACCESS_KEY');
  const region = process.env.S3_REGION?.trim() || 'auto';
  const forcePathStyle = process.env.S3_FORCE_PATH_STYLE !== 'false';
  const ssl = process.env.S3_SSL !== 'false';

  const client = new S3Client({
    region,
    endpoint,
    forcePathStyle,
    credentials: { accessKeyId, secretAccessKey },
  });

  const probeKey = `production/storage-verify-${Date.now()}.txt`;
  const body = Buffer.from('billing-baba-storage-verify');

  try {
    await client.send(
      new PutObjectCommand({
        Bucket: bucket,
        Key: probeKey,
        Body: body,
        ContentType: 'text/plain',
      }),
    );
    console.log('OK  server-side PutObject');
  } catch (error) {
    const name = error instanceof Error ? error.name : 'Error';
    console.error(`FAIL server-side PutObject (${name})`);
    console.error(
      'Fix: In Railway, set billing-baba-api S3_* from billing-baba-storage-bucket variable references.',
    );
    process.exit(1);
  }

  try {
    await client.send(
      new ListObjectsV2Command({
        Bucket: bucket,
        Prefix: probeKey,
        MaxKeys: 1,
      }),
    );
    console.log('OK  ListObjectsV2');
  } catch (error) {
    const name = error instanceof Error ? error.name : 'Error';
    console.error(`FAIL ListObjectsV2 (${name})`);
    process.exit(1);
  }

  const provider = new RailwayS3Provider({
    endpoint,
    publicEndpoint: process.env.S3_PUBLIC_ENDPOINT?.trim(),
    bucket,
    region,
    accessKeyId,
    secretAccessKey,
    forcePathStyle,
    ssl,
  });

  const upload = await provider.createUploadUrl({
    key: `${probeKey}.jpg`,
    mimeType: 'image/jpeg',
    expiresInSeconds: 900,
    contentLength: body.length,
  });

  const presignedPut = await fetch(upload.url, {
    method: 'PUT',
    headers: upload.headers,
    body,
  });
  if (!presignedPut.ok) {
    const text = await presignedPut.text();
    console.error(
      `FAIL presigned PUT (${presignedPut.status})`,
      text.slice(0, 200),
    );
    process.exit(1);
  }
  console.log('OK  presigned PUT (client upload path)');
}

main().catch((error) => {
  console.error(error);
  process.exit(1);
});
