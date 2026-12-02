# This file is responsible for configuring your application and its dependencies
# with the aid of the Mix.Config module.
#
# This configuration file is loaded before any dependency and is restricted to
# this project.

import Config

config :minesweeper,
  ecto_repos: [Minesweeper.Repo]

# Configure the database connection URL.
config :minesweeper, Minesweeper.Repo, url: "ecto://minesweeper@localhost/minesweeper"

# Configure the limits that keep the database from growing indefinitely.
config :minesweeper, Minesweeper.Limits,
  # Games that have neither been won nor lost yet. No new game can be started
  # while this many are ongoing.
  max_ongoing_games: 100,
  # Seconds after which a game expires, can no longer be played, and is deleted.
  max_game_duration: 3600,
  # Won and lost games that are kept. Older ones are deleted when a game ends.
  max_completed_games: 20

# Configure the web endpoint.
config :minesweeper, MinesweeperWeb.Endpoint,
  adapter: Bandit.PhoenixAdapter,
  http: [port: 3000],
  pubsub_server: Minesweeper.PubSub,
  render_errors: [view: MinesweeperWeb.Errors.ErrorsView, accepts: ~w(html json), layout: false],
  server: true,
  # Without a port, the URL uses the port the endpoint listens on.
  url: [host: "localhost"]

# Configures Elixir's Logger.
config :logger, :default_formatter,
  format: "$time $metadata[$level] $message\n",
  metadata: [:request_id]

# Use Elixir's built-in JSON module rather than the Jason library.
config :phoenix, :json_library, JSON
config :postgrex, :json_library, JSON

config_dir = Path.dirname(__ENV__.file)

# Import environment specific config. This must remain at the bottom of this
# file so it overrides the configuration defined above.
import_config Path.join(config_dir, "#{Mix.env()}.exs")

local_config_file = Path.join(config_dir, "local.exs")
if File.exists?(local_config_file), do: import_config(local_config_file)
