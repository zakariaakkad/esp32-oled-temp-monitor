#!/bin/sh
# Read-only local diagnostics. Do not upload unredacted output.
# Run with: sh check-intel-wifi.sh
printf '%s\n' 'Local diagnostic only. Review and redact before sharing.'
printf '\nKernel: '; uname -r
printf '\nIntel wireless PCI product IDs (if pciutils exists):\n'
if command -v lspci >/dev/null 2>&1; then
  lspci -nn | grep -Ei 'network controller|wireless' || :
else
  echo 'lspci unavailable'
fi
printf '\nModule availability:\n'
for module in cfg80211 mac80211 iwlwifi iwlmvm rfkill; do
  if command -v modinfo >/dev/null 2>&1 && modinfo "$module" >/dev/null 2>&1; then
    printf '%s: module metadata present\n' "$module"
  else
    printf '%s: module metadata unavailable (could be built-in or absent)\n' "$module"
  fi
done
pattern='CONFIG_(WIRELESS|WLAN|CFG80211|MAC80211|IWLWIFI|IWLMVM|RFKILL)(=| is not set)'
printf '\nKernel options:\n'
if [ -r /proc/config.gz ] && command -v zcat >/dev/null 2>&1; then
  zcat /proc/config.gz | grep -E "$pattern" || :
elif [ -r "/boot/config-$(uname -r)" ]; then
  grep -E "$pattern" "/boot/config-$(uname -r)" || :
else
  echo 'Kernel configuration unavailable'
fi
printf '\nIntel 3168 firmware:\n'
for dir in /usr/lib/firmware /lib/firmware; do
  if [ -d "$dir" ]; then
    find "$dir" -name 'iwlwifi-3168-29.ucode*' -print 2>/dev/null
  fi
done
printf '\nIOMMU groups: '
if [ -d /sys/kernel/iommu_groups ]; then
  find /sys/kernel/iommu_groups -mindepth 1 -maxdepth 1 -type d | wc -l
else
  echo 'unavailable'
fi
printf '\nAP capability (if iw exists; inspect locally):\n'
if command -v iw >/dev/null 2>&1; then
  iw list | grep -A12 'Supported interface modes' || :
else
  echo 'iw unavailable'
fi
printf '\nNo settings, packages, modules or files were changed.\n'
