#!/usr/bin/env bash

ui_show_banner() {
    printf '\n'
    printf '%s\n' '========================================'
    printf '%s\n' '          BASH DATABASE SYSTEM'
    printf '%s\n' '========================================'
}

ui_show_main_menu() {
    ui_show_banner
    printf '%s\n' 'MAIN MENU' \
        '  1. Create Database' \
        '  2. List Databases' \
        '  3. Connect to Database' \
        '  4. Drop Database' \
        '  5. Exit'
    printf '\n'
}

ui_show_database_menu() {
    local database_name="${1-unknown}"

    printf '\n'
    printf '%s\n' '========================================'
    printf '          DATABASE: %s\n' "$database_name"
    printf '%s\n' '========================================'
    printf '%s\n' 'DATABASE MENU' \
        '  1. Create Table' \
        '  2. List Tables' \
        '  3. Drop Table' \
        '  4. Insert into Table' \
        '  5. Select from Table' \
        '  6. Delete from Table' \
        '  7. Update Table' \
        '  8. Disconnect / Back to Main Menu'
    printf '\n'
}

ui_read_line() {
    local prompt="${1-}"
    local destination="${2-}"
    local input_value=""

    if [[ -z "$destination" ]]; then
        return 2
    fi

    if ! IFS= read -r -p "$prompt" input_value; then
        return 1
    fi

    printf -v "$destination" '%s' "$input_value"
}

ui_confirm() {
    local prompt="${1:-Are you sure? [y/N]: }"
    local answer=""

    while true; do
        if ! IFS= read -r -p "$prompt" answer; then
            return 2
        fi

        case "${answer,,}" in
            y|yes)
                return 0
                ;;
            n|no|"")
                return 1
                ;;
            *)
                printf '%s\n' 'Please answer y or n.'
                ;;
        esac
    done
}

ui_show_database_list() {
    local database_name
    local index=1

    printf '\n%s\n' 'AVAILABLE DATABASES' '-------------------'

    if [[ "$#" -eq 0 ]]; then
        printf '%s\n' 'No databases found.'
        printf '\n'
        return 0
    fi

    for database_name in "$@"; do
        printf '  %d. %s\n' "$index" "$database_name"
        index=$((index + 1))
    done
    printf '\n'
}

ui_show_success() {
    printf 'Success: %s\n' "$*"
}

ui_show_error() {
    printf 'Error: %s\n' "$*" >&2
}

ui_show_info() {
    printf '%s\n' "$*"
}

ui_show_data_type_menu() {
    printf '%s\n' 'Select data type:' \
        '  1. int' \
        '  2. string'
}

ui_show_primary_key_choices() {
    local index=1
    local column_name=""
    local data_type=""

    printf '%s\n' 'Choose the primary-key column:'
    while (( $# >= 2 )); do
        column_name="$1"
        data_type="$2"
        shift 2
        printf '  %d. %s (%s)\n' "$index" "$column_name" "$data_type"
        index=$((index + 1))
    done
}

ui_show_table_list() {
    local table_name=""
    local index=1

    printf '\n%s\n' 'AVAILABLE TABLES' '----------------'

    if [[ "$#" -eq 0 ]]; then
        printf '%s\n' 'No tables found.'
        printf '\n'
        return 0
    fi

    for table_name in "$@"; do
        printf '  %d. %s\n' "$index" "$table_name"
        index=$((index + 1))
    done
    printf '\n'
}

