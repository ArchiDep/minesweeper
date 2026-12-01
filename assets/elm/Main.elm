port module Main exposing (main)

{-| The Minesweeper frontend.

Phoenix renders the page layout and passes the previous games as flags. This
program renders everything else: the difficulty chooser, the list of previous
games, the board and the game status. It talks to the backend's JSON API, and
asks JavaScript to save the ongoing game in local storage through a port.

-}

import Api exposing (GameId, Params)
import Board exposing (Board, Cell(..), Position)
import Browser
import Clock exposing (Clock)
import Html exposing (Html, button, div, img, p, table, tbody, td, text, tr)
import Html.Attributes exposing (alt, attribute, class, id, src, type_)
import Html.Events exposing (onClick, preventDefaultOn)
import Http
import Json.Decode as D
import Json.Encode as E
import PreviousGame exposing (PreviousGame)
import Set exposing (Set)
import Task
import Time



-- PORTS


{-| Saves the ongoing game in local storage, or clears it when given `null`.
-}
port saveGame : E.Value -> Cmd msg



-- MODEL


{-| Each state only holds the data that makes sense in it.
-}
type Model
    = Choosing (List PreviousGame)
      -- A saved game is being fetched again. The previous games are kept in
      -- case it is over, or cannot be fetched.
    | Loading (List PreviousGame)
    | Ready ReadyGame
    | Playing PlayingGame
    | Finished FinishedGame


{-| A board the player has chosen. The backend only creates the game with the
first move.
-}
type alias ReadyGame =
    { params : Params
    , board : Board

    -- The first move, which creates the game.
    , request : Request
    }


type alias PlayingGame =
    { id : GameId
    , params : Params
    , board : Board
    , clock : Clock

    -- The last move.
    , request : Request
    }


{-| The state of the move sent when the player last clicked a cell. Clicks are
ignored while it is pending. When it failed, the player sees why and can click
again.
-}
type Request
    = Idle
    | Pending
    | Failed String


type alias FinishedGame =
    { params : Params
    , board : Board
    , bombs : Set Position
    , outcome : Outcome
    }


type Outcome
    = Win
    | Loss


type alias Flags =
    { stored : Maybe StoredGame
    , previousGames : List PreviousGame
    }


{-| What is saved in local storage while a game is ongoing.
-}
type alias StoredGame =
    { gameId : GameId
    , flagged : List Position
    }


init : D.Value -> ( Model, Cmd Msg )
init rawFlags =
    let
        flags =
            D.decodeValue flagsDecoder rawFlags
                |> Result.withDefault { stored = Nothing, previousGames = [] }
    in
    case flags.stored of
        Just stored ->
            ( Loading flags.previousGames
            , Api.loadGame stored.gameId (GameLoaded stored)
            )

        Nothing ->
            ( Choosing flags.previousGames, Cmd.none )



-- UPDATE


type Msg
    = Configure Params
    | Uncover Position
    | ToggleFlag Position
    | GameLoaded StoredGame (Result Http.Error Api.LoadedGame)
    | GameStarted (Result Http.Error Api.StartedGame)
      -- The game was created and the clock can start.
    | StartedAt Api.StartedGame Time.Posix
    | MovePlayed (Result Http.Error Api.PlayedMove)
    | Tick Time.Posix
    | PlayAgain


