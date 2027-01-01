# pipit, a Raspberry Pi 5 (8 GB) that mostly belongs to an agent. Anything on
# it may end up with the agent, so treat the whole machine as the sandbox.
{ pkgs, ... }:
let
  publicKeys = import ../../publicKeys.nix;
  authorizedKeys = with publicKeys; [
    tuiJack
    keaJack
    iSH
    laTerminal
  ];
in
{
  imports = [ ./hardware.nix ./data.nix ./packages.nix ./roam ];

  networking = {
    hostName = "pipit";
    useNetworkd = true;
  };

  # Answer to pipit.local, to find it on the LAN before Tailscale is joined
  services.avahi = {
    enable = true;
    nssmdns4 = true;
    settings.publish = {
      disable-publishing = false;
      publish-addresses = true;
    };
  };

  time.timeZone = "Australia/Melbourne";
  i18n.defaultLocale = "en_AU.UTF-8";

  services.openssh = {
    enable = true;
    settings = {
      PermitRootLogin = "prohibit-password";
      PasswordAuthentication = false;
    };
  };

  # Joined once by hand, like weka
  services.tailscale = {
    enable = true;
    openFirewall = true;
  };

  users.users.root.openssh.authorizedKeys.keys = authorizedKeys;

  users.users.jack = {
    isNormalUser = true;
    shell = pkgs.fish;
    extraGroups = [ "wheel" ];
    openssh.authorizedKeys.keys = authorizedKeys;
  };

  programs.fish.enable = true;

  # Allow passwordless sudo for wheel group (for remote deploys)
  security.sudo.wheelNeedsPassword = false;

  # NEVER CHANGE THIS
  system.stateVersion = "26.11"; # Did you read the comment?
}
