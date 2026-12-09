# EPYC — NixOS

Headless NixOS с LUKS2, TPM 2.0, собственными ключами Secure Boot, Limine и SSH через YubiKey. Конфигурация — в [`flake.nix`](flake.nix).

## 1. Установка с нуля

### Установочная флешка (macOS)

Скачать актуальный graphical ISO с [nixos.org/download](https://nixos.org/download/), сверить SHA-256 с официальной суммой. Проверить номер флешки через `diskutil list` (ниже — `/dev/disk4`, все данные на ней будут уничтожены).

```sh
cd ~/Downloads
diskutil unmountDisk /dev/disk4
sudo dd if=nixos-graphical-26.11.1731.4d32be5ef474-x86_64-linux.iso of=/dev/rdisk4 bs=4m status=progress
sync
diskutil eject /dev/disk4
```

### BIOS и установка

1. Физически отсоединить все диски ZFS, оставить только системный NVMe.
2. Сбросить BIOS. Включить UEFI, TPM 2.0 и onboard VGA (ASPEED). Secure Boot — Disabled, System Mode — Setup, Factory Key Provision — Disabled. Если PK сохранился после сброса, выбрать Reset To Setup Mode.
3. Загрузиться с флешки, установить NixOS через GUI: Erase disk / Reinstall, ext4, LUKS, No Swap, пользователь `evgenii`.
4. Перезагрузиться в установленную систему, подключить сеть, убрать флешку.

### Конфигурация NixOS

Из каталога с `flake.nix`:

```sh
sudo install -m 0600 flake.nix /etc/nixos/flake.nix
sudo -i
cd /etc/nixos
lsblk -f
nano flake.nix
```

Заменить UUID в `luksName` и UUID ESP (`/boot`). Проверить публичный SSH-ключ. Генерация и enrollment Secure Boot keys включены во flake.

```sh
nixos-rebuild switch --flake path:/etc/nixos#nixos --install-bootloader
sbctl status
sbctl list-enrolled-keys
sbverify --cert /var/lib/sbctl/keys/db/db.pem /boot/EFI/limine/BOOTX64.EFI
efibootmgr
```

**До перезагрузки** проверить новые SSH-подключения под `root` и `evgenii`. Не использовать `nixos-rebuild test` для миграции учётных записей: блокировка паролей переживает reboot, а новое поколение не устанавливается.

### Secure Boot

```sh
systemctl reboot --firmware-setup
```

В BIOS:

- Advanced → Network Stack и ненужные Option ROM — Disabled.
- Secure Boot → Enabled, Mode → Custom, Factory Key Provision → Disabled.
- Boot Order → Limine only.

Сохранить настройки и загрузиться с паролем LUKS. Под root проверить:

```sh
sbctl status
sbctl list-enrolled-keys
efibootmgr
nvidia-smi
```

Ожидаем: Secure Boot Enabled, Setup Mode Disabled, Vendor Keys none, BootCurrent — Limine.

### TPM + LUKS

Только после включения Secure Boot. Подставить UUID системного LUKS-раздела:

```sh
DEV=/dev/disk/by-uuid/UUID_LUKS
systemd-cryptenroll --tpm2-device=auto --tpm2-pcrs=7:sha256 --tpm2-with-pin=no "$DEV"
systemd-cryptenroll "$DEV"
systemctl poweroff
```

Ввести существующий пароль LUKS при enrollment; сохранить парольный keyslot. Обесточить сервер и включить: загрузка должна пройти без пароля.

```sh
sbctl status
tpm2_pcrread -T device:/dev/tpmrm0 sha256:7
systemctl --failed
nvidia-smi
cat /sys/class/watchdog/watchdog0/{identity,state,timeout}
systemctl list-timers nixos-upgrade.timer
```

После успешной проверки можно подключить ZFS-диски. Не форматировать их и не импортировать пулы автоматически без отдельной проверки.

## 2. Что дальше

- ANSSI-hardening: [Sécurix — ANSSI modules](https://github.com/cloud-gouv/securix/tree/main/modules/anssi). Перенести подходящие настройки в наш flake без лишних зависимостей.
- Проверить автоматические обновления и rollback Limine; предусмотреть защиту от отката к уязвимым поколениям.
- Рассмотреть измеренную загрузку и проверку целостности root filesystem (dm-verity / IMA).
- Изолировать workloads: rootless Podman, GPU passthrough, минимальные привилегии.
- Настроить декларативное подключение зашифрованных ZFS-пулов, резервные копии и мониторинг.
