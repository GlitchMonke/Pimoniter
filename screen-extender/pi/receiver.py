#!/usr/bin/env python3
"""Pi side: sit idle until the Mac connects, then decode and show its H.264 stream."""
import socket
import subprocess
import sys
import threading

PORT = 5599
GST = ["gst-launch-1.0", "-q",
       "fdsrc", "fd=0", "do-timestamp=true", "!",
       "h264parse", "!",
       "v4l2h264dec", "!",
       "kmssink", "sync=false"]


def log(*a):
    print(*a, file=sys.stderr, flush=True)


class Session:
    def __init__(self, conn):
        self.conn = conn
        self.proc = None
        self.closed = False
        self.lock = threading.Lock()
        self.thread = threading.Thread(target=self.run, daemon=True)

    def run(self):
        try:
            self.proc = subprocess.Popen(GST, stdin=subprocess.PIPE)
            log("stream started")
            while True:
                data = self.conn.recv(65536)
                if not data:
                    break
                self.proc.stdin.write(data)
                self.proc.stdin.flush()
        except OSError as e:
            log("stream error:", e)
        finally:
            self.close()
            log("stream ended")

    def close(self):
        with self.lock:
            if self.closed:
                return
            self.closed = True
        try:
            self.conn.shutdown(socket.SHUT_RDWR)
        except OSError:
            pass
        self.conn.close()
        if self.proc:
            try:
                self.proc.stdin.close()
            except OSError:
                pass
            self.proc.terminate()
            try:
                self.proc.wait(timeout=2)
            except subprocess.TimeoutExpired:
                self.proc.kill()
                self.proc.wait()


def main():
    srv = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
    srv.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
    srv.bind(("0.0.0.0", PORT))
    srv.listen(1)
    log("waiting for Mac on port", PORT)
    current = None
    while True:
        conn, addr = srv.accept()
        log("connection from", addr[0])
        if current:
            current.close()
            current.thread.join(timeout=3)
        conn.setsockopt(socket.IPPROTO_TCP, socket.TCP_NODELAY, 1)
        conn.setsockopt(socket.SOL_SOCKET, socket.SO_KEEPALIVE, 1)
        current = Session(conn)
        current.thread.start()


if __name__ == "__main__":
    main()
