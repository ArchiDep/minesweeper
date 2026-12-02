import Config

# Configure the database connection.
config :minesweeper, Minesweeper.Repo, pool: Ecto.Adapters.SQL.Sandbox

# We don't run a server during test. If one is required, you can enable the
# server option below.
config :minesweeper, MinesweeperWeb.Endpoint, server: false

# Hide the info logs of the application starting before the tests run.
# test_helper.exs lowers the level to info before any test runs, so that tests
# can capture and assert info logs. Tests must capture every log they expect,
# so any log printed during a test run is unexpected.
config :logger, level: :notice

# Generate coverage report when re-running tests.
config :mix_test_watch, tasks: ["coveralls.html"]
