defmodule Minesweeper do
  @moduledoc """
  Minesweeper keeps the contexts that define your domain
  and business logic.

  Contexts are also responsible for managing your data, regardless
  if it comes from the database, an external API or others.
  """

  import Ecto.Query, only: [from: 2]
  import Minesweeper.Board, only: [is_column: 1, is_row: 1]

  alias Ecto.Multi
  alias Ecto.UUID
  alias Minesweeper.Game
  alias Minesweeper.GameServer
  alias Minesweeper.Limits
  alias Minesweeper.Move
  alias Minesweeper.Repo

  require Logger

  @doc """
  Creates a game and plays its first move, unless too many games are ongoing.
  Expired games are deleted first, so that they do not count. If the first move
  ends the game, the oldest completed games beyond the limit are deleted.
  """
  def start_game(params) when is_map(params) do
    result =
      Multi.new()
      |> Multi.run(:expired_games, fn repo, _ -> Limits.delete_expired_games(repo) end)
      |> Multi.insert(:game, Game.new(params, Limits.max_game_duration()), returning: [:id])
      |> Multi.run(:ongoing_games, fn repo, _ -> Limits.check_ongoing_games(repo) end)
      |> Multi.insert(:first_move, fn %{game: game} -> Move.first(game.first_move, game) end)
      |> Multi.run(:old_games, fn repo, %{game: game} ->
        if game.state == :ongoing, do: {:ok, 0}, else: Limits.delete_old_completed_games(repo)
      end)
      |> Repo.transact()

    case result do
      {:ok, %{game: game, first_move: first_move, expired_games: expired, old_games: old}} ->
        Limits.log_deleted_games(expired, "expired")
        Limits.log_deleted_games(old, "old completed")

        Logger.info(
          "Created game #{game.id} (#{game.width}x#{game.height}, #{length(game.bombs)} bombs) " <>
            "with first move #{inspect(first_move.position)}"
        )

        log_game_end(game)
        result

      {:error, :ongoing_games, {:too_many_ongoing_games, max} = reason, _} ->
        Logger.info("Refused to create a game: #{max} games are already ongoing")
        {:error, reason}

      error ->
        error
    end
  end

  def find_game(id) when is_binary(id) do
    with {:ok, game_id} <- cast_game_id(id) do
      case Repo.one(from g in Game, where: g.id == ^game_id, preload: :moves) do
        nil -> {:error, {:not_found, :game}}
        game -> ensure_not_expired(game)
      end
    end
  end

  def list_games() do
    games =
      Repo.all(
        from g in Game,
          where: g.state in [:win, :loss],
          order_by: [desc: g.updated_at],
          preload: :moves
      )

    {:ok, games}
  end

  def play(id, [col, row] = position)
      when is_binary(id) and is_column(col) and is_row(row) do
    with {:ok, game_id} <- cast_game_id(id),
         :ok <- ensure_game_ongoing(game_id),
         {:ok, %Move{} = move} <- play_in_game_server(game_id, position) do
      Logger.info("Played move #{inspect(move.position)} in game #{game_id}")
      log_game_end(move.game)
      delete_old_completed_games(move.game)
      {:ok, move}
    end
  end

  # A game's server stops when the game ends or expires, or when it has been idle
  # for a while. If it stopped just before the move was sent to it, it is started
  # again, which checks the game's state again.
  defp play_in_game_server(game_id, position, attempts \\ 2) do
    with {:ok, _} <- GameServer.start_link(game_id) do
      case GameServer.play(game_id, position) do
        {:error, :game_server_stopped} when attempts > 1 ->
          play_in_game_server(game_id, position, attempts - 1)

        result ->
          result
      end
    end
  end

  # Once a game ends, the oldest completed games beyond the limit are deleted. If
  # this fails, they will be deleted when the next game ends.
  defp delete_old_completed_games(%Game{state: :ongoing}), do: :ok

  defp delete_old_completed_games(%Game{}) do
    {:ok, count} = Limits.delete_old_completed_games(Repo)
    Limits.log_deleted_games(count, "old completed")
  end

  defp log_game_end(%Game{state: :ongoing}), do: :ok

  defp log_game_end(%Game{id: id, state: state}) do
    Logger.info("Game #{id} ended with state #{state}")
  end

  defp ensure_game_ongoing(game_id) do
    case Repo.one(from(g in Game, where: g.id == ^game_id)) do
      nil ->
        {:error, {:not_found, :game}}

      %Game{state: :ongoing} = game ->
        with {:ok, _} <- ensure_not_expired(game), do: :ok

      %Game{state: state} ->
        {:error, {:game_done, state}}
    end
  end

  defp ensure_not_expired(%Game{} = game) do
    if Limits.expired?(game) do
      {:error, {:game_expired, game}}
    else
      {:ok, game}
    end
  end

  defp cast_game_id(id) do
    case UUID.cast(id) do
      {:ok, uuid} -> {:ok, uuid}
      _ -> {:error, {:not_found, :game}}
    end
  end
end
