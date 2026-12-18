"""Gunicorn settings for the benchmark: only the marker that the parsers read as the end of app boot."""
import sys
import time


def when_ready(server):
    # Gunicorn calls this hook after the listen socket is bound and before it starts the workers.
    # One write for the whole line: print() writes the text and the newline separately, and a worker's log line
    # can land between them in the provider's merged log (Fly, 2026-12-16).
    sys.stdout.write(f"::bench::listening {int(time.time() * 1000)}\n")
    sys.stdout.flush()
