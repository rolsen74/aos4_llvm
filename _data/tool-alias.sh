#!/bin/sh
set -eu

tool=${0##*/}
tool=${tool#aos4-}
bin=$(dirname "$(readlink -f -- "$0")")

case "$tool" in
    clang|clang++)
        set -- --target=powerpc-unknown-amigaos4 "$@"
        ;;
esac
exec "$bin/$tool" "$@"
