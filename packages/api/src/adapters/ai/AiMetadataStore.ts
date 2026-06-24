import { PutObjectCommand, S3Client } from '@aws-sdk/client-s3';
import type { VlmSegmentCaption } from './HuggingFaceVlmAdapter';

/** Persist HF JSON captions under tenant metadata/ prefix in S3. */
export class AiMetadataStore {
  private s3: S3Client | null;
  private defaultBucket: string;

  constructor() {
    this.defaultBucket = process.env.AWS_S3_BUCKET?.trim() ?? '';
    this.s3 =
      process.env.AWS_REGION && this.defaultBucket
        ? new S3Client({ region: process.env.AWS_REGION })
        : null;
  }

  async writeCaption(params: {
    storageUri: string;
    imageId: string;
    washId: string;
    caption: VlmSegmentCaption;
  }): Promise<string | null> {
    if (!this.s3) return null;

    const { bucket, keyRoot } = this.parseStorageUri(params.storageUri);
    const bucketName = bucket || this.defaultBucket;
    const metaKey = `${keyRoot}/metadata/${params.washId}/${params.imageId}.json`;

    await this.s3.send(
      new PutObjectCommand({
        Bucket: bucketName,
        Key: metaKey,
        ContentType: 'application/json',
        Body: JSON.stringify({
          imageId: params.imageId,
          washId: params.washId,
          capturedAt: new Date().toISOString(),
          caption: params.caption,
        }),
      }),
    );

    return `s3://${bucketName}/${metaKey}`;
  }

  private parseStorageUri(uri: string): { bucket: string; keyRoot: string } {
    if (!uri.startsWith('s3://')) {
      return { bucket: this.defaultBucket, keyRoot: 'metadata' };
    }
    const without = uri.slice(5);
    const slash = without.indexOf('/');
    const bucket = without.slice(0, slash);
    const key = without.slice(slash + 1);
    const parts = key.split('/');
    parts.pop();
    return { bucket, keyRoot: parts.join('/') || 'metadata' };
  }
}
