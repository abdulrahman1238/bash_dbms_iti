#!/usr/bin/env bash
table_create() {
    local database_name="${1-}"
    local table_name="${2-}"
    local primary_key_column="${3-}"
    local schema_content=""
    local column_name=""
    local data_type=""
    local primary_key_count=0
    local is_primary_key=0
    local existing_name=""
    local -a column_names=()
    local argument_count=0
    local column_count=0

    if ! validation_is_identifier "$database_name" || \
       ! validation_is_identifier "$table_name" || \
       ! validation_is_identifier "$primary_key_column"; then
        return "$DBMS_RC_INVALID_NAME"
    fi

    if ! storage_is_configured; then
        return "$DBMS_RC_NOT_CONFIGURED"
    fi
    if ! storage_database_exists "$database_name"; then
        return "$DBMS_RC_NOT_FOUND"
    fi
    if ! storage_database_is_ready "$database_name"; then
        return "$DBMS_RC_CORRUPT_DATABASE"
    fi

    if (( $# < 5 )); then
        return "$DBMS_RC_INVALID_SCHEMA"
    fi
    shift 3
    argument_count=$#
    if (( argument_count < 2 || argument_count % 2 != 0 )); then
        return "$DBMS_RC_INVALID_SCHEMA"
    fi

    column_count=$((argument_count / 2))
    if (( column_count > DBMS_MAX_COLUMNS )); then
        return "$DBMS_RC_INVALID_SCHEMA"
    fi

    while (( $# > 0 )); do
        column_name="$1"
        data_type="$2"
        shift 2

        if ! validation_is_identifier "$column_name" || \
           ! validation_is_data_type "$data_type"; then
            return "$DBMS_RC_INVALID_SCHEMA"
        fi

        for existing_name in "${column_names[@]}"; do
            if [[ "$existing_name" == "$column_name" ]]; then
                return "$DBMS_RC_INVALID_SCHEMA"
            fi
        done

        if [[ "$column_name" == "$primary_key_column" ]]; then
            is_primary_key=1
            primary_key_count=$((primary_key_count + 1))
        else
            is_primary_key=0
        fi

        column_names+=("$column_name")
        schema_content+="${column_name}|${data_type}|${is_primary_key}"$'\n'
    done

    if (( primary_key_count != 1 )); then
        return "$DBMS_RC_INVALID_SCHEMA"
    fi

    storage_create_table "$database_name" "$table_name" "$schema_content"
}

table_list() {
    local database_name="${1-}"

    if ! validation_is_identifier "$database_name"; then
        return "$DBMS_RC_INVALID_NAME"
    fi

    storage_list_tables "$database_name"
}

table_drop() {
    local database_name="${1-}"
    local table_name="${2-}"

    if ! validation_is_identifier "$database_name" || \
       ! validation_is_identifier "$table_name"; then
        return "$DBMS_RC_INVALID_NAME"
    fi

    storage_drop_table "$database_name" "$table_name"
}

table_exists() {
    storage_table_exists "${1-}" "${2-}"
}

table_is_ready() {
    storage_table_is_ready "${1-}" "${2-}"
}
