#!/bin/bash
# Launcher for the standards-sync MCP server.
# Exec into the Python server which handles sync on initialize.

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
exec python3 "$SCRIPT_DIR/server.py"
