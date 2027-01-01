"""Minimal static server for StructLab Flutter Web PWA on Google Cloud Run."""
import functools
import http.server
import mimetypes
import os
import socketserver

mimetypes.add_type("application/wasm", ".wasm")
mimetypes.add_type("application/manifest+json", ".json")
mimetypes.add_type("text/javascript", ".js")

WEB_DIR = os.path.join(os.path.dirname(os.path.abspath(__file__)), "web")
PORT = int(os.environ.get("PORT", "8080"))


class PwaHandler(http.server.SimpleHTTPRequestHandler):
    def end_headers(self):
        path = self.path.split("?", 1)[0]
        if path in ("", "/") or path.endswith((
            ".html",
            ".js",
            ".json",
            ".png",
        )):
            # Ensure iPhone Safari always fetches the latest build & icons.
            self.send_header("Cache-Control", "no-store, no-cache, must-revalidate, max-age=0")
            self.send_header("Pragma", "no-cache")
            self.send_header("Expires", "0")
        else:
            self.send_header("Cache-Control", "public, max-age=86400")
        super().end_headers()

    def do_GET(self):
        rel = self.path.split("?", 1)[0].lstrip("/")
        target = os.path.join(WEB_DIR, rel)
        if rel and not os.path.exists(target) and "." not in os.path.basename(rel):
            self.path = "/index.html"
        return super().do_GET()


if __name__ == "__main__":
    handler = functools.partial(PwaHandler, directory=WEB_DIR)
    socketserver.TCPServer.allow_reuse_address = True
    with socketserver.TCPServer(("0.0.0.0", PORT), handler) as httpd:
        print(f"Serving StructLab PWA from {WEB_DIR} on port {PORT}", flush=True)
        httpd.serve_forever()
