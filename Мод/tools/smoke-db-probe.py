#!/usr/bin/env python3
"""CI-only end-to-end Pawn/MySQL/MariaDB probe. Never contacts production."""
import json
import os
import secrets
import socket
import struct
import subprocess
import sys
import time
from pathlib import Path

def tail(path):
    return path.read_text(encoding="utf-8", errors="replace") if path.exists() else ""

def main(binary, directory):
    amx = directory / "gamemodes/vostera_database_probe.amx"
    if not amx.is_file() or amx.stat().st_size < 100:
        raise RuntimeError("No compiled probe AMX")
    if not os.environ.get("VOSTERA_DB_CI_PASSWORD"):
        raise RuntimeError("CI disposable MariaDB password missing")
    # The file contains an environment reference, not an actual secret.
    ini = "host = 127.0.0.1\nuser = vostera_ci\ndatabase = vostera_ci\npassword = "
    ini += chr(36) + "{VOSTERA_DB_CI_PASSWORD}\n"
    (directory / "mysql.ini").write_text(ini, encoding="utf-8")
    (directory / "mysql.ini").chmod(0o600)
    with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as temp:
        temp.bind(("127.0.0.1", 0))
        port = temp.getsockname()[1]
    config = {
        "name": "VOSTERA DB Probe", "language": "Russian",
        "announce": False, "enable_query": True, "max_players": 10,
        "network": {"bind": "127.0.0.1", "port": port},
        "pawn": {"main_scripts": ["vostera_database_probe 1"],
                 "side_scripts": [], "legacy_plugins": []},
        "rcon": {"enable": False, "password": secrets.token_urlsafe(32)},
        "logging": {"enable": True, "file": "vostera-db-server.log"}
    }
    (directory / "config.json").write_text(json.dumps(config), encoding="utf-8")
    stdout = directory / "vostera-db-output.log"
    proc = None
    try:
        with stdout.open("wb") as log:
            proc = subprocess.Popen([str(binary)], cwd=directory,
                                    stdin=subprocess.PIPE, stdout=log,
                                    stderr=subprocess.STDOUT, start_new_session=True)
            q = b"SAMP" + socket.inet_aton("127.0.0.1") + struct.pack("<H", port) + b"i"
            found_udp = False
            began = time.monotonic()
            with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as udp:
                udp.settimeout(0.4)
                while time.monotonic() - began < 28:
                    if proc.poll() is not None:
                        raise RuntimeError("open.mp stopped before DB probe finished")
                    try:
                        udp.sendto(q, ("127.0.0.1", port))
                        raw, address = udp.recvfrom(2048)
                        if address == ("127.0.0.1", port) and raw[:11] == q:
                            found_udp = True
                            break
                    except socket.timeout:
                        time.sleep(0.1)
            if not found_udp:
                raise RuntimeError("open.mp did not respond to the UDP probe")
            print("OK: isolated open.mp responded to UDP query")
            marker = "VOSTERA-DBPROBE:PASS prepared-select"
            auth_marker = "VOSTERA-AUTHPROBE:PASS argon2id-hash-store-positive-negative"
            while time.monotonic() - began < 30:
                captured = tail(stdout) + "\n" + tail(directory / "vostera-db-server.log")
                if "VOSTERA-DBPROBE:FAIL" in captured or "VOSTERA-AUTHPROBE:FAIL" in captured:
                    raise RuntimeError("Database probe failed (see log)")
                if marker in captured and auth_marker in captured:
                    print("OK: Pawn callback read zero wallet/jobs from real MariaDB")
                    print("OK: Argon2id hash persisted, correct password accepted, wrong password rejected")
                    return
                if proc.poll() is not None:
                    raise RuntimeError("open.mp terminated before MySQL callback")
                time.sleep(0.2)
            raise RuntimeError("Pawn/MariaDB or Argon2id callback did not confirm both checks")
    finally:
        if proc is not None and proc.poll() is None:
            try:
                proc.stdin.write(b"exit\n")
                proc.stdin.flush()
                proc.wait(timeout=4)
            except (BrokenPipeError, OSError, subprocess.TimeoutExpired):
                proc.terminate()
                try:
                    proc.wait(timeout=3)
                except subprocess.TimeoutExpired:
                    proc.kill()
                    proc.wait()
        print("=== open.mp tail ===")
        print("\n".join((tail(stdout) + "\n" +
                         tail(directory / "vostera-db-server.log")).splitlines()[-70:]))

if __name__ == "__main__":
    if len(sys.argv) != 3:
        raise SystemExit("Usage: smoke-db-probe.py <omp-server> <temp-server-root>")
    main(Path(sys.argv[1]).resolve(), Path(sys.argv[2]).resolve())
