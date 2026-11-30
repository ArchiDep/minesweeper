port module Main exposing (main)

{-| The Minesweeper frontend.

Phoenix renders the page layout and passes the previous games as flags. This
program renders everything else: the difficulty chooser, the list of previous
games, the board and the game status. It talks to the backend's JSON API, and
asks JavaScript to save the ongoing game in local storage through a port.

Positions are `( column, row )` pairs starting at 1, as in the API.

-}

import Browser
import Dict exposing (Dict)
import Html exposing (Html, button, div, h2, img, li, p, table, tbody, td, text, tr, ul)
import Html.Attributes exposing (alt, class, id, src, type_)
import Html.Events exposing (onClick, preventDefaultOn)
import Http
import Iso8601
import Json.Decode as D
import Json.Encode as E
import Task
import Time



-- PORTS


{-| Saves the ongoing game in local storage, or clears it when given `null`.
-}
port saveGame : E.Value -> Cmd msg



-- MODEL


type alias Position =
    ( Int, Int )


type alias Params =
    { width : Int
    , height : Int
    , numberOfBombs : Int
    }


type Cell
    = Hidden
    | Flagged
    | Revealed Int
    | Bomb


type State
    = NoGame
    | Loading
    | Configured
    | Ongoing
    | Won
    | Lost


type alias PreviousGame =
    { width : Int
    , height : Int
    , state : State
    , numberOfBombs : Int
    , numberOfMoves : Int
    , updatedAt : Time.Posix

    -- The offset of the browser's time zone at that time, in minutes.
    , utcOffset : Int
    }


type alias Model =
    { state : State
    , gameId : Maybe String
    , params : Maybe Params

    -- Cells that are not in the dictionary are hidden.
    , board : Dict Position Cell

    -- Whether a request to the API is in progress; clicks are ignored meanwhile.
    , playing : Bool
    , startTime : Maybe Time.Posix
    , now : Maybe Time.Posix
    , previousGames : List PreviousGame

    -- The list of previous games is hidden for good once a game starts, since
    -- it is only rendered when the page loads.
    , showPreviousGames : Bool
    }


type alias Flags =
    { stored : Stored
    , previousGames : List PreviousGame
    }


{-| What is saved in local storage while a game is ongoing.
-}
type alias Stored =
    { gameId : Maybe String
    , flagged : List Position
    }


init : D.Value -> ( Model, Cmd Msg )
init rawFlags =
    let
        flags =
            D.decodeValue flagsDecoder rawFlags
                |> Result.withDefault { stored = { gameId = Nothing, flagged = [] }, previousGames = [] }

        model =
            { state = NoGame
            , gameId = Nothing
            , params = Nothing
            , board = Dict.empty
            , playing = False
            , startTime = Nothing
            , now = Nothing
            , previousGames = flags.previousGames
            , showPreviousGames = True
            }
    in
    case flags.stored.gameId of
        Just gameId ->
            ( { model | state = Loading }
            , Http.get
                { url = "/api/games/" ++ gameId
                , expect = Http.expectJson (GameLoaded gameId flags.stored.flagged) loadedGameDecoder
                }
            )

        Nothing ->
            ( model, Cmd.none )



-- UPDATE


type Msg
    = Configure Params
    | Uncover Position
    | ToggleFlag Position
    | GameLoaded String (List Position) (Result Http.Error LoadedGame)
    | GameStarted (Result Http.Error StartedGame)
    | MovePlayed (Result Http.Error PlayedMove)
    | StartedAt Time.Posix
    | Tick Time.Posix
    | PlayAgain


