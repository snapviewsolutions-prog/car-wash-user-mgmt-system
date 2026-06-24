import { createTimestamp } from '../repositories/InMemoryDb';

export interface LogEntry {
  level: 'info' | 'warn' | 'error';
  message: string;
  timestamp: string;
  [key: string]: unknown;
}

/**
 * Structured Logger with PII and Secret Sanitization.
 *
 * Requirement 16.1: API SHALL support structured logging using JSON format.
 * Requirement 19.3: Worker logs MUST use structured JSON format, including level, message, and timestamp.
 * Requirement 19.4: Logger MUST sanitize logs, ensuring no secrets (JWT_SECRET, HuggingFace keys) or customer PII (names, phone) are leaked.
 */
export class StructuredLogger {
  private secretsToRedact: Set<string> = new Set();

  constructor() {
    // Add active secrets from environment variables to redaction list
    if (process.env.JWT_SECRET) this.secretsToRedact.add(process.env.JWT_SECRET);
    if (process.env.JWT_REFRESH_SECRET) this.secretsToRedact.add(process.env.JWT_REFRESH_SECRET);
    if (process.env.HUGGINGFACE_API_KEY) this.secretsToRedact.add(process.env.HUGGINGFACE_API_KEY);
    if (process.env.PLATE_RECOGNIZER_TOKEN) this.secretsToRedact.add(process.env.PLATE_RECOGNIZER_TOKEN);
    if (process.env.AWS_SECRET_ACCESS_KEY) {
      this.secretsToRedact.add(process.env.AWS_SECRET_ACCESS_KEY);
    }
  }

  /** Adds dynamic secrets to the redaction dictionary during runtime or test. */
  addSecret(secret: string): void {
    if (secret && secret.trim().length > 3) {
      this.secretsToRedact.add(secret);
    }
  }

  /**
   * Sanitizes strings by replacing secrets and 10-digit phone numbers with placeholders.
   */
  public sanitize(text: string): string {
    let sanitized = text;

    // 1. Redact known secrets
    for (const secret of this.secretsToRedact) {
      if (secret && secret.length > 0) {
        // Escape special regex characters in the secret
        const escaped = secret.replace(/[-\/\\^$*+?.()|[\]{}]/g, '\\$&');
        const regex = new RegExp(escaped, 'g');
        sanitized = sanitized.replace(regex, '[REDACTED_SECRET]');
      }
    }

    // 2. Redact 10-digit phone numbers (standard PII pattern)
    sanitized = sanitized.replace(/\b[0-9]{10}\b/g, '[REDACTED_PHONE]');

    return sanitized;
  }

  private log(level: 'info' | 'warn' | 'error', message: string, metadata?: Record<string, unknown>): string {
    const entry: LogEntry = {
      level,
      message: this.sanitize(message),
      timestamp: new Date().toISOString(),
    };

    if (metadata) {
      // Sanitize metadata string values
      const sanitizedMeta: Record<string, unknown> = {};
      for (const [key, val] of Object.entries(metadata)) {
        if (typeof val === 'string') {
          sanitizedMeta[key] = this.sanitize(val);
        } else {
          sanitizedMeta[key] = val;
        }
      }
      Object.assign(entry, sanitizedMeta);
    }

    const logString = JSON.stringify(entry);
    
    // In live environments, write to process.stdout/stderr
    if (process.env.NODE_ENV !== 'test') {
      if (level === 'error') {
        console.error(logString);
      } else {
        console.log(logString);
      }
    }

    return logString;
  }

  info(message: string, metadata?: Record<string, unknown>): string {
    return this.log('info', message, metadata);
  }

  warn(message: string, metadata?: Record<string, unknown>): string {
    return this.log('warn', message, metadata);
  }

  error(message: string, metadata?: Record<string, unknown>): string {
    return this.log('error', message, metadata);
  }
}
export const appLogger = new StructuredLogger();
