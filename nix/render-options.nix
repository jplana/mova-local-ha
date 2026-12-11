# render-options <settings.json> <out> [credential name...]
# options.json = settings + each named systemd credential ($CREDENTIALS_DIRECTORY/<name>) as a string,
# minus one trailing newline. A missing, empty or newline-only credential fails before anything is written.
{ writeShellApplication, jq, coreutils }:

writeShellApplication {
  name = "render-options";
  runtimeInputs = [ jq coreutils ];
  text = ''
    settings=$1 out=$2
    shift 2
    args=()
    for name in "$@"; do
      file="''${CREDENTIALS_DIRECTORY:?no credentials directory}/$name"
      # empty, or only a newline (agenix files made with `echo ""`): refuse, never an empty password
      if [ ! -s "$file" ] || [ -z "$(cat "$file")" ]; then
        echo "render-options: credential $name is missing or empty" >&2
        exit 1
      fi
      args+=(--rawfile "$name" "$file")
    done
    filter=.
    for name in "$@"; do
      filter="$filter | .[\"$name\"] = (\$$name | rtrimstr(\"\\n\"))"
    done
    umask 077
    tmp=$(mktemp "$out.XXXXXX")
    trap 'rm -f "$tmp"' EXIT
    jq "''${args[@]}" "$filter" "$settings" > "$tmp"
    mv "$tmp" "$out"
    trap - EXIT
  '';
}
