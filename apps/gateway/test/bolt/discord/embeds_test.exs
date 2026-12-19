defmodule Bolt.Discord.EmbedsTest do
  use ExUnit.Case, async: true

  alias Bolt.Discord.Embeds
  alias Bolt.V1.{ResolveResponse, Track}

  @track %Track{
    id: "youtube:a",
    source: "youtube",
    title: "Around The World",
    author: "Daft Punk",
    duration_ms: 242_000,
    uri: "https://www.youtube.com/watch?v=a",
    artwork_url: "https://i.ytimg.com/vi/a/hqdefault.jpg",
    requester_id: 42
  }

  defp snapshot(overrides \\ %{}) do
    Map.merge(
      %{
        channel_id: 1,
        current: @track,
        next: nil,
        size: 0,
        total_ms: 0,
        loop: :off,
        status: :playing,
        position_ms: 61_000,
        ends_at: 1_800_000_000,
        volume: 1.0
      },
      overrides
    )
  end

  defp embed(%{embeds: [embed]}), do: embed

  defp field(embed, name), do: Enum.find(embed.fields, &(&1.name == name))

  test "now playing shows artwork, progress, a live countdown and two button rows" do
    payload = Embeds.now_playing(snapshot())
    embed = embed(payload)

    assert embed.author.name == "Now playing"
    assert embed.title == "Around The World"
    assert embed.url == @track.uri
    assert embed.image.url == @track.artwork_url
    assert embed.color == 0xFF0033
    assert embed.description =~ "by **Daft Punk**"
    assert embed.description =~ "`1:01`"
    assert embed.description =~ "Ends <t:1800000000:R>"
    assert field(embed, "Requested by").value == "<@42>"
    assert field(embed, "Up next").value == "Nothing queued"
    assert field(embed, "Volume").value == "100%"
    assert length(payload.components) == 2
  end

  test "a paused player shows no countdown and a resume button" do
    payload = Embeds.now_playing(snapshot(%{status: :paused}))
    [first_row | _] = payload.components

    refute embed(payload).description =~ "Ends"
    assert Enum.at(first_row.components, 1).emoji.name == "▶️"
  end

  test "live tracks say live instead of drawing a bar" do
    live = %{@track | is_live: true, duration_ms: 0}
    assert embed(Embeds.now_playing(snapshot(%{current: live}))).description =~ "🔴 Live"
  end

  test "nothing playing is a notice without buttons" do
    assert %{components: []} = Embeds.now_playing(snapshot(%{current: nil}))
  end

  test "a queued track shows its position and when it starts" do
    found = %ResolveResponse{tracks: [@track]}
    embed = embed(Embeds.queued(found, %{position: 3, starts_in_ms: 120_000}))

    assert embed.author.name == "Added to queue"
    assert embed.thumbnail.url == @track.artwork_url
    assert field(embed, "Position").value == "#3"
    assert field(embed, "Starts").value =~ ~r/^<t:\d+:R>$/
  end

  test "a track that starts right away says so" do
    embed =
      embed(Embeds.queued(%ResolveResponse{tracks: [@track]}, %{position: 0, starts_in_ms: 0}))

    assert embed.author.name == "Playing now"
    assert field(embed, "Starts").value == "Now"
  end

  test "a playlist lists its first five tracks and counts the rest" do
    tracks = for index <- 1..8, do: %{@track | title: "Song #{index}", id: "youtube:#{index}"}
    found = %ResolveResponse{playlist_title: "Mix", tracks: tracks}
    embed = embed(Embeds.queued(found, %{position: 4, starts_in_ms: nil}))

    assert embed.title == "Mix"
    assert embed.description =~ "**8 tracks**"
    assert embed.description =~ "`5.` [Song 5]"
    refute embed.description =~ "Song 6"
    assert embed.description =~ "…and 3 more"
    assert field(embed, "Starts").value == "After the live stream"
  end

  test "queue pages number tracks and only page when there is more than one page" do
    page = %{
      current: @track,
      status: :playing,
      position_ms: 0,
      tracks: [{@track, 11}, {@track, 12}],
      page: 2,
      pages: 3,
      size: 25,
      total_ms: 600_000,
      loop: :queue
    }

    payload = Embeds.queue(page)

    assert embed(payload).description =~ "**Now:**"
    assert embed(payload).description =~ "`11.`"
    assert embed(payload).footer.text =~ "Page 2 of 3"
    assert [_pager] = payload.components
    assert %{components: []} = Embeds.queue(%{page | pages: 1})
  end

  test "embeds never carry empty fields" do
    bare = %{@track | requester_id: 0, artwork_url: "", author: ""}
    embed = embed(Embeds.now_playing(snapshot(%{current: bare})))

    refute Map.has_key?(embed, :image)
    refute field(embed, "Requested by")
    assert embed.description =~ "YouTube"
  end
end
