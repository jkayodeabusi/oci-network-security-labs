#!/bin/bash
# Tiny web server on 8080 with /health, for curl, load balancer health checks and Path Analyzer.
systemctl disable --now firewalld
cat > /opt/app.py <<'PY'
import http.server, socket
class H(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        self.send_response(200)
        self.end_headers()
        self.wfile.write(f"{socket.gethostname()} ok {self.path}\n".encode())
http.server.ThreadingHTTPServer(("", 8080), H).serve_forever()
PY
cat > /etc/systemd/system/labapp.service <<'UNIT'
[Unit]
Description=lab web app on 8080
After=network-online.target
[Service]
ExecStart=/usr/bin/python3 /opt/app.py
Restart=always
[Install]
WantedBy=multi-user.target
UNIT
systemctl daemon-reload
systemctl enable --now labapp
