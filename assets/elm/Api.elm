module Api exposing
    ( GameId, Params, Status(..), LoadedGame, StartedGame, PlayedMove
    , Error(..), fromResponse
    , listGames, loadGame, startGame, playMove
    , loadedGameDecoder, startedGameDecoder, playedMoveDecoder
    , gameIdDecoder, encodeGameId, statusDecoder, positionDecoder, encodePosition
    )

{-| The backend's JSON API.

@docs GameId, Params, Status, LoadedGame, StartedGame, PlayedMove
@docs Error, fromResponse
@docs listGames, loadGame, startGame, playMove
@docs loadedGameDecoder, startedGameDecoder, playedMoveDecoder
@docs gameIdDecoder, encodeGameId, statusDecoder, positionDecoder, encodePosition

-}

import Board exposing (Position)
import Http
import Iso8601
import Json.Decode as D
import Json.Encode as E
import Task exposing (Task)
import Time


{-| The identifier the backend gives a game when it is created.
-}
type GameId
    = GameId String


{-| The size of a board and how many bombs it hides.
-}
type alias Params =
    { width : Int
    , height : Int
    , numberOfBombs : Int
    }


{-| The state of a game, as the API reports it.
-}
type Status
    = Ongoing
    | Won
    | Lost


{-| A game fetched again, with every cell its moves uncovered, and the number
of seconds it lasts at most before it expires.
-}
type alias LoadedGame =
    { status : Status
    , params : Params
    , createdAt : Time.Posix
    , maxDuration : Int
    , uncovered : List ( Position, Int )
    }


type alias StartedGame =
    { id : GameId
    , status : Status
    , maxDuration : Int
    , uncovered : List ( Position, Int )
    }


{-| The result of a move. The bombs are only given once the game is over.
-}
type alias PlayedMove =
    { status : Status
    , uncovered : List ( Position, Int )
    , bombs : List Position
    }



-- ERRORS


{-| Why a request failed. The API's errors that the player can understand are
told apart from other HTTP errors.
-}
type Error
    = HttpError Http.Error
    | GameNotFound
      -- The game lasted longer than the given number of seconds.
    | GameExpired Int
      -- No game can be created while the given number of games are ongoing.
    | TooManyOngoingGames Int
      -- The invalid fields of a new game, such as "/width", with their message,
      -- such as "must be less than or equal to 50".
    | InvalidData (List ( String, String ))


{-| Turns a response into a result: its body decoded with the given decoder if
it succeeded, or the API's error.
-}
fromResponse : D.Decoder a -> Http.Response String -> Result Error a
fromResponse decoder response =
    case response of
        Http.BadUrl_ url ->
            Err (HttpError (Http.BadUrl url))

        Http.Timeout_ ->
            Err (HttpError Http.Timeout)

        Http.NetworkError_ ->
            Err (HttpError Http.NetworkError)

        Http.BadStatus_ metadata body ->
            Err
                (D.decodeString (errorDecoder metadata.statusCode) body
                    |> Result.withDefault (HttpError (Http.BadStatus metadata.statusCode))
                )

        Http.GoodStatus_ _ body ->
            D.decodeString decoder body
                |> Result.mapError (D.errorToString >> Http.BadBody >> HttpError)


errorDecoder : Int -> D.Decoder Error
errorDecoder status =
    D.field "code" D.string
        |> D.andThen
            (\code ->
                case ( status, code ) of
                    ( 404, "resource_not_found" ) ->
                        D.succeed GameNotFound

                    ( 410, "game_expired" ) ->
                        D.map GameExpired (D.field "max_duration" D.int)

                    ( 429, "too_many_ongoing_games" ) ->
                        D.map TooManyOngoingGames (D.field "max" D.int)

                    ( 422, "invalid_data" ) ->
                        D.map InvalidData
                            (D.field "errors"
                                (D.list
                                    (D.map2 Tuple.pair
                                        (D.field "path" D.string)
                                        (D.field "message" D.string)
                                    )
                                )
                            )

                    _ ->
                        D.fail ("Unknown error: " ++ code)
            )


expectJson : (Result Error a -> msg) -> D.Decoder a -> Http.Expect msg
expectJson toMsg decoder =
    Http.expectStringResponse toMsg (fromResponse decoder)



-- REQUESTS


