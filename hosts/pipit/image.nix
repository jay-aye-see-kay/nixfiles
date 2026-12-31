# The SD card image pipit is installed from: `nix build .#pipit-image` on
# aarch64-linux. Only added to the image, never to the deployed system.
{ lib, modulesPath, pkgs, ... }:
{
  imports = [ "${modulesPath}/installer/sd-card/sd-image-aarch64.nix" ];
  # The installer's extra tools and filesystems (ZFS included)
  disabledModules = [ "profiles/base.nix" ];

  # Without this the options are listed twice, and the first deploy fails
  # trying to update a mount that isn't loaded
  fileSystems."/boot/firmware".options = lib.mkForce [ "nofail" "noauto" ];

  # The stock service grows root over the whole card. Stop at 28 GiB instead,
  # to leave room for an encrypted partition for the agent's data.
  sdImage.expandOnBoot = false;
  systemd.services.expand-root-partition = {
    description = "Grow the root partition and filesystem to 28 GiB";
    unitConfig = {
      DefaultDependencies = false;
      ConditionPathExists = "/nix-path-registration";
    };
    wantedBy = [ "sysinit.target" ];
    before = [ "sysinit.target" "shutdown.target" "register-nix-paths.service" ];
    after = [ "local-fs.target" ];
    conflicts = [ "shutdown.target" ];
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
    };
    script = ''
      rootPart=$(${lib.getExe' pkgs.util-linux "findmnt"} -n -o SOURCE /)
      bootDevice=$(${lib.getExe' pkgs.util-linux "lsblk"} -npo PKNAME "$rootPart")
      partNum=$(< "/sys/class/block/''${rootPart##*/}/partition")
      echo ",28G" | ${lib.getExe' pkgs.util-linux "sfdisk"} -N"$partNum" --no-reread "$bootDevice"
      ${lib.getExe' pkgs.parted "partprobe"}
      ${lib.getExe' pkgs.e2fsprogs "resize2fs"} "$rootPart"
    '';
  };
}
