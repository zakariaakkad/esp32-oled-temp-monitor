# Intel Wi-Fi on TrueNAS: Debian VM access point

**Experimental guide; not an end-to-end tested deployment.** For TrueNAS SCALE/Community Edition 25.10, keep the NAS wired and use a Debian 13 guest. This is separate from the ESP32 project. Do not patch the appliance kernel or install Debian packages on the TrueNAS host. See the [complete Dutch walkthrough](README.nl.md).

## Hardware and architecture

The Intel Wireless-AC 3168 (generic PCI ID 8086:24fb) uses Linux iwlwifi/iwlmvm and iwlwifi-3168-29.ucode. The Linux driver documents 2.4 GHz AP support for iwlmvm; 5 GHz AP is limited. Check `iw list` for AP support. You need an Ethernet uplink, virtualization and IOMMU (VT-d/AMD-Vi), antennas, local console and a separate Debian VM. This is a routed IPv4 NAT hotspot, not a transparent bridge or native TrueNAS Wi-Fi interface.

## Procedure

1. Back up the TrueNAS configuration privately, check virtualization and IOMMU in firmware, and keep a local console. On TrueNAS use `lspci -nnk`, `modinfo iwlwifi` and `ls /sys/kernel/iommu_groups` to identify the adapter and inspect the kernel. If wireless kernel options are disabled, a firmware blob alone cannot add Wi-Fi. Check the adapter's IOMMU group; stop if it shares a group with required host devices. Never override isolation or load arbitrary kernel modules.
2. In Virtual Machines create a Debian VM (e.g. 2 vCPUs, 2–4 GiB RAM, 16–32 GiB guest disk) using the official Debian ISO. Attach a virtual Ethernet NIC with a functioning uplink. Follow the TrueNAS bridge instructions only if needed; do not casually change the management interface. Install Debian to the guest disk, test DNS and default route, shut down.
3. In the stopped VM's Devices menu select Add → PCI Passthrough Device. Choose the actual Wi-Fi PCI function from local lspci output, not the storage or management Ethernet device. Start the VM; confirm the Intel adapter appears in guest lspci. If not isolated or not reliably resettable, stop and use another supported adapter or an external access point.
4. **Inside Debian only**, enable the official Debian non-free-firmware repository component if necessary and run:

```sh
sudo apt update
sudo apt install firmware-iwlwifi pciutils iw rfkill network-manager wpasupplicant dnsmasq-base
sudo modprobe iwlwifi
sudo modprobe iwlmvm
sudo systemctl enable --now NetworkManager
sudo reboot
```

5. Check `lspci -nnk`, `sudo journalctl -k -b | grep -Ei 'iwlwifi|firmware'`, `iw dev`, `iw list`, `rfkill list` and `nmcli device status`. Confirm AP mode, legal 2.4 GHz channel, no hard block and a working Ethernet uplink. Ensure NetworkManager manages the wireless interface without conflicting network managers.
6. From the VM console create a new profile (choose a unique profile name if nas-hotspot exists); replace the interface with your own discovered interface. Channel 6 is an example, use a legal available channel.

```sh
read -r -p 'Wi-Fi interface: ' WIFI_IF
iw dev "$WIFI_IF" info
sudo nmcli connection add type wifi ifname "$WIFI_IF" con-name nas-hotspot ssid Lab-Hotspot connection.autoconnect no
sudo nmcli connection modify nas-hotspot \
  802-11-wireless.mode ap 802-11-wireless.band bg 802-11-wireless.channel 6 \
  802-11-wireless.ap-isolation yes wifi-sec.key-mgmt wpa-psk \
  wifi-sec.proto rsn wifi-sec.pairwise ccmp wifi-sec.group ccmp \
  ipv4.method shared ipv6.method disabled
sudo nmcli --ask connection up nas-hotspot
```

Set a unique strong WPA2 passphrase at the local prompt. If it is not saved, use the local NetworkManager editor/root-only profile; never commit secrets. Shared mode supplies DHCP/DNS and IPv4 NAT, so do not start a second DHCP server or hostapd on the same interface. Ensure the subnet does not overlap your uplink.
7. Connect a trusted test client. Verify WPA2, DHCP, gateway, DNS and HTTPS, as well as independent TrueNAS Ethernet management. Inspect `nmcli connection show --active`, `ip route`, `iw dev "$WIFI_IF" info` and NetworkManager logs. Check for firmware errors or unsupported AP mode if it fails.
8. After successful tests, save the password securely in the local connection profile, verify it starts without prompting, then enable `sudo nmcli connection modify nas-hotspot connection.autoconnect yes` and optionally enable VM start on boot in TrueNAS. To undo, disable autoconnect, bring down/delete the new profile, stop the VM and remove its PCI passthrough device. Do not delete the NAS storage or modify its boot pool.

## Security and privacy

Client isolation is not LAN isolation. NAT is not a guest firewall. Do not allow untrusted users until separate VLAN/firewall controls protect NAS management, SSH, SMB/NFS and private networks. Use only authorized equipment and frequencies. Keep passphrases, MAC addresses, IPs, real SSIDs, private logs, hostnames, usernames and backup data out of public issues and commits.

## Sources

- [TrueNAS VM devices / PCI passthrough](https://www.truenas.com/docs/scale/25.10/scaletutorials/virtualmachines/addmanagevmdevicesscale/)
- [TrueNAS bridges](https://www.truenas.com/docs/scale/25.10/scaletutorials/network/interfaces/settingupbridge/)
- [Linux Wireless iwlwifi](https://wireless.docs.kernel.org/en/latest/en/users/drivers/iwlwifi.html)
- [Debian Intel firmware](https://packages.debian.org/trixie/firmware-iwlwifi)
- [NetworkManager CLI](https://networkmanager.pages.freedesktop.org/NetworkManager/NetworkManager/nmcli.html)
- [NetworkManager profile settings](https://networkmanager.pages.freedesktop.org/NetworkManager/NetworkManager/nm-settings-nmcli.html)