update : Msg -> Model -> ( Model, Cmd Msg )
update msg model =
    case ( msg, model ) of
        ( Configure params, Choosing _ ) ->
            ( Ready { params = params, board = Board.empty, request = Idle }, Cmd.none )

        ( Uncover position, Ready game ) ->
            if game.request == Pending then
                ( model, Cmd.none )

            else
                ( Ready { game | request = Pending }, Api.startGame game.params position GameStarted )

        ( Uncover position, Playing game ) ->
            if game.request == Pending then
                ( model, Cmd.none )

            else
                ( Playing { game | request = Pending }, Api.playMove game.id position MovePlayed )

        ( ToggleFlag position, Ready game ) ->
            ( Ready { game | board = Board.toggleFlag position game.board }, Cmd.none )

        ( ToggleFlag position, Playing game ) ->
            let
                newGame =
                    { game | board = Board.toggleFlag position game.board }
            in
            ( Playing newGame, persist newGame )

        ( GameLoaded stored (Ok loaded), Loading previousGames ) ->
            case loaded.status of
                Api.Ongoing ->
                    ( Playing
                        { id = stored.gameId
                        , params = loaded.params
                        , board =
                            Board.empty
                                |> Board.reveal loaded.uncovered
                                |> Board.withFlags stored.flagged
                        , clock = Clock.start loaded.createdAt
                        , request = Idle
                        }
                    , Task.perform Tick Time.now
                    )

                _ ->
                    ( Choosing previousGames, saveGame E.null )

        ( GameLoaded _ (Err _), Loading previousGames ) ->
            ( Choosing previousGames, Cmd.none )

        ( GameStarted (Ok started), Ready game ) ->
            let
                board =
                    Board.reveal started.uncovered game.board
            in
            case started.status of
                Api.Ongoing ->
                    ( model, Task.perform (StartedAt started) Time.now )

                Api.Won ->
                    ( finish Win game.params board [], Cmd.none )

                Api.Lost ->
                    ( finish Loss game.params board [], Cmd.none )

        ( GameStarted (Err error), Ready game ) ->
            ( Ready { game | request = Failed (errorMessage error) }, Cmd.none )

        ( StartedAt started time, Ready game ) ->
            let
                newGame =
                    { id = started.id
                    , params = game.params
                    , board = Board.reveal started.uncovered game.board
                    , clock = Clock.start time
                    , request = Idle
                    }
            in
            ( Playing newGame, persist newGame )

        ( MovePlayed (Ok move), Playing game ) ->
            let
                board =
                    Board.reveal move.uncovered game.board
            in
            case move.status of
                Api.Ongoing ->
                    ( Playing { game | board = board, request = Idle }, Cmd.none )

                Api.Won ->
                    ( finish Win game.params board move.bombs, saveGame E.null )

                Api.Lost ->
                    ( finish Loss game.params board move.bombs, saveGame E.null )

        ( MovePlayed (Err error), Playing game ) ->
            ( Playing { game | request = Failed (errorMessage error) }, Cmd.none )

        ( Tick time, Playing game ) ->
            ( Playing { game | clock = Clock.tick time game.clock }, Cmd.none )

        ( PlayAgain, Finished _ ) ->
            -- The previous games are only rendered when the page loads, so the
            -- list is not shown again.
            ( Choosing [], Cmd.none )

        _ ->
            -- The message belongs to another state, such as a tick that arrives
            -- after the game is over.
            ( model, Cmd.none )


errorMessage : Http.Error -> String
errorMessage error =
    case error of
        Http.NetworkError ->
            "The server could not be reached. Check your connection and try again."

        Http.Timeout ->
            "The server took too long to answer. Please try again."

        Http.BadStatus status ->
            "The server could not play this move (error " ++ String.fromInt status ++ "). Please try again."

        Http.BadUrl _ ->
            "The move could not be sent. Please try again."

        Http.BadBody _ ->
            "The server's answer could not be understood. Please try again."


finish : Outcome -> Params -> Board -> List Position -> Model
finish outcome params board bombs =
    Finished { params = params, board = board, bombs = Set.fromList bombs, outcome = outcome }


{-| Saves the game and its flags.
-}
persist : PlayingGame -> Cmd msg
persist game =
    saveGame <|
        E.object
            [ ( "gameId", Api.encodeGameId game.id )
            , ( "flagged", E.list Api.encodePosition (Board.flaggedPositions game.board) )
            ]



-- FLAGS


{-| Local storage may hold anything, such as a game saved by an older version or
edited by hand, so the stored game is decoded leniently: without a valid game
id there is no game to resume, and invalid flags are dropped. Either way, the
previous games are still shown.
-}
flagsDecoder : D.Decoder Flags
flagsDecoder =
    D.map2 Flags
        (D.maybe
            (D.field "stored"
                (D.map2 StoredGame
                    (D.field "gameId" Api.gameIdDecoder)
                    (D.oneOf [ D.field "flagged" (D.list Api.positionDecoder), D.succeed [] ])
                )
            )
        )
        (D.field "previousGames" (D.list PreviousGame.decoder))



-- SUBSCRIPTIONS


