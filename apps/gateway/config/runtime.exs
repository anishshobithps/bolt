import Config

present = fn
  nil -> nil
  value -> if String.trim(value) == "", do: nil, else: String.trim(value)
end

engine_nodes =
  "BOLT_ENGINE_NODES"
  |> System.get_env(System.get_env("BOLT_ENGINE_ADDR", "127.0.0.1:50051"))
  |> String.split(",", trim: true)
  |> Enum.map(&String.trim/1)

config :bolt,
  engine_nodes: engine_nodes,
  engine_dns: present.(System.get_env("BOLT_ENGINE_DNS")),
  resolver_target: System.get_env("BOLT_RESOLVER_ADDR", "127.0.0.1:50052"),
  dev_guild_id: present.(System.get_env("BOLT_DEV_GUILD_ID")),
  database_url: present.(System.get_env("BOLT_DATABASE_URL"))

if url = present.(System.get_env("BOLT_DATABASE_URL")) do
  config :bolt, Bolt.Repo,
    url: url,
    pool_size: String.to_integer(System.get_env("BOLT_DATABASE_POOL", "5"))
end

if config_env() != :test do
  config :nostrum, token: System.fetch_env!("BOLT_DISCORD_TOKEN")
end
