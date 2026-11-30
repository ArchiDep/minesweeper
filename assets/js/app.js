// The game itself is an Elm program (see "../elm/Main.elm"). This file starts
// it with the data it needs, and saves the ongoing game in local storage when
// the program asks for it, since Elm cannot access local storage itself.
import { Elm } from '../elm/Main.elm';

const storageKey = 'minesweeper';

const node = document.getElementById('minesweeper');
const previousGames = JSON.parse(
  document.getElementById('previous-games-data')?.textContent ?? '[]'
);

const app = Elm.Main.init({
  node,
  flags: { stored: readStoredGame(), previousGames }
});

app.ports.saveGame.subscribe(game => {
  try {
    if (game === null) {
      localStorage.removeItem(storageKey);
    } else {
      localStorage.setItem(storageKey, JSON.stringify(game));
    }
  } catch (err) {
    console.warn('Could not save the game in local storage', err);
  }
});

function readStoredGame() {
  try {
    return JSON.parse(localStorage.getItem(storageKey)) ?? {};
  } catch (err) {
    console.warn('Could not read the game from local storage', err);
    return {};
  }
}
