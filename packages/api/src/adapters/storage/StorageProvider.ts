import { UploadParams, StorageFile } from '@carwash/shared';

/**
 * StorageProvider Interface.
 *
 * Requirement 10.1: Exposes uploadFile, deleteFile, generateSignedUrl, archiveFile, and moveToColdStorage.
 */
export interface StorageProvider {
  uploadFile(params: UploadParams): Promise<StorageFile>;
  deleteFile(fileId: string): Promise<void>;
  generateSignedUrl(fileId: string, expiresInSeconds: number): Promise<string>;
  archiveFile(fileId: string): Promise<void>;
  moveToColdStorage(fileId: string): Promise<void>;
}