subscriptions : Model -> Sub Msg
subscriptions model =
    case model of
        Playing _ ->
            Time.every 1000 Tick

        _ ->
            Sub.none



-- VIEW


view : Model -> Html Msg
view model =
    case model of
        Choosing previousGames ->
            div []
                [ viewDifficultyChooser
                , if List.isEmpty previousGames then
                    text ""

                  else
                    PreviousGame.view previousGames
                ]

        Loading _ ->
            text ""

        Ready game ->
            viewGame (viewBoard game.params (viewCell game.board))
                (viewRequestError game.request
                    ++ [ lead "text-info" "Ready"
                       , lead "text-danger" (bombsLeft game.params game.board)
                       , p [ class "text-center text-muted" ] [ text "Click on a cell to start the game." ]
                       ]
                )

        Playing game ->
            viewGame (viewBoard game.params (viewCell game.board))
                (viewRequestError game.request
                    ++ [ lead "text-info" (Clock.elapsed game.clock)
                       , lead "text-danger" (bombsLeft game.params game.board)
                       , div [ class "col-6 offset-3" ]
                            [ p [ class "text-center text-muted" ]
                                [ text "Revealed cells shows the number of adjacent bombs. Reveal all cells without bombs to win. Right-click a cell to flag it as a potential bomb." ]
                            ]
                       ]
                )

        Finished game ->
            let
                viewFinishedCell position =
                    if Set.member position game.bombs then
                        viewBomb game.outcome

                    else
                        viewCell game.board position
            in
            viewGame (viewBoard game.params viewFinishedCell)
                [ case game.outcome of
                    Win ->
                        lead "text-success" "You win!"

                    Loss ->
                        lead "text-danger" "You lose."
                , button [ type_ "button", class "btn btn-primary", onClick PlayAgain ] [ text "Play again" ]
                ]


viewGame : Html Msg -> List (Html Msg) -> Html Msg
viewGame board status =
    div [ class "d-flex flex-column justify-content-center align-items-center" ]
        [ board
        , div [ class "mt-5" ] status
        ]


viewRequestError : Request -> List (Html msg)
viewRequestError request =
    case request of
        Failed message ->
            [ div [ class "alert alert-danger text-center", attribute "role" "alert" ] [ text message ] ]

        _ ->
            []


lead : String -> String -> Html msg
lead classes content =
    p [ class ("lead text-center " ++ classes) ] [ text content ]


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


{-| Renders every cell of the board with the given function. Clicking a cell
uncovers it, and right-clicking it toggles its flag.
-}
viewBoard : Params -> (Position -> Html Msg) -> Html Msg
viewBoard params viewContent =
    table [ id "game", class "mt-5" ]
        [ tbody []
            (List.range 1 params.height
                |> List.map
                    (\row ->
                        tr []
                            (List.range 1 params.width
                                |> List.map
                                    (\col ->
                                        td
                                            [ onClick (Uncover ( col, row ))
                                            , preventDefaultOn "contextmenu" (D.succeed ( ToggleFlag ( col, row ), True ))
                                            ]
                                            [ viewContent ( col, row ) ]
                                    )
                            )
                    )
            )
        ]


viewCell : Board -> Position -> Html msg
viewCell board position =
    case Board.get position board of
        Flagged ->
            div [ class "flagged" ] []

        Hidden ->
            div [ class "unknown" ] []

        Revealed bombs ->
            div [ class "uncovered" ] [ text (String.fromInt bombs) ]


viewBomb : Outcome -> Html msg
viewBomb outcome =
    div
        [ class
            (case outcome of
                Win ->
                    "defused"

                Loss ->
                    "bomb"
            )
        ]
        [ img [ src "/images/bomb.svg", alt "Bomb" ] [] ]


{-| The number of bombs minus the number of flags. It is negative when there are
more flags than bombs.
-}
bombsLeft : Params -> Board -> String
bombsLeft params board =
    let
        count =
            params.numberOfBombs - List.length (Board.flaggedPositions board)
    in
    if count == 1 || count == -1 then
        String.fromInt count ++ " bomb left"

    else
        String.fromInt count ++ " bombs left"



-- MAIN


main : Program D.Value Model Msg
main =
    Browser.element
        { init = init
        , update = update
        , view = view
        , subscriptions = subscriptions
        }
