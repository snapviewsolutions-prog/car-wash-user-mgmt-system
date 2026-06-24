import { randomUUID } from 'crypto';
import {
  S3Client,
  PutObjectCommand,
  DeleteObjectCommand,
  GetObjectCommand,
  HeadObjectCommand,
  CopyObjectCommand,
  PutObjectTaggingCommand,
} from '@aws-sdk/client-s3';
import { getSignedUrl } from '@aws-sdk/s3-request-presigner';
import type { UploadParams, StorageFile } from '@carwash/shared';
import { StorageProvider } from './StorageProvider';
import { AppError } from '../../shared/errors';
import type { StorageContext } from '../../services/storageContext';

/** Encode S3 CopySource bucket/key segment per AWS semantics. */
function copySource(bucket: string, key: string): string {
  return `${bucket}/${key.split('/').map(encodeURIComponent).join('/')}`;
}

const clientCache = new Map<string, S3Client>();

function getS3Client(region: string): S3Client {
  const cached = clientCache.get(region);
  if (cached) return cached;

  const endpoint = process.env.AWS_ENDPOINT_URL?.trim();
  const client = new S3Client({
    region,
    ...(endpoint
      ? { endpoint, forcePathStyle: endpoint.includes('localhost') || endpoint.includes('127.0.0.1') }
      : {}),
  });
  clientCache.set(region, client);
  return client;
}

/**
 * AWS S3-backed storage with **per-request** bucket/prefix (Phase 2 model 2b).
 */
export class S3StorageProvider implements StorageProvider {
  private readonly client: S3Client;
  private readonly bucket: string;
  private readonly keyPrefix: string;

  constructor(context?: StorageContext) {
    const region = process.env.AWS_REGION?.trim();
    const defaultBucket = process.env.AWS_S3_BUCKET?.trim();
    if (!region || !defaultBucket) {
      throw new Error('[S3StorageProvider] AWS_REGION and AWS_S3_BUCKET are required when STORAGE_PROVIDER=s3.');
    }

    this.client = getS3Client(region);
    this.bucket = context?.bucket ?? defaultBucket;
    const basePrefix = (process.env.AWS_S3_KEY_PREFIX || '').replace(/^\/+|\/+$/g, '');
    this.keyPrefix = context?.keyPrefix ?? basePrefix;
  }

  private objectKey(params: UploadParams, fileId: string): string {
    const safe = params.fileName.replace(/[^a-zA-Z0-9._-]/g, '_');
    const segments = [this.keyPrefix, params.outletId, params.washId, `${fileId}-${safe}`].filter(Boolean);
    return segments.join('/');
  }

  private async assertExists(key: string): Promise<void> {
    try {
      await this.client.send(new HeadObjectCommand({ Bucket: this.bucket, Key: key }));
    } catch (e: unknown) {
      const name = typeof e === 'object' && e && 'name' in e ? String((e as { name?: string }).name) : '';
      const status =
        typeof e === 'object' && e && '$metadata' in e
          ? (e as { $metadata?: { httpStatusCode?: number } }).$metadata?.httpStatusCode ?? 0
          : 0;
      if (name === 'NotFound' || status === 404) {
        throw new AppError(404, 'STORAGE_FILE_NOT_FOUND', 'File not found in object storage.');
      }
      throw e;
    }
  }

  async uploadFile(params: UploadParams): Promise<StorageFile> {
    const fileId = randomUUID();
    const key = this.objectKey(params, fileId);

    await this.client.send(
      new PutObjectCommand({
        Bucket: this.bucket,
        Key: key,
        Body: params.fileBuffer,
        ContentType: params.mimeType,
        Metadata: {
          outletId: params.outletId,
          washId: params.washId,
          imageCategory: params.imageCategory,
        },
      }),
    );

    return {
      fileId: key,
      storageUri: `s3://${this.bucket}/${key}`,
      sizeBytes: params.fileBuffer.length,
    };
  }

  async deleteFile(fileId: string): Promise<void> {
    const key = fileId;
    await this.assertExists(key);
    await this.client.send(new DeleteObjectCommand({ Bucket: this.bucket, Key: key }));
  }

  async generateSignedUrl(fileId: string, expiresInSeconds: number): Promise<string> {
    const key = fileId;
    await this.assertExists(key);
    const cmd = new GetObjectCommand({ Bucket: this.bucket, Key: key });
    return getSignedUrl(this.client, cmd, { expiresIn: expiresInSeconds });
  }

  async archiveFile(fileId: string): Promise<void> {
    const key = fileId;
    await this.assertExists(key);
    await this.client.send(
      new PutObjectTaggingCommand({
        Bucket: this.bucket,
        Key: key,
        Tagging: {
          TagSet: [
            { Key: 'archived', Value: 'true' },
            { Key: 'managed-by', Value: 'carwash-api' },
          ],
        },
      }),
    );
  }

  async moveToColdStorage(fileId: string): Promise<void> {
    const key = fileId;
    await this.assertExists(key);
    await this.client.send(
      new CopyObjectCommand({
        Bucket: this.bucket,
        CopySource: copySource(this.bucket, key),
        Key: key,
        StorageClass: 'GLACIER_IR',
        MetadataDirective: 'COPY',
        TaggingDirective: 'COPY',
      }),
    );
  }
}
