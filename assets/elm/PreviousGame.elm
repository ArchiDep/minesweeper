module PreviousGame exposing (PreviousGame, decoder, view, summary)

{-| The finished games listed when the page loads. Phoenix renders them into
the page, and JavaScript adds the offset of the browser's time zone, since Elm
has no time zone database.

@docs PreviousGame, decoder, view, summary

-}

import Api exposing (Status)
import Html exposing (Html, div, h2, li, text, ul)
import Html.Attributes exposing (class, id)
import Iso8601
import Json.Decode as D
import Time


type alias PreviousGame =
    { width : Int
    , height : Int
    , status : Status
    , numberOfBombs : Int
    , numberOfMoves : Int
    , updatedAt : Time.Posix

    -- The offset of the browser's time zone at that time, in minutes.
    , utcOffset : Int
    }


decoder : D.Decoder PreviousGame
decoder =
    D.map7 PreviousGame
        (D.field "width" D.int)
        (D.field "height" D.int)
        (D.field "state" Api.statusDecoder)
        (D.field "number_of_bombs" D.int)
        (D.field "number_of_moves" D.int)
        (D.field "updated_at" Iso8601.decoder)
        (D.oneOf [ D.field "utc_offset" D.int, D.succeed 0 ])


view : List PreviousGame -> Html msg
view games =
    div [ id "previous-games", class "container mt-5 text-center" ]
        [ h2 [] [ text "Previous games" ]
        , ul [ class "mt-3 list-unstyled" ] (List.map (\game -> li [] [ text (summary game) ]) games)
        ]


{-| Describes a game in local time, such as "9x9 game with 10 bombs won at 14:05
on November 30, 2026".
-}
summary : PreviousGame -> String
summary game =
    let
        zone =
            Time.customZone game.utcOffset []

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
