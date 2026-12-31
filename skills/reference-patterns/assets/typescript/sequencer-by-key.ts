/**
 * Runs tasks that share a key in order; different keys run in parallel.
 * A failed task does not block the next one. A task that never settles does: give it a deadline.
 * Coordinates ONE process only. Across processes use a transaction or a database lock.
 *
 * Adapted from microsoft/vscode, src/vs/base/common/async.ts (SequencerByKey).
 * Copyright (c) Microsoft Corporation. MIT License, see ../THIRD_PARTY_NOTICES.md.
 */
export class SequencerByKey<K> {
  readonly #tails = new Map<K, Promise<unknown>>();

  queue<T>(key: K, task: () => Promise<T>): Promise<T> {
    const previous = this.#tails.get(key) ?? Promise.resolve();
    const next = previous
      .catch(() => {})
      .then(task)
      .finally(() => {
        // A newer task may have been queued meanwhile: only the last one clears the key.
        if (this.#tails.get(key) === next) this.#tails.delete(key);
      });
    this.#tails.set(key, next);
    return next;
  }

  get size(): number {
    return this.#tails.size;
  }
}
