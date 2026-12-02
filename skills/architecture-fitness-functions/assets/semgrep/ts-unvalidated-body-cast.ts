interface CreateOrderDto {
  amount: number;
}

declare function parseOrder(raw: unknown): CreateOrderDto;

export function badCast(req: { body: unknown }): CreateOrderDto {
  // ruleid: ts-unvalidated-body-cast
  return req.body as CreateOrderDto;
}

export function goodValidated(req: { body: unknown }): CreateOrderDto {
  // ok: ts-unvalidated-body-cast
  return parseOrder(req.body);
}
