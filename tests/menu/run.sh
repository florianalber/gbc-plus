#!/bin/sh
# Menu, picture sizes, data slots and info text of both cores against each other and against
# core_top.sv (check.py says what exactly). Needs python3.
set -e
cd "$(dirname "$0")"
python3 check.py
