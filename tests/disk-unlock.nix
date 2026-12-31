# Plattenlayout und Entsperren von BFG9000 in der VM, mit simuliertem TPM:
# disko formatiert zwei leere Platten, disk-unlock-enroll richtet TPM und PIN ein,
# danach Boot per PIN, Hibernate mit erneuter PIN und Notzugang per Passphrase.
{ pkgs, disko }:
pkgs.testers.runNixOSTest {
  name = "disk-unlock";

  nodes.machine =
    { lib, pkgs, ... }:
    {
      imports = [
        disko.nixosModules.disko
        ../modules/hardware/disk-unlock
        ../modules/hardware/lenovo-x1extr-G3/disko.nix
      ];

      disko.devices.disk.ssd1.device = lib.mkForce "/dev/disk/by-id/virtio-ssd1";
      disko.devices.disk.ssd2.device = lib.mkForce "/dev/disk/by-id/virtio-ssd2";
      local.diskUnlock = {
        enable = true;
        # Im Installationssystem blendet qemu-vm.nix die LUKS-Einträge aus
        device = "/dev/vg0/crypt";
      };

      virtualisation = {
        memorySize = 1536;
        emptyDiskImages = [
          { size = 6144; driveConfig.deviceExtraOpts.serial = "ssd1"; }
          { size = 6144; driveConfig.deviceExtraOpts.serial = "ssd2"; }
        ];
        useBootLoader = true;
        useEFIBoot = true;
        efi.OVMF = pkgs.OVMFFull;
        tpm.enable = true;
        # virtiofs verträgt kein Hibernate
        useNixStoreImage = true;
        writableStore = true;
        sharedDirectories = lib.mkForce { };
      };
      boot.loader.systemd-boot.enable = true;
      boot.loader.timeout = 0;
      environment.systemPackages = [ pkgs.cryptsetup ];
      powerManagement.powerDownCommands = "systemctl --no-block stop backdoor.service";
      powerManagement.resumeCommands = "systemctl --no-block restart backdoor.service";

      specialisation.encrypted.configuration = {
        # LUKS-Eintrag aus disko.nix und disk-unlock statt aus qemu-vm.nix
        virtualisation.useDefaultFilesystems = false;
        virtualisation.fileSystems."/" = {
          device = "/dev/mapper/cryptroot";
          fsType = "ext4";
        };
        swapDevices = lib.mkOverride 0 [ { device = "/swapfile"; size = 3072; } ];
      };
    };

  testScript =
    { nodes, ... }:
    let
      encrypted = nodes.machine.specialisation.encrypted.configuration.system.build.toplevel;
    in
    ''
      import time

      # Die Abfrage selbst hat kein Zeilenende und käme beim Treiber verspätet an
      def unlock(secret):
          machine.wait_for_console_text("Starting password query on /dev/ttyS0")
          time.sleep(1)
          machine.send_console(secret + "\n")

      machine.wait_for_unit("multi-user.target")

      with subtest("disko legt das Layout an"):
          machine.succeed("IN_DISKO_TEST=1 ${nodes.machine.system.build.diskoScript} >&2")
          print(machine.succeed("lsblk; lvs -o +stripes,stripe_size; pvs"))
          assert "striped" in machine.succeed("lvs --noheadings -o segtype vg0/crypt")
          machine.succeed("findmnt -no FSTYPE /mnt | grep -x ext4")
          machine.succeed("cryptsetup isLuks --type luks2 /dev/vg0/crypt")

      with subtest("Ohne Secure Boot wird abgelehnt"):
          machine.fail("PASSWORD=disko NEWPIN=geheim12 disk-unlock-enroll >&2")

      with subtest("TPM und PIN einrichten"):
          machine.succeed("PASSWORD=disko NEWPIN=geheim12 disk-unlock-enroll --force >&2")
          status = machine.succeed("disk-unlock-enroll --status")
          assert "tpm2" in status and "password" in status, status
          machine.succeed("umount -R /mnt")

      with subtest("Boot mit PIN"):
          machine.succeed("${encrypted}/bin/switch-to-configuration boot")
          machine.succeed("sync")
          machine.crash()
          machine.start()
          unlock("geheim12")
          machine.wait_for_unit("multi-user.target")
          machine.succeed("findmnt -no SOURCE / | grep -x /dev/mapper/cryptroot")
          machine.wait_until_succeeds("swapon --show=NAME --noheadings | grep -x /swapfile")

      with subtest("Hibernate, Aufwachen nur mit PIN"):
          machine.succeed("mkdir /run/t && mount -t ramfs ramfs /run/t && echo ok > /run/t/ram")
          machine.execute("systemctl hibernate >&2 &", check_return=False)
          machine.wait_for_shutdown()
          machine.start()
          unlock("geheim12")
          machine.succeed("grep -x ok /run/t/ram")

      with subtest("Notzugang per Passphrase nach falschen PINs"):
          machine.succeed("sync")
          machine.crash()
          machine.start()
          for _ in range(5):
              unlock("falsch")
          unlock("disko")
          machine.wait_for_unit("multi-user.target")
          machine.fail("test -e /run/t/ram")
          journal = machine.succeed("journalctl -b -u systemd-cryptsetup@cryptroot")
          assert "TPM2 PIN unlock failed, falling back to traditional unlocking" in journal, journal
    '';
}
