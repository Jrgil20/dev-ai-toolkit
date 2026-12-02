declare function requireSession(req: unknown): Promise<{ userId: string }>;
declare function loadOrders(userId: string): Promise<unknown>;

// ruleid: handler-requires-session
export async function GET(req: unknown) {
  return loadOrders("anonymous");
}

// ok: handler-requires-session
export async function POST(req: unknown) {
  const session = await requireSession(req);
  return loadOrders(session.userId);
}

// ok: handler-requires-session
export async function helperFunction(req: unknown) {
  return loadOrders("internal");
}
