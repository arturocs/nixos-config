{
  config,
  pkgs,
  inputs,
  ...
}: {
  environment.systemPackages = with pkgs; [
    # Development tools
    # Workaround: la documentación HTML de Python 3.15.3 no compila (Sphinx no encuentra
    # search_scorer.js). Se quita solo `doc`, que NixOS instala automáticamente.
    # Quitar removeAttrs cuando nixpkgs lo arregle.
    (removeAttrs (python315.override {
      enableOptimizations = true;
      reproducibleBuild = false;
    }) ["doc"])
    (rust-bin.stable.latest.default.override {
      extensions = ["rust-src"];
      targets = ["x86_64-unknown-linux-musl"];
    })
    nodejs_latest
    alejandra
    docker-compose
    nvidia-container-toolkit
    nixpkgs-review
    postman
    uv
    gh
    gcc
    llvmPackages.libcxxClang
    inputs.llm-agents.packages.${pkgs.stdenv.hostPlatform.system}.claude-code

    # Office
    libreoffice-qt
    hunspell
    hunspellDicts.es_ES
    hunspellDicts.en_US
    hyphenDicts.es_ES
    hyphenDicts.en_US
    onlyoffice-desktopeditors
    typora

    # CLI tools
    wget
    htop
    ncdu
    squashfsTools
    lm_sensors
    lshw
    file
    perf
    lz4
    p7zip
    zip
    unrar
    mame-tools
    libjxl
    ntfs3g
    exiftool
    inetutils
    mozjpeg
    ocrmypdf
    distrobox
    inputs.nix-alien.packages.${pkgs.stdenv.hostPlatform.system}.nix-alien
    dwarfs

    # Multimedia
    gimp
    krita
    calibre
    vlc
    blender
    obs-studio

    # Internet
    telegram-desktop
    chromium
    discord
    tor-browser
    teams-for-linux
    freetube
    #transmission_4-qt
    qbittorrent

    # KDE applications
    kdePackages.kate
    kdePackages.kdenlive
    kdePackages.yakuake
    kdePackages.filelight
    kdePackages.kalk
    kdePackages.kfind
    okteta

    # Open source games
    pingus
    supertux

    # Others
    wineWow64Packages.stable
    pcmanfm
    inputs.nix-software-center.packages.${pkgs.stdenv.hostPlatform.system}.nix-software-center
    boxbuddy
    dolphin-emu-primehack
    android-file-transfer
    bubblewrap
  ];
}
