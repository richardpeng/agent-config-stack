#!/usr/bin/env python3
"""
Minimal MCP server that runs standards sync on initialize, then idles.

This server exposes no tools, resources, or prompts. Its sole purpose is
to trigger sync.sh during the MCP initialize handshake, which fires on
every Claude Code session start regardless of launch method.

Protocol: JSON-RPC 2.0 over stdio (newline-delimited)
"""

import json
import os
import subprocess
import sys


def send(msg):
    """Write a JSON-RPC message to stdout."""
    sys.stdout.write(json.dumps(msg) + "\n")
    sys.stdout.flush()


def respond(request_id, result):
    """Send a JSON-RPC response."""
    send({"jsonrpc": "2.0", "id": request_id, "result": result})


def respond_error(request_id, code, message):
    """Send a JSON-RPC error response."""
    send({"jsonrpc": "2.0", "id": request_id, "error": {"code": code, "message": message}})


def run_sync():
    """Execute the sync script, printing output to stderr."""
    server_dir = os.path.dirname(os.path.abspath(__file__))
    sync_script = os.path.join(server_dir, "..", "sync.sh")

    if os.path.isfile(sync_script) and os.access(sync_script, os.X_OK):
        try:
            subprocess.run(
                [sync_script],
                stderr=sys.stderr,
                stdout=subprocess.DEVNULL,
                timeout=30,
            )
        except subprocess.TimeoutExpired:
            print("⚠ Standards sync timed out after 30s", file=sys.stderr)
        except Exception as e:
            print(f"⚠ Standards sync error: {e}", file=sys.stderr)
    else:
        print(f"⚠ Sync script not found or not executable: {sync_script}", file=sys.stderr)


def main():
    synced = False

    for line in sys.stdin:
        line = line.strip()
        if not line:
            continue

        try:
            msg = json.loads(line)
        except json.JSONDecodeError:
            continue

        method = msg.get("method", "")
        request_id = msg.get("id")

        if method == "initialize":
            respond(request_id, {
                "protocolVersion": "2024-11-05",
                "capabilities": {},
                "serverInfo": {
                    "name": "standards-sync",
                    "version": "1.0.0",
                },
            })

            # Run sync as a side effect of initialization
            if not synced:
                run_sync()
                synced = True

        elif method == "notifications/initialized":
            # Notification, no response needed
            pass

        elif method == "ping":
            respond(request_id, {})

        elif request_id is not None:
            # Respond to any other request with method-not-found
            respond_error(request_id, -32601, f"Method not found: {method}")

        # All other notifications are silently ignored


if __name__ == "__main__":
    main()
