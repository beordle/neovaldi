#!/usr/bin/env python3
"""Zero-cache static HTTP server for NeoValdi WebGPU + Wasm development."""
import http.server
import os
import sys

class NoCacheHandler(http.server.SimpleHTTPRequestHandler):
    # Keep-alive: a page load is some twenty requests, and a browser reuses its six connections
    # for them instead of opening one each. Every response here carries a Content-Length.
    protocol_version = "HTTP/1.1"

    def end_headers(self):
        self.send_header("Cache-Control", "no-store, no-cache, must-revalidate, max-age=0")
        self.send_header("Pragma", "no-cache")
        self.send_header("Expires", "0")
        super().end_headers()

if __name__ == "__main__":
    web_dir = sys.argv[1] if len(sys.argv) > 1 else os.path.join(os.path.dirname(__file__), "..", "web")
    port = int(sys.argv[2]) if len(sys.argv) > 2 else 8765
    os.chdir(web_dir)
    http.server.ThreadingHTTPServer.allow_reuse_address = True
    with http.server.ThreadingHTTPServer(("127.0.0.1", port), NoCacheHandler) as httpd:
        print(f"[NeoValdi WebGPU] Serving {os.getcwd()} on http://127.0.0.1:{port}/ (Cache-Control: no-store)", flush=True)
        httpd.serve_forever()
