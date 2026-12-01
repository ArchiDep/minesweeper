module ClockTest exposing (suite)

import Clock
import Expect
import Test exposing (Test, describe, test)
import Time


suite : Test
suite =
    describe "Clock"
        [ test "shows no time when it starts" <|
            \_ ->
                Clock.start (at 0)
                    |> Clock.elapsed
                    |> Expect.equal "00:00"
        , test "shows minutes and seconds since it started" <|
            \_ ->
                Clock.start (at 0)
                    |> Clock.tick (at 125000)
                    |> Clock.elapsed
                    |> Expect.equal "02:05"
        , test "keeps only the time of the last tick" <|
            \_ ->
                Clock.start (at 0)
                    |> Clock.tick (at 125000)
                    |> Clock.tick (at 7000)
                    |> Clock.elapsed
                    |> Expect.equal "00:07"
        , test "counts whole seconds" <|
            \_ ->
                Clock.start (at 0)
                    |> Clock.tick (at 1999)
                    |> Clock.elapsed
                    |> Expect.equal "00:01"
        , test "keeps counting minutes after an hour" <|
            \_ ->
                Clock.start (at 0)
                    |> Clock.tick (at 3665000)
                    |> Clock.elapsed
                    |> Expect.equal "61:05"
        , test "shows no time while the browser's clock is behind the start" <|
            \_ ->
                Clock.start (at 10000)
                    |> Clock.tick (at 4000)
                    |> Clock.elapsed
                    |> Expect.equal "00:00"
        ]


{-| A time, in milliseconds after an arbitrary start.
-}
at : Int -> Time.Posix
at millis =
    Time.millisToPosix (1796047500000 + millis)
