#!/usr/bin/env bash
DBMS_RC_OK=0
DBMS_RC_INVALID_NAME=2
DBMS_RC_ALREADY_EXISTS=3
DBMS_RC_NOT_FOUND=4
DBMS_RC_IO_ERROR=5
DBMS_RC_ALREADY_CONNECTED=6
DBMS_RC_CONNECTED_DATABASE=7
DBMS_RC_CORRUPT_DATABASE=8
DBMS_RC_NOT_CONFIGURED=9

DBMS_PROJECT_ROOT="${DBMS_PROJECT_ROOT:-}"
DBMS_DATA_DIR="${DBMS_DATA_DIR:-}"
DBMS_DATABASES_DIR="${DBMS_DATABASES_DIR:-}"

storage_configure() {
    local requested_root="${1-}"
    local resolved_root=""

    if [[ -z "$requested_root" || ! -d "$requested_root" ]]; then
        return "$DBMS_RC_NOT_CONFIGURED"
    fi

    resolved_root="$(cd "$requested_root" 2>/dev/null && pwd -P)" || \
        return "$DBMS_RC_IO_ERROR"

    DBMS_PROJECT_ROOT="$resolved_root"
    DBMS_DATA_DIR="${DBMS_PROJECT_ROOT}/data"
    DBMS_DATABASES_DIR="${DBMS_DATA_DIR}/databases"
    return "$DBMS_RC_OK"
}

storage_is_configured() {
    [[ -n "$DBMS_PROJECT_ROOT" && -n "$DBMS_DATABASES_DIR" ]]
}

storage_is_safe_name() {
    local name="${1-}"
    [[ "$name" =~ ^[A-Za-z][A-Za-z0-9_]{0,63}$ ]]
}

storage_init() {
    if ! storage_is_configured; then
        return "$DBMS_RC_NOT_CONFIGURED"
    fi

    if ! mkdir -p -- "$DBMS_DATABASES_DIR"; then
        return "$DBMS_RC_IO_ERROR"
    fi

    if [[ ! -d "$DBMS_DATABASES_DIR" || -L "$DBMS_DATABASES_DIR" ]]; then
        return "$DBMS_RC_IO_ERROR"
    fi

    return "$DBMS_RC_OK"
}

storage_database_path() {
    local database_name="${1-}"

    if ! storage_is_configured; then
        return "$DBMS_RC_NOT_CONFIGURED"
    fi
    if ! storage_is_safe_name "$database_name"; then
        return "$DBMS_RC_INVALID_NAME"
    fi

    printf '%s/%s\n' "$DBMS_DATABASES_DIR" "$database_name"
}

storage_tables_path() {
    local database_name="${1-}"
    local database_path=""

    database_path="$(storage_database_path "$database_name")" || return $?
    printf '%s/tables\n' "$database_path"
}

storage_table_path() {
    local database_name="${1-}"
    local table_name="${2-}"
    local tables_path=""

    if ! storage_is_safe_name "$table_name"; then
        return "$DBMS_RC_INVALID_NAME"
    fi

    tables_path="$(storage_tables_path "$database_name")" || return $?
    printf '%s/%s\n' "$tables_path" "$table_name"
}

storage_database_exists() {
    local database_name="${1-}"
    local database_path=""

    database_path="$(storage_database_path "$database_name")" || return 1
    [[ -d "$database_path" && ! -L "$database_path" ]]
}

storage_database_is_ready() {
    local database_name="${1-}"
    local database_path=""
    local tables_path=""

    database_path="$(storage_database_path "$database_name")" || return 1
    tables_path="${database_path}/tables"

    [[ -d "$database_path" && ! -L "$database_path" && \
       -d "$tables_path" && ! -L "$tables_path" ]]
}

storage_table_exists() {
    local database_name="${1-}"
    local table_name="${2-}"
    local table_path=""

    table_path="$(storage_table_path "$database_name" "$table_name")" || return 1
    [[ -d "$table_path" && ! -L "$table_path" ]]
}

storage_create_database() {
    local database_name="${1-}"
    local database_path=""

    if ! storage_is_configured; then
        return "$DBMS_RC_NOT_CONFIGURED"
    fi
    if ! storage_is_safe_name "$database_name"; then
        return "$DBMS_RC_INVALID_NAME"
    fi
    if [[ ! -d "$DBMS_DATABASES_DIR" ]]; then
        return "$DBMS_RC_NOT_CONFIGURED"
    fi

    database_path="${DBMS_DATABASES_DIR}/${database_name}"

    if [[ -e "$database_path" || -L "$database_path" ]]; then
        return "$DBMS_RC_ALREADY_EXISTS"
    fi

    if ! mkdir -- "$database_path"; then
        if [[ -e "$database_path" || -L "$database_path" ]]; then
            return "$DBMS_RC_ALREADY_EXISTS"
        fi
        return "$DBMS_RC_IO_ERROR"
    fi

    if ! mkdir -- "${database_path}/tables"; then
        rmdir -- "$database_path" 2>/dev/null || true
        return "$DBMS_RC_IO_ERROR"
    fi

    return "$DBMS_RC_OK"
}

storage_drop_database() {
    local database_name="${1-}"
    local database_path=""

    if ! storage_is_configured; then
        return "$DBMS_RC_NOT_CONFIGURED"
    fi
    if ! storage_is_safe_name "$database_name"; then
        return "$DBMS_RC_INVALID_NAME"
    fi

    database_path="${DBMS_DATABASES_DIR}/${database_name}"

    if [[ ! -d "$database_path" || -L "$database_path" ]]; then
        return "$DBMS_RC_NOT_FOUND"
    fi

    if ! rm -r -- "$database_path"; then
        return "$DBMS_RC_IO_ERROR"
    fi

    return "$DBMS_RC_OK"
}

storage_list_databases() {
    local entry

    if ! storage_is_configured; then
        return "$DBMS_RC_NOT_CONFIGURED"
    fi
    if [[ ! -d "$DBMS_DATABASES_DIR" ]]; then
        return "$DBMS_RC_NOT_CONFIGURED"
    fi

    for entry in "${DBMS_DATABASES_DIR}"/*; do
        [[ -d "$entry" && ! -L "$entry" ]] || continue
        basename -- "$entry"
    done |  sort
}
