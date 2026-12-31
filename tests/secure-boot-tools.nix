# Memtest86+ und netboot.xyz unter Lanzaboote: signiert, im Menü und mit aktivem
# Secure Boot startbar. Die Testumgebung (Image, Firmware) stammt aus Lanzaboote.
{ pkgs, lanzaboote }:
let
  common = "${lanzaboote}/nix/tests/lanzaboote/common";
in
pkgs.testers.runNixOSTest {
  name = "secure-boot-tools";
  globalTimeout = 300;
  enableOCR = true;

  nodes.machine =
    { pkgs, ... }:
    {
      imports = [
        lanzaboote.nixosModules.lanzaboote
        "${common}/lanzaboote.nix"
        (import ../modules/hardware/secure-boot { inherit lanzaboote; })
      ];

      lanzabooteTest = {
        keyFixture = false;
        persistentRoot = true;
      };
      boot.lanzaboote = {
        pkiBundle = "/var/lib/sbctl";
        autoGenerateKeys.enable = true;
        autoEnrollKeys.enable = true;
      };
      boot.loader.systemd-boot = {
        memtest86.enable = true;
        netbootxyz.enable = true;
      };
      virtualisation.tpm.enable = true;
      environment.systemPackages = [ pkgs.sbctl pkgs.sbsigntool ];
    };

  testScript =
    { nodes, ... }:
    (import "${common}/image-helper.nix" { inherit (nodes) machine; })
    + ''
      tools = ["EFI/memtest86/memtest.efi", "EFI/netbootxyz/netboot.xyz.efi"]

      with subtest("Nach dem Erzeugen der Schlüssel sind beide signiert"):
          machine.wait_for_unit("prepare-sb-auto-enroll.service")
          for tool in tools:
              machine.succeed(f"sbverify --cert /var/lib/sbctl/keys/db/db.pem /boot/{tool}")
          print(machine.succeed("sbctl verify; cat /boot/loader/entries/*.conf"))

      machine.reboot()

      with subtest("Secure Boot ist aktiv, beide stehen im Menü"):
          t.assertIn("Secure Boot: enabled (user)", machine.succeed("bootctl status"))
          entries = machine.succeed("bootctl list --no-pager")
          print(entries)
          t.assertIn("Memtest86+", entries)
          t.assertIn("netboot.xyz", entries)

      with subtest("Memtest86+ startet mit aktivem Secure Boot"):
          machine.succeed("bootctl set-oneshot memtest86.conf && sync")
          machine.execute("systemctl reboot --no-block")
          machine.connected = False
          # Den Titel verliest die Texterkennung
          machine.wait_for_text("Memory DMI|L3 Cache", timeout=120)
          machine.screenshot("memtest")
    '';
}
