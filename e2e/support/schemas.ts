import * as z from 'zod';

export const Position = z.tuple([z.number(), z.number()]);
export type Position = z.infer<typeof Position>;

export const GameState = z.enum(['ongoing', 'win', 'loss']);
export type GameState = z.infer<typeof GameState>;

/**
 * Checks that a value from outside the tests (an API response or a database
 * row) has the expected shape, and returns it with the corresponding type.
 */
export function parse<T>(
  schema: z.ZodType<T>,
  value: unknown,
  description: string
): T {
  const result = schema.safeParse(value);
  if (!result.success) {
    throw new Error(
      `Invalid ${description}:\n${z.prettifyError(result.error)}`
    );
  }

  return result.data;
}
