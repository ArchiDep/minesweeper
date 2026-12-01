module ApiTest exposing (suite)

import Api exposing (Status(..))
import Expect
import Json.Decode as D
import Json.Encode as E
import Test exposing (Test, describe, test)
import Time


suite : Test
suite =
    describe "Api"
        [ describe "loadedGameDecoder"
            [ test "decodes a game and every cell its moves uncovered" <|
                \_ ->
                    """
                    {
                      "id": "abc",
                      "width": 9,
                      "height": 8,
                      "number_of_bombs": 10,
                      "state": "ongoing",
                      "created_at": "2026-11-30T14:05:00.123456Z",
                      "moves": [
                        { "position": [1, 1], "uncovered": [[[1, 1], 0], [[2, 1], 1]] },
                        { "position": [5, 5], "uncovered": [[[5, 5], 2]] }
                      ]
                    }
                    """
                        |> D.decodeString Api.loadedGameDecoder
                        |> Expect.equal
                            (Ok
                                { status = Ongoing
                                , params = { width = 9, height = 8, numberOfBombs = 10 }
                                , createdAt = Time.millisToPosix 1796047500123
                                , uncovered = [ ( ( 1, 1 ), 0 ), ( ( 2, 1 ), 1 ), ( ( 5, 5 ), 2 ) ]
                                }
                            )
            , test "skips moves that uncovered nothing" <|
                \_ ->
                    """
                    {
                      "width": 5,
                      "height": 5,
                      "number_of_bombs": 3,
                      "state": "loss",
                      "created_at": "2026-11-30T14:05:00Z",
                      "moves": [
                        { "position": [1, 1], "uncovered": [[[1, 1], 1]] },
                        { "position": [2, 2] }
                      ],
                      "bombs": [[2, 2], [3, 3], [4, 4]]
                    }
                    """
                        |> D.decodeString Api.loadedGameDecoder
                        |> Result.map (\game -> ( game.status, game.uncovered ))
                        |> Expect.equal (Ok ( Lost, [ ( ( 1, 1 ), 1 ) ] ))
            ]
        , test "startedGameDecoder decodes the id and the cells of the first move" <|
            \_ ->
                """
                {
                  "id": "abc",
                  "width": 5,
                  "height": 5,
                  "number_of_bombs": 3,
                  "state": "ongoing",
                  "moves": [
                    {
                      "position": [3, 3],
                      "uncovered": [[[3, 3], 1]],
                      "played_at": "2026-11-30T14:05:00.123456Z"
                    }
                  ],
                  "created_at": "2026-11-30T14:05:00.123456Z"
                }
                """
                    |> D.decodeString Api.startedGameDecoder
                    |> Result.map (\game -> ( E.encode 0 (Api.encodeGameId game.id), game.status, game.uncovered ))
                    |> Expect.equal (Ok ( "\"abc\"", Ongoing, [ ( ( 3, 3 ), 1 ) ] ))
        , describe "playedMoveDecoder"
            [ test "decodes an ongoing game's move, without bombs" <|
                \_ ->
                    """
                    {
                      "id": "def",
                      "game_id": "abc",
                      "game": { "id": "abc", "state": "ongoing" },
                      "position": [1, 2],
                      "uncovered": [[[1, 2], 3]],
                      "played_at": "2026-11-30T14:05:00.123456Z"
                    }
                    """
                        |> D.decodeString Api.playedMoveDecoder
                        |> Expect.equal (Ok { status = Ongoing, uncovered = [ ( ( 1, 2 ), 3 ) ], bombs = [] })
            , test "decodes a losing move, which uncovers nothing and shows the bombs" <|
                \_ ->
                    """
                    {
                      "id": "def",
                      "game_id": "abc",
                      "game": { "id": "abc", "state": "loss", "bombs": [[1, 2], [4, 4]] },
                      "position": [1, 2],
                      "uncovered": null,
                      "played_at": "2026-11-30T14:05:00.123456Z"
                    }
                    """
                        |> D.decodeString Api.playedMoveDecoder
                        |> Expect.equal (Ok { status = Lost, uncovered = [], bombs = [ ( 1, 2 ), ( 4, 4 ) ] })
            , test "accepts a move without uncovered cells" <|
                \_ ->
                    """
                    {
                      "game": { "id": "abc", "state": "loss", "bombs": [[1, 2]] },
                      "position": [1, 2]
                    }
                    """
                        |> D.decodeString Api.playedMoveDecoder
                        |> Expect.equal (Ok { status = Lost, uncovered = [], bombs = [ ( 1, 2 ) ] })
            , test "fails on invalid uncovered cells" <|
                \_ ->
                    """
                    {
                      "game": { "id": "abc", "state": "ongoing" },
                      "position": [1, 2],
                      "uncovered": "nope"
                    }
                    """
                        |> D.decodeString Api.playedMoveDecoder
                        |> Expect.err
            , test "fails on invalid bombs" <|
                \_ ->
                    """
                    {
                      "game": { "id": "abc", "state": "loss", "bombs": [1, 2] },
                      "position": [1, 2],
                      "uncovered": null
                    }
                    """
                        |> D.decodeString Api.playedMoveDecoder
                        |> Expect.err
            ]
        , describe "statusDecoder"
            [ test "decodes the API's states" <|
                \_ ->
                    """["ongoing", "win", "loss"]"""
                        |> D.decodeString (D.list Api.statusDecoder)
                        |> Expect.equal (Ok [ Ongoing, Won, Lost ])
            , test "fails on an unknown state" <|
                \_ ->
                    "\"draw\""
                        |> D.decodeString Api.statusDecoder
                        |> Expect.err
            ]
        , test "positions are encoded and decoded as [column, row]" <|
            \_ ->
                Api.encodePosition ( 3, 7 )
                    |> Expect.all
                        [ E.encode 0 >> Expect.equal "[3,7]"
                        , D.decodeValue Api.positionDecoder >> Expect.equal (Ok ( 3, 7 ))
                        ]
        ]
