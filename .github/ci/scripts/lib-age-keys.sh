#!/bin/bash
# Sourced by the tests that make throwaway age keys. age_each_kind runs such a test once with
# post-quantum keys and once with classic ones, and age_keygen makes a key of the kind the run tests.
# Not named `test-*`, so `make test` does not run it as a test.
#
# age has two kinds of keys. Post-quantum hybrid ones (ML-KEM-768 + X25519: `age1pq1` recipients,
# `AGE-SECRET-KEY-PQ-1` identities) came in age 1.3.0, behind `age-keygen -pq`, and are what
# `age-keygen` makes by default since 1.4.0, which warns on every use of a classic key. Classic
# X25519 ones (`age1` recipients, `AGE-SECRET-KEY-1` identities) were the only kind before 1.3.0,
# and are `-pq=false` since. Every key the repository uses has been post-quantum since 2026-12-15,
# and every device refuses classic ones (AGE_PQC_REQUIRED=YES), but the scripts that handle a key
# take either kind, so every test of such a script runs with both: the post-quantum run as every
# device runs, the classic one with age allowed to use classic keys.

# The line holding an identity's secret half, of either kind, for `grep -E`.
AGE_SECRET_KEY_RE='^AGE-SECRET-KEY-(PQ-)?1'

# age_each_kind <test name>: in a run without AGE_KEY_KIND, runs the calling test again once per
# kind of key, with AGE_KEY_KIND naming it (`pq` or `classic`), and exits with the combined status;
# inside such a run, it exports the AGE_PQC_REQUIRED the kind runs under and returns, and the test
# goes on: YES for post-quantum keys, as on every device, and ALLOW_INSECURE for classic ones, which
# YES refuses. Neither run takes the value from the shell that started the test, whose ~/.zshenv
# exports YES. `AGE_KEY_KIND=pq bash <test>` runs one kind alone. An age-keygen that knows no -pq
# (one older than 1.3.0) makes classic keys alone: the post-quantum run is then skipped on a
# workstation, and fails on CI, where a skip would pass a job that tested nothing.
age_each_kind() {
    local name="$1" kind status=0 help
    help="$(age-keygen --help 2>&1)" || true
    if [[ "$help" == *-pq* ]]; then
        _AGE_KNOWS_PQ=1
    else
        _AGE_KNOWS_PQ=0
    fi
    if [[ -n "${AGE_KEY_KIND:-}" ]]; then
        if [[ "$AGE_KEY_KIND" == pq ]]; then
            export AGE_PQC_REQUIRED=YES
        else
            export AGE_PQC_REQUIRED=ALLOW_INSECURE
        fi
        return 0
    fi

    for kind in pq classic; do
        if [[ "$kind" == pq && "$_AGE_KNOWS_PQ" == 0 ]]; then
            if [[ -n "${CI:-}" ]]; then
                echo "[$name] FAIL: age-keygen makes no post-quantum keys; age 1.3.0 or later does" >&2
                status=1
            else
                echo "[$name] SKIP: post-quantum keys: age-keygen makes none; age 1.3.0 or later does" >&2
            fi
            continue
        fi
        echo "[$name] with $([[ "$kind" == pq ]] && echo post-quantum || echo classic) keys:" >&2
        AGE_KEY_KIND="$kind" bash "$0" || status=1
    done
    exit "$status"
}

# age_keygen <file>: writes a new identity of the kind this run tests to <file>. The kind is named
# with -pq whenever age-keygen knows it, so that it never depends on the version's default, and a
# post-quantum run on an age-keygen without it fails rather than test classic keys under that name.
age_keygen() {
    local file="$1"
    if [[ "$_AGE_KNOWS_PQ" == 1 ]]; then
        age-keygen -pq="$([[ "$AGE_KEY_KIND" == pq ]] && echo true || echo false)" -o "$file" 2>/dev/null
    elif [[ "$AGE_KEY_KIND" == classic ]]; then
        age-keygen -o "$file" 2>/dev/null
    else
        echo "age_keygen: age-keygen makes no post-quantum keys; age 1.3.0 or later does" >&2
        return 1
    fi
}
