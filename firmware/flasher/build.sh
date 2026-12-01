#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
#
# Builds the box firmware and puts what ESP-IDF flashes (bootloader, partition table and app) next to the flashing
# page, with the offsets in manifest.json. Then serve the page:
#   python3 -m http.server 8000 --directory firmware/flasher
# and open http://localhost:8000 in Chrome or Edge.
if ! command -v idf.py >/dev/null; then
  . "${IDF_PATH:-$HOME/esp/esp-idf}/export.sh" >/dev/null
fi
set -euo pipefail
cd "$(dirname "$0")/.."
idf.py build
# The page must write exactly what ESP-IDF flashes, at the same offsets: the box's settings (NVS) sit between the
# partition table and the app, so an image that covers them would wipe a box on every update.
python3 - <<'CHECK'
import json
flash = json.load(open('build/flasher_args.json'))['flash_files']
want = {int(offset, 16): path.split('/')[-1] for offset, path in flash.items()}
got = {p['offset']: p['path'] for p in json.load(open('flasher/manifest.json'))['builds'][0]['parts']}
assert got == want, f'flasher/manifest.json writes {got}, but ESP-IDF flashes {want}'
CHECK
cp build/bootloader/bootloader.bin build/partition_table/partition-table.bin build/vroo_box.bin flasher/
