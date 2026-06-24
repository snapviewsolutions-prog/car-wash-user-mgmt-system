import { AppError } from '../../shared/errors';

/**
 * Resolves the opaque object key for delete/signed-URL calls.
 * Prefer persisted {@link import('@carwash/shared').ImageRecord.storageFileId}; else parse `s3://bucket/key`.
 */
export function resolveStorageObjectKey(record: {
  storageFileId?: string;
  storageUri?: string;
}): string {
  if (record.storageFileId && record.storageFileId.trim() !== '') {
    return record.storageFileId;
  }
  const uri = record.storageUri?.trim() ?? '';
  const s3 = uri.match(/^s3:\/\/[^/]+\/(.+)$/s);
  if (s3?.[1]) {
    return s3[1];
  }
  throw new AppError(
    500,
    'IMAGE_STORAGE_KEY_MISSING',
    'Image record has no storageFileId and storageUri is not a valid s3:// URI.',
  );
}
