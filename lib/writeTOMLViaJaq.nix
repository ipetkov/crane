{
  pkgsBuildBuild,
}:

let
  inherit (pkgsBuildBuild)
    jaq
    runCommand
    ;
in
name: contents:
runCommand name
  {
    contents = builtins.toJSON contents;
    passAsFile = [ "contents" ];
    nativeBuildInputs = [ jaq ];
  }
  ''
    jaq --sort-keys --from json --to toml >"$out" '.' <"$contentsPath"
  ''
