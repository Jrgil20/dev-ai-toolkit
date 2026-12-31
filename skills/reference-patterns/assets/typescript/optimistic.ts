/**
 * Optimistic update with rollback and re-read. In React, prefer TanStack Query itself.
 * Order taken from its onMutate / onError / onSettled; own implementation.
 */
export async function optimistic<S, R>(o: {
  get: () => S;
  set: (state: S) => void;
  /** Must return a new value; mutating in place makes rollback impossible. */
  apply: (state: S) => S;
  commit: () => Promise<R>;
  refetch: () => Promise<S>;
}): Promise<R> {
  const before = o.get();
  const guess = o.apply(before);
  o.set(guess);
  try {
    return await o.commit();
  } catch (err) {
    // If another action changed the state, restoring the snapshot would erase its work.
    if (o.get() === guess) o.set(before);
    throw err;
  } finally {
    // The server wins. A failed re-read must not hide the original error.
    await o.refetch().then(o.set, () => {});
  }
}
