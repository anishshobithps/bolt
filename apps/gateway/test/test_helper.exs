exclude = if System.get_env("BOLT_DATABASE_URL") in [nil, ""], do: [:database], else: []
ExUnit.start(exclude: exclude)
