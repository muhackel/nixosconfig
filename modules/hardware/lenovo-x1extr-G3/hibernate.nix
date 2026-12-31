{
  # So groß wie der RAM (64 GB), damit ein volles Speicherabbild hineinpasst. Den
  # Speicherort meldet systemd dem initrd über die EFI-Variable HibernateLocation.
  swapDevices = [
    { device = "/swapfile"; size = 64 * 1024; }
  ];

  # Nach einer Stunde Standby auf die Platte: Erst dann ist der LUKS-Schlüssel aus dem RAM.
  systemd.sleep.settings.Sleep.HibernateDelaySec = "1h";
  services.logind.settings.Login.HandleLidSwitch = "suspend-then-hibernate";

  # In der Plasma-Sitzung entscheidet PowerDevil statt logind (3 = SuspendThenHibernate).
  # Nur Vorgabe, ~/.config/powerdevilrc geht vor.
  environment.etc."xdg/powerdevilrc".text = ''
    [AC][SuspendAndShutdown]
    SleepMode=3

    [Battery][SuspendAndShutdown]
    SleepMode=3

    [LowBattery][SuspendAndShutdown]
    SleepMode=3
  '';
}
