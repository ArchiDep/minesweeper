import Config

# Configure the database connection URL.
config :minesweeper, Minesweeper.Repo, url: Minesweeper.Config.database_url!()

# Configure the limits on the number and duration of games.
config :minesweeper, Minesweeper.Limits,
  max_ongoing_games: Minesweeper.Config.max_ongoing_games!(),
  max_game_duration: Minesweeper.Config.max_game_duration!(),
  max_completed_games: Minesweeper.Config.max_completed_games!()

# Configure the web endpoint.
config :minesweeper, MinesweeperWeb.Endpoint,
  http: [port: Minesweeper.Config.port!()],
  secret_key_base: Minesweeper.Config.secret_key_base!(),
  url: Minesweeper.Config.url!()
