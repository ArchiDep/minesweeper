module PreviousGameTest exposing (suite)

import Api exposing (Status(..))
import Expect
import Json.Decode as D
import PreviousGame exposing (PreviousGame)
import Test exposing (Test, describe, test)
import Time
import TimeZone


suite : Test
suite =
    describe "PreviousGame"
        [ describe "summary"
            [ test "describes a won game with its number of bombs" <|
                \_ ->
                    PreviousGame.summary (offset 0) (game Won 1796047500)
                        |> Expect.equal "9x9 game with 10 bombs won at 14:05 on November 30, 2026"
            , test "describes a lost game with its number of moves" <|
                \_ ->
                    PreviousGame.summary (offset 0) (game Lost 1796047500)
                        |> Expect.equal "9x9 game lost in 12 moves at 14:05 on November 30, 2026"
            , test "pads hours and minutes" <|
                \_ ->
                    PreviousGame.summary (offset 0) (game Won 1772697780)
                        |> Expect.equal "9x9 game with 10 bombs won at 08:03 on March 5, 2026"
            , test "shows the time and date in a time zone ahead of UTC" <|
                \_ ->
                    -- December 31, 2026 at 23:30 UTC.
                    PreviousGame.summary (offset 120) (game Won 1798759800)
                        |> Expect.equal "9x9 game with 10 bombs won at 01:30 on January 1, 2027"
            , test "shows the time and date in a time zone behind UTC" <|
                \_ ->
                    -- January 1, 2026 at 02:00 UTC.
                    PreviousGame.summary (offset -300) (game Lost 1767232800)
                        |> Expect.equal "9x9 game lost in 12 moves at 21:00 on December 31, 2025"
            , test "uses the offset of the time zone in summer" <|
                \_ ->
                    -- July 1, 2026 at 12:00 UTC, 14:00 in Zurich (UTC+2).
                    PreviousGame.summary (TimeZone.europe__zurich ()) (game Won 1782907200)
                        |> Expect.equal "9x9 game with 10 bombs won at 14:00 on July 1, 2026"
            , test "uses the offset of the time zone in winter" <|
                \_ ->
                    -- January 15, 2026 at 12:00 UTC, 13:00 in Zurich (UTC+1).
                    PreviousGame.summary (TimeZone.europe__zurich ()) (game Won 1768478400)
                        |> Expect.equal "9x9 game with 10 bombs won at 13:00 on January 15, 2026"
            ]
        , describe "decoder"
            [ test "decodes a game" <|
                \_ ->
                    """
                    {
                      "width": 9,
                      "height": 9,
                      "state": "win",
                      "number_of_bombs": 10,
                      "number_of_moves": 12,
                      "updated_at": "2026-11-30T14:05:00.000000Z"
                    }
                    """
                        |> D.decodeString PreviousGame.decoder
                        |> Expect.equal (Ok (game Won 1796047500))
            ]
        ]


{-| A 9x9 game with 10 bombs and 12 moves, last updated at the given number of
seconds since the epoch.
-}
game : Status -> Int -> PreviousGame
game status seconds =
    { width = 9
    , height = 9
    , status = status
    , numberOfBombs = 10
    , numberOfMoves = 12
    , updatedAt = Time.millisToPosix (seconds * 1000)
    }


{-| A time zone with a fixed offset from UTC, in minutes.
-}
offset : Int -> Time.Zone
offset minutes =
    Time.customZone minutes []
