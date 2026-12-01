import { execFile } from 'node:child_process';

import * as z from 'zod';

import { GameState, parse, Position } from './schemas';

const StoredGame = z.object({
  state: GameState,
  bombs: z.array(Position),
  moves: z.number(),
  // Seconds since the epoch, in UTC.
  updated_at: z.number()
});
export type StoredGame = z.infer<typeof StoredGame>;

// The game's ID is passed as a psql variable, which psql quotes, rather than
// written into the query.
const selectGame = `
  SELECT json_build_object(
    'state', state,
    'bombs', bombs,
    'moves', (SELECT count(*) FROM moves WHERE game_id = games.id),
    'updated_at', extract(epoch FROM updated_at)
  )
  FROM games
  WHERE id = :'id';
`;

/**
 * Reads a game from the database of the Docker Compose application. This is
 * how the tests know where the bombs are, which the application only reveals
 * once the game is over.
 */
export async function readGame(id: string): Promise<StoredGame> {
  const output = await run(
    'docker',
    [
      'compose',
      'exec',
      '--no-TTY',
      'db',
      'psql',
      '--username=minesweeper',
      '--dbname=minesweeper',
      '--no-align',
      '--tuples-only',
      '--quiet',
      '--set=ON_ERROR_STOP=1',
      `--set=id=${id}`
    ],
    selectGame
  );

  if (output.trim() === '') {
    throw new Error(`Game ${id} not found in the database`);
  }

  const row: unknown = JSON.parse(output);
  return parse(StoredGame, row, `game ${id} from the database`);
}

function run(
  command: string,
  args: readonly string[],
  input: string
): Promise<string> {
  return new Promise((resolve, reject) => {
    const child = execFile(command, args, (error, stdout, stderr) => {
      if (error) {
        reject(new Error(`${command} failed: ${stderr}`, { cause: error }));
      } else {
        resolve(stdout);
      }
    });

    if (child.stdin === null) {
      reject(new Error(`Could not write to the standard input of ${command}`));
    } else {
      child.stdin.end(input);
    }
  });
}
