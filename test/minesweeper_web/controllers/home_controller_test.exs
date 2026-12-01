defmodule MinesweeperWeb.HomeControllerTest do
  use MinesweeperWeb.ConnCase

  import Minesweeper.Factory
  import Minesweeper.TestUtils, only: [capture_logs: 1]

  test "GET /", %{conn: conn} do
    {conn, logs} = capture_logs(fn -> get(conn, "/") end)
    body = html_response(conn, 200)
    assert_request_logs(conn, logs, "GET /", 200)
    assert body =~ "Minesweeper"
    assert previous_games(body) == []
  end

  test "GET / embeds the finished games for the frontend", %{conn: conn} do
    lost =
      insert(:game, [width: 3, height: 3, bombs: [[1, 2], [2, 1], [2, 2]], state: :loss],
        returning: [:id]
      )

    insert(:move, game: lost, position: [1, 1])
    insert(:move, game: lost, position: [2, 1])

    won = insert(:game, [width: 4, height: 2, bombs: [[1, 1]], state: :win], returning: [:id])
    insert(:game, state: :ongoing)

    {conn, logs} = capture_logs(fn -> get(conn, "/") end)
    assert_request_logs(conn, logs, "GET /", 200)

    assert previous_games(html_response(conn, 200)) |> Enum.sort_by(& &1["width"]) == [
             %{
               "width" => 3,
               "height" => 3,
               "state" => "loss",
               "number_of_bombs" => 3,
               "number_of_moves" => 2,
               "updated_at" => DateTime.to_iso8601(lost.updated_at)
             },
             %{
               "width" => 4,
               "height" => 2,
               "state" => "win",
               "number_of_bombs" => 1,
               "number_of_moves" => 0,
               "updated_at" => DateTime.to_iso8601(won.updated_at)
             }
           ]
  end

  defp previous_games(body) do
    body
    |> LazyHTML.from_document()
    |> LazyHTML.query("script#previous-games-data")
    |> LazyHTML.text()
    |> JSON.decode!()
  end
end
