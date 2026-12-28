{
  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.05";
    cangjie-nix = {
      url = "github:ide4cj/cangjie-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs =
    inputs@{
      self,
      flake-parts,
      ...
    }:
    flake-parts.lib.mkFlake { inputs = inputs; } {
      systems = [
        "x86_64-linux"
        "aarch64-linux"
        "aarch64-darwin"
        "x86_64-darwin"
      ];
      perSystem =
        {
          config,
          self',
          inputs',
          pkgs,
          system,
          ...
        }:
        let
          cangjie = inputs'.cangjie-nix.packages.default.override {
            inherit (pkgs) stdenv;
            stdx = null;
          };
        in
        {
          devShells.default = pkgs.mkShell {
            buildInputs = with pkgs; [
              self'.packages.viperserver
              jdk11_headless
              jq
              nlohmann_json
              z3
            ] ++ lib.optional stdenv.isLinux cangjie;
            CANGJIE_HOME = pkgs.lib.optionalString pkgs.stdenv.isLinux "${cangjie}";
            VIPER_JAR = "${self'.packages.viperserver}/lib/viperserver.jar";
          };

          packages = {
            viperserver = pkgs.stdenvNoCC.mkDerivation rec {
              pname = "viperserver";
              version = "26.08";

              src = builtins.fetchurl {
                url = "https://github.com/viperproject/viperserver/releases/download/v.${version}-release/viperserver.jar";
                sha256 = "sha256-bRHStz7+l7lwJgUPE9lmxexZnPcNQwIjRjguBlpJz3w=";
              };
              dontUnpack = true;

              nativeBuildInputs = [ pkgs.makeWrapper ];

              installPhase = ''
                mkdir -p $out/bin $out/lib
                install -Dm644 $src $out/lib/viperserver.jar

                makeWrapper ${pkgs.jdk11_headless}/bin/java $out/bin/viperserver \
                  --add-flags "-jar $out/lib/viperserver.jar" \
                  --prefix PATH ":" "${pkgs.jdk11_headless}/bin" \
                  --prefix PATH ":" "${pkgs.z3}/bin" \
                  --prefix PATH ":" "${pkgs.boogie}/bin"
              '';
            };
          };

          # packages = {
          #   viperserver = sbt.lib.mkSbtDerivation rec {
          #     inherit pkgs;
          #     overrides = {
          #       sbt = pkgs.sbt.override { jre = pkgs.jdk11_headless; };
          #     };
          #     pname = "viperserver";
          #     version = "26.08-release";
          #     src = pkgs.fetchgit {
          #       url = "https://github.com/viperproject/viperserver.git";
          #       rev = "v.${version}";
          #       fetchSubmodules = true;
          #       hash = "sha256-EK9wX+58aEDbjdXfup0HtK6tehZCeqKfihrAe8eyIFY=";
          #     };
          #     depsSha256 = "sha256-hLOIfX9kHM1PQsmOwmfftJE/nq7q0l6++T48nSMSCk4=";
          #     buildInputs = with pkgs; [
          #       z3
          #       boogie
          #       git
          #     ];
          #     depsWarmupCommand = "sbt update";
          #     buildPhase = "sbt assembly";
          #     installPhase = ''
          #       mkdir -p $out/server
          #       mkdir -p $out/boogie/Binaries/
          #       cp target/scala-2.13/viperserver.jar $out/server/viperserver.jar
          #       cp -r ${pkgs.z3} $out/z3
          #       cp ${pkgs.boogie}/bin/boogie $out/boogie/Binaries/Boogie
          #     '';
          #     Z3_EXE = "${pkgs.z3}/bin/z3";
          #     BOOGIE_EXE = "${pkgs.boogie}/bin/boogie";
          #   };
          # };
        };
      flake = { };
    };
}
