defmodule Bolt.Discord.OwnerEmbedsTest do
  use ExUnit.Case, async: true

  alias Bolt.Discord.{Commands, Embeds, Format}
  alias Bolt.V1.{EngineStats, FailingAddress, FreeAddressesResponse, GetRoutePlannerResponse}

  defp embed(%{embeds: [embed]}), do: embed

  defp values(payload),
    do: payload |> embed() |> Map.get(:fields) |> Map.new(&{&1.name, &1.value})

  test "status shows players, the database and each engine node" do
    stats = %EngineStats{players: 3, playing_players: 2, uptime_ms: 90_000_000, draining: false}

    fields =
      values(
        Embeds.status(%{
          players: 3,
          database: "Connected",
          nodes: %{
            "10.0.0.1:50051" => %{status: :up, guilds: 3, stats: stats},
            "10.0.0.2:50051" => %{status: :down, guilds: 0, stats: nil}
          }
        })
      )

    assert fields["Players"] == "3"
    assert fields["Database"] == "Connected"
    assert fields["Engine 10.0.0.1:50051"] == "🟢 Up · 3 guilds · 2/3 playing · up 1d 1h"
    assert fields["Engine 10.0.0.2:50051"] == "🔴 Down · 0 guilds"
  end

  test "routes show the pool and cap the banned list" do
    failing =
      for n <- 1..12,
          do: %FailingAddress{address: "2001:db8::#{n}", failing_since_ms: 1_800_000_000_000}

    fields =
      values(
        Embeds.routes(%GetRoutePlannerResponse{
          enabled: true,
          strategy: "rotate-on-ban",
          ip_blocks: ["2001:db8::/48"],
          block_size: "/48",
          rotations: 4,
          failing_addresses: failing
        })
      )

    assert fields["Current address"] == "None"
    assert fields["Blocks"] == "`2001:db8::/48`"
    assert fields["Banned"] =~ "`2001:db8::1` <t:1800000000:R>"
    assert fields["Banned"] =~ "and 2 more"
  end

  test "routes say when rotation is off" do
    assert embed(Embeds.routes(%GetRoutePlannerResponse{enabled: false})).description =~ "off"
  end

  test "freeing counts addresses in words" do
    assert embed(Embeds.freed(%FreeAddressesResponse{freed: 1})).description ==
             "Freed 1 banned address."

    assert embed(Embeds.freed(%FreeAddressesResponse{freed: 0})).description ==
             "Freed 0 banned addresses."
  end

  test "help fits in Discord's field limits" do
    for field <- embed(Embeds.help(Commands.help_sections(true))).fields do
      assert String.length(field.value) <= 1024
    end
  end

  test "uptime reads in the two largest units" do
    assert Format.uptime(59_000) == "0m"
    assert Format.uptime(3_900_000) == "1h 5m"
    assert Format.uptime(90_000_000) == "1d 1h"
  end
end
