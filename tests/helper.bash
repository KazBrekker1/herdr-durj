setup_durj() {
  DURJ_ROOT="$(cd "$(dirname "$BATS_TEST_FILENAME")/.." && pwd)"
  export DURJ_ROOT
  export PATH="$DURJ_ROOT/tests/stubs:$PATH"
  export DURJ_STUB_LOG="$BATS_TEST_TMPDIR/stub.log"
  export DURJ_CACHE_DIR="$BATS_TEST_TMPDIR/cache"
  export DURJ_STATE_FILE="$BATS_TEST_TMPDIR/state.json"
  : > "$DURJ_STUB_LOG"
}
