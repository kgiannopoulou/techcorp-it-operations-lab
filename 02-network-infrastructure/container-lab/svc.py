#!/usr/bin/env python3
"""Tiny TCP listeners for the TechCorp container lab.

Usage: svc.py NAME ADDR:PORT [ADDR:PORT ...]
Every connection gets one line back: "<NAME> <ADDR:PORT> seen-from <client-ip>",
which lets the lab prove both reachability and NAT (the source address the
server saw).
"""
import socket
import sys
import threading


def serve(name, addr, port):
    s = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
    s.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
    s.bind((addr, port))
    s.listen(16)
    while True:
        conn, peer = s.accept()
        try:
            conn.sendall(f"{name} {addr}:{port} seen-from {peer[0]}\n".encode())
        finally:
            conn.close()


def main():
    name = sys.argv[1]
    threads = []
    for spec in sys.argv[2:]:
        addr, port = spec.rsplit(":", 1)
        t = threading.Thread(target=serve, args=(name, addr, int(port)), daemon=True)
        t.start()
        threads.append(t)
    for t in threads:
        t.join()


if __name__ == "__main__":
    main()
