# collect all my "core" cli tools, describe then
# install them on all hosts from here
{ pkgs, pkgs-unstable, ... }: with pkgs;
let
  linuxOnlyPackages = [
    lsof # list open files
    hdparm # query hard drive info
    pciutils # provides lspci
    parted # partition disks
    progress # show progress of running processes
    powertop
    git # mac+hm doesn't like having this twice?? idk it's fine on linux
    curl # use macos' built in
    ltunify # manage logitech unifying receiver dongle (linux only)
    httm # TUI for zfs snapshots
  ];

  # macOS ships BSD userland, which lacks timeout, nproc, tac, shuf,
  # numfmt, shred and GNU flags like `date -d` / `stat -c`.
  # This shadows the BSD tools with GNU versions on purpose.
  darwinOnlyPackages = [
    coreutils
    gnused
  ];

  platformSpecificPackages =
    lib.optionals stdenv.hostPlatform.isLinux linuxOnlyPackages
    ++ lib.optionals (!stdenv.hostPlatform.isLinux) darwinOnlyPackages;
in
platformSpecificPackages ++ [
  # shells
  bashInteractive
  fish
  nushell

  # working with json
  jq # query json
  yq-go # jq for yaml
  jid # incrementally narrow json
  jiq # jid with jq syntax
  jc # parse common cli outputs to json
  gron # expands out json to make it greppable
  fx # interactive json viewer

  # search
  fd
  fzf
  ripgrep

  # unix-y "extensions"
  pv # progress of pipes?
  duf # a "better" df
  dust # a "better" du
  tree # view directory and sub-dirs as tree
  entr # watch files and re-run a command
  pwgen
  nmap
  wget
  tmux
  screen

  tldr # sometimes better docs

  # tools?
  just
  atool # uncompress or compress common formats with a common interface
  unzip
  pigz
  usql # decent universal db cli

  # dashboards
  htop
  btop

  # measuring
  hyperfine
  tokei
  stress
  ast-grep

  # nix stuff
  nix-tree # show dependencies and sizes of installed nixpkgs

  # agent/llm toolbelt additions
  duckdb
  uv # fast python runner + package manager (pip/venv replacement)
  imagemagick # image conversion/inspection; ffmpeg covers video
  exiftool # read media metadata
  difftastic # syntax-aware diffs, `git difft` (delta is also installed)
  pkgs-unstable.worktrunk

  # document conversion
  # pandoc pipes to/from many text formats, but cannot READ pdf itself:
  # pdftotext (from poppler-utils) is the standard pre-processor for that
  htmlq
  pandoc
  # pdf -> text, the "general pdf reader" for the toolbelt
  # picked over: mupdf (less layout-aware text output), ghostscript (heavy,
  # clunky), qpdf/pdfcpu/pdftk (structure manipulation, not extraction),
  # pdfplumber/pypdf (best tables but needs a python env), ocrmypdf/tesseract
  # (ocr, only needed for scanned pdfs), docling/marker (llm-era, heavy deps)
  # @see: https://pandoc.org/MANUAL.html#option--pdf-engine
  poppler-utils # pdftotext (-layout keeps columns), pdfinfo, pdftoppm, pdfimages
]
