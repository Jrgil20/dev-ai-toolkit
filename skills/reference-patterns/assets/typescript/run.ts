import { spawn } from "node:child_process";

export type RunResult = {
  code: number | null;
  stdout: string;
  stderr: string;
  ended: "exit" | "timeout" | "output-limit";
};

/**
 * Runs a program without a shell, with a deadline and bounded output.
 * Ideas (arguments as data, kill the whole tree) from google/zx; own implementation.
 * Group kill works on Linux and macOS, not on Windows.
 */
export function run(
  file: string,
  args: readonly string[],
  o: { timeoutMs: number; maxBytes?: number; cwd?: string },
): Promise<RunResult> {
  const maxBytes = o.maxBytes ?? 1_000_000;
  return new Promise((resolve, reject) => {
    // detached creates a process group, so grandchildren can be killed too.
    const child = spawn(file, args, { cwd: o.cwd, shell: false, detached: true, stdio: ["ignore", "pipe", "pipe"] });
    const out: Buffer[] = [];
    const err: Buffer[] = [];
    let bytes = 0;
    let ended: RunResult["ended"] = "exit";

    const stop = (why: "timeout" | "output-limit") => {
      if (ended !== "exit") return;
      ended = why;
      try {
        process.kill(-child.pid!, "SIGKILL");
      } catch {
        // The group already exited.
      }
    };
    const collect = (into: Buffer[]) => (chunk: Buffer) => {
      bytes += chunk.length;
      if (bytes > maxBytes) stop("output-limit");
      else into.push(chunk);
    };

    const timer = setTimeout(() => stop("timeout"), o.timeoutMs);
    child.stdout.on("data", collect(out));
    child.stderr.on("data", collect(err));
    child.on("error", (e) => {
      clearTimeout(timer);
      reject(new Error(`could not start ${file}`, { cause: e }));
    });
    child.on("close", (code) => {
      clearTimeout(timer);
      resolve({ code, stdout: Buffer.concat(out).toString(), stderr: Buffer.concat(err).toString(), ended });
    });
  });
}
