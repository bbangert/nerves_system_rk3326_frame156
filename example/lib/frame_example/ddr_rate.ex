defmodule FrameExample.DdrRate do
  @moduledoc """
  Raises the DDR rate from the loader's 332 MHz to the board's stock rate

  That's the highest rate its device tree offers: 400 MHz on the board with
  the RK809 PMIC and 666 MHz on the one with the RK805.

  The kernel's PX30 DMC driver starts with the userspace governor and
  leaves the rate alone, so a fresh boot always runs at the loader's rate.
  This waits until the running firmware is validated before switching, so
  a firmware that misbehaves at the higher rate can still fall back on its
  own, and a power cycle always brings back 332 MHz.
  """
  use Task, restart: :transient

  require Logger

  @devfreq "/sys/class/devfreq/dmc"
  @check_ms 5_000

  @spec start_link(keyword()) :: {:ok, pid()}
  def start_link(opts \\ []) do
    Task.start_link(__MODULE__, :run, [Keyword.get(opts, :devfreq, @devfreq)])
  end

  @doc false
  @spec run(Path.t()) :: :ok
  def run(devfreq) do
    if File.exists?(Path.join(devfreq, "userspace/set_freq")) do
      wait_until_valid()
      set_highest_rate(devfreq)
    else
      Logger.info("DdrRate: no DMC devfreq with the userspace governor, leaving DDR alone")
    end
  end

  defp wait_until_valid() do
    unless Nerves.Runtime.firmware_valid?() do
      Process.sleep(@check_ms)
      wait_until_valid()
    end
  end

  defp set_highest_rate(devfreq) do
    with {:ok, rates} <- File.read(Path.join(devfreq, "available_frequencies")),
         {:ok, rate_hz} <- highest(rates),
         :ok <- File.write(Path.join(devfreq, "userspace/set_freq"), Integer.to_string(rate_hz)),
         {:ok, current} <- File.read(Path.join(devfreq, "cur_freq")) do
      Logger.info("DdrRate: DDR now at #{String.trim(current)} Hz")
    else
      {:error, reason} ->
        Logger.warning("DdrRate: couldn't raise the DDR rate: #{inspect(reason)}")
    end
  end

  defp highest(rates) do
    case rates |> String.split() |> Enum.map(&String.to_integer/1) do
      [] -> {:error, :no_rates}
      rates -> {:ok, Enum.max(rates)}
    end
  end
end
