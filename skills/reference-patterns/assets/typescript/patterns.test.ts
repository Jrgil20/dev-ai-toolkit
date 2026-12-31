import assert from "node:assert/strict";
import { existsSync, mkdtempSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { after, test } from "node:test";
import { setTimeout as sleep } from "node:timers/promises";
import { optimistic } from "./optimistic.ts";
import { run } from "./run.ts";
import { SequencerByKey } from "./sequencer-by-key.ts";
import { toPublic, VisibleError } from "./visible-error.ts";

const dir = mkdtempSync(join(tmpdir(), "reference-patterns-"));
after(() => rmSync(dir, { recursive: true, force: true }));

test("SequencerByKey keeps both updates and survives a failed task", async () => {
  const queue = new SequencerByKey<string>();
  let stock = 10;
  const sell = (n: number) => async () => {
    const read = stock;
    await sleep(5);
    stock = read - n;
  };
  const failed = queue.queue("p1", async () => { throw new Error("boom"); });
  const rest = [queue.queue("p1", sell(3)), queue.queue("p1", sell(4))];
  await assert.rejects(failed, /boom/);
  await Promise.all(rest);
  assert.equal(stock, 3);
  assert.equal(queue.size, 0, "keys must not leak");
});

for (const tc of [
  { name: "visible error", err: new VisibleError("ON_HOLD", 409, "Order on hold.", new Error("secret row")), status: 409, code: "ON_HOLD" },
  { name: "unknown error", err: new Error("secret"), status: 500, code: "INTERNAL" },
  { name: "thrown string", err: "secret", status: 500, code: "INTERNAL" },
]) {
  test(`toPublic: ${tc.name}`, () => {
    const got = toPublic(tc.err);
    assert.equal(got.status, tc.status);
    assert.equal(got.body.error, tc.code);
    assert.doesNotMatch(JSON.stringify(got), /secret/);
  });
}

test("optimistic rolls back, re-reads and keeps the original error", async () => {
  let state = ["a"];
  const base = { get: () => state, set: (s: string[]) => { state = s; }, apply: (s: string[]) => [...s, "b"] };
  await assert.rejects(
    optimistic({ ...base, commit: async () => { throw new Error("denied"); }, refetch: async () => { throw new Error("offline"); } }),
    /denied/,
  );
  assert.deepEqual(state, ["a"]);
  await optimistic({ ...base, commit: async () => 1, refetch: async () => ["a", "from-server"] });
  assert.deepEqual(state, ["a", "from-server"]);
});

test("run treats a hostile argument as text", async () => {
  const mark = join(dir, "injected");
  const hostile = `account; touch ${mark}`;
  const r = await run(process.execPath, ["-e", "console.log(process.argv[1])", hostile], { timeoutMs: 5000 });
  assert.equal(r.stdout.trim(), hostile);
  assert.equal(existsSync(mark), false);
});

test("run kills grandchildren on timeout and bounds output", async () => {
  const mark = join(dir, "grandchild");
  const t = await run("sh", ["-c", `(sleep 1; touch ${mark}) & sleep 9`], { timeoutMs: 150 });
  assert.equal(t.ended, "timeout");
  await sleep(1200);
  assert.equal(existsSync(mark), false, "a grandchild survived");
  const big = await run("sh", ["-c", "yes"], { timeoutMs: 5000, maxBytes: 10_000 });
  assert.equal(big.ended, "output-limit");
  await assert.rejects(run("no-such-program", [], { timeoutMs: 500 }), /could not start/);
});