update : Msg -> Model -> ( Model, Cmd Msg )
update msg model =
    case msg of
        Configure params ->
            ( { model
                | state = Configured
                , params = Just params
                , board = Dict.empty
                , showPreviousGames = False
              }
            , Cmd.none
            )

        Uncover position ->
            case ( model.state, model.params, model.gameId ) of
                ( Configured, Just params, _ ) ->
                    if model.playing then
                        ( model, Cmd.none )

                    else
                        ( { model | playing = True }, startGame params position )

                ( Ongoing, _, Just gameId ) ->
                    if model.playing then
                        ( model, Cmd.none )

                    else
                        ( { model | playing = True }, playMove gameId position )

                _ ->
                    ( model, Cmd.none )

        ToggleFlag position ->
            if model.state == Configured || model.state == Ongoing then
                let
                    newModel =
                        { model | board = Dict.update position toggleFlag model.board }
                in
                ( newModel, persist newModel )

            else
                ( model, Cmd.none )

        GameLoaded gameId flagged (Ok game) ->
            if game.state == Ongoing then
                let
                    flags =
                        flagged
                            |> List.filter (\position -> not (Dict.member position revealed))
                            |> List.map (\position -> ( position, Flagged ))
                            |> Dict.fromList

                    revealed =
                        reveal game.uncovered Dict.empty
                in
                ( { model
                    | state = Ongoing
                    , gameId = Just gameId
                    , params = Just game.params
                    , board = Dict.union revealed flags
                    , startTime = Just game.createdAt
                    , showPreviousGames = False
                  }
                , Task.perform Tick Time.now
                )

            else
                ( { model | state = NoGame }, saveGame E.null )

        GameLoaded _ _ (Err _) ->
            ( { model | state = NoGame }, Cmd.none )

        GameStarted (Ok game) ->
            let
                newModel =
                    { model
                        | state = game.state
                        , gameId = Just game.id
                        , board = reveal game.uncovered model.board
                        , playing = False
                    }
            in
            ( newModel
            , if game.state == Ongoing then
                Cmd.batch [ persist newModel, Task.perform StartedAt Time.now ]

              else
                Cmd.none
            )

        GameStarted (Err _) ->
            ( { model | playing = False }, Cmd.none )

        MovePlayed (Ok move) ->
            let
                newModel =
                    { model
                        | state = move.state
                        , board =
                            model.board
                                |> reveal move.uncovered
                                |> revealBombs move.bombs
                        , playing = False
                    }
            in
            ( newModel
            , if move.state == Ongoing then
                Cmd.none

              else
                saveGame E.null
            )

        MovePlayed (Err _) ->
            ( { model | playing = False }, Cmd.none )

        StartedAt time ->
            ( { model | startTime = Just time, now = Just time }, Cmd.none )

        Tick time ->
            ( { model | now = Just time }, Cmd.none )

        PlayAgain ->
            ( { model
                | state = NoGame
                , gameId = Nothing
                , params = Nothing
                , board = Dict.empty
                , playing = False
                , startTime = Nothing
                , now = Nothing
              }
            , Cmd.none
            )


toggleFlag : Maybe Cell -> Maybe Cell
toggleFlag cell =
    case cell of
        Nothing ->
            Just Flagged

        Just Hidden ->
            Just Flagged

        Just Flagged ->
            Nothing

        _ ->
            cell


reveal : List ( Position, Int ) -> Dict Position Cell -> Dict Position Cell
reveal uncovered board =
    List.foldl (\( position, bombs ) -> Dict.insert position (Revealed bombs)) board uncovered


revealBombs : List Position -> Dict Position Cell -> Dict Position Cell
revealBombs bombs board =
    List.foldl (\position -> Dict.insert position Bomb) board bombs


{-| Saves the game and its flags, once the backend has given it an id.
-}
persist : Model -> Cmd msg
persist model =
    case model.gameId of
        Just gameId ->
            saveGame <|
                E.object
                    [ ( "gameId", E.string gameId )
                    , ( "flagged", E.list encodePosition (flaggedPositions model.board) )
                    ]

        Nothing ->
            Cmd.none


flaggedPositions : Dict Position Cell -> List Position
flaggedPositions board =
    Dict.foldr
        (\position cell acc ->
            if cell == Flagged then
                position :: acc

            else
                acc
        )
        []
        board



-- API


type alias LoadedGame =
    { state : State
    , params : Params
    , createdAt : Time.Posix
    , uncovered : List ( Position, Int )
    }


type alias StartedGame =
    { id : String
    , state : State
    , uncovered : List ( Position, Int )
    }


type alias PlayedMove =
    { state : State
    , uncovered : List ( Position, Int )
    , bombs : List Position
    }


startGame : Params -> Position -> Cmd Msg
startGame params position =
    Http.post
        { url = "/api/games"
        , body =
            Http.jsonBody <|
                E.object
                    [ ( "width", E.int params.width )
                    , ( "height", E.int params.height )
                    , ( "number_of_bombs", E.int params.numberOfBombs )
                    , ( "first_move", encodePosition position )
                    ]
        , expect = Http.expectJson GameStarted startedGameDecoder
        }


playMove : String -> Position -> Cmd Msg
playMove gameId position =
    Http.post
        { url = "/api/games/" ++ gameId ++ "/moves"
        , body = Http.jsonBody <| E.object [ ( "position", encodePosition position ) ]
        , expect = Http.expectJson MovePlayed playedMoveDecoder
        }


encodePosition : Position -> E.Value
encodePosition ( col, row ) =
    E.list E.int [ col, row ]


