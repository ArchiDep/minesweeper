defmodule Minesweeper.Application do
  # See https://hexdocs.pm/elixir/Application.html
  # for more information on OTP Applications
  @moduledoc false

  use Application

  def start(_type, _args) do
    Minesweeper.Limits.log_configuration()

    children = [
      # Start the Ecto repository
      Minesweeper.Repo,
      # Apply pending database migrations before accepting requests
      {Ecto.Migrator,
       repos: Application.fetch_env!(:minesweeper, :ecto_repos), skip: skip_migrations?()},
      # Start the PubSub system
      {Phoenix.PubSub, name: Minesweeper.PubSub},
      # Start the Endpoint (http/https)
      MinesweeperWeb.Endpoint
      # Start a worker by calling: Minesweeper.Worker.start_link(arg)
      # {Minesweeper.Worker, arg}
    ]

    # See https://hexdocs.pm/elixir/Supervisor.html
    # for other strategies and supported options
    opts = [strategy: :one_for_one, name: Minesweeper.Supervisor]
    Supervisor.start_link(children, opts)
  end

  # Migrations are applied at startup only in a release (such as in production),
  # since there is no Mix to run "mix ecto.migrate" with. In development and
  # tests, Mix runs them instead.
  defp skip_migrations?() do
    System.get_env("RELEASE_NAME") == nil
  end

  # Tell Phoenix to update the endpoint configuration
  # whenever the application is updated.
  def config_change(changed, _new, removed) do
    MinesweeperWeb.Endpoint.config_change(changed, removed)
    :ok
  end
end
