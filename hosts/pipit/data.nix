# /data, the encrypted partition for everything that belongs to the agent: its
# home, Roam's data and logins, its GitHub key. The rest of the card is plain,
# so pipit always boots and can be reached over SSH, with /data locked or not.
#
# Unlocked after boot by clevis from the same Tang server as weka (keystone, in
# the infra repo), with a key set of its own ("pipit") so it can be revoked if
# the Pi is stolen. It answers only the home IPv4. By hand if that fails:
#   sudo cryptsetup open /dev/disk/by-label/pipit-data data
# Either way /data mounts by itself once it's unlocked. Anything that keeps
# secrets there needs RequiresMountsFor=/data, or it would write to the plain
# partition while /data is locked.
#
# Set up once, after installing: sudo pipit-data-setup <thp>
{ lib, pkgs, ... }:
let
  tangUrl = "https://tang.jackrose.co.nz/pipit";

  # IPv4 only, since the Tang key set allows only the home IPv4
  curlHome = pkgs.writeTextDir ".curlrc" ''
    ipv4
    max-time = 10
    cacert = ${pkgs.cacert}/etc/ssl/certs/ca-bundle.crt
  '';

  setup = pkgs.writeShellApplication {
    name = "pipit-data-setup";
    runtimeInputs = with pkgs; [ clevis cryptsetup curl e2fsprogs jq util-linux ];
    text = ''
      thp=''${1:?usage: pipit-data-setup <thp> [disk] [tang url]}
      disk=''${2:-/dev/$(lsblk -no PKNAME "$(findmnt -no SOURCE /)")}
      url=''${3:-${tangUrl}}
      export CURL_HOME=${curlHome}
      part=''${disk}p3
      name=''${disk##*/}

      [ "$(id -u)" = 0 ] || { echo "run it with sudo" >&2; exit 1; }
      [ ! -e "/sys/class/block/''${name}p3" ] || { echo "$part already exists, not touching it" >&2; exit 1; }
      [ -e "/sys/class/block/''${name}p2" ] || { echo "$disk has no second partition" >&2; exit 1; }

      # Before changing the disk: is Tang there, and do its keys match?
      cfg=$(jq -nc --arg url "$url" --arg thp "$thp" '{url: $url, thp: $thp}')
      [ "$(printf test | clevis encrypt tang "$cfg" | clevis decrypt)" = test ] \
        || { echo "Tang didn't work with this thp" >&2; exit 1; }

      read -rsp "Passphrase for /data (the fallback, keep it in 1Password): " pass; echo
      read -rsp "Again: " again; echo
      [ -n "$pass" ] && [ "$pass" = "$again" ] || { echo "empty, or they don't match" >&2; exit 1; }

      # All the space after the second partition, aligned to 1 MiB
      start=$(( ($(< "/sys/class/block/''${name}p2/start") + $(< "/sys/class/block/''${name}p2/size") + 2047) / 2048 * 2048 ))
      echo "start=$start, type=83" | sfdisk --append --no-reread --no-tell-kernel "$disk"
      # udev may have reread the partition table already, but can't while root is
      # mounted from the same disk
      udevadm settle
      [ -e "/sys/class/block/''${name}p3" ] || partx --add --nr 3 "$disk" || true
      udevadm settle
      [ -b "$part" ] || { echo "the kernel didn't pick up $part" >&2; exit 1; }

      printf %s "$pass" | cryptsetup luksFormat --batch-mode --type luks2 --label pipit-data --key-file - "$part"
      printf %s "$pass" | clevis luks bind -d "$part" -k - tang "$cfg"
      printf %s "$pass" | cryptsetup open --key-file - "$part" pipit-data-setup
      mkfs.ext4 -q -L data /dev/mapper/pipit-data-setup
      cryptsetup close pipit-data-setup
      udevadm settle
      echo "Done. To unlock and mount it: systemctl restart data-unlock"
    '';
  };
in
{
  environment.systemPackages = [ setup pkgs.clevis pkgs.cryptsetup ];

  systemd.services.data-unlock = {
    description = "Unlock /data with Tang";
    wants = [ "network-online.target" ];
    after = [ "network-online.target" ];
    wantedBy = [ "multi-user.target" ];
    unitConfig = {
      ConditionPathExists = "/dev/disk/by-label/pipit-data";
      # Keep trying, for when the internet takes a while after a power cut
      StartLimitIntervalSec = 0;
    };
    environment.CURL_HOME = "${curlHome}";
    path = [ pkgs.clevis pkgs.cryptsetup pkgs.curl ];
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
      Restart = "on-failure";
      RestartSec = 30;
      TimeoutStartSec = 60;
    };
    script = ''
      [ -e /dev/mapper/data ] || clevis luks unlock -d /dev/disk/by-label/pipit-data -n data
    '';
  };

  # Mounted when the unlocked device shows up, whoever unlocked it. Nothing
  # waits for it at boot.
  fileSystems."/data" = {
    device = "/dev/mapper/data";
    fsType = "ext4";
    options = [ "noatime" "noauto" "nofail" "x-systemd.wanted-by=dev-mapper-data.device" ];
  };

  # The agent's temporary files shouldn't end up on the plain partition
  boot.tmp.useTmpfs = lib.mkDefault true;
}
