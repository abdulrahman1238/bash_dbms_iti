#!/usr/bin/env bash

DBMS_MAX_COLUMNS=32

validation_is_identifier() {
    local value="${1-}"
    [[ "$value" =~ ^[A-Za-z][A-Za-z0-9_]{0,63}$ ]]
}


validation_is_integer() {
    local value="${1-}"
    [[ "$value" =~ ^-?[0-9]+$ ]]
}


validation_is_data_type() {
    case "${1-}" in
        int|string) return 0 ;;
        *) return 1 ;;
    esac
}


validation_is_string_value() {
    local value="${1-}"

    [[ -n "$value" && "$value" != *'|'* && \
       "$value" != *$'\r'* && "$value" != *$'\n'* ]]
}

validation_is_column_count() {
    local value="${1-}"
    local count=0

    [[ "$value" =~ ^[0-9]{1,2}$ ]] || return 1
    count=$((10#$value))
    (( count >= 1 && count <= DBMS_MAX_COLUMNS ))
}

validation_is_menu_selection() {
    local value="${1-}"
    local maximum="${2-}"
    local selected=0
    local max_value=0

    [[ "$value" =~ ^[0-9]{1,2}$ && "$maximum" =~ ^[0-9]{1,2}$ ]] || return 1
    selected=$((10#$value))
    max_value=$((10#$maximum))
    (( selected >= 1 && selected <= max_value ))
}

validation_is_value_for_type() {
    local data_type="${1-}"
    local value="${2-}"

    case "$data_type" in
        int)
            validation_is_integer "$value"
            ;;
        string)
            validation_is_string_value "$value"
            ;;
        *)
            return 1
            ;;
    esac
}
