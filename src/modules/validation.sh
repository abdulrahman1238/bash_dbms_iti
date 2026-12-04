#!/usr/bin/env bash
# Domain/input validation for Bash DBMS.
# This module does not read user input or access the filesystem.

# The first version intentionally caps table width to keep interactive schema
# creation manageable and terminal output readable. Increase this in one place
# if the project requirements change.
DBMS_MAX_COLUMNS=32

# Return 0 when a name is a valid database/table/column identifier.
# Rule: 1-64 ASCII characters; starts with a letter; then letters, digits,
# or underscores. storage.sh repeats this check as a filesystem safety guard.
validation_is_identifier() {
    local value="${1-}"
    [[ "$value" =~ ^[A-Za-z][A-Za-z0-9_]{0,63}$ ]]
}

# Return 0 when value is a decimal whole number in the supported integer
# representation. A leading minus sign is allowed; plus signs and decimals
# are not. No arithmetic conversion is performed, so huge values are safe to
# validate here and do not overflow Bash arithmetic.
validation_is_integer() {
    local value="${1-}"
    [[ "$value" =~ ^-?[0-9]+$ ]]
}

# Return 0 only for one of the two data types supported by version one.
validation_is_data_type() {
    case "${1-}" in
        int|string) return 0 ;;
        *) return 1 ;;
    esac
}

# Return 0 when the supplied string can be safely stored in the current
# delimiter-based row format. Empty fields, '|', CR, and LF are unsupported.
# Spaces and backslashes are allowed and preserved by read -r.
validation_is_string_value() {
    local value="${1-}"

    [[ -n "$value" && "$value" != *'|'* && \
       "$value" != *$'\r'* && "$value" != *$'\n'* ]]
}

# Validate a user-entered positive column count. The application supports
# 1..DBMS_MAX_COLUMNS. The length guard prevents unsafe arithmetic on huge
# strings; 10# ensures values such as 08 are interpreted as decimal.
validation_is_column_count() {
    local value="${1-}"
    local count=0

    [[ "$value" =~ ^[0-9]{1,2}$ ]] || return 1
    count=$((10#$value))
    (( count >= 1 && count <= DBMS_MAX_COLUMNS ))
}

# Return 0 when selection is a decimal integer in the inclusive range 1..max.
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

# Validate one value using its declared column type.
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
