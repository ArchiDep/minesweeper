# Lower the level that config/test.exs raised for the application's startup, so
# that tests can capture and assert info logs.
Logger.configure(level: :info)

{:ok, _} = Application.ensure_all_started(:ex_machina)
ExUnit.start()
Ecto.Adapters.SQL.Sandbox.mode(Minesweeper.Repo, :manual)
