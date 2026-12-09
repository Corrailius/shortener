defmodule Shortener.RateLimiter do
  @moduledoc """
  Minimal fixed-window rate limiter backed by ETS.

  Configure with `config :shortener, rate_limit: [limit: 30, window_ms: 60_000]`.
  Clients are keyed by `conn.remote_ip`; behind a reverse proxy, make sure the
  proxy's address is replaced by the real client address (e.g. `Plug.RewriteOn`
  or `RemoteIp`) or every client will share one bucket.
  """

  use GenServer

  @table __MODULE__

  def start_link(_opts), do: GenServer.start_link(__MODULE__, nil, name: __MODULE__)

  @doc "Counts a request for `key`. Returns `:ok` or `{:error, retry_after_seconds}`."
  def hit(key) do
    {limit, window_ms} = settings()
    now = System.system_time(:millisecond)
    bucket = div(now, window_ms)
    entry = {key, bucket}

    if :ets.update_counter(@table, entry, 1, {entry, 0}) <= limit do
      :ok
    else
      {:error, max(div((bucket + 1) * window_ms - now, 1000), 1)}
    end
  end

  @doc "Clears all counters (used by the tests)."
  def reset, do: :ets.delete_all_objects(@table)

  @impl true
  def init(_) do
    :ets.new(@table, [:named_table, :public, :set, write_concurrency: true])
    schedule_sweep()
    {:ok, nil}
  end

  @impl true
  def handle_info(:sweep, state) do
    {_limit, window_ms} = settings()
    current = div(System.system_time(:millisecond), window_ms)
    :ets.select_delete(@table, [{{{:_, :"$1"}, :_}, [{:<, :"$1", current}], [true]}])
    schedule_sweep()
    {:noreply, state}
  end

  defp schedule_sweep, do: Process.send_after(self(), :sweep, :timer.minutes(1))

  defp settings do
    opts = Application.fetch_env!(:shortener, :rate_limit)
    {Keyword.fetch!(opts, :limit), Keyword.fetch!(opts, :window_ms)}
  end
end
