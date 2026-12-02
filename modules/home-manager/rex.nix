{ config, lib, pkgs, ... }:
let
  cfg = config.modules.rex;
  domain = "com.superlogical.rex";
in
{
  options.modules.rex = {
    enable = lib.mkEnableOption "Rex terminal multiplexer config and app settings";
  };

  config = lib.mkIf cfg.enable {
    # Lua config: keybindings and actions. Rex has no Lua API for app settings,
    # so those are managed via user defaults below.
    #
    # The server reads init.lua, so sessions on weka use weka's copy
    # (hosts/weka/apps/rex.nix). These bindings don't work there yet:
    # - ctrl+h/j/k/l moves between Rex panes, but weka's nvim has no
    #   smart-splits, so focus doesn't come back out of nvim
    # - ctrl+shift+n notes: there's no ~/obsidian/notes on weka
    # - cmd+o open session: weka has no zoxide
    xdg.configFile."rex/init.lua".source = config.lib.file.mkOutOfStoreSymlink
      "${config.home.homeDirectory}/nixfiles/dots/rex/init.lua";

    # Rex app settings (Settings… window). `defaults import` merges, so
    # per-machine state in the same plist (window frames, session ids, update
    # checks, etc.) is left alone. Quit Rex before switching, or it may write
    # its in-memory values back over these.
    targets.darwin.defaults.${domain} = {
      # appearance
      "Workspace.lightThemeID" = "custom-DD1CEEE1-FC58-4929-B534-60FBCFCFBC8A";
      "Workspace.animationStyle" = "snappy";
      "Workspace.paneDensity" = "compact";
      "Workspace.paneHeaderVisibility" = "always";
      "Workspace.showsActivePaneBorder" = false;
      "Workspace.appIcon" = "shell";
      "Workspace.shellIconTheme" = "default";
      "Workspace.appearance" = "light";
      "Workspace.interfaceStyle" = "blendTheme";
      # "Pane material: Glass", lights pane edges with the colors beneath them
      "Workspace.prefersSampledPaneRim" = true;
      "Workspace.terminalPaddingColor" = "background";
      "Workspace.terminalSelectionForeground" = "theme";

      # terminal text
      "Workspace.terminalFontPointSize" = 13.0;
      "Workspace.terminalCellHeightPercent" = 0.0;
      "Workspace.terminalAllowsLigatures" = false;
      "Workspace.terminalSmoothScrolling" = true;

      # cursor
      "Workspace.terminalCursorStyle" = "block";
      "Workspace.cursorShadersEnabled" = false;
      "Workspace.cursorShader" = "warp";
      "Workspace.terminalCursorBlinkUsesCustomInterval" = false;
      "Workspace.terminalCursorBlinkIntervalMilliseconds" = 500;

      # tabs and sidebar
      "Workspace.tabStyle" = "horizontal";
      "Workspace.sidebarPosition" = "left";
      "Workspace.sidebarShowsActivity" = false;
      "Workspace.activityGrouping" = "priority";
      "Workspace.sidebarSwipe" = "off";
      "Workspace.sidebarTextPointSize" = 13.0;

      # agents
      "rex.agents.names-sessions" = false;

      # app and server
      # remote control is needed for smart-splits-backend-rex's resize path
      "rex.client.remoteControl" = true;
      "rex.server.automatic-restart-enabled" = true;
      "rex.server.run-mode" = "bundled";
      "SUAutomaticallyUpdate" = true;
      "SUEnableAutomaticChecks" = true;
    };

    # Custom themes are stored as a binary (data) blob of JSON, which
    # targets.darwin.defaults can't express. The ids in the JSON are what
    # Workspace.lightThemeID/darkThemeID above refer to.
    # The theme was originally imported from Ghostty's "GitHub Light Default".
    home.activation.rexCustomThemes = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
      run /usr/bin/defaults write ${domain} Workspace.customThemes -data \
        "$(${pkgs.jq}/bin/jq --compact-output . ${../../dots/rex/custom-themes.json} | /usr/bin/xxd -p | tr -d '\n')"
    '';
  };
}
