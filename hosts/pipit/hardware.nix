# Raspberry Pi 5, booting from its SD card: Pi firmware -> U-Boot -> extlinux.
# Uses the mainline kernel, which is in the binary cache. nixos-hardware's
# raspberry-pi-5 profile builds Raspberry Pi's kernel from source. Mainline
# doesn't drive the fan header (no RP1 PWM driver as of 7.3).
# @see: https://wiki.nixos.org/wiki/NixOS_on_ARM/Raspberry_Pi_5
_:
{
  boot = {
    loader.grub.enable = false;
    loader.generic-extlinux-compatible = {
      enable = true;
      configurationLimit = 10;
    };
  };

  # The same initrd modules and firmware as the image it was installed from
  hardware.enableAllHardware = true;

  # Mainline has the driver for the CPU temperature sensor, but not its
  # device-tree node. This is copied from Raspberry Pi's kernel.
  # @see: https://github.com/raspberrypi/linux/blob/rpi-6.18.y/arch/arm64/boot/dts/broadcom/bcm2712-ds.dtsi
  hardware.deviceTree.overlays = [
    {
      name = "bcm2712-thermal";
      # Matched as plain text, not the glob its docs describe
      filter = "-rpi-5-b";
      dtsText = ''
        /dts-v1/;
        /plugin/;
        / { compatible = "brcm,bcm2712"; };

        &soc {
          avs-monitor@7d542000 {
            compatible = "brcm,bcm2711-avs-monitor", "syscon", "simple-mfd";
            reg = <0x7d542000 0xf00>;

            thermal: thermal {
              compatible = "brcm,bcm2711-thermal";
              #thermal-sensor-cells = <0>;
            };
          };
        };

        &{/} {
          thermal-zones {
            cpu-thermal {
              polling-delay-passive = <1000>;
              polling-delay = <1000>;
              coefficients = <(-550) 450000>;
              thermal-sensors = <&thermal>;

              trips {
                cpu-crit {
                  temperature = <110000>;
                  hysteresis = <0>;
                  type = "critical";
                };
              };
            };
          };
        };
      '';
    }
  ];

  # Labels set by the SD image, see image.nix
  fileSystems = {
    "/" = {
      device = "/dev/disk/by-label/NIXOS_SD";
      fsType = "ext4";
      options = [ "noatime" ];
    };
    # Only the Pi firmware and U-Boot, not needed once it's running
    "/boot/firmware" = {
      device = "/dev/disk/by-label/FIRMWARE";
      fsType = "vfat";
      options = [ "nofail" "noauto" ];
    };
  };

  # No swap partition, to spare the SD card
  zramSwap.enable = true;

  nixpkgs.hostPlatform = "aarch64-linux";
}
