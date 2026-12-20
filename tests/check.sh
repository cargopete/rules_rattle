#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
bazel=${BAZEL:-bazel}
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

"$bazel" build --nobuild //...
"$bazel" aquery 'mnemonic("Rattle.*", //examples/proved)' > "$tmp/actions"
for step in Contracts Theorem Verdict; do
    grep -q "^  Mnemonic: Rattle$step$" "$tmp/actions"
done

fixture=(--@rattle//bazel:rattle=//tests:driver --symlink_prefix=fixture- --platform_suffix=-fixture --nocache_test_results)
"$bazel" test "${fixture[@]}" --test_output=errors //tests:fixture_test //examples/app:check //examples/app:mir \
    //tests/upstream:check //tests/upstream:mir //tests/upstream:fixture_test
for file in app/app.rti app/app.rtc answer/answer.rti answer/answer.rtc app/app.rtm answer/answer.rtm; do
    test -s "fixture-bin/examples/$file"
done
for ext in rti rtc rtm; do
    test -s "fixture-bin/tests/upstream/consumer.$ext"
done
# The fixture prints "fixture", so the real output assertion must reject it.
if "$bazel" test "${fixture[@]}" //examples/app:app_test > "$tmp/negative" 2>&1; then
    echo "incorrect stdout accepted" >&2
    exit 1
fi
grep -q '^+fixture$' fixture-testlogs/examples/app/app_test/test.log

# Cross-check the example's Rust dialect source with a separate compiler.
rustc --edition=2024 --test examples/answer/src/lib.rs -o "$tmp/unit"
"$tmp/unit"
rustc --edition=2024 --crate-name answer --crate-type lib examples/answer/src/lib.rs -o "$tmp/libanswer.rlib"
rustc --edition=2024 examples/app/src/main.rs --extern answer="$tmp/libanswer.rlib" -o "$tmp/app"
"$tmp/app" > "$tmp/actual"
printf '42\n' | diff -u - "$tmp/actual"
