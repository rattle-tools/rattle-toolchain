#!/usr/bin/env bash
# Shared helpers for tests. Source, don't execute.
pass() { printf 'PASS %s\n' "$*"; }
fail() { printf 'FAIL %s\n' "$*" >&2; exit 1; }
