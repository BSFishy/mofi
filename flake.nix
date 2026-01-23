{
  description = "mofi - rofi for macOS";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixpkgs-unstable";
  };

  outputs =
    { self, nixpkgs }:
    let
      supportedSystems = [
        "aarch64-darwin"
        "x86_64-darwin"
      ];
      forAllSystems = nixpkgs.lib.genAttrs supportedSystems;
      nixpkgsFor = forAllSystems (system: import nixpkgs { inherit system; });
    in
    {
      packages = forAllSystems (
        system:
        let
          pkgs = nixpkgsFor.${system};
        in
        {
          default = pkgs.swiftPackages.stdenv.mkDerivation {
            pname = "mofi";
            version = "0.1.0";

            src = ./.;

            nativeBuildInputs = with pkgs; [
              swiftPackages.swift
              swiftpm
              darwin.sigtool
            ];

            buildPhase = ''
              export HOME=$TMPDIR
              swift build -c release
            '';

            installPhase = ''
              mkdir -p $out/Applications/mofi.app/Contents/MacOS
              mkdir -p $out/Applications/mofi.app/Contents/Resources
              cp .build/release/mofi $out/Applications/mofi.app/Contents/MacOS/mofi
              cp Info.plist $out/Applications/mofi.app/Contents/Info.plist

              # Also install binary to bin for CLI access
              mkdir -p $out/bin
              ln -s $out/Applications/mofi.app/Contents/MacOS/mofi $out/bin/mofi
            '';

            meta = with pkgs.lib; {
              description = "rofi-like application launcher for macOS";
              homepage = "https://github.com/BSFishy/mofi";
              license = licenses.mit;
              platforms = platforms.darwin;
              mainProgram = "mofi";
            };
          };
        }
      );

      devShells = forAllSystems (
        system:
        let
          pkgs = nixpkgsFor.${system};
        in
        {
          default = pkgs.mkShell.override { inherit (pkgs.swiftPackages) stdenv; } {
            nativeBuildInputs = with pkgs; [
              swiftPackages.swift
              swiftpm
              swiftformat
              darwin.sigtool
            ];
          };
        }
      );
    };
}
