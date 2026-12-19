defmodule Bolt.Restore do
  @moduledoc """
  Brings saved queues back once per boot, after the gateway first reaches Discord and
  the store is ready. Later READY events, from gateway reconnects, leave running
  players alone.
  """

  require Logger

  alias Bolt.{Player, Store}

  @flag {__MODULE__, :done}

  def once do
    unless :persistent_term.get(@flag, false) do
      :persistent_term.put(@flag, true)
      Task.Supervisor.start_child(Bolt.TaskSupervisor, &run/0)
    end

    :ok
  end

  defp run do
    Store.await_ready()
    saved = Store.saved_queues()
    Enum.each(saved, &Player.restore/1)
    if saved != [], do: Logger.info("restored #{length(saved)} saved queues")
  end
end
