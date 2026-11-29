defmodule ExPoser.Client.Handshake do
  @moduledoc false
  # Opens a connection to the add-on and exchanges the hello frames. The host,
  # port and token come from the options or the session file. `ExPoser.Client`
  # runs this in a task, so a hanging connect doesn't block requests.

  alias ExPoser.{Codec, Error, Session}

  @version Mix.Project.config()[:version]

  @spec handshake(keyword(), module()) :: {:ok, term(), map()} | {:error, term()}
  def handshake(opts, transport) do
    with {:ok, target} <- target(opts),
         {:ok, conn} <- transport.connect(target.host, target.port, opts[:connect_timeout]) do
      hello = {:hello, %{token: target.token, protocol: 1, client: "ex_poser #{@version}"}}

      with :ok <- transport.send_frame(conn, Codec.encode(hello)),
           {:ok, bin} <- transport.recv_frame(conn, opts[:connect_timeout]),
           {:ok, info} <- hello_reply(Codec.decode(bin)) do
        {:ok, conn, info}
      else
        error ->
          transport.close(conn)
          error
      end
    end
  end

  defp hello_reply({:ok, {:r, 0, %{protocol: 1} = info}}), do: {:ok, info}

  defp hello_reply({:ok, {:e, 0, reason}}),
    do: {:error, Error.from_wire(reason)}

  defp hello_reply(_), do: {:error, %Error{kind: :handshake_failed}}

  defp target(opts) do
    session = Session.read(opts[:session] || Session.default_path())
    target(session, opts[:host], opts[:port], opts[:token])
  end

  defp target({:ok, s}, host, port, token) do
    {:ok,
     %{
       host: host || Session.pick_host(s.hosts),
       port: port || s.port,
       token: token || s.token
     }}
  end

  defp target(_error, host, port, token)
       when is_binary(host) and is_integer(port) and is_binary(token),
       do: {:ok, %{host: host, port: port, token: token}}

  defp target(error, _host, _port, _token), do: error
end
