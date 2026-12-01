defmodule MinesweeperWeb.Home.HomeController do
  use MinesweeperWeb, :controller

  # The previous games are fetched by the frontend from the API.
  def index(conn, _params) do
    render(conn, :index)
  end
end
