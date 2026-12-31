{ config, lib, pkgs, ... }:

let
  # Der Treiber setzt den Modus zurück, sobald sich der Prozess beendet, der ihn gesetzt hat
  nvidiaMaxPerformance = pkgs.writers.writePython3 "nvidia-max-performance" { } ''
    import ctypes
    import signal
    import sys


    class PowerMizerModes(ctypes.Structure):
        _fields_ = [
            ("currentMode", ctypes.c_uint),
            ("mode", ctypes.c_uint),
            ("supportedPowerMizerModes", ctypes.c_uint),
        ]


    nvml = ctypes.CDLL("/run/opengl-driver/lib/libnvidia-ml.so.1")
    nvml.nvmlErrorString.restype = ctypes.c_char_p


    def check(rc):
        if rc:
            sys.exit(nvml.nvmlErrorString(rc).decode())


    gpu = ctypes.c_void_p()
    check(nvml.nvmlInit_v2())
    check(nvml.nvmlDeviceGetHandleByIndex_v2(0, ctypes.byref(gpu)))
    modes = PowerMizerModes(mode=1)
    check(nvml.nvmlDeviceSetPowerMizerMode_v1(gpu, ctypes.byref(modes)))
    signal.pause()
  '';
in
{
  imports = [
    ../../hardware/lenovo-x1extr-G3
    ../../hardware/bluetooth
    ../../hardware/keyboard
    ../../hardware/mouse/logitech-wireless
    ../../hardware/printer
    ../../hardware/printer/HP
    ../../hardware/printer/HP/hplj4100
  ];
  nixpkgs.overlays = [
        (final: prev: {
          ferdium = prev.ferdium.overrideAttrs (oldAttrs: {
            # Wir hängen unsere Flags an den bestehenden Wrapper-Prozess an
            postFixup = (oldAttrs.postFixup or "") + ''
              wrapProgram $out/bin/ferdium \
                --add-flags "--disable-gpu --disable-software-rasterizer"
            '';
          });
        })
      ];
  #boot.kernelPackages = pkgs.linuxPackages_latest;
  programs.gamemode = {
    settings = {
      general = {
        renice = 10;
        #igpu_desiredgov = "performance"; # Hybrid
        igpu_power_threshold = 10000; # schaltet die Intel-Prüfung ab, das dokumentierte -1 wirkt nicht
      };
      # Der Treiber vergisst nv_powermizer_mode sofort wieder, deshalb hält ihn nvidia-max-performance.service (siehe start/end)
      gpu = {
        apply_gpu_optimisations = "accept-responsibility";
        gpu_device = 1; # Nvidia, solange im BIOS „Discrete Graphics“ steht. Hybrid: 0
        nv_powermizer_mode = 1;
      };
      custom = {
        start = [
          "${pkgs.systemd}/bin/systemctl --user start nvidia-max-performance.service"
          "${pkgs.libnotify}/bin/notify-send 'GameMode started'"
        ];
        end = [
          "${pkgs.systemd}/bin/systemctl --user stop nvidia-max-performance.service"
          "${pkgs.libnotify}/bin/notify-send 'GameMode ended'"
        ];
      };
    };
  };
  systemd.user.services.nvidia-max-performance = {
    description = "Nvidia-Leistungsmodus, solange GameMode aktiv ist";
    bindsTo = [ "gamemoded.service" ];
    after = [ "gamemoded.service" ];
    serviceConfig.ExecStart = nvidiaMaxPerformance;
  };

  networking = {
    hostName = "BFG9000";
    hostId = "DEADBEEF";
    networkmanager.enable = true;
    usePredictableInterfaceNames = false;
    #proxy = {
      #default = "http://user:password@proxy:port/";
      #noProxy = "127.0.0.1,localhost,internal.domain";
    #};
    firewall.enable = false;
  };
}