positionDecoder : D.Decoder Position
positionDecoder =
    D.map2 Tuple.pair (D.index 0 D.int) (D.index 1 D.int)


{-| Decodes the API's `[[col, row], adjacentBombs]` pairs.
-}
uncoveredDecoder : D.Decoder (List ( Position, Int ))
uncoveredDecoder =
    D.list (D.map2 Tuple.pair (D.index 0 positionDecoder) (D.index 1 D.int))


stateDecoder : D.Decoder State
stateDecoder =
    D.string
        |> D.andThen
            (\state ->
                case state of
                    "ongoing" ->
                        D.succeed Ongoing

                    "win" ->
                        D.succeed Won

                    "loss" ->
                        D.succeed Lost

                    _ ->
                        D.fail ("Unknown game state: " ++ state)
            )


{-| Decodes a field that may be missing or `null`, as an empty list.
-}
optionalList : String -> D.Decoder (List a) -> D.Decoder (List a)
optionalList name decoder =
    D.maybe (D.field name (D.nullable decoder))
        |> D.map (Maybe.andThen identity >> Maybe.withDefault [])


paramsDecoder : D.Decoder Params
paramsDecoder =
    D.map3 Params
        (D.field "width" D.int)
        (D.field "height" D.int)
        (D.field "number_of_bombs" D.int)


loadedGameDecoder : D.Decoder LoadedGame
loadedGameDecoder =
    D.map4 LoadedGame
        (D.field "state" stateDecoder)
        paramsDecoder
        (D.field "created_at" Iso8601.decoder)
        (D.field "moves" (D.list (optionalList "uncovered" uncoveredDecoder))
            |> D.map List.concat
        )


startedGameDecoder : D.Decoder StartedGame
startedGameDecoder =
    D.map3 StartedGame
        (D.field "id" D.string)
        (D.field "state" stateDecoder)
        (D.field "moves" (D.index 0 (D.field "uncovered" uncoveredDecoder)))


playedMoveDecoder : D.Decoder PlayedMove
playedMoveDecoder =
    D.map3 PlayedMove
        (D.at [ "game", "state" ] stateDecoder)
        (optionalList "uncovered" uncoveredDecoder)
        (D.field "game" (optionalList "bombs" (D.list positionDecoder)))


flagsDecoder : D.Decoder Flags
flagsDecoder =
    D.map2 Flags
        (D.field "stored"
            (D.map2 Stored
                (D.maybe (D.field "gameId" D.string))
                (optionalList "flagged" (D.list positionDecoder))
            )
        )
        (D.field "previousGames"
            (D.list
                (D.map7 PreviousGame
                    (D.field "width" D.int)
                    (D.field "height" D.int)
                    (D.field "state" stateDecoder)
                    (D.field "number_of_bombs" D.int)
                    (D.field "number_of_moves" D.int)
                    (D.field "updated_at" Iso8601.decoder)
                    (D.oneOf [ D.field "utc_offset" D.int, D.succeed 0 ])
                )
            )
        )



-- SUBSCRIPTIONS


subscriptions : Model -> Sub Msg
subscriptions model =
    if model.state == Ongoing && model.startTime /= Nothing then
        Time.every 1000 Tick

    else
        Sub.none



-- VIEW


view : Model -> Html Msg
view model =
    div []
        [ if model.state == NoGame then
            viewDifficultyChooser

          else
            text ""
        , if model.state == NoGame && model.showPreviousGames && not (List.isEmpty model.previousGames) then
            viewPreviousGames model.previousGames

          else
            text ""
        , div [ class "d-flex flex-column justify-content-center align-items-center" ]
            [ case model.params of
                Just params ->
                    viewBoard model params

                Nothing ->
                    text ""
            , div [ class "mt-5" ] (viewStatus model)
            ]
        ]


viewDifficultyChooser : Html Msg
viewDifficultyChooser =
    let
        difficulty classes label params =
            button [ type_ "button", class ("btn btn-lg mt-1 " ++ classes), onClick (Configure params) ]
                [ text label ]
    in
    div [ class "d-flex justify-content-center flex-wrap mt-5" ]
        [ difficulty "btn-info me-2" "Piece of cake" { width = 5, height = 5, numberOfBombs = 3 }
        , difficulty "btn-success me-2" "Beginner" { width = 9, height = 9, numberOfBombs = 10 }
        , difficulty "btn-warning me-2" "Intermediate" { width = 16, height = 16, numberOfBombs = 40 }
        , difficulty "btn-danger" "Expert" { width = 30, height = 16, numberOfBombs = 99 }
        ]


