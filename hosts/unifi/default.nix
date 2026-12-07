{ lib, pkgs, ... }:

let
  # MongoDB 7.0 is what the nixpkgs UniFi module expects, but nixpkgs only
  # builds it from source, which would take many hours under emulation here.
  # MongoDB's own prebuilt ARM64 binary is the same version, so use that.
  # The Pi 5's Cortex-A76 is ARMv8.2-A, which MongoDB 5+ needs (a Pi 4 isn't).
  mongodb-7_0-bin = pkgs.mongodb-ce.overrideAttrs (old: rec {
    pname = "mongodb-bin";
    version = "7.0.48";
    src = pkgs.fetchurl {
      url = "https://fastdl.mongodb.org/linux/mongodb-linux-aarch64-ubuntu2204-${version}.tgz";
      hash = "sha256-0p8FzGNIjQpkb7kbJ0W0wgya9jkUofpIMENMITh7wj0=";
    };
  });
in
{
  networking.hostName = "unifi";
  system.stateVersion = "26.05";

  # UniFi (Ubiquiti licence) and MongoDB (SSPL) are both unfree.
  nixpkgs.config.allowUnfreePredicate =
    pkg:
    builtins.elem (lib.getName pkg) [
      "unifi-controller"
      "mongodb-bin"
      "mongodb-ce"
    ];

  # Wired Ethernet with DHCP: give the Pi a fixed lease on the router.
  networking.useDHCP = true;

  services.unifi = {
    enable = true;
    mongodbPackage = mongodb-7_0-bin;
    # Opens 8080 (device inform), 3478/udp (STUN), 10001/udp (discovery),
    # 6789 (speed test) and 1900/udp (L2 discovery).
    openFirewall = true;
  };
  # Web UI: https://unifi.local:8443 (or the Pi's IP).
  networking.firewall.allowedTCPPorts = [ 8443 ];

  # Announce the Pi as unifi.local over mDNS.
  services.avahi = {
    enable = true;
    nssmdns4 = true;
    openFirewall = true;
    publish = {
      enable = true;
      addresses = true;
    };
  };

  zramSwap.enable = true;
  documentation.enable = false;
  services.journald.extraConfig = "SystemMaxUse=200M";

  nix.gc = {
    automatic = true;
    dates = "weekly";
    options = "--delete-older-than 14d";
  };
  # tobias must be trusted to receive unsigned builds from rognix.
  nix.settings.trusted-users = [
    "root"
    "tobias"
  ];

  users.users.tobias = {
    isNormalUser = true;
    extraGroups = [ "wheel" ];
    openssh.authorizedKeys.keys = [
      # slacklap (td0s GitHub key, ECDSA, SHA256:N/R4F0VU...)
      "ecdsa-sha2-nistp521 AAAAE2VjZHNhLXNoYTItbmlzdHA1MjEAAAAIbmlzdHA1MjEAAACFBACbVTOq5l/wwIpGLt3WbRn+L0xsEBKl3rFpEzDYTyB92/7kO0jimhI15m6fZEDySOreB3N84p33XxglWWPwrx2AtAGVKXexoZDcxc1gV+6hWnO0xXmF44juXfjV0HSzHVxxw7WSPaK7NYjVaPZvhwcS6lJUwHNabmilr3nlJzV8UK5xTg== slacklap"
    ];
  };
  security.sudo.wheelNeedsPassword = false;

  services.openssh = {
    enable = true;
    settings = {
      PasswordAuthentication = false;
      KbdInteractiveAuthentication = false;
    };
  };

  # Joins the tailnet once a key is copied to /var/lib/tailscale-authkey by
  # hand (same as the pi host); until then Tailscale just sits idle.
  services.tailscale = {
    enable = true;
    authKeyFile = "/var/lib/tailscale-authkey";
    extraSetFlags = [ "--ssh" ];
  };
  networking.firewall.trustedInterfaces = [ "tailscale0" ];
  networking.nftables.enable = true;
}
