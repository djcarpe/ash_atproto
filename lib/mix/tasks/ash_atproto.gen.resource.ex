defmodule Mix.Tasks.AshAtproto.Gen.Resource do
  use Mix.Task

  @shortdoc "Generate an Ash resource stub for an AT Protocol record type"

  @moduledoc """
  Generates an Ash resource module pre-configured with the `AshAtproto.Resource`
  extension for a given NSID.

  ## Usage

      mix ash_atproto.gen.resource app.bsky.feed.post MyApp.Social --module MyApp.Post

  ## Arguments

  - `nsid`   — the AT Protocol NSID (e.g. `app.bsky.feed.post`)
  - `domain` — the Ash domain module name (e.g. `MyApp.Social`)

  ## Options

  - `--module` / `-m`  — override the generated module name (default: derived from NSID)
  - `--key-type` / `-k` — `:tid`, `:literal`, `:any`, `:none` (default: `:tid`)
  - `--dir` / `-d`     — output directory (default: `lib/`)
  """

  @switches [module: :string, key_type: :string, dir: :string]
  @aliases [m: :module, k: :key_type, d: :dir]

  def run(args) do
    {opts, positional, _} = OptionParser.parse(args, switches: @switches, aliases: @aliases)

    case positional do
      [nsid, domain | _] ->
        generate(nsid, domain, opts)

      [nsid] ->
        Mix.shell().error("Missing domain argument. Usage: mix ash_atproto.gen.resource #{nsid} MyApp.Social")
        exit({:shutdown, 1})

      [] ->
        Mix.shell().info(@moduledoc)
        exit({:shutdown, 1})
    end
  end

  defp generate(nsid, domain_str, opts) do
    key_type = Keyword.get(opts, :key_type, "tid")
    module_name = Keyword.get(opts, :module) || nsid_to_module(nsid)
    dir = Keyword.get(opts, :dir, "lib")
    file_path = Path.join(dir, module_to_path(module_name))

    content = render(nsid, domain_str, module_name, key_type)

    if File.exists?(file_path) do
      Mix.shell().error("File already exists: #{file_path}")
      exit({:shutdown, 1})
    end

    File.mkdir_p!(Path.dirname(file_path))
    File.write!(file_path, content)
    Mix.shell().info("Generated #{file_path}")
  end

  defp render(nsid, domain, module_name, key_type) do
    properties = example_properties_for(nsid)

    """
    defmodule #{module_name} do
      use Ash.Resource,
        domain: #{domain},
        data_layer: Ash.DataLayer.Simple,
        extensions: [AshAtproto.Resource]

      atproto do
        nsid "#{nsid}"
        key_type :#{key_type}
        description "#{nsid} record"
    #{properties}
      end

      attributes do
        # Add non-atproto attributes here, e.g.:
        # attribute :indexed_at, :utc_datetime_usec, default: &DateTime.utc_now/0
      end
    end
    """
  end

  # Generate stub properties based on common NSID patterns
  defp example_properties_for(nsid) do
    base_props = """
        property :created_at do
          type :string
          format :datetime
          required true
          json_name "createdAt"
        end
    """

    text_prop = """
        property :text do
          type :string
          required true
          max_length 3000
        end
    """

    subject_prop = """
        property :subject do
          type :ref
          ref "com.atproto.repo.strongRef"
          required true
        end
    """

    cond do
      String.ends_with?(nsid, ".post") -> text_prop <> base_props
      String.ends_with?(nsid, ".like") -> subject_prop <> base_props
      String.ends_with?(nsid, ".repost") -> subject_prop <> base_props
      String.ends_with?(nsid, ".follow") -> subject_prop <> base_props
      true -> base_props
    end
  end

  defp nsid_to_module(nsid) do
    nsid
    |> String.split(".")
    |> Enum.map(&String.capitalize/1)
    |> Enum.join(".")
  end

  defp module_to_path(module_name) do
    module_name
    |> String.replace(~r/([A-Z])/, "_\\1")
    |> String.trim_leading("_")
    |> String.downcase()
    |> String.replace(".", "/")
    |> Kernel.<>(".ex")
  end
end
