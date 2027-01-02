{
  description = "My flake";

  inputs = {
    nixpkgs.url = "git+https://github.com/NixOS/nixpkgs.git?ref=nixos-26.11";
    nixpkgs-unstable.url = "git+https://github.com/NixOS/nixpkgs.git?ref=nixpkgs-unstable";
    home-manager.url = "git+https://github.com/nix-community/home-manager.git?ref=release-26.11";
    home-manager.inputs.nixpkgs.follows = "nixpkgs";
    nur = {
      url = "git+https://github.com/nix-community/NUR.git";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    rust-overlay = {
      url = "git+https://github.com/oxalica/rust-overlay.git";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    plasma-manager = {
      url = "git+https://github.com/nix-community/plasma-manager.git";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.home-manager.follows = "home-manager";
    };
    nix-flatpak.url = "git+https://github.com/gmodena/nix-flatpak.git?ref=refs/tags/latest";
    autofirma-nix = {
      url = "git+https://github.com/nix-community/autofirma-nix.git?ref=main";
      #url = "git+https://github.com/nix-community/autofirma-nix.git?ref=release-25.11";
      #inputs.nixpkgs.follows = "nixpkgs";
    };

    nix-software-center.url = "git+https://github.com/snowfallorg/nix-software-center.git";
    nix-alien.url = "git+https://github.com/thiagokokada/nix-alien.git";
    nix-vscode-extensions.url = "git+https://github.com/nix-community/nix-vscode-extensions.git";
    #nix-cachyos-kernel.url = "git+https://github.com/xddxdd/nix-cachyos-kernel.git";
    llm-agents.url = "github:numtide/llm-agents.nix";
    laminix = {
      url = "github:jackboykin/laminix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs = {
    self,
    nixpkgs,
    nixpkgs-unstable,
    home-manager,
    ...
  } @ inputs: let
    system = "x86_64-linux";
    lib = nixpkgs.lib;
    pkgs-unstable = import nixpkgs-unstable {
      inherit system;
      config = {
        allowUnfree = true;
        allowUnfreePredicate = _: true;
      };
      overlays = [inputs.nix-vscode-extensions.overlays.default];
    };

    mkSystem = name:
      lib.nixosSystem {
        inherit system;
        modules = [./${name}/hardware-configuration.nix ./${name}/configuration.nix ./general_configuration.nix];
        specialArgs = {inherit home-manager pkgs-unstable inputs;};
      };
  in {
    nixosConfigurations = {
      nixosvm = mkSystem "nixosvm";
      desktop = mkSystem "desktop";
    };
  };
}
