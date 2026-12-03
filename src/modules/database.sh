#!/usr/bin/env bash

DBMS_CURRENT_DATABASE="${DBMS_CURRENT_DATABASE:-}"

database_create() {
    local database_name="${1-}"

    if ! storage_is_safe_name "$database_name"; then
        return "$DBMS_RC_INVALID_NAME"
    fi

    storage_create_database "$database_name"
}

database_list() {
    storage_list_databases
}

database_connect() {
    local database_name="${1-}"

    if ! storage_is_safe_name "$database_name"; then
        return "$DBMS_RC_INVALID_NAME"
    fi

    if ! storage_is_configured; then
        return "$DBMS_RC_NOT_CONFIGURED"
    fi

    if [[ -n "$DBMS_CURRENT_DATABASE" ]]; then
        if [[ "$DBMS_CURRENT_DATABASE" == "$database_name" ]]; then
            return "$DBMS_RC_OK"
        fi
        return "$DBMS_RC_ALREADY_CONNECTED"
    fi

    if ! storage_database_exists "$database_name"; then
        return "$DBMS_RC_NOT_FOUND"
    fi

    if ! storage_database_is_ready "$database_name"; then
        return "$DBMS_RC_CORRUPT_DATABASE"
    fi

    DBMS_CURRENT_DATABASE="$database_name" 
    return "$DBMS_RC_OK"
}

database_disconnect() {
    DBMS_CURRENT_DATABASE=""
    return "$DBMS_RC_OK"
}

database_is_connected() {
    [[ -n "$DBMS_CURRENT_DATABASE" ]]
}

database_current_name() {
    if ! database_is_connected; then
        return "$DBMS_RC_NOT_FOUND"
    fi
    printf '%s\n' "$DBMS_CURRENT_DATABASE"
}

database_drop() {
    local database_name="${1-}"

    if ! storage_is_safe_name "$database_name"; then
        return "$DBMS_RC_INVALID_NAME"
    fi

    if [[ "$DBMS_CURRENT_DATABASE" == "$database_name" ]]; then
        return "$DBMS_RC_CONNECTED_DATABASE"
    fi

    storage_drop_database "$database_name"
}
