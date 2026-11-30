import Config

# Configure the database connection.
config :minesweeper, Minesweeper.Repo,
  show_sensitive_data_on_connection_error: true,
  pool_size: 10

# For development, we disable any cache and enable debugging and code reloading.
#
# The watchers configuration can be used to run external watchers to your
# application. We use it to rebuild the frontend (Elm, JavaScript and CSS) with
# esbuild when its sources change.
config :minesweeper, MinesweeperWeb.Endpoint,
  debug_errors: true,
  code_reloader: true,
  check_origin: false,
  watchers: [
    node: [
      "build.mjs",
      "--watch",
      cd: Path.expand("../assets", __DIR__)
    ]
  ]

# Watch static and templates for browser reloading.
config :minesweeper, MinesweeperWeb.Endpoint,
  live_reload: [
    patterns: [
      ~r"priv/static/.*(js|css|png|jpeg|jpg|gif|svg)$",
      ~r"lib/minesweeper_web/(controllers|errors|layout)/.*(ex|eex)$",
      ~r"lib/minesweeper_web/router\.ex$"
    ]
  ]

# Do not include metadata nor timestamps in development logs.
config :logger, :default_formatter, format: "[$level] $message\n"

# Set a higher stacktrace during development. Avoid configuring such
# in production as building large stacktraces may be expensive.
config :phoenix, :stacktrace_depth, 20

# Initialize plugs at runtime for faster development compilation.
config :phoenix, :plug_init_mode, :runtime
