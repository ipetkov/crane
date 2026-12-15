{
  description = "Example E2E testing";
  inputs = {
    nixpkgs.url = "https://channels.nixos.org/nixpkgs-unstable/nixexprs.tar.zst";

    crane.url = "github:ipetkov/crane";

    rust-overlay = {
      url = "github:oxalica/rust-overlay";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };
  outputs =
    {
      nixpkgs,
      crane,
      rust-overlay,
      ...
    }:
    let
      eachSystem =
        systems: f:
        let
          # Merge together the outputs for all systems.
          op =
            attrs: system:
            let
              ret = f system;
              op =
                attrs: key:
                attrs
                // {
                  ${key} = (attrs.${key} or { }) // {
                    ${system} = ret.${key};
                  };
                };
            in
            builtins.foldl' op attrs (builtins.attrNames ret);
        in
        builtins.foldl' op { } systems;

      eachDefaultSystem = eachSystem [
        "aarch64-linux"
        "aarch64-darwin"
        "x86_64-linux"
      ];
    in
    eachDefaultSystem (
      system:
      let
        pkgs = import nixpkgs {
          inherit system;
          overlays = [ (import rust-overlay) ];
        };
        inherit (pkgs) lib;

        craneLib = (crane.mkLib pkgs).overrideToolchain (p: p.rust-bin.stable.latest.default);
        src = craneLib.cleanCargoSource ./.;

        workspace = craneLib.buildPackage {
          inherit src;
          doCheck = false;
        };

        # The script inlined for brevity, consider extracting it
        # so that it becomes independent of nix
        runE2ETests =
          pkgs.runCommand "e2e-tests"
            {
              nativeBuildInputs = with pkgs; [
                retry
                curl
                geckodriver
                firefox
                cacert
                postgresql
              ];
            }
            ''

              wait-for-connection() {
                timeout 5s \
                  retry --until=success --delay "1" -- \
                    curl -s "$@"
              }

              initdb postgres-data
              pg_ctl --pgdata=postgres-data --options "-c unix_socket_directories=$PWD" start
              export DATABASE_URL="postgres:///postgres?host=$PWD"
              psql "$DATABASE_URL" <<EOF
                CREATE TABLE users(name TEXT);
              EOF

              ${workspace}/bin/server &
              wait-for-connection --fail localhost:8000

              # Firefox likes to write to $HOME
              HOME="$(mktemp -d)" geckodriver &
              wait-for-connection localhost:4444

              ${workspace}/bin/e2e_tests

              touch $out
            '';
      in
      {
        checks = {
          inherit workspace;
          # Firefox is broken in some platforms (namely "aarch64-apple-darwin"), skip those
        }
        // (lib.optionalAttrs (lib.meta.availableOn system pkgs.firefox) {
          inherit runE2ETests;
        });

        devShells.default = pkgs.mkShell {
          buildInputs =
            with pkgs;
            [
              rustc
              cargo
            ]
            ++ (lib.optionals (!pkgs.stdenv.hostPlatform.isDarwin) [
              geckodriver
              firefox
            ]);
        };
      }
    );
}
