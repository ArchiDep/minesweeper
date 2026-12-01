import { expect, test } from '@playwright/test';

import {
  allPositions,
  cell,
  formatPreviousGameTime,
  includesPosition,
  isHidden,
  previousGame,
  startGame,
  uncover,
  uncoverAll
} from './support/board';
import { readGame } from './support/database';
import type { Position } from './support/schemas';

// The tests play on the "Beginner" board.
const width = 9;
const height = 9;
const numberOfBombs = 10;

test('a player wins a game after resuming it, and finds it among the previous games', async ({
  page
}) => {
  await page.goto('/');

  const gameId = await startGame(page, 'Beginner', [5, 5]);
  await expect(page.getByText(`${numberOfBombs} bombs left`)).toBeVisible();

  const { bombs } = await readGame(gameId);
  expect(bombs).toHaveLength(numberOfBombs);
  const safePositions = allPositions(width, height).filter(
    position => !includesPosition(bombs, position)
  );

  // Flag a bomb.
  const flaggedBomb = bombs[0];
  if (flaggedBomb === undefined) {
    throw new Error('The game has no bombs');
  }

  await cell(page, flaggedBomb).click({ button: 'right' });
  await expect(cell(page, flaggedBomb).locator('.flagged')).toBeVisible();
  await expect(page.getByText(`${numberOfBombs - 1} bombs left`)).toBeVisible();

  // Play half of the game, then come back to it later: the board and the flag
  // are as they were.
  await uncoverAll(page, safePositions.slice(0, safePositions.length / 2));
  const uncoveredCount = await page.locator('#game .uncovered').count();

  await page.reload();
  await expect(page.locator('#game .uncovered')).toHaveCount(uncoveredCount);
  await expect(cell(page, flaggedBomb).locator('.flagged')).toBeVisible();
  await expect(page.getByText(`${numberOfBombs - 1} bombs left`)).toBeVisible();

  // Win by uncovering all the other cells without a bomb.
  await uncoverAll(page, safePositions);
  await expect(page.getByText('You win!')).toBeVisible();
  await expect(page.locator('#game .defused')).toHaveCount(numberOfBombs);

  const game = await readGame(gameId);
  expect(game.state).toBe('win');

  // The game is now listed among the previous games.
  await page.reload();
  await expect(
    previousGame(
      page,
      `${width}x${height} game with ${numberOfBombs} bombs won at ${formatPreviousGameTime(game.updated_at)}`
    )
  ).toBeVisible();
});

test('a player loses a game, and finds it among the previous games', async ({
  page
}) => {
  await page.goto('/');

  const gameId = await startGame(page, 'Beginner', [1, 1]);
  const { bombs } = await readGame(gameId);

  // Uncover one more cell without a bomb.
  let safePosition: Position | undefined;
  for (const position of allPositions(width, height)) {
    if (!includesPosition(bombs, position) && (await isHidden(page, position))) {
      safePosition = position;
      break;
    }
  }

  if (safePosition === undefined) {
    throw new Error('The game has no hidden cell without a bomb');
  }

  await uncover(page, safePosition);

  // Then step on a bomb.
  const bomb = bombs[0];
  if (bomb === undefined) {
    throw new Error('The game has no bombs');
  }

  await uncover(page, bomb);
  await expect(page.getByText('You lose.')).toBeVisible();
  await expect(page.locator('#game .bomb')).toHaveCount(numberOfBombs);

  const game = await readGame(gameId);
  expect(game.state).toBe('loss');
  expect(game.moves).toBe(3);

  // Playing again brings back the choice of difficulty, and the game is now
  // listed among the previous games.
  await page.getByRole('button', { name: 'Play again' }).click();
  await expect(
    page.getByRole('button', { name: 'Beginner', exact: true })
  ).toBeVisible();

  await page.reload();
  await expect(
    previousGame(
      page,
      `${width}x${height} game lost in ${game.moves} moves at ${formatPreviousGameTime(game.updated_at)}`
    )
  ).toBeVisible();
});
