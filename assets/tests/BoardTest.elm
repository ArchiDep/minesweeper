module BoardTest exposing (suite)

import Board exposing (Cell(..))
import Expect
import Test exposing (Test, describe, test)


suite : Test
suite =
    describe "Board"
        [ test "every cell of an empty board is hidden" <|
            \_ ->
                Board.get ( 1, 1 ) Board.empty
                    |> Expect.equal Hidden
        , describe "toggleFlag"
            [ test "flags a hidden cell" <|
                \_ ->
                    Board.empty
                        |> Board.toggleFlag ( 2, 3 )
                        |> Board.get ( 2, 3 )
                        |> Expect.equal Flagged
            , test "hides a flagged cell" <|
                \_ ->
                    Board.empty
                        |> Board.toggleFlag ( 2, 3 )
                        |> Board.toggleFlag ( 2, 3 )
                        |> Board.get ( 2, 3 )
                        |> Expect.equal Hidden
            , test "leaves a revealed cell as it is" <|
                \_ ->
                    Board.empty
                        |> Board.reveal [ ( ( 2, 3 ), 1 ) ]
                        |> Board.toggleFlag ( 2, 3 )
                        |> Board.get ( 2, 3 )
                        |> Expect.equal (Revealed 1)
            ]
        , test "reveal replaces flags with the number of adjacent bombs" <|
            \_ ->
                Board.empty
                    |> Board.toggleFlag ( 1, 1 )
                    |> Board.reveal [ ( ( 1, 1 ), 0 ), ( ( 1, 2 ), 2 ) ]
                    |> Expect.all
                        [ Board.get ( 1, 1 ) >> Expect.equal (Revealed 0)
                        , Board.get ( 1, 2 ) >> Expect.equal (Revealed 2)
                        ]
        , test "withFlags only flags cells that are still hidden" <|
            \_ ->
                Board.empty
                    |> Board.reveal [ ( ( 1, 1 ), 1 ) ]
                    |> Board.withFlags [ ( 1, 1 ), ( 2, 2 ) ]
                    |> Expect.all
                        [ Board.get ( 1, 1 ) >> Expect.equal (Revealed 1)
                        , Board.get ( 2, 2 ) >> Expect.equal Flagged
                        ]
        , test "flaggedPositions lists only the flags, in ascending order" <|
            \_ ->
                Board.empty
                    |> Board.toggleFlag ( 3, 1 )
                    |> Board.toggleFlag ( 1, 2 )
                    |> Board.toggleFlag ( 1, 1 )
                    |> Board.reveal [ ( ( 2, 2 ), 1 ) ]
                    |> Board.flaggedPositions
                    |> Expect.equal [ ( 1, 1 ), ( 1, 2 ), ( 3, 1 ) ]
        ]
