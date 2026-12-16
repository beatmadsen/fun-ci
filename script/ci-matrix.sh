#!/usr/bin/env bash
# Runs the gate as CI does (frozen lockfile, the lockfile's Bundler, the gems in
# vendor/bundle, the Rust
# rust-toolchain.toml pins) on each Ruby in .github/workflows/ci.yml, in a
# clean Linux container per Ruby. The toolchain is cached in the Docker volume
# fun-ci-rust; the renderer is built afresh in each container. Prints the host's
# load averages first, each Ruby's seconds and, at the start and the end of its
# run, how long a fixed loop took in the Docker VM with the VM's load and
# pressure, and for a red one the tests that failed, so a red run says how busy
# the machine was and how long it took.
# Usage: script/ci-matrix.sh [ruby-version...]   (default: the CI matrix)
set -euo pipefail
root=$(cd "$(dirname "$0")/.." && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
cd "$root"
git ls-files -co --exclude-standard | COPYFILE_DISABLE=1 tar --no-xattrs -czf "$work/src.tgz" -T - 2>/dev/null \
  || git ls-files -co --exclude-standard | tar -czf "$work/src.tgz" -T -
cat > "$work/gate.sh" <<'SH'
set -eo pipefail
# How long a fixed loop takes by the wall clock (about 320 ms on a VM the host schedules freely: the VM's own
# figures can't show a host that starves it), the VM's load, and the share of the last 10 s, 60 s and 300 s in
# which some task waited for CPU, memory or I/O.
vm() {
  local began i=0
  began=$(date +%s%N)
  while [ "$i" -lt 200000 ]; do i=$((i + 1)); done
  echo "VM at the $1: fixed loop $(( ($(date +%s%N) - began) / 1000000 )) ms; load $(cut -d' ' -f1-3 /proc/loadavg);$(for kind in cpu memory io; do
    printf ' %s %s;' "$kind" "$(head -1 "/proc/pressure/$kind" 2>/dev/null | sed -E 's/some |avg[0-9]+=| total=.*//g')"
  done)"
}
vm start
trap 'vm end' EXIT
export RUSTUP_HOME=/rust/rustup CARGO_HOME=/rust/cargo PATH="/rust/cargo/bin:$PATH"
command -v rustup >/dev/null || curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs \
  | sh -s -- -y --no-modify-path --default-toolchain none --profile minimal >/dev/null
mkdir /app && cd /app && tar -xzf /src/src.tgz 2>/dev/null
rustup toolchain install >/dev/null
git init -q . && git add -A >/dev/null && git -c user.name=ci -c user.email=ci@example.invalid commit -qm snapshot
gem install bundler -v "$(tail -1 Gemfile.lock | tr -d ' ')" --no-document >/dev/null
bundle config set frozen true >/dev/null
# As ruby/setup-ruby's bundler-cache does in CI: the gems inside the checkout.
bundle config set path vendor/bundle >/dev/null
bundle install --quiet
bundle exec rake
SH
versions=("$@")
if [ ${#versions[@]} -eq 0 ]; then
  read -r -a versions <<< "$(ruby -ryaml -e 'puts YAML.safe_load_file(".github/workflows/ci.yml").dig("jobs", "gate", "strategy", "matrix", "ruby").join(" ")')"
fi
status=0
echo "Host load averages at the start: $(uptime | sed 's/.*load averages*: *//')"
for version in "${versions[@]}"; do
  started=$SECONDS
  if docker run --rm -v "$work:/src:ro" -v fun-ci-rust:/rust "ruby:$version" bash /src/gate.sh > "$work/$version.log" 2>&1; then
    echo "Ruby $version: green in $((SECONDS - started)) s ($(grep -E 'runs,' "$work/$version.log"))"
  else
    echo "Ruby $version: RED after $((SECONDS - started)) s"; status=1
    grep -E '^[A-Za-z0-9_:]+#test_[^ ]+( \[.*\])?:$' "$work/$version.log" | sort -u || true
    tail -40 "$work/$version.log"
  fi
  grep -E '^VM at the ' "$work/$version.log" | sed 's/^/  /' || true
done
exit $status
