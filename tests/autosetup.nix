# Ablauf von autosetup in der VM. disko und nixos-install sind Attrappen, die nur ihre
# Argumente festhalten; das echte Formatieren prüft tests/disk-unlock.nix.
{ pkgs }:
let
  stub = name: pkgs.writeShellScriptBin name ''echo "${name} $*" >> /tmp/calls'';
  autosetup = flake: pkgs.callPackage ../packages/autosetup {
    disko = stub "disko";
    nixos-install = stub "nixos-install";
    inherit flake;
    hosts.testhost = [ "/dev/disk/by-id/virtio-ssd1" "/dev/disk/by-id/virtio-ssd2" ];
    hosts.anderer = [ "/dev/disk/by-id/virtio-fehlt" ];
  };
  flakeDir = text: pkgs.runCommand "flake" { } ''mkdir -p $out/packages; echo '${text}' > $out/packages/datei'';
  good = pkgs.lib.getExe (autosetup (flakeDir "inhalt"));
  noLfs = pkgs.lib.getExe (autosetup (flakeDir "version https://git-lfs.github.com/spec/v1"));
in
pkgs.testers.runNixOSTest {
  name = "autosetup";

  nodes.machine.virtualisation = {
    useEFIBoot = true;
    useBootLoader = true;
    mountHostNixStore = true;
    emptyDiskImages = [
      { size = 64; driveConfig.deviceExtraOpts.serial = "ssd1"; }
      { size = 64; driveConfig.deviceExtraOpts.serial = "ssd2"; }
    ];
  };
  nodes.machine.boot.loader.systemd-boot.enable = true;

  testScript = ''
    machine.wait_for_unit("multi-user.target")

    with subtest("Bricht vor jeder Änderung ab"):
        assert "Aufruf:" in machine.fail("${good} 2>&1")
        assert "kein Plattenlayout" in machine.fail("${good} gibtsnicht 2>&1")
        assert "Ist das wirklich anderer" in machine.fail("${good} anderer 2>&1")
        assert "LFS-Dateien fehlen" in machine.fail("${noLfs} testhost 2>&1")
        assert "Abgebrochen" in machine.fail("echo ja | ${good} testhost 2>&1")
        assert "nichts verändert" in machine.succeed("${good} --check testhost")
        machine.succeed("mkfs.ext4 -q /dev/disk/by-id/virtio-ssd2 && mkdir /x && mount /dev/disk/by-id/virtio-ssd2 /x")
        assert "in Benutzung" in machine.fail("echo testhost | ${good} testhost 2>&1")
        machine.succeed("umount /x")
        machine.fail("test -e /tmp/calls")

    with subtest("Formatiert und installiert nach Bestätigung"):
        machine.succeed("echo testhost | ${good} testhost >&2")
        calls = machine.succeed("cat /tmp/calls").splitlines()
        assert len(calls) == 2, calls
        assert calls[0].startswith("disko --mode destroy,format,mount --yes-wipe-all-disks --flake "), calls
        assert calls[1].startswith("nixos-install --flake "), calls
        assert all("#testhost" in call for call in calls), calls
  '';
}
