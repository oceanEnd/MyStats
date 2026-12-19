#!/usr/bin/env python3
"""Exercise one local Host. Omit --port only for a manual live test."""

import argparse
import json
import socket
import time


def request(port, *parts):
    with socket.create_connection(("127.0.0.1", port), timeout=5) as connection:
        for i, part in enumerate(parts):
            if i:
                time.sleep(0.05)
            connection.sendall(part)
        response = bytearray()
        while True:
            try:
                chunk = connection.recv(8192)
            except ConnectionResetError:
                # The Host can cancel a rejected request with unread input.
                break
            if not chunk:
                break
            response.extend(chunk)
            assert len(response) <= 70_000
        return bytes(response)


def check(port):
    host = f"Host: 127.0.0.1:{port}\r\n".encode()
    get = b"GET /snapshot HTTP/1.1\r\n"
    response = request(port, b"GET /snap", b"shot HTTP/1.1\r\n" + host + b"\r\n")
    headers, body = response.split(b"\r\n\r\n", 1)
    assert headers.startswith(b"HTTP/1.1 200 OK")
    assert b"Cache-Control: no-store" in headers
    assert f"Content-Length: {len(body)}".encode() in headers
    snapshot = json.loads(body)
    assert snapshot["version"] == 1
    assert 0 <= snapshot["cpu"]["utilization"] <= 1
    assert 0 < snapshot["memory"]["used"] <= snapshot["memory"]["total"]

    rejected = [
        b"POST /snapshot HTTP/1.1\r\n" + host,
        b"GET /unknown HTTP/1.1\r\n" + host,
        get,
        get + b"Host: invalid.example\r\n",
        get + host + host,
        get + host + b"Origin: https://invalid.example\r\n",
        get + host + b"Transfer-Encoding: chunked\r\n",
        get + host + b"Content-Length: 42\r\n",
    ]
    for message in rejected:
        assert request(port, message + b"\r\n").startswith(b"HTTP/1.1 404"), message

    prefix = get + host + b"X-Padding: "
    exact = prefix + b"x" * (4096 - len(prefix) - 4) + b"\r\n\r\n"
    assert request(port, exact).startswith(b"HTTP/1.1 200")
    assert request(port, b"X" * 4097) == b""
    started = time.monotonic()
    assert request(port, b"GET /") == b""
    assert 2 <= time.monotonic() - started < 5
    print("PASS fragmented GET, snapshot ranges, method, path, host, origin, size limit and idle timeout")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--port", type=int, default=49761)
    check(parser.parse_args().port)
