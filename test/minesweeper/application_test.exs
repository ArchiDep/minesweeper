defmodule Minesweeper.ApplicationTest do
  use ExUnit.Case

  test "start the application and log its limits" do
    ExUnit.CaptureLog.capture_log(fn -> :ok = Application.stop(:minesweeper) end)

    logs = ExUnit.CaptureLog.capture_log(fn -> :ok = Application.start(:minesweeper) end)

    assert logs =~
             "Limits: at most 100 ongoing games, games expire after 3600 seconds, " <>
               "20 completed games kept"
  end

  test "change the configuration" do
    assert Minesweeper.Application.config_change([], [], []) == :ok
  end
end
