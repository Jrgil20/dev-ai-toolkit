/**
 * An error with two audiences: `message` is safe for users, `cause` is for logs only.
 * Idea from tailscale/util/vizerror; own implementation.
 */
export class VisibleError extends Error {
  readonly code: string;
  readonly status: number;

  constructor(code: string, status: number, publicMessage: string, cause?: unknown) {
    super(publicMessage, { cause });
    this.name = "VisibleError";
    this.code = code;
    this.status = status;
  }
}

export function toPublic(err: unknown): { status: number; body: { error: string; message: string } } {
  if (err instanceof VisibleError) {
    return { status: err.status, body: { error: err.code, message: err.message } };
  }
  // Unclassified errors stay hidden: they may carry SQL, paths or credentials. Log them.
  return { status: 500, body: { error: "INTERNAL", message: "Internal error." } };
}
