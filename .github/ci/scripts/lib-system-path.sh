#!/bin/bash
# Sourced by the tests that run a script with nothing of the developer's on PATH. Sets SYSTEM_PATH:
# the system's own directories, which such a PATH holds behind the test's stubs.
#
# /usr/bin and /bin hold bash and the base tools on most Linux systems, but not on Termux: there
# /usr does not exist, /bin is Android's /system/bin (toybox, with no bash, git, jq or zsh), and the
# tools live in $PREFIX/bin. So the directory of the bash running the test goes first wherever it is
# neither, and a `bash` looked up through such a PATH is the one running the test. Elsewhere this is
# /usr/bin:/bin unchanged. Not named `test-*`, so `make test` does not run it as a test.

SYSTEM_PATH=/usr/bin:/bin
if [[ ":$SYSTEM_PATH:" != *":${BASH%/*}:"* ]]; then
    SYSTEM_PATH="${BASH%/*}:$SYSTEM_PATH"
fi
