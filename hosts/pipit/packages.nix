# What the agents have to work with, besides modules.cli-utils. Anything else
# they can get for themselves with `nix shell`, npm or uv.
{ pkgs, pkgs-unstable, ... }:
{
  environment.systemPackages = with pkgs; [
    # Building and running code. npm also installs Roam's plugins.
    bun
    cmake
    gcc
    gh
    git
    git-lfs
    gnumake
    nodejs
    pkg-config
    pnpm
    python3
    shellcheck
    shfmt
    sqlite
    uv

    # Files and media
    chromium
    ffmpeg
    file
    p7zip
    tesseract # text from images
    typst # typeset PDFs
    pkgs-unstable.yt-dlp # old versions stop working as sites change
    zip

    # Shell scripts and debugging
    bc
    dnsutils
    jq
    openssl
    psmisc # killall, fuser, pstree
    ripgrep
    socat
    unixtools.xxd
  ];

  # Otherwise there are almost none, and web pages and PDFs show boxes
  fonts.packages = with pkgs; [
    liberation_ttf
    noto-fonts
    noto-fonts-cjk-sans
    noto-fonts-color-emoji
  ];

  # Programs the agents download (npm, uv) expect a normal Linux
  programs.nix-ld = {
    enable = true;
    # For the Chromium that `npx playwright install` downloads. Every Playwright
    # version wants its own build of it, so that's left to each project, and
    # only the libraries it needs come from here.
    libraries = with pkgs; [
      alsa-lib
      at-spi2-core
      cairo
      cups
      dbus
      expat
      glib
      libdrm
      libgbm
      libx11
      libxcb
      libxcomposite
      libxdamage
      libxext
      libxfixes
      libxkbcommon
      libxrandr
      nspr
      nss
      pango
      udev
    ];
  };
}
