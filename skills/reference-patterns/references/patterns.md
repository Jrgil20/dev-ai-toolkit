# Pattern cards

Sources read on 2026-12-30. Code links are pinned to the commit that was read.

## P1. Typed errors

- **Source:** LevelDB [`Status`](https://github.com/google/leveldb/blob/29465588d3dfdc80fba5e198037582b8fdb5dd60/include/leveldb/status.h#L24-L76) and the HTTPX [exception tree](https://github.com/encode/httpx/blob/e347fb5e93b91f7cf63a575f595f33db8d90fe20/httpx/_exceptions.py#L1-L33).
- **Idea:** "not found" and "corrupt" are different answers. A failure never looks like valid data.
- **Apply:** list the failures the caller would treat differently and give each a type or code. If all are treated the same, let the error propagate.
- **Does not solve:** retries or deadlines.
- **Check:** force a network failure and an empty result; the caller must tell them apart.

## P2. Arguments as data, kill the tree

- **Source:** google/zx [`quote`](https://github.com/google/zx/blob/3b04a6ae3e34b1a7ee6b925f1efcceb901f0d8a5/src/util.ts#L75-L92) and [`kill`](https://github.com/google/zx/blob/3b04a6ae3e34b1a7ee6b925f1efcceb901f0d8a5/src/core.ts#L1057-L1092).
- **Idea:** user input never becomes shell syntax, and cancelling also ends the grandchildren.
- **Apply:** argument array with `shell: false`, a deadline, an output limit and a process group.
- **Does not solve:** a program that treats its own arguments as code or options. Validate those values.
- **Check:** pass `x; touch marker` and confirm the marker does not exist; time out a process that has a child.

## P3. Separate process for model-generated code

- **Source:** nanochat [`execution.py`](https://github.com/karpathy/nanochat/blob/92d63d4e8bb4df75c3b71618f31ddde2378b2bcd/nanochat/execution.py). Its header also lists what is not covered.
- **Idea:** the evaluator survives infinite loops and memory abuse, and does not lend its secrets.
- **Apply:** new interpreter, clean environment, temporary folder, memory limit and deadline. Record timeout and error as separate outcomes.
- **Does not solve:** hostile code. It can use the network and read files. Use a container or a virtual machine.
- **Check:** run an infinite loop from a worker thread. `SIGALRM` only works in the main thread.

## P4. Queue per key

- **Source:** VS Code [`SequencerByKey`](https://github.com/microsoft/vscode/blob/265d56eaa45c67b53bc9f31d62fff6b1ede676c3/src/vs/base/common/async.ts#L362-L379).
- **Idea:** work on the same item runs in order; everything else stays parallel.
- **Apply:** use the narrowest key that protects the data, such as an order or chat ID.
- **Does not solve:** several processes or servers. Use a transaction, a unique constraint or a database lock.
- **Check:** run two updates of one key at once, with a failed task before them; both must persist.

## P5. Optimistic update with rollback

- **Source:** TanStack Query [optimistic updates guide](https://github.com/TanStack/query/blob/294671ddd0ec85a935279821775d6e055ba1db2c/docs/framework/react/guides/optimistic-updates.md?plain=1#L107-L122).
- **Idea:** save the previous state, restore it on error and always read again.
- **Apply:** in React use the library. Elsewhere, keep the three steps in one function.
- **Does not solve:** two overlapping updates. Serialize them with P4 or let the re-read decide.
- **Check:** make the server reject the write; the screen must return to the real value and show the error.

## P6. Injectable clock

- **Source:** Tailscale [`Clock`](https://github.com/tailscale/tailscale/blob/b3c6c81757947c70eb17104a2c5403dfbf3580a5/tstime/tstime.go#L108-L137).
- **Idea:** time is a dependency, so tests control it without waiting.
- **Apply:** a `now` parameter with the real clock as default is usually enough. Put "today" in one function with an explicit time zone.
- **Does not solve:** clocks that differ between machines.
- **Check:** test just before and after local midnight. `toISOString().slice(0, 10)` returns the UTC date, not the local one.

## P7. Public error apart from the cause

- **Source:** Tailscale [`vizerror`](https://github.com/tailscale/tailscale/blob/b3c6c81757947c70eb17104a2c5403dfbf3580a5/util/vizerror/vizerror.go).
- **Idea:** what the user may see is marked on purpose. Everything else is hidden by default.
- **Apply:** one handler converts errors to responses and logs the cause.
- **Does not solve:** secrets written to logs.
- **Check:** throw an unclassified error containing a fake secret; it must not appear in the response.

## P8. Comments that record decisions

- **Source:** Go [`errgroup`](https://github.com/golang/sync/blob/1f920df1e8fcf601d1aaf0f2ea500e1d2ccce105/errgroup/errgroup.go#L81-L90) explains a rejected alternative. [`singleflight`](https://github.com/golang/sync/blob/1f920df1e8fcf601d1aaf0f2ea500e1d2ccce105/singleflight/singleflight.go#L74-L75) says what its mutex protects. LevelDB makes that [checkable by the compiler](https://github.com/google/leveldb/blob/29465588d3dfdc80fba5e198037582b8fdb5dd60/db/db_impl.h#L176-L205).
- **Idea:** write why, and what was rejected, where someone would be tempted to simplify.
- **Apply:** one line beside each lock, and "X was rejected because Y" at the decision.
- **Does not solve:** confusing code. Simplify it first. Never invent a reason: ask or leave it unknown.
- **Check:** each new comment says something the code does not.

## P9. Useful test failures

- **Source:** Google Go style, [useful test failures](https://google.github.io/styleguide/go/decisions.html#useful-test-failures), and its code review guide, [tests](https://google.github.io/eng-practices/review/reviewer/looking-for.html).
- **Idea:** a failure names the function, input, actual and expected values. A test must fail when the code is broken.
- **Apply:** assert the exact error code. Never put the "should have failed" assertion inside the `try` whose `catch` accepts any error.
- **Does not solve:** missing cases.
- **Check:** break the code on purpose, see the test fail with a clear message, then restore it.

## P10. One change, one idea

- **Source:** Google [small CLs](https://google.github.io/eng-practices/review/developer/small-cls.html): about 100 lines is usually reasonable and 1000 is usually too large.
- **Idea:** a small change is easier to review, revert and blame.
- **Apply:** separate refactor, behavior and documentation. Keep each test with its behavior.
- **Does not solve:** a design that is wrong as a whole.
- **Check:** the commit subject describes the entire diff without "and", and the suite passes at that commit.
