# Plattenlayout für Installation und Mounts. ACHTUNG: `disko --mode destroy,format,mount`
# löscht beide SSDs.
#
#   SSD 1: ESP | LVM ─┐
#   SSD 2:       LVM ─┴─ vg0/crypt (gestript) → LUKS2 → ext4 samt Swapfile
let
  pv = {
    size = "100%";
    content = {
      type = "lvm_pv";
      vg = "vg0";
    };
  };
in
{
  disko.devices = {
    disk = {
      ssd1 = {
        type = "disk";
        device = "/dev/disk/by-id/nvme-eui.8ce38e05006587d7";
        content = {
          type = "gpt";
          partitions = {
            ESP = {
              size = "2G";
              type = "EF00";
              content = {
                type = "filesystem";
                format = "vfat";
                mountpoint = "/boot";
                mountOptions = [ "umask=0077" ];
              };
            };
            lvm = pv;
          };
        };
      };
      ssd2 = {
        type = "disk";
        device = "/dev/disk/by-id/nvme-eui.8ce38e0500658768";
        content = {
          type = "gpt";
          partitions.lvm = pv;
        };
      };
    };

    lvm_vg.vg0 = {
      type = "lvm_vg";
      lvs.crypt = {
        size = "100%";
        extraArgs = [ "--type=striped" "--stripes=2" "--stripesize=128k" ];
        content = {
          type = "luks";
          name = "cryptroot";
          settings = {
            allowDiscards = true;
            bypassWorkqueues = true;
          };
          content = {
            type = "filesystem";
            format = "ext4";
            extraArgs = [ "-m1" ];
            mountpoint = "/";
            mountOptions = [ "noatime" ];
          };
        };
      };
    };
  };
}
