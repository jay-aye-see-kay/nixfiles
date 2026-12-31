# Pi Roam: https://pipit.tarpan-krait.ts.net, on the tailnet only. Its agents
# run as `agent`, whose home (with Roam's data and logins) is on /data.
#
# To sign in as the owner: `ssh jack@pipit roam-login` prints a one-time link.
# Everyone else is invited from Roam itself. Roam only answers to localhost
# until its address is added in Global > Settings > Public address, so the very
# first sign-in goes through the SSH tunnel that roam-login names.
# Its log: sudo tail -f /data/agent/.local/state/pi/pis/default/logs/server.log
{ config, lib, pkgs, ... }:
let
  pi-roam = pkgs.callPackage ./package.nix { };
  host = "pipit.tarpan-krait.ts.net";
  port = 8799; # Roam's default, on localhost
  tailscale = lib.getExe config.services.tailscale.package;

  roam-login = pkgs.writeShellApplication {
    name = "roam-login";
    text = ''
      # Without this, logging in would start Roam outside its service
      systemctl is-active --quiet pi-roam || { echo "pi-roam isn't running: systemctl status pi-roam" >&2; exit 1; }
      # `start` on a running Pi only prints a fresh owner link, for localhost
      link=$(sudo -iu agent pi-roam start | grep -oE 'https?://[^[:space:]]+/owner/[^[:space:]]*#[^[:space:]]+' | head -1)
      [ -n "$link" ] || { echo "Roam gave no sign-in link" >&2; exit 1; }
      echo "Works once, for 10 minutes:"
      echo "  https://${host}/''${link#*://*/}"
      echo "or, through ssh -L ${toString port}:127.0.0.1:${toString port} jack@pipit:"
      echo "  $link"
    '';
  };
in
{
  users.groups.agent = { };
  users.users.agent = {
    isNormalUser = true;
    group = "agent";
    home = "/data/agent";
    # Made by the service, once /data is unlocked. Here it would end up on the
    # plain partition.
    createHome = false;
  };

  environment.systemPackages = [ pi-roam roam-login ] ++ (with pkgs; [
    # For the agents. npm also installs Roam's plugins.
    gcc
    gh
    git
    gnumake
    jq
    nodejs
    python3
    ripgrep
    uv
  ]);

  # Programs the agents download (npm, uv) expect a normal Linux
  programs.nix-ld.enable = true;

  systemd.services.pi-roam = {
    description = "Pi Roam";
    wants = [ "network-online.target" ];
    after = [ "network-online.target" ];
    # Starts whenever /data gets unlocked, and never without it
    wantedBy = [ "data.mount" ];
    bindsTo = [ "data.mount" ];
    unitConfig.RequiresMountsFor = "/data";

    # A deploy shouldn't cut off agents at work: sudo systemctl restart pi-roam
    restartIfChanged = false;

    environment.HOME = "/data/agent";
    # The agents' commands inherit this
    path = lib.mkForce [ "/run/wrappers" "/run/current-system/sw" ];

    serviceConfig = {
      # Roam's own supervisor goes to the background and keeps the server
      # running. The Restart button in Roam and restoring a backup need it. The
      # service counts as running for as long as any of its processes are.
      Type = "forking";
      GuessMainPID = false;
      User = "agent";
      Group = "agent";
      ExecStartPre = "+${lib.getExe' pkgs.coreutils "install"} -d -o agent -g agent -m 700 /data/agent";
      ExecStart = "${lib.getExe pi-roam} start --port ${toString port}";
      ExecStop = "${lib.getExe pi-roam} stop";
      WorkingDirectory = "-/data/agent";
      # It prints a sign-in link when it starts, which doesn't belong in the log
      StandardOutput = "null";
      Restart = "always";
      RestartSec = 10;
      TimeoutStartSec = 180;
      # Leave room for SSH and Tailscale whatever the agents get up to
      MemoryHigh = "6G";
      MemoryMax = "7G";
      OOMPolicy = "continue";
    };
  };

  # HTTPS on the tailnet, with Tailscale's certificate
  systemd.services.roam-serve = {
    description = "Serve Pi Roam on the tailnet";
    after = [ "tailscaled.service" ];
    wants = [ "tailscaled.service" ];
    wantedBy = [ "multi-user.target" ];
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
      Restart = "on-failure";
      RestartSec = 5;
    };
    script = ''
      ${tailscale} wait
      ${tailscale} serve --bg --https=443 http://127.0.0.1:${toString port}
    '';
  };
}
