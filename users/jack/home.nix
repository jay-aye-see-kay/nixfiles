{ pkgs, pkgs-unstable, config, lib, ... }:
let
  # Shared source of truth for short git aliases (also drives fish g* abbrs in
  # fish.nix). Entries using $() command substitution need a shell, so they're
  # prefixed with `!git`. "-" is dropped as it isn't a valid git alias name.
  gitShortAliases = import ./git-aliases.nix;
  toGitAlias = v: if lib.hasInfix "$(" v then "!git ${v}" else v;
  generatedGitAliases =
    lib.mapAttrs (_: toGitAlias)
      (lib.filterAttrs (n: _: n != "-") gitShortAliases);
  darwinOnlyPackages = [
    pkgs.docker-client
    pkgs.docker-compose
    pkgs.docker-credential-helpers
    pkgs.granted
    pkgs-unstable.mise
    pkgs.jira-cli-go
    pkgs.google-cloud-sdk
  ];
  linuxOnlyPackages = [
    pkgs.awscli2
    pkgs.arandr
    pkgs.gparted
    pkgs.easyeffects
    pkgs.imv
    pkgs.mpv
    pkgs.pdfarranger
    pkgs.prusa-slicer
    pkgs.syncthing
    pkgs.calibre
    pkgs-unstable.opencode
    pkgs-unstable.devbox

    pkgs.clang # comes with xcode, things expect to use that version
  ];
