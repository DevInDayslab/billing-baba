export class AppError extends Error {
  readonly code: string;
  readonly statusCode: number;
  readonly errors: Record<string, string[]> | null;
  readonly retryable?: boolean;

  constructor(
    code: string,
    message: string,
    statusCode = 500,
    errors: Record<string, string[]> | null = null,
    retryable?: boolean,
  ) {
    super(message);
    this.name = 'AppError';
    this.code = code;
    this.statusCode = statusCode;
    this.errors = errors;
    if (retryable !== undefined) {
      this.retryable = retryable;
    }
  }
}
