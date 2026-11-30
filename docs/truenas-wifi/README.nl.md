# Intel Wi-Fi op TrueNAS SCALE / Community Edition: driver en beveiligde hotspot

**Status: experimentele, niet end-to-end geteste handleiding.** De aanbevolen route installeert de Intel-driver en firmware in een afzonderlijke Debian-VM. De TrueNAS-host blijft via Ethernet verbonden. Dit is geen officiële TrueNAS-wififunctie, geen patch van de TrueNAS-kernel en geen garantie dat elke PCI-kaart passthrough ondersteunt. De gids richt zich op TrueNAS 25.10 en Debian 13; kijk bij andere versies in de bijbehorende documentatie.

## 1. Doel en werking

Een Intel Dual Band Wireless-AC 3168 (3168NGW, PCI vendor/device ID 8086:24fb; generiek product-ID, geen serienummer) wordt aan een Linux-VM toegewezen. Linux gebruikt de modules iwlwifi en iwlmvm en de bijbehorende microcode iwlwifi-3168-29.ucode. NetworkManager configureert een WPA2-beveiligd 2,4 GHz toegangspunt met DHCP, DNS en IPv4 NAT.

```text
Internet / eigen router
        |
    Ethernet
        |
TrueNAS host (beheer en opslag blijven bedraad)
        |
 Virtuele NIC van Debian-VM
        |
 Debian: routing, NAT, DHCP, DNS
        |
 Intel Wi-Fi-kaart via PCI-passthrough
        |
   WPA2 Wi-Fi-clients
```

Dit is een gerouteerde hotspot, geen transparante wifi-bridge en geen vervanging van de primaire TrueNAS-netwerkinterface. Een VM kan een extra netwerk aanbieden; zonder een werkende Ethernet-uplink heeft de hotspot geen internet. Gebruik de hotspot uitsluitend op een netwerk en radio waarvoor je toestemming hebt. Het is geen geïsoleerd gastnetwerk zonder extra firewallregels (zie stap 10).

## 2. Benodigdheden en voorbereiding

- TrueNAS SCALE/Community Edition met werkende Ethernet-verbinding en lokale console.
- Intel Wi-Fi-kaart met antennes en ondersteuning voor AP-modus; voor de 3168 is 2,4 GHz de beoogde AP-band. 5 GHz AP-modus is beperkt door Intel/Linux-regelgevingsondersteuning.
- CPU, firmware en chipset met virtualisatie plus IOMMU (Intel VT-x en VT-d of AMD-V en AMD-Vi).
- Een opslagpool met voldoende vrije ruimte; bijvoorbeeld 2 vCPU's, 2–4 GiB RAM en 16–32 GiB virtuele schijf voor Debian zonder desktop.
- Debian 13 amd64 ISO van https://www.debian.org/distrib/.
- Maak vóór wijzigingen een TrueNAS-configuratieback-up via de beheerinterface; bewaar deze privé. Zorg voor een onafhankelijke back-up van belangrijke gegevens.
- Houd de fysieke console bereikbaar. Verander niet op afstand de enige beheerinterface. Stop wanneer je een waarschuwing krijgt over onveilige IOMMU-groepen of een kaart die niet resetbaar is.

## 3. Controleer op de TrueNAS-host (alleen lezen)

Open de lokale shell van TrueNAS. Voer de volgende commando's uit; deze installeren niets:

```sh
uname -r
lspci -nnk | grep -A4 -Ei 'network controller|wireless'
modinfo iwlwifi 2>/dev/null || echo 'iwlwifi module niet gevonden'
modinfo iwlmvm 2>/dev/null || echo 'iwlmvm module niet gevonden'
if test -r /proc/config.gz; then
  zcat /proc/config.gz | grep -E 'CONFIG_(WIRELESS|WLAN|CFG80211|MAC80211|IWLWIFI|IWLMVM|RFKILL)(=| is not set)'
elif test -r "/boot/config-$(uname -r)"; then
  grep -E 'CONFIG_(WIRELESS|WLAN|CFG80211|MAC80211|IWLWIFI|IWLMVM|RFKILL)(=| is not set)' "/boot/config-$(uname -r)"
else
  echo 'Kernelconfig niet beschikbaar; ontbrekende config is geen bewijs dat wifi uitgeschakeld is.'
fi
ls /sys/kernel/iommu_groups 2>/dev/null
```

Zoek de Intel-kaart en noteer lokaal de PCI-adreswaarde die je eigen lspci toont. Deze wijkt per computer af. Controleer de IOMMU-groep via de sysfs-verwijzing van het **werkelijke** PCI-apparaat:

```sh
# Vervang 0000:BB:DD.F door het werkelijke adres inclusief domein.
BDF='0000:BB:DD.F'
readlink -f "/sys/bus/pci/devices/$BDF/iommu_group"
ls -l "/sys/bus/pci/devices/$BDF/iommu_group/devices"
```

Als draadloze kernelopties uit staan, helpt alleen het kopiëren van een .ucode-bestand niet. De firmware is data voor de wifi-chip, niet de Linux-kernelmodule. Als de opties aanwezig zijn, controleer alsnog de officiële ondersteuning voor die TrueNAS-release. De native route kan afhankelijk zijn van kernelconfiguratie, ABI, modules, dependencies en gebruikerssoftware. Installeer geen Debian-pakketten op de TrueNAS-host, forceer geen .ko van een andere kernel, wijzig de bootpool niet en gebruik geen ACS-override om onveilige groepen op te splitsen. Als de kaart een IOMMU-groep deelt met essentiële storage, beheer-Ethernet of andere benodigde apparaten, stop en gebruik een andere adapter of extern access point. De diagnostische scriptvariant in deze map voert uitsluitend lokale read-only controles uit.

## 4. Maak een Debian-VM

1. Download een officiële Debian-ISO en controleer de checksum volgens Debian.
2. Open Virtual Machines in TrueNAS 25.10 en kies Add.
3. Selecteer Linux, UEFI indien passend, maak een eigen virtuele schijf en voeg een VirtIO NIC toe.
4. Gebruik een al bestaande, geschikte Ethernet-uplink voor de virtuele NIC. Een bridge is pas nodig als het gekozen netwerkpad of communicatie met de NAS dat vereist. Volg hiervoor de officiële TrueNAS-bridgegids; zorg voor consoletoegang en gebruik de ingebouwde test/rollback. Verplaats de beheer-IP niet op goed geluk.
5. Voeg de ISO als CD-ROM toe, maak een VM-display voor de installatie en start de VM.
6. Installeer Debian op de virtuele schijf, niet op een NAS-schijf. Kies een minimaal systeem met standaardhulpmiddelen; maak een gewone beheeraccount met sudo of gebruik root vanuit de console.
7. Haal de ISO na installatie uit de virtuele CD-ROM of wijzig de bootvolgorde zodat de VM vanaf de virtuele schijf start.
8. Test het bedrade virtuele netwerk vanuit de VM:

```sh
ip -br link
ip -br address
ip route
getent hosts deb.debian.org
```

Zorg dat Debian een IPv4-default route via de virtuele Ethernet-interface en DNS heeft voordat de wifi wordt ingesteld. Schakel de VM daarna uit.

## 5. Wijs de Intel PCI-kaart toe

In de TrueNAS-webinterface: Virtual Machines → selecteer de gestopte VM → Devices → Add → PCI Passthrough Device. Selecteer het PCI-adres van de juiste Intel-wififunctie, in het formaat bus/slot/functie dat de interface vraagt. Bewaar en start de VM. Wijs niet per ongeluk de Ethernet-controller of een opslagcontroller toe. De PCI-functie is tijdens passthrough exclusief voor de VM. Bluetooth van een combokaart kan een afzonderlijk USB-apparaat zijn en is voor deze gids niet nodig. Als de GUI het apparaat niet accepteert, ga niet handmatig VFIO-binding of kernelparameters forceren.

Controleer **in Debian**:

```sh
sudo apt update
sudo apt install pciutils
lspci -nnk | grep -A4 -Ei 'network controller|wireless'
```

Geen Intel-kaart in de gast? Controleer IOMMU, PCI-selectie, VM-logs en of de VM echt opnieuw gestart is. Bij instabiele reset of niet-geïsoleerde groepen: stop, verwijder de passthrough en overweeg een ondersteunde USB-wifi-adapter of een fysiek access point.

## 6. Installeer de Intel-driver en firmware (alleen in Debian)

Debian levert iwlwifi/iwlmvm in de standaard Linux-kernel. Installeer het officiële firmwarepakket en de netwerkhulpmiddelen. Als apt het firmwarepakket niet vindt, controleer de Debian repository-component non-free-firmware in /etc/apt/sources.list of /etc/apt/sources.list.d/debian.sources. Voeg de component toe aan de bestaande Debian-bronnen voor jouw release zonder andere bronnen te wissen; voer apt update opnieuw uit.

