// The game itself is an Elm program (see "../elm/Main.elm"). This file starts
// it with the data it needs, and saves the ongoing game in local storage when
// the program asks for it, since Elm cannot access local storage itself.
import { Elm } from '../elm/Main.elm';

const storageKey = 'minesweeper';

// The script is also loaded by pages without the game, such as error pages.
const node = document.getElementById('minesweeper');
if (node) {
  startGame(node);
}

function startGame(node) {
  // Elm has no time zone database, so the offset of the browser's time zone at
  // the time of each game (which depends on daylight saving time) is added
  // here, for the game to be displayed in local time.
  const previousGames = JSON.parse(
    document.getElementById('previous-games-data')?.textContent ?? '[]'
  ).map(game => ({
    ...game,
    utc_offset: -new Date(game.updated_at).getTimezoneOffset()
  }));

  const app = Elm.Main.init({
    node,
    flags: { stored: readStoredGame(), previousGames }
  });

  app.ports.saveGame.subscribe(saveGame);
}

function saveGame(game) {
  try {
    if (game === null) {
      localStorage.removeItem(storageKey);
    } else {
      localStorage.setItem(storageKey, JSON.stringify(game));
    }
  } catch (err) {
    console.warn('Could not save the game in local storage', err);
  }
}

function readStoredGame() {
  try {
    return JSON.parse(localStorage.getItem(storageKey)) ?? {};
  } catch (err) {
    console.warn('Could not read the game from local storage', err);
    return {};
  }
}
