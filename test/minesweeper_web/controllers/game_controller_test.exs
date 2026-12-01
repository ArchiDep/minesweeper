defmodule MinesweeperWeb.GameControllerTest do
  use MinesweeperWeb.ConnCase

  alias Ecto.UUID
  alias Minesweeper.Game
  alias Minesweeper.Move
  alias Minesweeper.Repo

  import Ecto.Query, only: [from: 2]
  import Minesweeper.Factory
  import Minesweeper.TestUtils

  test "GET /api/games lists no games", %{conn: conn} do
    {conn, logs} = capture_logs(fn -> get(conn, "/api/games") end)
    assert_request_logs(conn, logs, "GET /api/games", 200)
    assert json_response(conn, 200) == []
  end

  test "GET /api/games lists the finished games", %{conn: conn} do
    lost =
      insert(:game, [width: 3, height: 3, bombs: [[1, 2], [2, 1], [2, 2]], state: :loss],
        returning: [:id]
      )

    insert(:move, game: lost, position: [1, 1])
    insert(:move, game: lost, position: [2, 1])

    won = insert(:game, [width: 4, height: 2, bombs: [[1, 1]], state: :win], returning: [:id])
    insert(:game, state: :ongoing)

    {conn, logs} = capture_logs(fn -> get(conn, "/api/games") end)
    assert_request_logs(conn, logs, "GET /api/games", 200)

    assert json_response(conn, 200) |> Enum.sort_by(& &1["width"]) == [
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

  test "POST /api/games starts a game", %{conn: conn, now: now} do
    {conn, logs} =
      capture_logs(fn ->
        post(conn, "/api/games", width: 30, height: 16, number_of_bombs: 99, first_move: [2, 3])
      end)

    body = json_response(conn, 201)
    assert_database_counts(%{Game => 1, Move => 1})

    assert %{
             "id" => id,
             "state" => state,
             "moves" => [
               %{"uncovered" => uncovered, "played_at" => played_at_str}
             ],
             "created_at" => created_at_str,
             "expires_at" => expires_at_str
           } = body

    assert_request_logs(conn, logs, "POST /api/games", 201, [
      "Created game #{id} (30x16, 99 bombs) with first move [2, 3]"
      | if(state == "win", do: ["Game #{id} ended with state win"], else: [])
    ])

    assert id =~ uuid_regexp()
    assert state == "ongoing" || state == "win"
    assert length(uncovered) >= 1
    assert length(uncovered) <= 30 * 16 - 99
    assert [2, 3] in Enum.map(uncovered, &List.first/1)

    for [[col, row], bombs_uncovered] <- uncovered do
      assert col >= 1
      assert col <= 30
      assert row >= 1
      assert row <= 16
      assert bombs_uncovered >= 0
      assert bombs_uncovered <= 8
    end

    assert {:ok, played_at, 0} = DateTime.from_iso8601(played_at_str)
    assert DateTime.diff(now, played_at, :second) <= 1

    assert {:ok, created_at, 0} = DateTime.from_iso8601(created_at_str)
    assert DateTime.diff(now, created_at, :second) <= 1

    # Games expire after an hour by default.
    assert {:ok, expires_at, 0} = DateTime.from_iso8601(expires_at_str)
    assert DateTime.diff(expires_at, created_at, :second) == 3600

    assert body == %{
             "id" => id,
             "width" => 30,
             "height" => 16,
             "number_of_bombs" => 99,
             "state" => state,
             "moves" => [
               %{
                 "position" => [2, 3],
                 "uncovered" => uncovered,
                 "played_at" => played_at_str
               }
             ],
             "created_at" => created_at_str,
             "expires_at" => expires_at_str
           }

    created_game = from(g in Game, where: g.id == ^id) |> Repo.one()
    assert %Game{state: game_state, bombs: bombs} = created_game

    assert Atom.to_string(game_state) == state
    assert length(bombs) == 99
    assert Enum.uniq(bombs) == bombs

    assert Enum.all?(bombs, fn [col, row] ->
             assert col >= 1
             assert col <= 30
             assert row >= 1
             assert row <= 16
           end)

    assert created_game == %Game{
             __meta__: created_game.__meta__,
             id: id,
             width: 30,
             height: 16,
             state: game_state,
             bombs: bombs,
             created_at: created_at,
             updated_at: created_at,
             expires_at: expires_at
           }

    [created_move] = from(m in Move, where: m.game_id == ^id) |> Repo.all()

    assert created_move == %Move{
             __meta__: created_move.__meta__,
             id: created_move.id,
             game_id: id,
             position: [2, 3],
             played_at: played_at
           }
  end

  test "POST /api/games cannot start a game with invalid data", %{conn: conn} do
    {conn, logs} =
      capture_logs(fn ->
        post(conn, "/api/games", height: 0, number_of_bombs: "foo", first_move: [1])
      end)

    body = json_response(conn, 422)
    assert_database_counts(%{})
    assert_request_logs(conn, logs, "POST /api/games", 422)

    assert_validation_errors(body, [
      %{"path" => "/width", "message" => "can't be blank"},
      %{"path" => "/height", "message" => "must be greater than or equal to 2"},
      %{"path" => "/number_of_bombs", "message" => "is invalid"},
      %{"path" => "/first_move", "message" => "is not a column and row pair"}
    ])
  end

  test "GET /api/games/:id shows an ongoing game", %{conn: conn} do
    game = insert(:game, [width: 3, height: 3, bombs: [[1, 2], [2, 1], [2, 2]]], returning: [:id])
    insert(:move, game: game, position: [1, 1])
    assert_database_counts(%{Game => 1, Move => 1})

    {conn, logs} = capture_logs(fn -> get(conn, "/api/games/#{game.id}") end)

    body = json_response(conn, 200)
    assert_database_counts(%{Game => 1, Move => 1})
    assert_request_logs(conn, logs, "GET /api/games/#{game.id}", 200)

    assert body == %{
             "id" => game.id,
             "width" => 3,
             "height" => 3,
             "number_of_bombs" => length(game.bombs),
             "state" => "ongoing",
             "created_at" => DateTime.to_iso8601(game.created_at),
             "expires_at" => DateTime.to_iso8601(game.expires_at),
             "moves" => [
               %{"position" => [1, 1], "uncovered" => [[[1, 1], 3]]}
             ]
           }
  end

  test "GET /api/games/:id shows a lost game", %{conn: conn} do
    game =
      insert(:game, [width: 3, height: 3, bombs: [[1, 2], [2, 1], [2, 2]], state: :loss],
        returning: [:id]
      )

    insert(:move, game: game, position: [1, 1])
    insert(:move, game: game, position: [2, 1])

    assert_database_counts(%{Game => 1, Move => 2})

    {conn, logs} = capture_logs(fn -> get(conn, "/api/games/#{game.id}") end)

    body = json_response(conn, 200)
    assert_database_counts(%{Game => 1, Move => 2})
    assert_request_logs(conn, logs, "GET /api/games/#{game.id}", 200)

    assert body == %{
             "id" => game.id,
             "width" => 3,
             "height" => 3,
             "bombs" => [[1, 2], [2, 1], [2, 2]],
             "number_of_bombs" => length(game.bombs),
             "state" => "loss",
             "created_at" => DateTime.to_iso8601(game.created_at),
             "expires_at" => DateTime.to_iso8601(game.expires_at),
             "moves" => [
               %{"position" => [1, 1], "uncovered" => [[[1, 1], 3]]},
               %{"position" => [2, 1]}
             ]
           }
  end

  test "GET /api/games/:id shows a won game", %{conn: conn} do
    game = insert(:game, [width: 3, height: 3, bombs: [[1, 1]], state: :win], returning: [:id])
    insert(:move, game: game, position: [2, 1])
    insert(:move, game: game, position: [3, 3])
    assert_database_counts(%{Game => 1, Move => 2})

    {conn, logs} = capture_logs(fn -> get(conn, "/api/games/#{game.id}") end)

    body = json_response(conn, 200)
    assert_database_counts(%{Game => 1, Move => 2})
    assert_request_logs(conn, logs, "GET /api/games/#{game.id}", 200)

    assert body == %{
             "id" => game.id,
             "width" => 3,
             "height" => 3,
             "bombs" => [[1, 1]],
             "number_of_bombs" => length(game.bombs),
             "state" => "win",
             "created_at" => DateTime.to_iso8601(game.created_at),
             "expires_at" => DateTime.to_iso8601(game.expires_at),
             "moves" => [
               %{"position" => [2, 1], "uncovered" => [[[2, 1], 1]]},
               %{
                 "position" => [3, 3],
                 "uncovered" => [
                   [[1, 2], 1],
                   [[1, 3], 0],
                   [[2, 2], 1],
                   [[2, 3], 0],
                   [[3, 1], 0],
                   [[3, 2], 0],
                   [[3, 3], 0]
                 ]
               }
             ]
           }
  end

  test "GET /api/games/:id cannot find a game with an invalid ID", %{conn: conn} do
    insert(:game, [width: 3, height: 3, bombs: [[1, 2], [2, 1], [2, 2]]], returning: [:id])
    assert_database_counts(%{Game => 1})

    {conn, logs} = capture_logs(fn -> get(conn, "/api/games/foo") end)

    body = json_response(conn, 404)
    assert_database_counts(%{Game => 1})
    assert_request_logs(conn, logs, "GET /api/games/foo", 404)

    assert body == %{
             "code" => "resource_not_found",
             "resource" => "game"
           }
  end

  test "GET /api/games/:id cannot show a non-existing game", %{conn: conn} do
    insert(:game, [width: 3, height: 3, bombs: [[1, 2], [2, 1], [2, 2]]], returning: [:id])
    assert_database_counts(%{Game => 1})

    id = UUID.generate()
    {conn, logs} = capture_logs(fn -> get(conn, "/api/games/#{id}") end)

    body = json_response(conn, 404)
    assert_database_counts(%{Game => 1})
    assert_request_logs(conn, logs, "GET /api/games/#{id}", 404)

    assert body == %{
             "code" => "resource_not_found",
             "resource" => "game"
           }
  end

  test "POST /api/games/:id/moves plays a move in a game", %{conn: conn, now: now} do
    game = insert(:game, [width: 3, height: 3, bombs: [[1, 2], [2, 1], [2, 2]]], returning: [:id])
    assert_database_counts(%{Game => 1})

    {conn, logs} =
      capture_logs(fn -> post(conn, "/api/games/#{game.id}/moves", position: [1, 1]) end)

    body = json_response(conn, 201)
    assert_database_counts(%{Game => 1, Move => 1})

    assert_request_logs(conn, logs, "POST /api/games/#{game.id}/moves", 201, [
      "Played move [1, 1] in game #{game.id}"
    ])

    assert %{"id" => id, "played_at" => played_at_str} = body
    assert id =~ uuid_regexp()
    assert {:ok, played_at, 0} = DateTime.from_iso8601(played_at_str)
    assert DateTime.diff(now, played_at, :second) <= 1

    assert body == %{
             "id" => id,
             "game_id" => game.id,
             "game" => %{
               "id" => game.id,
               "state" => "ongoing"
             },
             "position" => [1, 1],
             "uncovered" => [[[1, 1], 3]],
             "played_at" => played_at_str
           }

    created_move = from(m in Move, where: m.id == ^id) |> Repo.one()

    assert created_move == %Move{
             __meta__: created_move.__meta__,
             id: id,
             game_id: game.id,
             position: [1, 1],
             played_at: played_at
           }
  end

  test "POST /api/games/:id/moves can win the game", %{conn: conn, now: now} do
    game = insert(:game, [width: 5, height: 5, bombs: [[1, 5], [2, 4], [2, 5]]], returning: [:id])
    insert(:move, game: game, position: [1, 2])

    {conn, logs} =
      capture_logs(fn -> post(conn, "/api/games/#{game.id}/moves", position: [1, 4]) end)

    body = json_response(conn, 201)

    assert_request_logs(conn, logs, "POST /api/games/#{game.id}/moves", 201, [
      "Played move [1, 4] in game #{game.id}",
      "Game #{game.id} ended with state win"
    ])

    assert %{"id" => id, "played_at" => played_at_str} = body
    assert id =~ uuid_regexp()
    assert {:ok, played_at, 0} = DateTime.from_iso8601(played_at_str)
    assert DateTime.diff(now, played_at, :second) <= 1

    assert body == %{
             "id" => id,
             "game_id" => game.id,
             "game" => %{
               "id" => game.id,
               "state" => "win",
               "bombs" => [[1, 5], [2, 4], [2, 5]]
             },
             "position" => [1, 4],
             "uncovered" => [[[1, 4], 3]],
             "played_at" => played_at_str
           }

    created_move = from(m in Move, where: m.id == ^id) |> Repo.one()

    assert created_move == %Move{
             __meta__: created_move.__meta__,
             id: id,
             game_id: game.id,
             position: [1, 4],
             played_at: played_at
           }
  end

  test "POST /api/games/:id/moves can lose the game", %{conn: conn} do
    game = insert(:game, [width: 3, height: 3, bombs: [[1, 2], [2, 1], [2, 2]]], returning: [:id])
    insert(:move, game: game, position: [1, 1])

    {conn, logs} =
      capture_logs(fn -> post(conn, "/api/games/#{game.id}/moves", position: [2, 2]) end)

    body = json_response(conn, 201)
    assert_database_counts(%{Game => 1, Move => 2})

    assert_request_logs(conn, logs, "POST /api/games/#{game.id}/moves", 201, [
      "Played move [2, 2] in game #{game.id}",
      "Game #{game.id} ended with state loss"
    ])

    assert %{
             "position" => [2, 2],
             "game" => %{"id" => game_id, "state" => "loss"}
           } = body

    assert game_id == game.id
    assert %Game{state: :loss} = Repo.get!(Game, game.id)
  end

  test "POST /api/games/:id/moves cannot play a move with invalid data", %{conn: conn} do
    game = insert(:game, [width: 3, height: 3, bombs: [[1, 2], [2, 1], [2, 2]]], returning: [:id])
    assert_database_counts(%{Game => 1})

    {conn, logs} =
      capture_logs(fn -> post(conn, "/api/games/#{game.id}/moves", position: [0, 1]) end)

    body = json_response(conn, 422)
    assert_database_counts(%{Game => 1})
    assert_request_logs(conn, logs, "POST /api/games/#{game.id}/moves", 422)

    assert_validation_errors(body, [
      %{"path" => "/position", "message" => "is not a column and row pair"}
    ])
  end

  test "POST /api/games/:id/moves cannot play a move in an non-existent game", %{conn: conn} do
    assert_database_counts(%{})

    id = UUID.generate()
    {conn, logs} = capture_logs(fn -> post(conn, "/api/games/#{id}/moves", position: [1, 1]) end)

    body = json_response(conn, 404)
    assert_database_counts(%{})
    assert_request_logs(conn, logs, "POST /api/games/#{id}/moves", 404)

    assert body == %{
             "code" => "resource_not_found",
             "resource" => "game"
           }
  end

  test "POST /api/games/:id/moves cannot play a move in a completed game", %{conn: conn} do
    game = insert(:game, [width: 3, height: 3, bombs: [[1, 1]], state: :loss], returning: [:id])
    insert(:move, game: game, position: [1, 1])
    assert_database_counts(%{Game => 1, Move => 1})

    {conn, logs} =
      capture_logs(fn -> post(conn, "/api/games/#{game.id}/moves", position: [1, 1]) end)

    body = json_response(conn, 422)
    assert_database_counts(%{Game => 1, Move => 1})
    assert_request_logs(conn, logs, "POST /api/games/#{game.id}/moves", 422)

    assert body == %{
             "code" => "game_done",
             "state" => "loss"
           }
  end

  test "POST /api/games refuses to start a game when too many are ongoing", %{conn: conn} do
    put_limits(max_ongoing_games: 2)
    insert_list(2, :game, [], returning: [:id])
    assert_database_counts(%{Game => 2})

    {conn, logs} =
      capture_logs(fn ->
        post(conn, "/api/games", width: 9, height: 9, number_of_bombs: 10, first_move: [1, 1])
      end)

    body = json_response(conn, 429)
    assert_database_counts(%{Game => 2})

    assert_request_logs(conn, logs, "POST /api/games", 429, [
      "Refused to create a game: 2 games are already ongoing"
    ])

    assert body == %{"code" => "too_many_ongoing_games", "max" => 2}
  end

  test "POST /api/games deletes expired games, which do not count as ongoing", %{
    conn: conn,
    now: now
  } do
    put_limits(max_ongoing_games: 1)
    expired = insert(:game, [expires_at: DateTime.add(now, -1, :second)], returning: [:id])
    insert(:move, game: expired, position: [1, 1])
    insert(:game, [state: :win], returning: [:id])
    assert_database_counts(%{Game => 2, Move => 1})

    {conn, logs} =
      capture_logs(fn ->
        post(conn, "/api/games", width: 30, height: 16, number_of_bombs: 99, first_move: [1, 1])
      end)

    %{"id" => id, "state" => state} = json_response(conn, 201)
    assert_database_counts(%{Game => 2, Move => 1})
    refute Repo.get(Game, expired.id)

    assert_request_logs(conn, logs, "POST /api/games", 201, [
      "Deleted 1 expired game(s)",
      "Created game #{id} (30x16, 99 bombs) with first move [1, 1]"
      | if(state == "win", do: ["Game #{id} ended with state win"], else: [])
    ])
  end

  test "POST /api/games cannot start a game larger than 50x50", %{conn: conn} do
    {conn, logs} =
      capture_logs(fn ->
        post(conn, "/api/games", width: 51, height: 60, number_of_bombs: 10, first_move: [1, 1])
      end)

    body = json_response(conn, 422)
    assert_database_counts(%{})
    assert_request_logs(conn, logs, "POST /api/games", 422)

    assert_validation_errors(body, [
      %{"path" => "/width", "message" => "must be less than or equal to 50"},
      %{"path" => "/height", "message" => "must be less than or equal to 50"}
    ])
  end

  test "GET /api/games/:id cannot show an expired game", %{conn: conn, now: now} do
    game =
      insert(
        :game,
        [created_at: DateTime.add(now, -2, :hour), expires_at: DateTime.add(now, -1, :hour)],
        returning: [:id]
      )

    {conn, logs} = capture_logs(fn -> get(conn, "/api/games/#{game.id}") end)

    body = json_response(conn, 410)
    assert_request_logs(conn, logs, "GET /api/games/#{game.id}", 410)
    assert body == %{"code" => "game_expired", "max_duration" => 3600}
  end

  test "POST /api/games/:id/moves cannot play a move in an expired game", %{conn: conn, now: now} do
    game =
      insert(
        :game,
        [
          created_at: DateTime.add(now, -40, :minute),
          expires_at: DateTime.add(now, -10, :minute)
        ],
        returning: [:id]
      )

    {conn, logs} =
      capture_logs(fn -> post(conn, "/api/games/#{game.id}/moves", position: [1, 1]) end)

    body = json_response(conn, 410)
    assert_database_counts(%{Game => 1})
    assert_request_logs(conn, logs, "POST /api/games/#{game.id}/moves", 410)
    assert body == %{"code" => "game_expired", "max_duration" => 1800}
  end

  test "POST /api/games/:id/moves cannot play an uncovered cell again", %{conn: conn} do
    game = insert(:game, [width: 3, height: 3, bombs: [[1, 2], [2, 1], [2, 2]]], returning: [:id])
    insert(:move, game: game, position: [1, 1])

    {conn, logs} =
      capture_logs(fn -> post(conn, "/api/games/#{game.id}/moves", position: [1, 1]) end)

    body = json_response(conn, 422)
    assert_database_counts(%{Game => 1, Move => 1})
    assert_request_logs(conn, logs, "POST /api/games/#{game.id}/moves", 422)
    assert body == %{"code" => "invalid_move", "reason" => "position_already_uncovered"}
  end

  test "POST /api/games/:id/moves deletes the oldest completed games when a game ends", %{
    conn: conn,
    now: now
  } do
    put_limits(max_completed_games: 2)

    old_games =
      for minutes <- [30, 20, 10] do
        game =
          insert(:game, [state: :win, updated_at: DateTime.add(now, -minutes, :minute)],
            returning: [:id]
          )

        insert(:move, game: game, position: [1, 1])
        game
      end

    game = insert(:game, [width: 3, height: 3, bombs: [[1, 1]]], returning: [:id])
    assert_database_counts(%{Game => 4, Move => 3})

    {conn, logs} =
      capture_logs(fn -> post(conn, "/api/games/#{game.id}/moves", position: [1, 1]) end)

    json_response(conn, 201)

    assert_request_logs(conn, logs, "POST /api/games/#{game.id}/moves", 201, [
      "Played move [1, 1] in game #{game.id}",
      "Game #{game.id} ended with state loss",
      "Deleted 2 old completed game(s)"
    ])

    # The game that just ended and the most recent other one are kept.
    assert from(g in Game, select: g.id) |> Repo.all() |> Enum.sort() ==
             Enum.sort([game.id, List.last(old_games).id])

    assert_database_counts(%{Game => 2, Move => 2})
  end

  # Overrides some of the limits for the current test.
  defp put_limits(limits) do
    previous = Application.fetch_env!(:minesweeper, Minesweeper.Limits)
    Application.put_env(:minesweeper, Minesweeper.Limits, Keyword.merge(previous, limits))
    on_exit(fn -> Application.put_env(:minesweeper, Minesweeper.Limits, previous) end)
  end
end
