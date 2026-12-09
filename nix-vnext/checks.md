
cd /etc/nixos

nix eval --json \
  .#nixosConfigurations.nixos.config.boot.loader.limine.secureBoot

sbctl status
sbctl list-enrolled-keys
efibootmgr

sbverify --cert /var/lib/sbctl/keys/db/db.pem \
  /boot/EFI/limine/BOOTX64.EFI

tpm2_pcrread -T device:/dev/tpmrm0 sha256:7

DEV=$(lsblk -srno PATH,FSTYPE "$(findmnt -no SOURCE /)" |
  awk '$2 == "crypto_LUKS" {print $1; exit}')

systemd-cryptenroll "$DEV"

systemd-analyze time
systemctl --failed
nvidia-smi
cat /sys/class/watchdog/watchdog0/{identity,state,timeout}
systemctl list-timers --all nixos-upgrade.timer nix-gc.timer

sshd -T | grep -E 'permitrootlogin|passwordauthentication|kbdinteractiveauthentication|disableforwarding|allowusers'

passwd -S root
passwd -S evgenii

command -v sudo sudo-rs doas

systemctl list-units 'getty*' 'serial-getty*'

sysctl kernel.dmesg_restrict kernel.sysrq