module Clock exposing (Clock, start, tick, elapsed)

{-| The time since a game started, shown to the player while they play.

@docs Clock, start, tick, elapsed

-}

import Time


type Clock
    = Clock { start : Time.Posix, now : Time.Posix }


{-| A clock that started at the given time, and has not ticked yet.
-}
start : Time.Posix -> Clock
start time =
    Clock { start = time, now = time }


{-| Sets the current time.
-}
tick : Time.Posix -> Clock -> Clock
tick time (Clock clock) =
    Clock { clock | now = time }


{-| Formats the time since the clock started as "02:05", in whole seconds.

A resumed game starts at the time the server created it, which can be ahead of
the browser's clock. The time is then "00:00" until the browser catches up.

-}
elapsed : Clock -> String
elapsed (Clock clock) =
    let
        seconds =
            max 0 ((Time.posixToMillis clock.now - Time.posixToMillis clock.start) // 1000)
    in
    pad2 (seconds // 60) ++ ":" ++ pad2 (modBy 60 seconds)


pad2 : Int -> String
pad2 value =
    String.padLeft 2 '0' (String.fromInt value)
