declare function doWork(): void;
declare function logError(err: unknown): void;

export function badNamedCatch() {
  // ruleid: no-empty-catch
  try {
    doWork();
  } catch (err) {}
}

export function badOptionalCatch() {
  // ruleid: no-empty-catch
  try {
    doWork();
  } catch {}
}

export function goodCatch() {
  // ok: no-empty-catch
  try {
    doWork();
  } catch (err) {
    logError(err);
    throw err;
  }
}
