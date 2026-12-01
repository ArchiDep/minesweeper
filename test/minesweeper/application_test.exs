defmodule Minesweeper.ApplicationTest do
  use ExUnit.Case

  @tag capture_log: true
  test "start the application" do
    :ok = Application.stop(:minesweeper)
    :ok = Application.start(:minesweeper)
  end

  test "change the configuration" do
    assert Minesweeper.Application.config_change([], [], []) == :ok
  end
end
