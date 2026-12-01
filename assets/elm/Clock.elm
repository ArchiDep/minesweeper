module Clock exposing (Clock, start, tick, elapsed, remaining, isPast, formatDuration)

{-| The time since a game started, and the time left before it expires, shown
to the player while they play.

@docs Clock, start, tick, elapsed, remaining, isPast, formatDuration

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
elapsed clock =
    format (elapsedSeconds clock)


{-| Formats the time left until the given number of seconds have elapsed, such
as "57:55", or "00:00" once they have.

The server decides when a game expires. This is the browser's estimate, which
is a little late for a new game, since its clock only starts once the server
has answered.

-}
remaining : Int -> Clock -> String
remaining seconds clock =
    format (max 0 (seconds - elapsedSeconds clock))


{-| Whether the given number of seconds have elapsed.
-}
isPast : Int -> Clock -> Bool
isPast seconds clock =
    elapsedSeconds clock >= seconds


{-| Describes a number of seconds in words, such as "1 hour" or "1 hour and 30
minutes".
-}
formatDuration : Int -> String
formatDuration seconds =
    let
        unit count name =
            if count == 0 then
                Nothing

            else if count == 1 then
                Just ("1 " ++ name)

            else
                Just (String.fromInt count ++ " " ++ name ++ "s")

        parts =
            List.filterMap identity
                [ unit (seconds // 3600) "hour"
                , unit (modBy 3600 seconds // 60) "minute"
                , unit (modBy 60 seconds) "second"
                ]
    in
    case List.reverse parts of
        [] ->
            "0 seconds"

        [ only ] ->
            only

        last :: others ->
            String.join ", " (List.reverse others) ++ " and " ++ last


elapsedSeconds : Clock -> Int
elapsedSeconds (Clock clock) =
    max 0 ((Time.posixToMillis clock.now - Time.posixToMillis clock.start) // 1000)


format : Int -> String
format seconds =
    pad2 (seconds // 60) ++ ":" ++ pad2 (modBy 60 seconds)


pad2 : Int -> String
pad2 value =
    String.padLeft 2 '0' (String.fromInt value)
