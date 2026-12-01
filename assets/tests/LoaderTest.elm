module LoaderTest exposing (suite)

import Expect
import Loader exposing (Loader)
import Test exposing (Test, describe, test)


suite : Test
suite =
    describe "Loader.result"
        [ test "is nothing while loading" <|
            \_ ->
                Loader.result started
                    |> Expect.equal Nothing
        , test "is nothing when the result arrives before the minimum duration" <|
            \_ ->
                started
                    |> Loader.receive 42
                    |> Loader.result
                    |> Expect.equal Nothing
        , test "is nothing when the minimum duration elapses before the result arrives" <|
            \_ ->
                started
                    |> Loader.elapse
                    |> Loader.result
                    |> Expect.equal Nothing
        , test "is the result once it has arrived and the minimum duration has elapsed" <|
            \_ ->
                started
                    |> Loader.receive 42
                    |> Loader.elapse
                    |> Loader.result
                    |> Expect.equal (Just 42)
        , test "is the result when it arrives after the minimum duration" <|
            \_ ->
                started
                    |> Loader.elapse
                    |> Loader.receive 42
                    |> Loader.result
                    |> Expect.equal (Just 42)
        ]


started : Loader Int
started =
    Tuple.first (Loader.start ())
