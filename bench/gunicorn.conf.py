"""Gunicorn settings for the benchmark: only the marker that the parsers read as the end of app boot."""
import os
import sys
import time


def when_ready(server):
    # Gunicorn calls this hook after the listen socket is bound and before it starts the workers.
    now = int(time.time() * 1000)
    # One write for the whole line: print() writes the text and the newline separately, and a worker's log line
    # can land between them in the provider's merged log (Fly, 2026-12-16).
    sys.stdout.write(f"::bench::listening {now}\n")
    sys.stdout.flush()
    # The workers inherit it, and the app prints the marker again on its first /version request (config/urls.py).
    os.environ["BENCH_LISTENING_MS"] = str(now)
