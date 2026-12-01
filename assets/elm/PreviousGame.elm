module PreviousGame exposing (PreviousGame, PreviousGames, load, decoder, view, summary)

{-| The finished games listed before choosing a board, in the browser's time
zone.

@docs PreviousGame, PreviousGames, load, decoder, view, summary

-}

import Api exposing (Status)
import Html exposing (Html, div, h2, li, text, ul)
import Html.Attributes exposing (class, id)
import Http
import Iso8601
import Json.Decode as D
import Task exposing (Task)
import Time
import TimeZone


type alias PreviousGame =
    { width : Int
    , height : Int
    , status : Status
    , numberOfBombs : Int
    , numberOfMoves : Int
    , updatedAt : Time.Posix
    }


{-| The games, and the browser's time zone to display them in.
-}
type alias PreviousGames =
    { zone : Time.Zone
    , games : List PreviousGame
    }


{-| Fetches the finished games, and looks up the browser's time zone.

`Time.here` only gives the zone's current offset, which differs from the offset
of games played before a change to or from daylight saving time, so the zone
and the history of its offsets are looked up by name in the time zone database
instead. The current offset is only used if the browser gives no zone name, or
one that the database does not know.

-}
load : (Result Http.Error PreviousGames -> msg) -> Cmd msg
load toMsg =
    Task.map2 PreviousGames localZone (Api.listGames decoder)
        |> Task.attempt toMsg


localZone : Task x Time.Zone
localZone =
    TimeZone.getZone
        |> Task.map Tuple.second
        |> Task.onError (\_ -> Time.here)


decoder : D.Decoder PreviousGame
decoder =
    D.map6 PreviousGame
        (D.field "width" D.int)
        (D.field "height" D.int)
        (D.field "state" Api.statusDecoder)
        (D.field "number_of_bombs" D.int)
        (D.field "number_of_moves" D.int)
        (D.field "updated_at" Iso8601.decoder)


view : PreviousGames -> Html msg
view { zone, games } =
    let
        outcome game =
            case game.status of
                Api.Won ->
                    "won"

                _ ->
                    "lost"
    in
    div [ id "previous-games", class "panel" ]
        [ h2 [] [ text "Previous games" ]
        , ul [] (List.map (\game -> li [ class (outcome game) ] [ text (summary zone game) ]) games)
        ]


{-| Describes a game in the given time zone, such as "9x9 game with 10 bombs won
at 14:05 on November 30, 2026".
-}
summary : Time.Zone -> PreviousGame -> String
summary zone game =
    let
        outcome =
            case game.status of
                Api.Won ->
                    " with " ++ String.fromInt game.numberOfBombs ++ " bombs won"

                Api.Lost ->
                    " lost in " ++ String.fromInt game.numberOfMoves ++ " moves"

                Api.Ongoing ->
                    ""
    in
    String.fromInt game.width
        ++ "x"
        ++ String.fromInt game.height
        ++ " game"
        ++ outcome
        ++ " at "
        ++ formatTime zone game.updatedAt
        ++ " on "
        ++ formatDate zone game.updatedAt


{-| Formats a time as "14:05".
-}
formatTime : Time.Zone -> Time.Posix -> String
formatTime zone time =
    pad2 (Time.toHour zone time) ++ ":" ++ pad2 (Time.toMinute zone time)


{-| Formats a date as "November 30, 2026".
-}
formatDate : Time.Zone -> Time.Posix -> String
formatDate zone time =
    monthName (Time.toMonth zone time)
        ++ " "
        ++ String.fromInt (Time.toDay zone time)
        ++ ", "
        ++ String.fromInt (Time.toYear zone time)


pad2 : Int -> String
pad2 value =
    String.padLeft 2 '0' (String.fromInt value)


monthName : Time.Month -> String
monthName month =
    case month of
        Time.Jan ->
            "January"

        Time.Feb ->
            "February"

        Time.Mar ->
            "March"

        Time.Apr ->
            "April"

        Time.May ->
            "May"

        Time.Jun ->
            "June"

        Time.Jul ->
            "July"

        Time.Aug ->
            "August"

        Time.Sep ->
            "September"

        Time.Oct ->
            "October"

        Time.Nov ->
            "November"

        Time.Dec ->
            "December"
