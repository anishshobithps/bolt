defmodule Bolt.Discord.Format do
  @moduledoc "Small text helpers shared by embeds, buttons and autocomplete."

  alias Bolt.V1.Track

  @bar_width 18
  @sources %{
    "youtube" => "YouTube",
    "soundcloud" => "SoundCloud",
    "bandcamp" => "Bandcamp",
    "twitch" => "Twitch",
    "vimeo" => "Vimeo"
  }

  def clock(ms) when is_integer(ms) and ms > 0 do
    seconds = div(ms, 1000)
    {hours, minutes, secs} = {div(seconds, 3600), rem(div(seconds, 60), 60), rem(seconds, 60)}
    pad = &String.pad_leading(Integer.to_string(&1), 2, "0")
    if hours > 0, do: "#{hours}:#{pad.(minutes)}:#{pad.(secs)}", else: "#{minutes}:#{pad.(secs)}"
  end

  def clock(_ms), do: "0:00"

  def duration(%Track{is_live: true}), do: "LIVE"
  def duration(%Track{duration_ms: ms}) when ms > 0, do: clock(ms)
  def duration(_track), do: "?:??"

  def progress(position_ms, duration_ms) when duration_ms > 0 do
    filled = round(@bar_width * min(position_ms, duration_ms) / duration_ms)
    filled = min(filled, @bar_width - 1)
    String.duplicate("━", filled) <> "●" <> String.duplicate("─", @bar_width - filled - 1)
  end

  def progress(_position_ms, _duration_ms), do: String.duplicate("─", @bar_width)

  def link(%Track{title: title, uri: uri}, max) when is_binary(uri) and uri != "",
    do: "[#{escape(truncate(title, max))}](#{uri})"

  def link(%Track{title: title}, max), do: "**#{escape(truncate(title, max))}**"

  def source(%Track{source: source}), do: Map.get(@sources, source, String.capitalize(source))

  def total_ms(tracks) do
    tracks
    |> Enum.reject(& &1.is_live)
    |> Enum.map(& &1.duration_ms)
    |> Enum.sum()
  end

  def eq_label("flat"), do: "Flat"
  def eq_label("heavy_bass"), do: "Heavy bass"
  def eq_label(preset), do: String.capitalize(preset)

  def filtered?(settings),
    do: settings.eq != "flat" or settings.normalize or settings.compressor

  def blend(%{crossfade_ms: ms}) when ms > 0, do: "#{div(ms, 1000)}s crossfade"
  def blend(%{gapless: true}), do: "Gapless"
  def blend(_settings), do: "Off"

  def sound(nil), do: nil

  def sound(settings) do
    parts =
      [
        settings.eq != "flat" && eq_label(settings.eq),
        settings.normalize && "Normalized",
        settings.compressor && "Compressed",
        blend(settings) != "Off" && blend(settings)
      ]
      |> Enum.filter(&is_binary/1)

    if parts == [], do: "Original", else: Enum.join(parts, " · ")
  end

  def uptime(ms) when is_integer(ms) do
    minutes = div(ms, 60_000)

    case {div(minutes, 1_440), div(rem(minutes, 1_440), 60), rem(minutes, 60)} do
      {0, 0, m} -> "#{m}m"
      {0, h, m} -> "#{h}h #{m}m"
      {d, h, _m} -> "#{d}d #{h}h"
    end
  end

  def mention(id) when is_integer(id) and id > 0, do: "<@#{id}>"
  def mention(_id), do: nil

  def relative(unix_seconds), do: "<t:#{unix_seconds}:R>"

  def truncate(nil, _max), do: ""

  def truncate(text, max) do
    if String.length(text) <= max, do: text, else: String.slice(text, 0, max - 1) <> "…"
  end

  def escape(text), do: String.replace(text, ~r/([\\`*_~|\[\]])/, "\\\\\\1")
end