in
{
  imports = [
    ./fish.nix
  ];

  # faster rebuilds, hides a warning
  manual.manpages.enable = false;
  programs.man.enable = false;

  home.sessionVariables = {
    # Shared with Pi. Run scripts/setup-docker.sh from a regular terminal.
    DOCKER_HOST = lib.mkIf pkgs.stdenv.hostPlatform.isDarwin
      "unix://${config.home.homeDirectory}/.lima/docker/sock/docker.sock";
    RIPGREP_CONFIG_PATH = "$HOME/.config/ripgreprc";
    DIRENV_LOG_FORMAT = "";
    NPM_CONFIG_PREFIX = "${config.home.homeDirectory}/.npm-global"; # so `npm -g` works
  };

  home.sessionPath = [
    "${config.home.homeDirectory}/.npm-global/bin"
  ];

  xdg.configFile."ripgreprc".text = ''
    --hidden
    --ignore
  '';

  xdg.configFile."nvim".source = config.lib.file.mkOutOfStoreSymlink
    "${config.home.homeDirectory}/nixfiles/dots/nvim";

  xdg.configFile."karabiner/karabiner.json" = {
    enable = pkgs.stdenv.hostPlatform.isDarwin;
    source = config.lib.file.mkOutOfStoreSymlink
      "${config.home.homeDirectory}/nixfiles/dots/karabiner.json";
  };

  xdg.configFile."aerospace" = {
    enable = pkgs.stdenv.hostPlatform.isDarwin;
    source = config.lib.file.mkOutOfStoreSymlink
      "${config.home.homeDirectory}/nixfiles/dots/aerospace";
  };

  xdg.configFile."hunk" = {
    enable = pkgs.stdenv.hostPlatform.isDarwin;
    source = config.lib.file.mkOutOfStoreSymlink
      "${config.home.homeDirectory}/nixfiles/dots/hunk";
  };

  # Out-of-store so `wt config` edits land back in the repo
  xdg.configFile."worktrunk".source = config.lib.file.mkOutOfStoreSymlink
    "${config.home.homeDirectory}/nixfiles/dots/worktrunk";

  programs.gh = {
    enable = true;
    package = pkgs.gh;
    extensions = with pkgs; [
      gh-stack
      gh-dash
    ];
    settings = {
      git_protocol = "https";
      aliases.co = "pr checkout";
    };
  };

  home.packages = with pkgs;
    [
      manix
      trash-cli
      gnupg

      ffmpeg

      hunk

      (writeShellScriptBin
        "git-guess-default-branch"
        (builtins.readFile ../../scripts/guess-default-branch.sh))
    ]
    ++ (if pkgs.stdenv.hostPlatform.isLinux then linuxOnlyPackages else darwinOnlyPackages);

  # Development tools (LSPs, formatters, runtimes, etc) are in ../features/devtools.nix
  # Enable per-host in flake.nix by setting features.devtools.enable = true;

  programs = {
    home-manager.enable = true;

    direnv.enable = true;
    direnv.nix-direnv.enable = true;

    zoxide.enable = true;
    zoxide.enableFishIntegration = true;

    fzf.enable = true;
    fzf.enableFishIntegration = false;

    starship.enable = true;
    starship.enableFishIntegration = true;
    starship.settings = {
      gcloud.disabled = true;
      docker_context.disabled = true;
      nix_shell = {
        format = "[$symbol]($style)";
        symbol = "❄️ ";
        impure_msg = "";
        pure_msg = "";
        unknown_msg = "";
      };
      aws.region_aliases = { "us-west-2" = "usw2"; };
      aws.profile_aliases = {
        "cultureamp-development/Administrator2H" = "dev:admin";
        "cultureamp-development/ReadOnly" = "dev:ro";
        "cultureamp-meta/ReadOnly" = "meta:ro";
        "cultureamp-sandbox/Administrator4H" = "sandbox:admin";
        "cultureamp-sandbox/BedrockDevTools" = "sandbox:bedrock";
      };
    };

    ghostty = {
      enable = true;
      settings = {
        theme = "GitHub Light Default";
        font-size = 14;
        font-feature = "-calt"; # disable programming ligatures
        quit-after-last-window-closed = true;
        shell-integration-features = "ssh-env";
      };
    } // (if pkgs.stdenv.hostPlatform.isDarwin then {
      package = null; # use official .app on macOS
    } else {
      systemd.enable = true; # use service to make it faster on linux
    });

    git = {
      enable = true;
      package = pkgs.gitFull;
      settings = {
        user.name = "Jack Rose";
        user.email = "user@jackrose.co.nz";
        pull.rebase = false;
        push.default = "current";
        init.defaultBranch = "main";
        github.user = "jay-aye-see-kay";
        url."ssh://git@github.com/".insteadOf = "https://github.com/";
        # Short aliases come from git-aliases.nix (shared with fish g* abbrs).
        # Below are git-only aliases that introduce a new concept.
        alias = generatedGitAliases // {
          gdb = "guess-default-branch";
          unstage = "reset HEAD --";
          uncommit = "reset --soft HEAD~1";
          recommit = "commit --amend --no-edit";
          cp = "cherry-pick"; # can't use gcp
          brt =
            "!git for-each-ref refs/heads --color=always --sort -committerdate --format='%(HEAD)%(color:reset) %(color:yellow)%(refname:short)%(color:reset) %(contents:subject) %(color:green)(%(committerdate:relative))%(color:blue) <%(authorname)>'";
          changeset-recommit-branch = "git fetch && git checkout changeset-release/master && git reset --hard origin/changeset-release/master && git commit --amend --no-edit && git push --force-with-lease";
        };
      };
      ignores = [
        ".vim"
        "*.swp"
        "*.swo"
        "*.swn"
        "tags"
        ".node-version"
        ".python-version"
        ".npmrc"
      ];
    };

    delta = {
      enable = true;
      enableGitIntegration = true;
    };
  };

  # Standalone home-manager on the Macs has no system nix.gc, so old
  # generations and their store paths pile up. tui's home-manager runs inside
  # NixOS and has no generations of its own.
  services.home-manager.autoExpire = lib.mkIf pkgs.stdenv.hostPlatform.isDarwin {
    enable = true;
    frequency = "weekly";
    timestamp = "-30 days";
    store.cleanup = true;
    store.options = "--delete-older-than 30d";
  };
}
