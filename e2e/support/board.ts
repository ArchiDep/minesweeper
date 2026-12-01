import { expect, type Locator, type Page } from '@playwright/test';
import * as z from 'zod';

import { GameState, parse, type Position } from './schemas';

const StartedGame = z.object({ id: z.string(), state: GameState });

export function allPositions(width: number, height: number): Position[] {
  const positions: Position[] = [];
  for (let col = 1; col <= width; col++) {
    for (let row = 1; row <= height; row++) {
      positions.push([col, row]);
    }
  }

  return positions;
}

export function includesPosition(
  positions: readonly Position[],
  [col, row]: Position
): boolean {
  return positions.some(([c, r]) => c === col && r === row);
}

export function cell(page: Page, [col, row]: Position): Locator {
  return page
    .locator('#game tr')
    .nth(row - 1)
    .locator('td')
    .nth(col - 1);
}

export function isHidden(page: Page, position: Position): Promise<boolean> {
  return cell(page, position)
    .locator('.unknown')
    .count()
    .then(count => count > 0);
}

/**
 * Clicks a hidden cell and waits until the application has processed the
 * move: it ignores clicks while a move is in progress.
 */
export async function uncover(
  page: Page,
  position: Position
): Promise<unknown> {
  const [response] = await Promise.all([
    page.waitForResponse(
      res =>
        res.request().method() === 'POST' &&
        new URL(res.url()).pathname.startsWith('/api/games')
    ),
    cell(page, position).click()
  ]);

  expect(response.status()).toBe(201);
  await expect(cell(page, position).locator('.unknown')).toHaveCount(0);

  const body: unknown = await response.json();
  return body;
}

/**
 * Uncovers each of the positions that is still hidden, skipping the ones that
 * previous moves revealed.
 */
export async function uncoverAll(
  page: Page,
  positions: readonly Position[]
): Promise<void> {
  for (const position of positions) {
    if (await isHidden(page, position)) {
      await uncover(page, position);
    }
  }
}

/**
 * Chooses a difficulty and plays the first move, which creates the game, then
 * returns the game's ID. If the first move happens to reveal every cell
 * without a bomb (rare, but possible), there is nothing left to play, so it
 * starts another game.
 */
export async function startGame(
  page: Page,
  difficulty: string,
  firstMove: Position
): Promise<string> {
  const maxAttempts = 5;
  for (let attempt = 1; attempt <= maxAttempts; attempt++) {
    await page.getByRole('button', { name: difficulty, exact: true }).click();

    const body = await uncover(page, firstMove);
    const game = parse(StartedGame, body, 'started game');
    if (game.state === 'ongoing') {
      return game.id;
    }

    await page.getByRole('button', { name: 'Play again' }).click();
  }

  throw new Error(`No ongoing game after ${maxAttempts} first moves`);
}

export function previousGame(page: Page, text: string): Locator {
  return page
    .locator('#previous-games li')
    .getByText(text, { exact: true })
    .first();
}

/**
 * Formats a time as the list of previous games does, for example "14:05 on
 * December 1, 2026".
 */
export function formatPreviousGameTime(epochSeconds: number): string {
  const date = new Date(epochSeconds * 1000);
  const time = [date.getUTCHours(), date.getUTCMinutes()]
    .map(n => String(n).padStart(2, '0'))
    .join(':');
  const month = new Intl.DateTimeFormat('en-US', {
    month: 'long',
    timeZone: 'UTC'
  }).format(date);

  return `${time} on ${month} ${date.getUTCDate()}, ${date.getUTCFullYear()}`;
}
