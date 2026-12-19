defmodule Bolt.MixProject do
  use Mix.Project

  def project do
    [
      app: :bolt,
      version: "0.1.0",
      elixir: "~> 1.20",
      start_permanent: Mix.env() == :prod,
      deps: deps(),
      releases: [bolt: [include_executables_for: [:unix]]]
    ]
  end

  def application do
    [
      extra_applications: [:logger],
      mod: {Bolt.Application, []}
    ]
  end

  defp deps do
    [
      {:nostrum, "~> 0.10.4", runtime: Mix.env() != :test},
      {:grpc, "~> 1.1"},
      {:protobuf, "~> 0.17.1"},
      {:ecto_sql, "~> 3.15"},
      {:postgrex, "~> 0.23.1"}
    ]
  end
end