```sh
sudo apt update
sudo apt install firmware-iwlwifi iw rfkill network-manager wpasupplicant dnsmasq-base
sudo modprobe iwlwifi
sudo modprobe iwlmvm
sudo systemctl enable --now NetworkManager
sudo reboot
```

Doe netwerkbeheerwijzigingen vanaf de VM-console. Debian kan de virtuele Ethernet-interface via ifupdown beheren; laat een werkende uplink met rust. Beheer dezelfde interface niet tegelijkertijd met NetworkManager en ifupdown/systemd-networkd. Voer na het herstarten uit:

```sh
lspci -nnk | grep -A4 -Ei 'network controller|wireless'
find /usr/lib/firmware /lib/firmware -name 'iwlwifi-3168-29.ucode*' 2>/dev/null
sudo journalctl -k -b | grep -Ei 'iwlwifi|firmware'
iw dev
rfkill list
nmcli device status
iw list
```

De PCI-kaart moet een driver hebben en iw dev moet een wifi-interface tonen. Zoek in iw list naar Supported interface modes met AP. Controleer ook frequenties, de actuele regelgevingsregio en geldige interfacecombinaties. Als AP ontbreekt, stop. Zet niet zomaar een andere landcode om beperkingen te omzeilen. Indien softwarematig geblokkeerd: sudo rfkill unblock wifi. Een hard block vereist controle van de fysieke radioschakelaar of firmware. Als NetworkManager de wifi niet beheert, controleer de configuratie van ifupdown en NM voordat je de wifi-interface expliciet beheert met nmcli. Bewaar de uplink.

## 7. Maak een WPA2-hotspot

Kies de naam van de wifi-interface uit iw dev (bijvoorbeeld wlp1s0 is een voorbeeld, geen vaste naam). Kies een lokaal toegestaan 2,4 GHz-kanaal, bijvoorbeeld 1, 6 of 11 indien beschikbaar. Voer onderstaande opdrachten **in de Debian-VM** uit. Dit maakt een nieuw profiel met een voorbeeld-SSID; pas de naam desgewenst aan.

```sh
read -r -p 'Wi-Fi-interfacenaam uit iw dev: ' WIFI_IF
iw dev "$WIFI_IF" info
# Controleer dat de profielnaam nog niet bestaat:
nmcli connection show
sudo nmcli connection add type wifi ifname "$WIFI_IF" con-name nas-hotspot ssid Lab-Hotspot connection.autoconnect no
sudo nmcli connection modify nas-hotspot \
  802-11-wireless.mode ap \
  802-11-wireless.band bg \
  802-11-wireless.channel 6 \
  802-11-wireless.ap-isolation yes \
  wifi-sec.key-mgmt wpa-psk \
  wifi-sec.proto rsn \
  wifi-sec.pairwise ccmp \
  wifi-sec.group ccmp \
  ipv4.method shared \
  ipv6.method disabled
sudo nmcli --ask connection up nas-hotspot
```

Kies bij de lokale wachtwoordprompt een unieke, willekeurige WPA2-passphrase (minimaal 16 tekens aanbevolen; WPA2-PSK accepteert 8–63 ASCII-tekens). Typ nooit het echte wachtwoord in GitHub of in een commando dat in shellgeschiedenis belandt. Gebruik geen open hotspot of WEP. Als het wachtwoord niet wordt gevraagd of niet bewaard, configureer het profiel lokaal met de NetworkManager-verbindingeditor of een root-only keyfile; volg de officiële NM-documentatie. Deel die keyfile nooit. Controleer na activering dat RSN/CCMP en WPA-PSK daadwerkelijk zijn ingesteld. Als jouw NM-versie AP-isolation niet ondersteunt, gebruik de hotspot uitsluitend voor vertrouwde clients of gebruik een daarvoor geschikt extern AP.

ipv4.method shared zorgt dat NetworkManager een eigen subnet, DHCP/DNS en IPv4-NAT configureert. Start niet ook een los dnsmasq- of hostapd-proces op dezelfde interface. Controleer dat het subnet niet overlapt met het uplink-netwerk; kies indien nodig een vrije privé-range met ipv4.addresses in het hotspotprofiel. Geen vaste adressen uit een bestaande installatie zijn nodig.

## 8. Test

Op Debian:

```sh
nmcli device status
nmcli connection show --active
ip -br address
ip route
iw dev "$WIFI_IF" info
sudo iw dev "$WIFI_IF" station dump
sudo journalctl -u NetworkManager -b --no-pager -n 80
```

