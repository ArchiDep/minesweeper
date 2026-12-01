module Board exposing
    ( Board, Cell(..), Position
    , empty, get, flaggedPositions
    , toggleFlag, reveal, withFlags
    )

{-| The cells of a Minesweeper board, as far as the player knows them.

Positions are `( column, row )` pairs starting at 1, as in the API. Every cell
is hidden until it is flagged or revealed. Bombs are not part of the board: the
player only sees them once the game is over.

@docs Board, Cell, Position
@docs empty, get, flaggedPositions
@docs toggleFlag, reveal, withFlags

-}

import Dict exposing (Dict)


type alias Position =
    ( Int, Int )


type Cell
    = Hidden
    | Flagged
    | Revealed Int


{-| Hidden cells are not stored, so `Hidden` is never in the dictionary.
-}
type Board
    = Board (Dict Position Cell)


empty : Board
empty =
    Board Dict.empty


get : Position -> Board -> Cell
get position (Board cells) =
    Dict.get position cells |> Maybe.withDefault Hidden


{-| The flagged positions, in ascending order.
-}
flaggedPositions : Board -> List Position
flaggedPositions (Board cells) =
    Dict.foldr
        (\position cell acc ->
            if cell == Flagged then
                position :: acc

            else
                acc
        )
        []
        cells


{-| Flags a hidden cell, or hides a flagged one. Other cells are left as they
are.
-}
toggleFlag : Position -> Board -> Board
toggleFlag position (Board cells) =
    Board <|
        case Dict.get position cells of
            Nothing ->
                Dict.insert position Flagged cells

            Just Flagged ->
                Dict.remove position cells

            Just _ ->
                cells


{-| Reveals cells with their number of adjacent bombs, replacing any flag.
-}
reveal : List ( Position, Int ) -> Board -> Board
reveal uncovered (Board cells) =
    Board (List.foldl (\( position, bombs ) -> Dict.insert position (Revealed bombs)) cells uncovered)


{-| Flags the given cells, except those that are no longer hidden.
-}
withFlags : List Position -> Board -> Board
withFlags positions (Board cells) =
    Board
        (List.foldl
            (\position acc ->
                if Dict.member position acc then
                    acc

                else
                    Dict.insert position Flagged acc
            )
            cells
            positions
        )
