defmodule AshAtproto.MixProject do
  use Mix.Project

  @version "0.1.0"

  def project do
    [
      app: :ash_atproto,
      version: @version,
      elixir: "~> 1.15",
      elixirc_paths: elixirc_paths(Mix.env()),
      start_permanent: Mix.env() == :prod,
      deps: deps(),
      description: "Ash extension implementing the AT Protocol (atproto) specification",
      package: package(),
      docs: docs(),
      aliases: aliases()
    ]
  end

  def application do
    [extra_applications: [:logger]]
  end

  defp elixirc_paths(:test), do: ["lib", "test/support"]
  defp elixirc_paths(_), do: ["lib"]

  defp deps do
    [
      {:ash, "~> 3.0"},
      {:jason, "~> 1.4"},
      {:plug, "~> 1.14", optional: true},
      # Jetstream WebSocket client — required for AshAtproto.Jetstream.Client
      {:websockex, "~> 0.4", optional: true},
      # Dev / proof script / example app
      {:bandit, "~> 1.5", only: :dev, optional: true},
      {:req, "~> 0.5", optional: true},
      {:benchee, "~> 1.3", only: :dev, optional: true},
      {:ash_sqlite, "~> 0.2", only: :dev, optional: true},
      {:ex_doc, "~> 0.34", only: :dev, runtime: false}
    ]
  end

  defp package do
    [
      name: "ash_atproto",
      licenses: ["MIT"],
      links: %{}
    ]
  end

  defp docs do
    [
      main: "AshAtproto",
      source_ref: "v#{@version}"
    ]
  end

  defp aliases do
    [test: "test --no-start"]
  end
end
