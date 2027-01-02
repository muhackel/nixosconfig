{ config, lib, ... }:

lib.mkIf config.local.features.tailscale {
  services.tailscale = {
    enable = true;
    # tailscale ohne sudo bedienen
    extraSetFlags = [ "--operator=muhackel" ];
  };

  # Ohne resolved überschreiben NetworkManager und tailscaled sich gegenseitig /etc/resolv.conf
  services.resolved.enable = true;
}
