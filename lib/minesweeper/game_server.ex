defmodule Minesweeper.GameServer do
  # Servers are started on demand by moves, and are not restarted when they stop.
  use GenServer, restart: :temporary

  import Ecto.Query, only: [from: 2]
  import Minesweeper.Board, only: [is_column: 1, is_row: 1]

  alias Ecto.Changeset
  alias Ecto.Multi
  alias Minesweeper.Game
  alias Minesweeper.Limits
  alias Minesweeper.Move
  alias Minesweeper.Repo
  alias Minesweeper.Rules
  alias Minesweeper.Utils

  defmodule State do
    @type t :: %__MODULE__{
            game: Game.t(),
            uncovered: list()
          }

    @enforce_keys [:game]
    defstruct [:game, uncovered: nil]
  end

  # A server stops when its game ends or expires, or after this many
  # milliseconds without a move, so that servers do not accumulate in memory.
  # It is started again by the next move.
  @idle_timeout :timer.minutes(5)

  def start_link(game_id) when is_binary(game_id) do
    Utils.start_singleton_gen_server(__MODULE__, game_id)
  end

  @doc """
  Plays a move. Returns `{:error, :game_server_stopped}` if the server stopped
  before handling it, in which case it can be started again.
  """
  def play(game_id, [col, row] = position)
      when is_binary(game_id) and is_column(col) and is_row(row) do
    GenServer.call({:global, {__MODULE__, game_id}}, {:play, position})
  catch
    :exit, {reason, _} when reason in [:noproc, :normal] ->
      {:error, :game_server_stopped}
  end

  # Server (callbacks)

  @impl true
  def init(game_id) when is_binary(game_id) do
    {:ok, nil, {:continue, game_id}}
  end

  @impl true
  def handle_continue(game_id, _) do
    case Repo.one(from(g in Game, where: g.id == ^game_id, preload: :moves)) do
      nil -> {:stop, :game_not_found, nil}
      %Game{state: :ongoing} = game -> {:noreply, initialize_state(game), @idle_timeout}
      %Game{state: state} -> {:stop, {:game_done, state}, nil}
    end
  end

  @impl true
  def handle_call({:play, [col, row] = position}, _from, state)
      when is_column(col) and is_row(row) do
    %State{
      game: %Game{width: width, height: height, bombs: bombs} = game,
      uncovered: uncovered_positions
    } = state

    with :ok <- validate_not_expired(game),
         :ok <- validate_position(game, position),
         :ok <- validate_hidden(uncovered_positions, position),
         {:ok, result} <- Rules.uncover(position, bombs, uncovered_positions, {width, height}),
         {:ok, %{game: updated_game, move: created_move}} <- persist_move(game, position, result) do
      new_state = %State{
        state
        | game: updated_game,
          uncovered: uncovered_positions ++ Enum.map(created_move.uncovered || [], &elem(&1, 0))
      }

      case updated_game.state do
        :ongoing -> {:reply, {:ok, created_move}, new_state, @idle_timeout}
        _done -> {:stop, :normal, {:ok, created_move}, new_state}
      end
    else
      {:error, {:game_expired, _}} = error -> {:stop, :normal, error, state}
      {:error, error} -> {:reply, {:error, error}, state, @idle_timeout}
    end
  end

  @impl true
  def handle_info(:timeout, state) do
    {:stop, :normal, state}
  end

  defp initialize_state(game) do
    %Game{bombs: bombs, moves: moves, width: width, height: height} = game

    {enriched_moves, all_uncovered} =
      Enum.reduce(moves, {[], []}, fn %Move{} = move, {moves, acc} ->
        {:ok, {:ongoing, uncovered}} = Rules.uncover(move.position, bombs, acc, {width, height})

        {moves ++ [%Move{move | uncovered: uncovered}],
         acc ++ Enum.map(uncovered, fn {pos, _} -> pos end)}
      end)

    %State{game: %Game{game | moves: enriched_moves}, uncovered: all_uncovered}
  end

  defp persist_move(game, position, {:ongoing, uncovered}) do
    Multi.new()
    |> Multi.put(:game, game)
    |> Multi.insert(
      :move,
      build_move(game, position, uncovered),
      returning: [:id]
    )
    |> Repo.transact()
  end

  defp persist_move(game, position, {:win, uncovered}) do
    Multi.new()
    |> Multi.update(:game, Changeset.change(game, state: :win))
    |> Multi.insert(
      :move,
      fn %{game: updated_game} -> build_move(updated_game, position, uncovered) end,
      returning: [:id]
    )
    |> Repo.transact()
  end

  defp persist_move(game, position, :loss) do
    Multi.new()
    |> Multi.update(:game, Changeset.change(game, state: :loss))
    |> Multi.insert(
      :move,
      fn %{game: game} -> build_move(game, position) end,
      returning: [:id]
    )
    |> Repo.transact()
  end

  defp build_move(game, position, uncovered \\ nil) do
    %Move{
      game: Game.shallow(game),
      position: position,
      uncovered: uncovered
    }
  end

  defp validate_not_expired(game) do
    if Limits.expired?(game), do: {:error, {:game_expired, game}}, else: :ok
  end

  # Playing an uncovered cell again would store another move without changing
  # the game, so a single game could fill the database.
  defp validate_hidden(uncovered_positions, position) do
    if position in uncovered_positions do
      {:error, {:game_error, :position_already_uncovered}}
    else
      :ok
    end
  end

  defp validate_position(game, position) do
    if Game.board_contains?(game, position) do
      :ok
    else
      {:error, {:game_error, :position_outside_board}}
    end
  end
end
