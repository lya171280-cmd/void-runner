#!/usr/bin/env python3
"""Serve the exported web build (builds/web) at http://localhost:8000/VoidRunner.html"""
import http.server
import os
import socketserver

PORT = 8000
ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "builds", "web")


class Handler(http.server.SimpleHTTPRequestHandler):
    def __init__(self, *a, **kw):
        super().__init__(*a, directory=ROOT, **kw)

    def end_headers(self):
        self.send_header("Cross-Origin-Opener-Policy", "same-origin")
        self.send_header("Cross-Origin-Embedder-Policy", "require-corp")
        self.send_header("Cross-Origin-Resource-Policy", "cross-origin")
        super().end_headers()

    def log_message(self, *a):
        pass


socketserver.TCPServer.allow_reuse_address = True
with socketserver.TCPServer(("0.0.0.0", PORT), Handler) as httpd:
    print(f"Void Runner ➜ http://localhost:{PORT}/VoidRunner.html")
    httpd.serve_forever()
