#!/usr/bin/env zsh

cd "$1" || exit 1
"$2" -c "$3" -o "$4" || exit 1

if [[ "$4" == /* ]]; then
    exe="$4"
else
    exe="./$4"
fi

"$exe" "${@:5}"
