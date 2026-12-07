#!/bin/bash
# Link every Eldan UI addon folder into the Bezgelor Wine prefix's Addons folder (Linux test box).
A=${WILDSTAR_ADDONS:-$HOME/.local/share/bezgelor/prefix/drive_c/users/steamuser/AppData/Roaming/NCSOFT/WildStar/Addons}
cd "$(dirname "$(readlink -f "$0")")"
for d in EldanUI*/; do ln -sfn "$PWD/${d%/}" "$A/${d%/}" && echo "linked ${d%/}"; done
