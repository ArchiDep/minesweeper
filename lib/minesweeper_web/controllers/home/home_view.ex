defmodule MinesweeperWeb.Home.HomeView do
  use MinesweeperWeb, :html

  alias Minesweeper.Game

  embed_templates "./*"

  @doc """
  Serializes the finished games for the frontend, as JSON that is safe to embed
  in a `<script>` element.
  """
  def previous_games_json(games) when is_list(games) do
    games
    |> Enum.map(fn %Game{} = game ->
      %{
        width: game.width,
        height: game.height,
        state: game.state,
        number_of_bombs: length(game.bombs),
        number_of_moves: length(game.moves),
        updated_at: game.updated_at
      }
    end)
    |> JSON.encode!()
    |> Phoenix.HTML.json_escape()
  end
end
