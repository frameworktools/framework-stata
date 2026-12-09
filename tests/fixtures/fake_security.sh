#!/bin/sh
# A stand-in for macOS security(1), so logout tests never touch the real
# keychain. It logs each call to $FW_STUB_LOG and holds one entry: the older
# framework.pub service.
echo "$*" >> "$FW_STUB_LOG"
case "$*" in
  "find-generic-password -s framework.pub -a token -w") echo fw_legacy_keychain_token; exit 0 ;;
  "delete-generic-password -s framework.pub -a token") exit 0 ;;
esac
exit 44
