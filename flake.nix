{
  description = "A SILE package for embedding LilyPond music";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    scoretk.url = "github:jperon/scoretk";
  };

  outputs =
    { self, nixpkgs, scoretk }:
    let
      systems = [
        "x86_64-linux"
        "aarch64-linux"
        "x86_64-darwin"
        "aarch64-darwin"
      ];
      forAllSystems = f: nixpkgs.lib.genAttrs systems (system: f nixpkgs.legacyPackages.${system});
      # Environnement Lua partagé par le devShell et les checks : busted pour
      # les specs, moonscript pour `moonc`, penlight et lfs pour
      # spec/helper.moon, luacov pour `make coverage`.
      luaEnv =
        pkgs:
        pkgs.luajit.withPackages (ps: [
          ps.busted
          ps.luacov
          ps.moonscript
          ps.penlight
          ps.luafilesystem
        ]);
    in
    {
      packages = forAllSystems (
        pkgs:
        let
          scoretkPackage = scoretk.packages.${pkgs.stdenv.hostPlatform.system}.default;
          sile-lilypond = pkgs.stdenvNoCC.mkDerivation {
            pname = "sile-lilypond";
            version = "0.1.0";

            src = ./.;

            dontBuild = true;

            installPhase = ''
              runHook preInstall
              mkdir -p $out/share/sile/packages
              cp -r packages/lilypond $out/share/sile/packages/
              runHook postInstall
            '';

            meta = {
              description = "LilyPond package for SILE";
              license = pkgs.lib.licenses.mit;
              platforms = pkgs.lib.platforms.unix;
            };
          };

          # SILE reads SILE_PATH as a ';'-separated list of roots. For each
          # root it tries <root>/?.lua and <root>/?/init.lua (among others),
          # so packages/lilypond/init.lua is found with SILE_PATH=$out/share/sile.
          sile = pkgs.symlinkJoin {
            name = "sile-lilypond-${sile-lilypond.version}";
            paths = [
              pkgs.sile
              sile-lilypond
            ];
            nativeBuildInputs = [ pkgs.makeWrapper ];
            postBuild = ''
              wrapProgram $out/bin/sile \
                --prefix SILE_PATH ';' "$out/share/sile" \
                --prefix PATH : '${pkgs.lilypond}/bin' \
                --prefix PATH : '${scoretkPackage}/bin'
            '';
            meta = sile-lilypond.meta // {
              mainProgram = "sile";
            };
          };
        in
        {
          inherit sile-lilypond;
          default = sile;
        }
      );

      apps = forAllSystems (pkgs: {
        default = {
          type = "app";
          program = "${self.packages.${pkgs.stdenv.hostPlatform.system}.default}/bin/sile";
          meta.description = "Run SILE with the LilyPond package";
        };
      });

      devShells = forAllSystems (pkgs: {
        default = pkgs.mkShell {
          packages = [
            self.packages.${pkgs.stdenv.hostPlatform.system}.default
            pkgs.lilypond
            scoretk.packages.${pkgs.stdenv.hostPlatform.system}.default
            pkgs.poppler-utils
            (luaEnv pkgs)
            pkgs.gnumake
          ];
          shellHook = ''
            # SILE_PATH is ';'-separated: put the working tree first so that
            # edits to packages/lilypond are picked up in the shell.
            export SILE_PATH="$PWD;''${SILE_PATH:-}"
          '';
        };
      });

      checks = forAllSystems (pkgs: {
        default = pkgs.runCommand "sile-lilypond-check" {
          nativeBuildInputs = [
            self.packages.${pkgs.stdenv.hostPlatform.system}.default
            scoretk.packages.${pkgs.stdenv.hostPlatform.system}.default
            pkgs.poppler-utils
          ];
          FONTCONFIG_FILE = pkgs.makeFontsConf {
            fontDirectories = [
              "${pkgs.gentium-plus}/share/fonts"
              "${pkgs.hack-font}/share/fonts"
              "${pkgs.lilypond}/share/lilypond/${pkgs.lilypond.version}/fonts"
            ];
          };
        } ''
          cp -r ${./.} src
          chmod -R u+w src
          cd src
          export HOME=$TMPDIR
          sile examples/demo.sil
          test -s examples/demo.pdf
          pdfinfo examples/demo.pdf
          touch $out
        '';

        tests = pkgs.runCommand "sile-lilypond-tests" {
          nativeBuildInputs = [ (luaEnv pkgs) ];
        } ''
          cp -r ${./.} src
          chmod -R u+w src
          cd src
          export HOME=$TMPDIR
          busted
          touch $out
        '';

        generated = pkgs.runCommand "sile-lilypond-generated" {
          nativeBuildInputs = [ (luaEnv pkgs) ];
        } ''
          cp -r ${./.} src
          chmod -R u+w src
          cd src
          cp packages/lilypond/init.lua "$TMPDIR/init.lua.orig"
          moonc packages/lilypond/init.moon
          cmp packages/lilypond/init.lua "$TMPDIR/init.lua.orig"
          touch $out
        '';
      });
    };
}
