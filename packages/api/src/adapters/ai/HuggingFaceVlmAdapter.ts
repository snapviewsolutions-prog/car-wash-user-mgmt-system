import { GetObjectCommand, S3Client } from '@aws-sdk/client-s3';
import { ImageCategory } from '@carwash/shared';

export interface VlmSegmentCaption {
  segmentName?: string;
  carNumber?: string;
  carType?: string;
  carColor?: string;
  carMakeModel?: string;
  visibleDamage?: string;
  qualitySummary?: string;
  interiorItems?: string;
  confidence: number;
}

/**
 * Downloads from S3 (or mock URIs), runs multimodal HF inference with segment prompt.
 */
export class HuggingFaceVlmAdapter {
  private apiKey: string;
  private modelId: string;
  private s3: S3Client | null;

  constructor() {
    this.apiKey = process.env.HUGGINGFACE_API_KEY || 'mock-hf-token';
    this.modelId = process.env.HUGGINGFACE_MODEL_ID || 'mock-hf-model';
    this.s3 =
      process.env.AWS_REGION && process.env.AWS_S3_BUCKET
        ? new S3Client({ region: process.env.AWS_REGION })
        : null;
  }

  async analyzeObject(
    storageUri: string,
    category: ImageCategory,
    segmentName?: string,
  ): Promise<VlmSegmentCaption> {
    const imageBytes = await this.resolveImageBytes(storageUri);
    return this.infer(imageBytes, category, segmentName);
  }

  private async resolveImageBytes(storageUri: string): Promise<Buffer> {
    if (storageUri.startsWith('memory://') || storageUri.startsWith('mock://')) {
      return Buffer.from('mock-image-bytes');
    }

    if (storageUri.startsWith('s3://') && this.s3) {
      const withoutScheme = storageUri.slice(5);
      const slash = withoutScheme.indexOf('/');
      const bucket = withoutScheme.slice(0, slash);
      const key = withoutScheme.slice(slash + 1);
      const res = await this.s3.send(new GetObjectCommand({ Bucket: bucket, Key: key }));
      const chunks: Uint8Array[] = [];
      const stream = res.Body as AsyncIterable<Uint8Array>;
      for await (const chunk of stream) {
        chunks.push(chunk);
      }
      return Buffer.concat(chunks);
    }

    if (storageUri.startsWith('http')) {
      const res = await fetch(storageUri);
      if (!res.ok) throw new Error(`Failed to fetch image HTTP ${res.status}`);
      return Buffer.from(await res.arrayBuffer());
    }

    return Buffer.from(storageUri, 'base64');
  }

  private async infer(
    imageBytes: Buffer,
    category: ImageCategory,
    segmentName?: string,
  ): Promise<VlmSegmentCaption> {
    if (this.apiKey === 'mock-hf-token' || process.env.NODE_ENV === 'test') {
      return {
        segmentName,
        carNumber: 'KA-03-MY-4123',
        carType: 'SUV',
        carColor: 'Black',
        carMakeModel: 'Demo Vehicle',
        visibleDamage: category === 'damage-evidence' ? 'Minor scratch on panel' : 'None',
        qualitySummary: 'Acceptable coverage for segment capture.',
        interiorItems: 'Standard cabin items',
        confidence: 0.9,
      };
    }

    const prompt =
      segmentName != null
        ? `Describe vehicle geometry + damage cues for segment ${segmentName}. Return JSON with carNumber, carType, carColor, carMakeModel, visibleDamage, qualitySummary, interiorItems.`
        : 'Describe vehicle geometry and damage cues. Return JSON fields carNumber, carType, carColor, carMakeModel, visibleDamage, qualitySummary, interiorItems.';

    const b64 = imageBytes.toString('base64');
    const response = await fetch(`https://api-inference.huggingface.co/models/${this.modelId}`, {
      method: 'POST',
      headers: {
        Authorization: `Bearer ${this.apiKey}`,
        'Content-Type': 'application/json',
      },
      body: JSON.stringify({
        inputs: {
          image: b64,
          text: prompt,
        },
      }),
    });

    if (!response.ok) {
      throw new Error(`HF VLM HTTP ${response.status}`);
    }

    const data = (await response.json()) as Record<string, unknown>;
    return {
      segmentName,
      carNumber: String(data.carNumber ?? ''),
      carType: String(data.carType ?? ''),
      carColor: String(data.carColor ?? ''),
      carMakeModel: String(data.carMakeModel ?? ''),
      visibleDamage: String(data.visibleDamage ?? ''),
      qualitySummary: String(data.qualitySummary ?? ''),
      interiorItems: String(data.interiorItems ?? ''),
      confidence: typeof data.confidence === 'number' ? data.confidence : 0.85,
    };
  }
}
