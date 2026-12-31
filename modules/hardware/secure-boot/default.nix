# Signiert Memtest86+ und netboot.xyz für Secure Boot und trägt sie ins Bootmenü ein.
#
# Die Schalter boot.loader.systemd-boot.{memtest86,netbootxyz}.enable wirken nur mit
# systemd-boot, Lanzaboote ignoriert sie. Der Wrapper um lzbt holt das nach. Er greift bei
# switch, beim ersten Erzeugen der Schlüssel und beim ESP-Resync nach dem GC.
{ lanzaboote }:
{ config, lib, pkgs, ... }:

let
  systemdBoot = config.boot.loader.systemd-boot;
  inherit (config.boot.lanzaboote) publicKeyFile privateKeyFile;
  esp = config.boot.loader.efi.efiSysMountPoint;
  lzbt = lanzaboote.packages.${pkgs.stdenv.hostPlatform.system}.lzbt;

  tools =
    lib.optional systemdBoot.memtest86.enable {
      entry = "memtest86";
      title = "Memtest86+";
      source = pkgs.memtest86plus.efi;
      target = "EFI/memtest86/memtest.efi";
      inherit (systemdBoot.memtest86) sortKey;
    }
    ++ lib.optional systemdBoot.netbootxyz.enable {
      entry = "netbootxyz";
      title = "netboot.xyz";
      source = "${pkgs.netbootxyz-efi}";
      target = "EFI/netbootxyz/netboot.xyz.efi";
      inherit (systemdBoot.netbootxyz) sortKey;
    };

  installTool = tool: ''
    echo "Signing ${tool.title}..."
    install -d "$esp/${dirOf tool.target}" "$esp/loader/entries"
    sbsign --key "$key" --cert "$cert" --output "$esp/${tool.target}.tmp" ${tool.source}
    mv -f "$esp/${tool.target}.tmp" "$esp/${tool.target}"
    install -m 0644 ${pkgs.writeText "${tool.entry}.conf" ''
      title    ${tool.title}
      efi      /${tool.target}
      sort-key ${tool.sortKey}
    ''} "$esp/loader/entries/${tool.entry}.conf"
  '';

  wrapper = pkgs.writeShellScriptBin "lzbt" ''
    set -euo pipefail
    ${lib.getExe lzbt} "$@"

    [[ " $* " == *" install "* ]] || exit 0

    export PATH=${lib.makeBinPath [ pkgs.coreutils pkgs.sbsigntool ]}:$PATH
    esp=${lib.escapeShellArg esp}
    key=${lib.escapeShellArg (toString privateKeyFile)}
    cert=${lib.escapeShellArg (toString publicKeyFile)}

    # Vor dem ersten Start fehlen die Schlüssel noch, prepare-sb-auto-enroll ruft lzbt erneut auf.
    if [[ ! -e $key || ! -d $esp ]]; then
      echo "Keine Secure-Boot-Schlüssel, Memtest86+ und netboot.xyz folgen später."
      exit 0
    fi

    ${lib.concatMapStringsSep "\n" installTool tools}
  '';
in
lib.mkIf (config.boot.lanzaboote.enable && tools != [ ]) {
  boot.lanzaboote.package = wrapper;
}
