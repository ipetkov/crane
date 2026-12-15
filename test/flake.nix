{
  nixConfig = {
    extra-substituters = [ "https://crane.cachix.org" ];
    extra-trusted-public-keys = [ "crane.cachix.org-1:8Scfpmn9w+hGdXH/Q9tTLiYAE/2dnJYRJP7kl80GuRk=" ];
  };

  inputs = {
    nixpkgs.url = "https://channels.nixos.org/nixpkgs-unstable/nixexprs.tar.zst";
    nixpkgs-latest-release.url = "https://channels.nixos.org/nixos-26.05/nixexprs.tar.zst";

    advisory-db = {
      url = "github:rustsec/advisory-db";
      flake = false;
    };

    crane.url = "github:ipetkov/crane";

    fenix = {
      url = "github:nix-community/fenix";
      inputs = {
        nixpkgs.follows = "nixpkgs";
        rust-analyzer-src.follows = "";
      };
    };

    flake-compat = {
      url = "github:edolstra/flake-compat";
      flake = false;
    };

    rust-overlay = {
      url = "github:oxalica/rust-overlay";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs =
    inputs@{ ... }:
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
        mkLib =
          pkgs:
          import ../default.nix {
            inherit pkgs;
          };
        nixpkgs = inputs.nixpkgs;
        pkgs = import nixpkgs {
          inherit system;
        };

        pkgsChecks = import nixpkgs {
          inherit system;
          overlays = [
            (import inputs.rust-overlay)
          ];
        };
        fenix = import inputs.fenix {
          inherit system;
        };
      in
      {
        checks = pkgsChecks.callPackages ../checks {
          pkgs = pkgsChecks;
          myLib = mkLib pkgsChecks;
          myLibCross = mkLib (
            import nixpkgs {
              localSystem = system;
              crossSystem = "wasm32-unknown-none";
            }
          );
          myLibFenix = (mkLib pkgs).overrideToolchain (
            fenix.latest.withComponents [
              "cargo"
              "rust-src"
              "rustc"
            ]
          );
          myLibWindows = mkLib (
            import nixpkgs {
              localSystem = system;
              crossSystem = {
                config = "x86_64-w64-mingw32";
                libc = "msvcrt";
              };
            }
          );
        };
      }
    );
}
