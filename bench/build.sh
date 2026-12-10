#!/bin/sh
# Build steps for every provider. The ::bench:: markers delimit the install and build phases in the build log.
set -eu

# Each marker carries the wall-clock time in epoch milliseconds, so a parser does not depend on the time at which
# the provider received the log line. A `date` without %N (BusyBox) falls back to whole seconds.
mark() {
  now="$(date +%s%3N)"
  case "$now" in *[!0-9]*) now="$(date +%s)000" ;; esac
  printf '::bench::%s %s%s\n' "$1" "$now" "${2:+ $2}"
}

install() {
  mark install_start
  # Railpack sets VIRTUAL_ENV and copies that venv into the image, but only its default install step creates it.
  # Render and the Dockerfiles have the venv already, so this is a no-op there.
  if [ -n "${VIRTUAL_ENV:-}" ] && [ ! -x "$VIRTUAL_ENV/bin/python" ]; then
    python -m venv "$VIRTUAL_ENV"
  fi
  "${VIRTUAL_ENV:+$VIRTUAL_ENV/bin/}python" -m pip install --disable-pip-version-check --require-hashes -r requirements.txt
  mark install_done
}

# Python has no compile step that the app needs. The closest equivalent is the bytecode compile of the app
# sources, plus the commit file that /version serves.
# The CPU and memory that the build can use (see "Builder resources" in the harness guide interpreting-results.md). It
# reads only files and never fails the build; the harness leaves its time out of the totals.
probe() {
  mark probe_start
  cpus="$(nproc 2>/dev/null || getconf _NPROCESSORS_ONLN 2>/dev/null || true)"
  cpu_max="$(cat /sys/fs/cgroup/cpu.max 2>/dev/null ||
    echo "$(cat /sys/fs/cgroup/cpu/cpu.cfs_quota_us 2>/dev/null || true) $(cat /sys/fs/cgroup/cpu/cpu.cfs_period_us 2>/dev/null || true)")"
  mem_max="$(cat /sys/fs/cgroup/memory.max 2>/dev/null || cat /sys/fs/cgroup/memory/memory.limit_in_bytes 2>/dev/null || true)"
  mem_kb="$(awk '/^MemTotal:/ { print $2 }' /proc/meminfo 2>/dev/null || true)"
  model="$(awk -F': ' '/^model name/ { print $2; exit }' /proc/cpuinfo 2>/dev/null | tr -d '"\\' || true)"
  mark probe_done "$(printf '{"nproc":"%s","cpu_max":"%s","mem_total_kb":"%s","mem_max":"%s","cpu_model":"%s"}' \
    "$cpus" "$cpu_max" "$mem_kb" "$mem_max" "$model")"
}

build() {
  probe
  mark build_start
  python -m compileall -q apps config helpers manage.py
  write_commit
  mark build_done
}

# The deployed commit comes from the build environment, so an old deployment keeps reporting its own commit.
# BENCH_COMMIT is for builds without a provider variable (Fly, local); git is the last resort.
write_commit() {
  commit="${BENCH_COMMIT:-${RENDER_GIT_COMMIT:-${RAILWAY_GIT_COMMIT_SHA:-${VERCEL_GIT_COMMIT_SHA:-}}}}"
  if [ -z "$commit" ]; then
    commit="$(git rev-parse HEAD 2>/dev/null || printf 'unknown')"
  fi
  printf '%s\n' "$commit" > .build-commit
}

case "${1:-all}" in
  install) install ;;
  build) build ;;
  all) install; build ;;
  *) printf 'Usage: %s {install|build|all}\n' "$0" >&2; exit 2 ;;
esac
