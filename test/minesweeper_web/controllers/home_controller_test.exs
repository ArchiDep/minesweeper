defmodule MinesweeperWeb.HomeControllerTest do
  use MinesweeperWeb.ConnCase

  import Minesweeper.TestUtils, only: [capture_logs: 1]

  test "GET /", %{conn: conn} do
    {conn, logs} = capture_logs(fn -> get(conn, "/") end)
    body = html_response(conn, 200)
    assert_request_logs(conn, logs, "GET /", 200)
    assert body =~ "Minesweeper"
  end
end
