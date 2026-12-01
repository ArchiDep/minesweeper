module Loader exposing
    ( Loader, start, receive, elapse, result
    , minimumDuration, view
    )

{-| Something being loaded, shown with a progress bar that runs for at least
`minimumDuration`, even when the result arrives sooner. The result is only
available once it has arrived and that time has elapsed.

@docs Loader, start, receive, elapse, result
@docs minimumDuration, view

-}

import Html exposing (Html, div, p, text)
import Html.Attributes exposing (attribute, class)
import Process
import Task


type Loader a
    = Loader
        { elapsed : Bool
        , received : Maybe a
        }


{-| How long the progress bar runs at least, in milliseconds. The stylesheet
times the bar's animation with it.
-}
minimumDuration : Float
minimumDuration =
    1200


{-| Starts loading, and the timer that sends the given message once the minimum
duration has elapsed.
-}
start : msg -> ( Loader a, Cmd msg )
start elapsed =
    ( Loader { elapsed = False, received = Nothing }
    , Process.sleep minimumDuration |> Task.perform (\_ -> elapsed)
    )


receive : a -> Loader a -> Loader a
receive value (Loader loader) =
    Loader { loader | received = Just value }


elapse : Loader a -> Loader a
elapse (Loader loader) =
    Loader { loader | elapsed = True }


{-| The result, once it has arrived and the minimum duration has elapsed.
-}
result : Loader a -> Maybe a
result (Loader loader) =
    if loader.elapsed then
        loader.received

    else
        Nothing


{-| A progress bar with a label, such as "Loading game". It fills most of the
way during the minimum duration, then creeps on until the result is shown.
-}
view : String -> Html msg
view label =
    div
        [ class "loader"
        , attribute "role" "progressbar"
        , attribute "aria-label" label

        -- Custom properties can only be set through the attribute: the `style`
        -- function silently ignores them.
        , attribute "style" ("--loader-duration: " ++ String.fromFloat minimumDuration ++ "ms")
        ]
        [ p [ class "loader-label" ] [ text label ]
        , div [ class "loader-track" ] [ div [ class "loader-fill" ] [] ]
        ]
