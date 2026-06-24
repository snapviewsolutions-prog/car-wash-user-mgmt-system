import { UploadParams, StorageFile } from '@carwash/shared';
import { StorageProvider } from './StorageProvider';
import { AppError } from '../../shared/errors';

/**
 * In-memory object storage for automated tests (`NODE_ENV=test`).
 * Matches S3 semantics: `fileId` is the opaque object key; `storageUri` uses `s3://` form for parsers.
 *
 * SnapView-style deploys always use {@link S3StorageProvider}; this class is never used in prod.
 */
export class MemoryStorageProvider implements StorageProvider {
  private static readonly MOCK_BUCKET = 'test-bucket';
  private mockFiles = new Map<
    string,
    { buffer: Buffer; fileName: string; isCold: boolean; isArchived: boolean }
  >();

  async uploadFile(params: UploadParams): Promise<StorageFile> {
    const suffix = `${params.outletId}/${params.washId}/${Math.random().toString(36).slice(2, 11)}-${params.fileName.replace(/[^a-zA-Z0-9._-]/g, '_')}`;
    const fileId = suffix;
    const storageUri = `s3://${MemoryStorageProvider.MOCK_BUCKET}/${fileId}`;

    this.mockFiles.set(fileId, {
      buffer: params.fileBuffer,
      fileName: params.fileName,
      isCold: false,
      isArchived: false,
    });

    return {
      fileId,
      storageUri,
      sizeBytes: params.fileBuffer.length,
    };
  }

  async deleteFile(fileId: string): Promise<void> {
    if (!this.mockFiles.has(fileId)) {
      throw new AppError(404, 'STORAGE_FILE_NOT_FOUND', 'File not found in object storage.');
    }
    this.mockFiles.delete(fileId);
  }

  async generateSignedUrl(fileId: string, expiresInSeconds: number): Promise<string> {
    if (!this.mockFiles.has(fileId)) {
      throw new AppError(404, 'STORAGE_FILE_NOT_FOUND', 'File not found in object storage.');
    }
    return `https://localhost/mock-signed/${encodeURIComponent(fileId)}?expires=${expiresInSeconds}`;
  }

  async archiveFile(fileId: string): Promise<void> {
    const file = this.mockFiles.get(fileId);
    if (!file) {
      throw new AppError(404, 'STORAGE_FILE_NOT_FOUND', 'File not found in object storage.');
    }
    file.isArchived = true;
    this.mockFiles.set(fileId, file);
  }

  async moveToColdStorage(fileId: string): Promise<void> {
    const file = this.mockFiles.get(fileId);
    if (!file) {
      throw new AppError(404, 'STORAGE_FILE_NOT_FOUND', 'File not found in object storage.');
    }
    file.isCold = true;
    this.mockFiles.set(fileId, file);
  }
}
