/**
 * Custom application-wide error class for the Car Wash Management Platform.
 *
 * Allows throwing rich domain errors with HTTP status codes and structured codes
 * which are captured by the global errorHandler middleware.
 */
export class AppError extends Error {
  constructor(
    public readonly statusCode: number,
    public readonly code: string,
    message: string,
    public readonly fields?: Array<{ field: string; reason: string }>
  ) {
    super(message);
    Object.setPrototypeOf(this, AppError.prototype);
  }
}
