defmodule Bolt.GrpcTarget do
  @moduledoc "Turns `host:port` into a gRPC target: `ipv4:`, `ipv6:` or `dns:///`."

  def of(address) do
    case parse_host(address) do
      {:ok, {_, _, _, _}} -> "ipv4:" <> address
      {:ok, _ipv6} -> "ipv6:" <> address
      :error -> "dns:///" <> address
    end
  end

  defp parse_host("[" <> rest) do
    [host | _] = String.split(rest, "]", parts: 2)
    parse(host)
  end

  defp parse_host(address) do
    [host | _] = String.split(address, ":", parts: 2)
    parse(host)
  end

  defp parse(host) do
    case :inet.parse_address(String.to_charlist(host)) do
      {:ok, ip} -> {:ok, ip}
      {:error, _} -> :error
    end
  end
end