{-| Fetches the finished games. It is a task, to be combined with others, so the
games are decoded by the caller's decoder.
-}
listGames : D.Decoder a -> Task Error (List a)
listGames decoder =
    Http.task
        { method = "GET"
        , headers = []
        , url = "/api/games"
        , body = Http.emptyBody
        , resolver = Http.stringResolver (fromResponse (D.list decoder))
        , timeout = Nothing
        }


loadGame : GameId -> (Result Error LoadedGame -> msg) -> Cmd msg
loadGame (GameId gameId) toMsg =
    Http.get
        { url = "/api/games/" ++ gameId
        , expect = expectJson toMsg loadedGameDecoder
        }


{-| Creates a game and plays its first move.
-}
startGame : Params -> Position -> (Result Error StartedGame -> msg) -> Cmd msg
startGame params position toMsg =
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
        , expect = expectJson toMsg startedGameDecoder
        }


playMove : GameId -> Position -> (Result Error PlayedMove -> msg) -> Cmd msg
playMove (GameId gameId) position toMsg =
    Http.post
        { url = "/api/games/" ++ gameId ++ "/moves"
        , body = Http.jsonBody <| E.object [ ( "position", encodePosition position ) ]
        , expect = expectJson toMsg playedMoveDecoder
        }



-- DECODERS


loadedGameDecoder : D.Decoder LoadedGame
loadedGameDecoder =
    D.map5 LoadedGame
        (D.field "state" statusDecoder)
        paramsDecoder
        (D.field "created_at" Iso8601.decoder)
        maxDurationDecoder
        (D.field "moves" (D.list (optionalList "uncovered" uncoveredDecoder))
            |> D.map List.concat
        )


startedGameDecoder : D.Decoder StartedGame
startedGameDecoder =
    D.map4 StartedGame
        (D.field "id" gameIdDecoder)
        (D.field "state" statusDecoder)
        maxDurationDecoder
        (D.field "moves" (D.index 0 (D.field "uncovered" uncoveredDecoder)))


{-| The number of seconds between a game's creation and its expiration.
-}
maxDurationDecoder : D.Decoder Int
maxDurationDecoder =
    D.map2 (\createdAt expiresAt -> (Time.posixToMillis expiresAt - Time.posixToMillis createdAt) // 1000)
        (D.field "created_at" Iso8601.decoder)
        (D.field "expires_at" Iso8601.decoder)


playedMoveDecoder : D.Decoder PlayedMove
playedMoveDecoder =
    D.map3 PlayedMove
        (D.at [ "game", "state" ] statusDecoder)
        (optionalList "uncovered" uncoveredDecoder)
        (D.field "game" (optionalList "bombs" (D.list positionDecoder)))


paramsDecoder : D.Decoder Params
paramsDecoder =
    D.map3 Params
        (D.field "width" D.int)
        (D.field "height" D.int)
        (D.field "number_of_bombs" D.int)


gameIdDecoder : D.Decoder GameId
gameIdDecoder =
    D.map GameId D.string


encodeGameId : GameId -> E.Value
encodeGameId (GameId gameId) =
    E.string gameId


statusDecoder : D.Decoder Status
statusDecoder =
    D.string
        |> D.andThen
            (\status ->
                case status of
                    "ongoing" ->
                        D.succeed Ongoing

                    "win" ->
                        D.succeed Won

                    "loss" ->
                        D.succeed Lost

                    _ ->
                        D.fail ("Unknown game state: " ++ status)
            )


{-| Decodes the API's `[[col, row], adjacentBombs]` pairs.
-}
uncoveredDecoder : D.Decoder (List ( Position, Int ))
uncoveredDecoder =
    D.list (D.map2 Tuple.pair (D.index 0 positionDecoder) (D.index 1 D.int))


positionDecoder : D.Decoder Position
positionDecoder =
    D.map2 Tuple.pair (D.index 0 D.int) (D.index 1 D.int)


encodePosition : Position -> E.Value
encodePosition ( col, row ) =
    E.list E.int [ col, row ]


{-| Decodes a field that may be missing or `null`, as an empty list. Any other
value must be a valid list.
-}
optionalList : String -> D.Decoder (List a) -> D.Decoder (List a)
optionalList name decoder =
    D.maybe (D.field name D.value)
        |> D.andThen
            (\field ->
                case field of
                    Nothing ->
                        D.succeed []

                    Just _ ->
                        D.field name (D.nullable decoder) |> D.map (Maybe.withDefault [])
            )
