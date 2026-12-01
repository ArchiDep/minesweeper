module PreviousGameTest exposing (suite)

import Api exposing (Status(..))
import Expect
import Json.Decode as D
import PreviousGame exposing (PreviousGame)
import Test exposing (Test, describe, test)
import Time


suite : Test
suite =
    describe "PreviousGame"
        [ describe "summary"
            [ test "describes a won game with its number of bombs" <|
                \_ ->
                    PreviousGame.summary (game Won 1796047500 0)
                        |> Expect.equal "9x9 game with 10 bombs won at 14:05 on November 30, 2026"
            , test "describes a lost game with its number of moves" <|
                \_ ->
                    PreviousGame.summary (game Lost 1796047500 0)
                        |> Expect.equal "9x9 game lost in 12 moves at 14:05 on November 30, 2026"
            , test "pads hours and minutes" <|
                \_ ->
                    PreviousGame.summary (game Won 1772697780 0)
                        |> Expect.equal "9x9 game with 10 bombs won at 08:03 on March 5, 2026"
            , test "shows the time and date in the browser's time zone, ahead of UTC" <|
                \_ ->
                    -- December 31, 2026 at 23:30 UTC.
                    PreviousGame.summary (game Won 1798759800 120)
                        |> Expect.equal "9x9 game with 10 bombs won at 01:30 on January 1, 2027"
            , test "shows the time and date in the browser's time zone, behind UTC" <|
                \_ ->
                    -- January 1, 2026 at 02:00 UTC.
                    PreviousGame.summary (game Lost 1767232800 -300)
                        |> Expect.equal "9x9 game lost in 12 moves at 21:00 on December 31, 2025"
            ]
        , describe "decoder"
            [ test "decodes a game with the offset of the browser's time zone" <|
                \_ ->
                    """
                    {
                      "width": 9,
                      "height": 9,
                      "state": "win",
                      "number_of_bombs": 10,
                      "number_of_moves": 12,
                      "updated_at": "2026-11-30T14:05:00.000000Z",
                      "utc_offset": 60
                    }
                    """
                        |> D.decodeString PreviousGame.decoder
                        |> Expect.equal (Ok (game Won 1796047500 60))
            , test "uses UTC when the offset is missing" <|
                \_ ->
                    """
                    {
                      "width": 9,
                      "height": 9,
                      "state": "loss",
                      "number_of_bombs": 10,
                      "number_of_moves": 12,
                      "updated_at": "2026-11-30T14:05:00Z"
                    }
                    """
                        |> D.decodeString PreviousGame.decoder
                        |> Expect.equal (Ok (game Lost 1796047500 0))
            ]
        ]


{-| A 9x9 game with 10 bombs and 12 moves, last updated at the given number of
seconds since the epoch.
-}
game : Status -> Int -> Int -> PreviousGame
game status seconds utcOffset =
    { width = 9
    , height = 9
    , status = status
    , numberOfBombs = 10
    , numberOfMoves = 12
    , updatedAt = Time.millisToPosix (seconds * 1000)
    , utcOffset = utcOffset
    }
