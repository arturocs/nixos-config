{
  config,
  pkgs,
  pkgs-unstable,
  ...
}: {
  imports = [
    ./storage.nix
    ./multipath.nix
  ];
  hardware.bluetooth.enable = true;
  hardware.bluetooth.powerOnBoot = false;
  hardware.cpu.amd.updateMicrocode = true;
  networking.networkmanager.wifi.powersave = false;
  boot.loader.systemd-boot.enable = true;
  boot.loader.systemd-boot.configurationLimit = 3;
  boot.loader.efi.canTouchEfiVariables = true;
  boot.tmp.useTmpfs = true;
  boot.tmp.tmpfsSize = "75%";
  networking.hostName = "desktop"; # Define your hostname.

  # networking.bonds.bond0 = {
  #   interfaces = ["enp11s0" "wlp12s0"];
  #   driverOptions = {
  #     mode = "balance-alb";
  #     miimon = "100";
  #   };
  # };

  # networking.interfaces.bond0.useDHCP = true;
  # networking.interfaces.enp11s0.useDHCP = false;
  # networking.interfaces.wlp12s0.useDHCP = false;

  #networking.networkmanager.wifi.backend = "iwd";
  # WiFi card is a MediaTek MT7922 (mt7921e driver), not Intel, so iwlmvm options have no effect.
  # PCIe ASPM on this card is known to cut throughput roughly in half on Linux.
  boot.extraModprobeConfig = ''
    options mt7921e disable_aspm=1
    # Skip firmware Country Location Control limits; kernel regdb (ES) still applies. May disable 6 GHz.
    options mt7921_common disable_clc=1
  '';
  # Enable OpenGL
  hardware.graphics.enable = true;
  hardware.nvidia-container-toolkit.enable = true;
  nixpkgs.config.nvidia.acceptLicense = true;
  # Load nvidia driver for Xorg and Wayland
  services.xserver.videoDrivers = ["nvidia"];
  environment.systemPackages = [
    pkgs.nvtopPackages.nvidia
  ];

  services.sunshine = {
    enable = false;
    autoStart = true;
    capSysAdmin = true; # only needed for Wayland -- omit this when using with Xorg
    openFirewall = true;
    package = pkgs.sunshine.override {
      cudaSupport = true;
      cudaPackages = pkgs.cudaPackages;
    };
  };

  virtualisation.docker.daemon.settings.features.cdi = true;
  virtualisation.virtualbox.host.enableKvm = true;
  virtualisation.virtualbox.host.addNetworkInterface = false;

  hardware.nvidia = {
    # Modesetting is required.
    modesetting.enable = true;

    # Nvidia power management. Experimental, and can cause sleep/suspend to fail.
    # Enable this if you have graphical corruption issues or application crashes after waking
    # up from sleep. This fixes it by saving the entire VRAM memory to /tmp/ instead
    # of just the bare essentials.
    powerManagement.enable = false;

    # Fine-grained power management. Turns off GPU when not in use.
    # Experimental and only works on modern Nvidia GPUs (Turing or newer).
    powerManagement.finegrained = false;

    # Use the NVidia open source kernel module (not to be confused with the
    # independent third-party "nouveau" open source driver).
    # Support is limited to the Turing and later architectures. Full list of
    # supported GPUs is at:
    # https://github.com/NVIDIA/open-gpu-kernel-modules#compatible-gpus
    # Only available from driver 515.43.04+
    # Currently alpha-quality/buggy, so false is currently the recommended setting.
    open = false;

    # Enable the Nvidia settings menu,
    # accessible via `nvidia-settings`.
    nvidiaSettings = true;

    # Optionally, you may need to select the appropriate driver version for your specific GPU.
    #package = pkgs.linuxKernel.packages.linux_6_18.nvidia_x11;
    package = pkgs.linuxPackages_latest.nvidia_x11;
    #package = pkgs-unstable.linuxPackages_latest.nvidia_x11;
    # package = config.boot.kernelPackages.nvidiaPackages.mkDriver {
    #   version = "595.112.07";
    #   sha256_64bit = "sha256-Gjjs1Tii2mIypzMBhAY69Z6fyUbJCMylVb0HkJhIufA=";
    #   sha256_aarch64 = "sha256-7qQuOKX9xS/wpKa+bEOqsS2euJjJu182vl+6UU6bxR0=";
    #   openSha256 = "sha256-nQnXGCcvo4i7eGaVft3Xc9dRUPPH0v9Zi87cfI4i/Ys=";
    #   settingsSha256 = "sha256-2bWSou/9J3EojhSRXBol/+yGGu2XZ6EuCptb5qXHM14=";
    #   persistencedSha256 = "sha256-cGMEUXN7WPu822zZDLTSu6Owj8VXG4PNmhe9oKqMMKI=";
    # };
  };
}