Verbind een eigen telefoon of laptop met de nieuwe SSID. Controleer:
- Het netwerk vraagt een wachtwoord en gebruikt WPA2.
- De client krijgt een IP, gateway en DNS via DHCP.
- De client kan de VM-gateway bereiken, DNS-resolutie werkt en een HTTPS-website opent.
- Uplink, TrueNAS-beheer en opslag blijven onafhankelijk werken via Ethernet.
- Een onbekende client wordt geweigerd zonder het wachtwoord.
- Herstart de VM en test opnieuw; pas autostart aan nadat de test slaagt.

Geen internet? Controleer eerst de default route en DNS vanuit Debian, daarna de hotspotconfiguratie en eventueel firewall/NAT. Geen DHCP? Kijk naar NetworkManager-logs en controleer of dnsmasq-base aanwezig is. Geen SSID? Controleer iw list, rfkill, regelgevingsregio en AP-modus; probeer een ander toegestaan 2,4 GHz-kanaal. Firmwarefout? Controleer het firmwarepakket en kernel-log, niet een willekeurige download. Onstabiel na VM-herstart? Sommige PCI-kaarten vereisen een reset die de hypervisor niet kan leveren.

## 9. Automatisch starten en stoppen

Na een geslaagde test: bewaar de passphrase in het lokale, door root beschermde NetworkManager-profiel met de verbindingeditor (geen GitHub-bestand). Test eerst een handmatige start zonder prompt. Zet daarna autoconnect aan en configureer eventueel Start on Boot voor de Debian-VM in TrueNAS.

```sh
sudo nmcli connection modify nas-hotspot connection.autoconnect yes
# Stoppen:
sudo nmcli connection modify nas-hotspot connection.autoconnect no
sudo nmcli connection down nas-hotspot
# Definitief verwijderen (alleen het eigen profiel):
sudo nmcli connection delete nas-hotspot
```

Schakel de VM uit en verwijder alleen het PCI-passthrough-apparaat uit de VM om terug te keren naar de oorspronkelijke hostopstelling. Verwijder geen zvol of NAS-pool. Controleer de bekabelde verbinding. Voor updates: gebruik reguliere Debian-updates in de VM en officiële TrueNAS-updates op de host. Herhaal de test na kernel- of hypervisorupdates.

## 10. Veiligheid: geen automatisch geïsoleerd gastnetwerk

NAT en wifi-clientisolatie alleen beschermen de beheerinterface of het LAN niet tegen alle hotspotclients. Deel de hotspot uitsluitend met vertrouwde clients totdat je een afzonderlijke VLAN/firewallpolicy hebt. Voor gasten: gebruik een daarvoor ingericht VLAN met firewall die toegang tot TrueNAS-beheer, SMB/NFS, SSH, andere private netwerken en routerbeheer weigert, maar noodzakelijke DNS/DHCP en internetverkeer toestaat. Test vanuit een echte gastclient. Maak geen port-forward naar de NAS of de VM. Deze gids installeert bewust geen generieke firewallregels die je beheerverbinding kunnen verbreken.

## 11. Privacy en rapporteren

Deze gids bevat uitsluitend algemene productidentificatie en fictieve voorbeelden, geen werkelijke netwerkconfiguratie of persoonsgegevens. Post nooit onbewerkte logs: verwijder MAC-adressen, serienummers, IP-adressen, hostnamen, gebruikersnamen, echte SSID's, sleutels, tokens, padnamen en back-upbestanden. Deel alleen benodigde geredigeerde foutmeldingen en algemene hardwaremodellen.

## Officiële bronnen
- [TrueNAS 25.10 VM's](https://www.truenas.com/docs/scale/25.10/scaletutorials/virtualmachines/)
- [TrueNAS PCI-passthrough](https://www.truenas.com/docs/scale/25.10/scaletutorials/virtualmachines/addmanagevmdevicesscale/#adding-a-pci-passthrough-device)
- [TrueNAS network bridge](https://www.truenas.com/docs/scale/25.10/scaletutorials/network/interfaces/settingupbridge/)
- [Linux Wireless iwlwifi](https://wireless.docs.kernel.org/en/latest/en/users/drivers/iwlwifi.html)
- [Debian firmware-iwlwifi](https://packages.debian.org/trixie/firmware-iwlwifi)
- [NetworkManager nmcli](https://networkmanager.pages.freedesktop.org/NetworkManager/NetworkManager/nmcli.html)
- [NetworkManager connection settings](https://networkmanager.pages.freedesktop.org/NetworkManager/NetworkManager/nm-settings-nmcli.html)
