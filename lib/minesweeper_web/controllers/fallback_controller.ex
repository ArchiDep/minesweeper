defmodule MinesweeperWeb.FallbackController do
  use MinesweeperWeb, :controller

  alias Ecto.Changeset

  def call(conn, {:error, {:not_found, resource}}) do
    conn
    |> put_status(:not_found)
    |> put_view(MinesweeperWeb.Errors.ErrorsView)
    |> render("404.json", %{resource: resource})
  end

  def call(conn, {:error, {:game_done, state}}) do
    conn
    |> put_status(:unprocessable_entity)
    |> put_view(MinesweeperWeb.Errors.ErrorsView)
    |> render("422.json", %{error: %{"code" => "game_done", "state" => state}})
  end

  # The game expired before it was won or lost.
  def call(conn, {:error, {:game_expired, game}}) do
    conn
    |> put_status(:gone)
    |> put_view(MinesweeperWeb.Errors.ErrorsView)
    |> render("410.json", %{game: game})
  end

  def call(conn, {:error, {:game_error, reason}}) when is_atom(reason) do
    conn
    |> put_status(:unprocessable_entity)
    |> put_view(MinesweeperWeb.Errors.ErrorsView)
    |> render("422.json", %{error: %{"code" => "invalid_move", "reason" => reason}})
  end

  # No game can be created until some of the ongoing games are won, lost or
  # expire.
  def call(conn, {:error, {:too_many_ongoing_games, max}}) do
    conn
    |> put_status(:too_many_requests)
    |> put_view(MinesweeperWeb.Errors.ErrorsView)
    |> render("429.json", %{max: max})
  end

  def call(conn, {:error, %Changeset{} = changeset}) do
    send_validation_errors(conn, changeset)
  end

  def call(conn, {:error, _, %Changeset{} = changeset, %{}}) do
    send_validation_errors(conn, changeset)
  end

  defp send_validation_errors(conn, %Changeset{} = changeset) do
    conn
    |> put_status(:unprocessable_entity)
    |> put_view(MinesweeperWeb.Errors.ErrorsView)
    |> render("422.json", %{changeset: changeset})
  end
end
