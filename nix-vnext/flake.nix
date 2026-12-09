{
  description = "EPYC server";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.11";

  outputs = { nixpkgs, ... }:
    let
      luksName = "luks-fc14f083-8244-4f13-99f4-403b86821a1f";
      espUUID = "23FE-AF77";
      sshKeys = [
        "sk-ssh-ed25519@openssh.com AAAAGnNrLXNzaC1lZDI1NTE5QG9wZW5zc2guY29tAAAAIMltMQTMSIcxPbZLNCxkAT/MWRqJo1IFOfH95OoscQbCAAAABHNzaDo= enovikov11@novikov.local"
      ];
    in {
      nixosConfigurations.nixos = nixpkgs.lib.nixosSystem {
        system = "x86_64-linux";
        modules = [
          ({ config, lib, pkgs, modulesPath, ... }: {
            imports = [ (modulesPath + "/installer/scan/not-detected.nix") ];

            system.stateVersion = "26.05";
            time.timeZone = "Europe/Belgrade";
            i18n.defaultLocale = "en_US.UTF-8";

            hardware.cpu.amd.updateMicrocode = lib.mkDefault config.hardware.enableRedistributableFirmware;

            boot = {
              loader = {
                timeout = 5;
                efi.canTouchEfiVariables = true;
                efi.efiSysMountPoint = "/boot";
                systemd-boot.enable = false;
                limine = {
                  enable = true;
                  efiSupport = true;
                  biosSupport = false;
                  efiInstallAsRemovable = false;
                  maxGenerations = 5;
                  enableEditor = false;
                  validateChecksums = true;
                  panicOnChecksumMismatch = true;
                  enrollConfig = true;
                  style = {
                    wallpapers = [];
                    graphicalTerminal.enable = false;
                  };
                  secureBoot = {
                    enable = true;
                    autoGenerateKeys = true;
                    autoEnrollKeys = {
                      enable = true;
                      extraArgs = [ "--yes-this-might-brick-my-machine" ];
                    };
                  };
                  extraInstallCommands = ''
                    ${pkgs.sbsigntool}/bin/sbverify \
                      --cert /var/lib/sbctl/keys/db/db.pem \
                      /boot/EFI/limine/BOOTX64.EFI
                  '';
                };
              };

              initrd = {
                availableKernelModules = [
                  "nvme" "xhci_pci" "ahci" "usbhid" "usb_storage" "sd_mod" "tpm_tis"
                ];
                systemd.tpm2.enable = true;
                systemd.emergencyAccess = false;
                luks.devices.${luksName} = {
                  device = "/dev/disk/by-uuid/${lib.removePrefix "luks-" luksName}";
                  crypttabExtraOpts = [ "tpm2-device=auto" ];
                };
              };

              kernelModules = [ "kvm-amd" "sp5100_tco" ];
              consoleLogLevel = 0;
              kernelParams = [
                "panic=10"
                "quiet"
                "console=tty0"
                "systemd.show_status=false"
                "rd.systemd.show_status=false"
              ];
              kernel.sysctl = {
                "kernel.dmesg_restrict" = 1;
                "kernel.sysrq" = 0;
              };
              supportedFilesystems = [ "zfs" ];
              zfs = {
                forceImportRoot = false;
                forceImportAll = false;
              };
            };

            fileSystems = {
              "/" = {
                device = "/dev/mapper/${luksName}";
                fsType = "ext4";
              };
              "/boot" = {
                device = "/dev/disk/by-uuid/${espUUID}";
                fsType = "vfat";
                options = [ "fmask=0077" "dmask=0077" ];
              };
            };
            swapDevices = [];

            networking = {
              hostName = "nixos";
              hostId = "06e694f9";
              networkmanager.enable = true;
              firewall.enable = true;
            };

            users.mutableUsers = false;
            users.users.root = {
              hashedPassword = "!";
              openssh.authorizedKeys.keys = sshKeys;
            };
            users.users.evgenii = {
              isNormalUser = true;
              hashedPassword = "!";
              extraGroups = [ "kvm" ];
              openssh.authorizedKeys.keys = sshKeys;
            };

            security.sudo.enable = false;
            security.sudo-rs.enable = false;

            services.openssh = {
              enable = true;
              openFirewall = true;
              authorizedKeysInHomedir = false;
              settings = {
                PasswordAuthentication = false;
                KbdInteractiveAuthentication = false;
                PermitRootLogin = "prohibit-password";
                AllowUsers = [ "root" "evgenii" ];
                DisableForwarding = true;
              };
            };

            services.getty.enable = false;
            systemd.enableEmergencyMode = false;

            services.xserver.enable = false;
            services.xserver.videoDrivers = [ "nvidia" ];
            hardware.graphics.enable = true;
            hardware.nvidia = {
              open = true;
              branch = "production";
              modesetting.enable = true;
              nvidiaSettings = false;
              videoAcceleration = false;
            };
            hardware.nvidia-container-toolkit.enable = true;

            virtualisation.podman = {
              enable = true;
              dockerSocket.enable = false;
            };

            systemd.settings.Manager = {
              RuntimeWatchdogSec = "60s";
              RebootWatchdogSec = "2min";
            };
            systemd.sleep.settings.Sleep = {
              AllowSuspend = "no";
              AllowHibernation = "no";
              AllowHybridSleep = "no";
              AllowSuspendThenHibernate = "no";
            };

            nixpkgs.config.allowUnfree = true;
            nix.settings = {
              experimental-features = [ "nix-command" "flakes" ];
              trusted-users = [ "root" ];
            };
            nix.gc = {
              automatic = true;
              dates = "weekly";
              options = "--delete-older-than 30d";
            };

            system.autoUpgrade = {
              enable = true;
              flake = "path:/etc/nixos#nixos";
              upgrade = false;
              operation = "switch";
              dates = "04:00";
              randomizedDelaySec = "30min";
              persistent = true;
              allowReboot = true;
              rebootWindow = {
                lower = "04:00";
                upper = "06:00";
              };
            };
            systemd.services.nixos-upgrade = lib.mkIf config.system.autoUpgrade.enable {
              preStart = ''
                ${config.nix.package}/bin/nix flake update --flake path:/etc/nixos nixpkgs
              '';
            };

            environment.systemPackages = with pkgs; [
              vim
              sbctl
              sbsigntool
              efibootmgr
              tpm2-tools
              cryptsetup
              qemu_kvm
            ];
          })
        ];
      };
    };
}

