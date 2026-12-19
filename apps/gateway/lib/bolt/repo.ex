defmodule Bolt.Repo do
  @moduledoc "Postgres repository for guild settings and saved queues."

  use Ecto.Repo, otp_app: :bolt, adapter: Ecto.Adapters.Postgres
end
