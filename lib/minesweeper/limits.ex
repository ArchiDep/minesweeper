defmodule Minesweeper.Limits do
  @moduledoc """
  The limits that keep the database from growing indefinitely, whoever uses the
  application:

  * No new game can be started while too many games are ongoing.
  * A game expires after a maximum duration. It can then no longer be played,
    and it is deleted when the next game is started.
  * Only the most recently completed games are kept. Older ones are deleted when
    a game ends.

  They are configured in `config/config.exs`, and can be overridden by
  environment variables (see `Minesweeper.Config`).
  """

  import Ecto.Query, only: [from: 2]

  alias Minesweeper.Game

  require Logger

  @doc """
  The largest width and height of a board. Larger boards would let a single game
  store thousands of moves.
  """
  def max_board_size(), do: 50

  def max_ongoing_games(), do: fetch!(:max_ongoing_games)

  def max_game_duration(), do: fetch!(:max_game_duration)

  def max_completed_games(), do: fetch!(:max_completed_games)

  @doc """
  Logs the configured limits, so that whoever runs the application can check
  them.
  """
  def log_configuration() do
    Logger.info(
      "Limits: at most #{max_ongoing_games()} ongoing games, " <>
        "games expire after #{max_game_duration()} seconds, " <>
        "#{max_completed_games()} completed games kept"
    )
  end

  @doc """
  Whether the game is ongoing but has expired.
  """
  def expired?(game, now \\ DateTime.utc_now())

  def expired?(%Game{state: :ongoing, expires_at: expires_at}, now) do
    DateTime.compare(expires_at, now) != :gt
  end

  def expired?(%Game{}, _now), do: false

  @doc """
  Fails if more games are ongoing than allowed. It is meant to run in the
  transaction that creates a game, after its creation and after expired games
  have been deleted.

  Concurrent transactions do not see each other's games, so concurrent requests
  may exceed the limit by a few games. This is acceptable: the limit protects the
  database, and the number of concurrent transactions is limited by the size of
  the database connection pool.
  """
  def check_ongoing_games(repo) do
    max = max_ongoing_games()
    count = repo.aggregate(from(g in Game, where: g.state == :ongoing), :count)

    if count <= max do
      {:ok, count}
    else
      {:error, {:too_many_ongoing_games, max}}
    end
  end

  def delete_expired_games(repo, now \\ DateTime.utc_now()) do
    {count, _} =
      repo.delete_all(from(g in Game, where: g.state == :ongoing and g.expires_at <= ^now))

    {:ok, count}
  end

  @doc """
  Logs how many games were deleted, once the transaction that deleted them has
  been committed.
  """
  def log_deleted_games(0, _kind), do: :ok

  def log_deleted_games(count, kind) when is_integer(count) do
    Logger.info("Deleted #{count} #{kind} game(s)")
  end

  @doc """
  Deletes the oldest completed games beyond the maximum number to keep. Their
  moves are deleted with them by the database.
  """
  def delete_old_completed_games(repo) do
    old_games =
      from(g in Game,
        where: g.state in [:win, :loss],
        order_by: [desc: g.updated_at],
        offset: ^max_completed_games(),
        select: g.id
      )

    {count, _} = repo.delete_all(from(g in Game, where: g.id in subquery(old_games)))

    {:ok, count}
  end

  defp fetch!(key) do
    :minesweeper
    |> Application.fetch_env!(__MODULE__)
    |> Keyword.fetch!(key)
  end
end
