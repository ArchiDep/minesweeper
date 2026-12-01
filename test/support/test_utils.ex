defmodule Minesweeper.TestUtils do
  import ExUnit.Assertions
  import ExUnit.CaptureLog, only: [with_log: 2]

  @uuid_regexp ~r/^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/

  def uuid_regexp() do
    @uuid_regexp
  end

  @doc """
  Calls the function and captures the logs at level info or above that it
  produces. Returns its result and the list of log lines, formatted as
  "[level] request_id=ID message" (the request ID only if there is one).

  Colors are disabled, otherwise the lines would contain ANSI escape codes when
  the tests run in a terminal.
  """
  def capture_logs(fun) when is_function(fun, 0) do
    {result, log} =
      with_log(
        [
          level: :info,
          format: "[$level] $metadata$message\n",
          metadata: [:request_id],
          colors: [enabled: false]
        ],
        fun
      )

    {result, String.split(log, "\n", trim: true)}
  end

  @doc """
  Asserts that the captured log lines are exactly the expected ones, in order.
  Each expected line is either a string, which must match exactly, or a regular
  expression.
  """
  def assert_logs(actual, expected) when is_list(actual) and is_list(expected) do
    matches? =
      length(actual) == length(expected) and
        Enum.zip(actual, expected)
        |> Enum.all?(fn {line, pattern} -> log_matches?(line, pattern) end)

    assert matches?, """
    Logs do not match.

    Actual logs:
    #{Enum.map_join(actual, "\n", &"  #{inspect(&1)}")}

    Expected logs:
    #{Enum.map_join(expected, "\n", &"  #{inspect(&1)}")}
    """
  end

  defp log_matches?(line, %Regex{} = pattern), do: line =~ pattern
  defp log_matches?(line, expected) when is_binary(expected), do: line == expected
end
