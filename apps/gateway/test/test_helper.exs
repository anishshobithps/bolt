database? = System.get_env("BOLT_DATABASE_URL") not in [nil, ""]
if database?, do: true = Bolt.Store.await_ready(30_000)
ExUnit.start(exclude: if(database?, do: [:no_database], else: [:database]))
