{
  config,
  inputs,
  pkgs,
  pkgs-unstable,
  ...
}: let
  virtualboxKernel74Patch = pkgs-unstable.fetchurl {
    name = "virtualbox-pr-956.patch";
    url = "https://github.com/VirtualBox/virtualbox/commit/b5e5161d2af3617ba74cc9376da99aada1323389.patch";
    hash = "sha256-4C+gmXl9WPpbY+9VbvPgCSpFt2yCmtRPj5OTdMQCP84=";
  };
  virtualboxGuestAdditions =
    pkgs-unstable.callPackage (
      inputs.nixpkgs-unstable
      + "/pkgs/by-name/vi/virtualbox/guest-additions"
    ) {
      kernel = config.boot.kernelPackages.kernel;
      kernelModuleMakeFlags = config.boot.kernelPackages.kernelModuleMakeFlags;
      callPackage = path: args:
        (pkgs-unstable.callPackage path args).overrideAttrs (old: {
          postPatch =
            (old.postPatch or "")
            + ''
              if grep -q 'RTLNX_VER_MIN(7,3,0)' src/VBox/Additions/linux/sharedfolders/dirops.c; then
                patch -p1 < ${virtualboxKernel74Patch}
              fi
            '';
        });
    };
in {
  # Bootloader.
  boot.loader.grub.enable = true;
  boot.loader.grub.device = "/dev/sda";
  boot.loader.grub.useOSProber = true;
  networking.hostName = "nixosvm"; # Define your hostname.
  virtualisation.virtualbox.guest = {
    enable = true;
    package = virtualboxGuestAdditions;
  };
  environment.systemPackages = [
    pkgs.bcachefs-tools
  ];
  system.activationScripts.createSymlinks.text = ''
    #!/bin/sh
    ln -sf /nix/flatpak /var/lib/flatpak
    ln -sf /nix/nix_cache /home/arturo/.cache/nix
  '';
}
