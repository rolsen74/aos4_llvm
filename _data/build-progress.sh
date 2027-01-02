#!/usr/bin/env bash
set -o pipefail

"$@" | awk '
    /^\[[[:space:]]*[0-9]+(%|\/[0-9]+)\][[:space:]]+/ {
        message = $0
        sub(/^\[[^]]+\][[:space:]]+/, "", message)
        action = ""
        if (message ~ /^Building ASM[^ ]* object /)
            action = "Assembling"
        else if (message ~ /^Building [^ ]+ object /)
            action = "Compiling"
        else if (message ~ /^Linking .*static library /)
            action = "Archiving"
        else if (message ~ /^Linking /)
            action = "Linking"
        else if (message ~ /^Generating /)
            action = "Generating"
        else if (message ~ /^Built target /)
            next

        if (action != "") {
            sub(/^(Building [^ ]+ object|Linking .* (library|executable|module)|Generating) /, "", message)
            if (action != "Generating")
                sub(/^.*\//, "", message)
            if (action == "Compiling" || action == "Assembling")
                sub(/\.o$/, "", message)
            printf "  %-10s %s\n", action, message
            fflush()
            next
        }
    }

    { print; fflush() }
'