viewPreviousGames : List PreviousGame -> Html Msg
viewPreviousGames games =
    div [ id "previous-games", class "container mt-5 text-center" ]
        [ h2 [] [ text "Previous games" ]
        , ul [ class "mt-3 list-unstyled" ] (List.map viewPreviousGame games)
        ]


viewPreviousGame : PreviousGame -> Html Msg
viewPreviousGame game =
    let
        zone =
            Time.customZone game.utcOffset []

        outcome =
            case game.state of
                Won ->
                    " with " ++ String.fromInt game.numberOfBombs ++ " bombs won"

                Lost ->
                    " lost in " ++ String.fromInt game.numberOfMoves ++ " moves"

                _ ->
                    ""
    in
    li []
        [ text
            (String.fromInt game.width
                ++ "x"
                ++ String.fromInt game.height
                ++ " game"
                ++ outcome
                ++ " at "
                ++ formatTime zone game.updatedAt
                ++ " on "
                ++ formatDate zone game.updatedAt
            )
        ]


viewBoard : Model -> Params -> Html Msg
viewBoard model params =
    table [ id "game", class "mt-5" ]
        [ tbody []
            (List.range 1 params.height
                |> List.map
                    (\row ->
                        tr []
                            (List.range 1 params.width
                                |> List.map (\col -> viewCell model.state ( col, row ) (cellAt ( col, row ) model.board))
                            )
                    )
            )
        ]


cellAt : Position -> Dict Position Cell -> Cell
cellAt position board =
    Dict.get position board |> Maybe.withDefault Hidden


viewCell : State -> Position -> Cell -> Html Msg
viewCell state position cell =
    td
        [ onClick (Uncover position)
        , preventDefaultOn "contextmenu" (D.succeed ( ToggleFlag position, True ))
        ]
        [ case cell of
            Flagged ->
                div [ class "flagged" ] []

            Hidden ->
                div [ class "unknown" ] []

            Revealed bombs ->
                div [ class "uncovered" ] [ text (String.fromInt bombs) ]

            Bomb ->
                case state of
                    Won ->
                        div [ class "defused" ] [ img [ src "/images/bomb.svg", alt "Bomb" ] [] ]

                    Lost ->
                        div [ class "bomb" ] [ img [ src "/images/bomb.svg", alt "Bomb" ] [] ]

                    _ ->
                        text ""
        ]


viewStatus : Model -> List (Html Msg)
viewStatus model =
    let
        lead classes content =
            p [ class ("lead text-center " ++ classes) ] [ text content ]

        remaining =
            remainingBombs model
    in
    case model.state of
        Configured ->
            [ lead "text-info" "Ready"
            , lead "text-danger" (bombsLeft remaining)
            , p [ class "text-center text-muted" ] [ text "Click on a cell to start the game." ]
            ]

        Ongoing ->
            [ lead "text-info" (elapsedTime model)
            , lead "text-danger" (bombsLeft remaining)
            , div [ class "col-6 offset-3" ]
                [ p [ class "text-center text-muted" ]
                    [ text "Revealed cells shows the number of adjacent bombs. Reveal all cells without bombs to win. Right-click a cell to flag it as a potential bomb." ]
                ]
            ]

        Won ->
            [ lead "text-success" "You win!", playAgainButton ]

        Lost ->
            [ lead "text-danger" "You lose.", playAgainButton ]

        _ ->
            []


playAgainButton : Html Msg
playAgainButton =
    button [ type_ "button", class "btn btn-primary", onClick PlayAgain ] [ text "Play again" ]


remainingBombs : Model -> Int
remainingBombs model =
    case model.params of
        Just params ->
            params.numberOfBombs - List.length (flaggedPositions model.board)

        Nothing ->
            0


bombsLeft : Int -> String
bombsLeft count =
    if count == 1 || count == -1 then
        String.fromInt count ++ " bomb left"

    else
        String.fromInt count ++ " bombs left"


elapsedTime : Model -> String
elapsedTime model =
    case ( model.startTime, model.now ) of
        ( Just start, Just now ) ->
            let
                seconds =
                    max 0 ((Time.posixToMillis now - Time.posixToMillis start) // 1000)
            in
            pad2 (seconds // 60) ++ ":" ++ pad2 (modBy 60 seconds)

        _ ->
            "00:00"


pad2 : Int -> String
pad2 value =
    String.padLeft 2 '0' (String.fromInt value)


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



-- MAIN


main : Program D.Value Model Msg
main =
    Browser.element
        { init = init
        , update = update
        , view = view
        , subscriptions = subscriptions
        }
