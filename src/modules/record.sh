#!/usr/bin/env bash

DBMS_RC_INVALID_VALUE="${DBMS_RC_INVALID_VALUE:-10}"
DBMS_RC_DUPLICATE_PK="${DBMS_RC_DUPLICATE_PK:-11}"
DBMS_RC_RECORD_NOT_FOUND="${DBMS_RC_RECORD_NOT_FOUND:-12}"

_record_resolve_paths() {
    local database_name="${1-}"
    local table_name="${2-}"
    local -n out_schema_path="${3}"
    local -n out_rows_path="${4}"

    if ! validation_is_identifier "$database_name" || \
       ! validation_is_identifier "$table_name"; then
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

    if ! storage_table_exists "$database_name" "$table_name"; then
        return "$DBMS_RC_NOT_FOUND"
    fi

    if ! storage_table_is_ready "$database_name" "$table_name"; then
        return "$DBMS_RC_CORRUPT_TABLE"
    fi

    out_schema_path="$(storage_schema_path "$database_name" "$table_name")" || return "$DBMS_RC_IO_ERROR"
    out_rows_path="$(storage_rows_path "$database_name" "$table_name")" || return "$DBMS_RC_IO_ERROR"
    return "$DBMS_RC_OK"
}

record_load_schema() {
    local database_name="${1-}"
    local table_name="${2-}"
    local -n out_col_names="${3}"
    local -n out_col_types="${4}"
    local -n out_pk_index="${5}"

    local schema_path=""
    local rows_path=""
    local line=""
    local col_name=""
    local col_type=""
    local is_pk=""
    local idx=0
    local pk_count=0

    out_col_names=()
    out_col_types=()
    out_pk_index=-1

    _record_resolve_paths "$database_name" "$table_name" schema_path rows_path || return $?

    while IFS= read -r line || [[ -n "$line" ]]; do
        [[ -z "$line" ]] && continue
        IFS='|' read -r col_name col_type is_pk <<< "$line"

        if ! validation_is_identifier "$col_name" || \
           ! validation_is_data_type "$col_type" || \
           [[ "$is_pk" != "0" && "$is_pk" != "1" ]]; then
            return "$DBMS_RC_CORRUPT_TABLE"
        fi

        out_col_names+=("$col_name")
        out_col_types+=("$col_type")

        if [[ "$is_pk" == "1" ]]; then
            out_pk_index="$idx"
            pk_count=$((pk_count + 1))
        fi

        idx=$((idx + 1))
    done < "$schema_path"

    if (( ${#out_col_names[@]} == 0 || pk_count != 1 )); then
        return "$DBMS_RC_CORRUPT_TABLE"
    fi

    return "$DBMS_RC_OK"
}

record_pk_exists() {
    local database_name="${1-}"
    local table_name="${2-}"
    local pk_value="${3-}"
    local skip_row_number="${4-0}"

    local schema_path=""
    local rows_path=""
    local -a col_names=()
    local -a col_types=()
    local pk_index=-1
    local line=""
    local row_num=0
    local -a fields=()

    _record_resolve_paths "$database_name" "$table_name" schema_path rows_path || return $?
    record_load_schema "$database_name" "$table_name" col_names col_types pk_index || return $?

    while IFS= read -r line || [[ -n "$line" ]]; do
        [[ -z "$line" ]] && continue
        row_num=$((row_num + 1))
        if (( skip_row_number > 0 && row_num == skip_row_number )); then
            continue
        fi

        IFS='|' read -r -a fields <<< "$line"
        if [[ "${fields[$pk_index]-}" == "$pk_value" ]]; then
            return 0
        fi
    done < "$rows_path"

    return 1
}

record_insert() {
    local database_name="${1-}"
    local table_name="${2-}"
    shift 2
    local -a values=("$@")

    local schema_path=""
    local rows_path=""
    local -a col_names=()
    local -a col_types=()
    local pk_index=-1
    local i=0
    local joined_row=""

    _record_resolve_paths "$database_name" "$table_name" schema_path rows_path || return $?
    record_load_schema "$database_name" "$table_name" col_names col_types pk_index || return $?

    if (( ${#values[@]} != ${#col_names[@]} )); then
        return "$DBMS_RC_INVALID_VALUE"
    fi

    for ((i = 0; i < ${#col_names[@]}; i++)); do
        if ! validation_is_value_for_type "${col_types[$i]}" "${values[$i]}"; then
            return "$DBMS_RC_INVALID_VALUE"
        fi
    done

    if record_pk_exists "$database_name" "$table_name" "${values[$pk_index]}"; then
        return "$DBMS_RC_DUPLICATE_PK"
    fi

    joined_row="$(IFS='|'; printf '%s' "${values[*]}")"
    if ! printf '%s\n' "$joined_row" >> "$rows_path"; then
        return "$DBMS_RC_IO_ERROR"
    fi

    return "$DBMS_RC_OK"
}

record_select() {
    local database_name="${1-}"
    local table_name="${2-}"
    local filter_col="${3-}"
    local filter_val="${4-}"

    local schema_path=""
    local rows_path=""
    local -a col_names=()
    local -a col_types=()
    local pk_index=-1
    local filter_idx=-1
    local i=0
    local line=""
    local -a fields=()

    _record_resolve_paths "$database_name" "$table_name" schema_path rows_path || return $?
    record_load_schema "$database_name" "$table_name" col_names col_types pk_index || return $?

    if [[ -n "$filter_col" ]]; then
        for ((i = 0; i < ${#col_names[@]}; i++)); do
            if [[ "${col_names[$i]}" == "$filter_col" ]]; then
                filter_idx="$i"
                break
            fi
        done
        if (( filter_idx == -1 )); then
            return "$DBMS_RC_INVALID_VALUE"
        fi
    fi

    printf '%s\n' "$(IFS=' | '; printf '%s' "${col_names[*]}")"
    printf '%s\n' '----------------------------------------'

    while IFS= read -r line || [[ -n "$line" ]]; do
        [[ -z "$line" ]] && continue
        IFS='|' read -r -a fields <<< "$line"

        if (( filter_idx != -1 )); then
            if [[ "${fields[$filter_idx]-}" != "$filter_val" ]]; then
                continue
            fi
        fi

        printf '%s\n' "$(IFS=' | '; printf '%s' "${fields[*]}")"
    done < "$rows_path"

    return "$DBMS_RC_OK"
}

record_delete_by_pk() {
    local database_name="${1-}"
    local table_name="${2-}"
    local pk_value="${3-}"

    local schema_path=""
    local rows_path=""
    local -a col_names=()
    local -a col_types=()
    local pk_index=-1
    local line=""
    local -a fields=()
    local tmp_file=""
    local deleted=0

    _record_resolve_paths "$database_name" "$table_name" schema_path rows_path || return $?
    record_load_schema "$database_name" "$table_name" col_names col_types pk_index || return $?

    if ! validation_is_value_for_type "${col_types[$pk_index]}" "$pk_value"; then
        return "$DBMS_RC_INVALID_VALUE"
    fi

    tmp_file="$(mktemp "${rows_path}.tmp.XXXXXX")" || return "$DBMS_RC_IO_ERROR"

    while IFS= read -r line || [[ -n "$line" ]]; do
        [[ -z "$line" ]] && continue
        IFS='|' read -r -a fields <<< "$line"

        if [[ "${fields[$pk_index]-}" == "$pk_value" ]]; then
            deleted=1
            continue
        fi

        if ! printf '%s\n' "$line" >> "$tmp_file"; then
            rm -f -- "$tmp_file"
            return "$DBMS_RC_IO_ERROR"
        fi
    done < "$rows_path"

    if (( deleted == 0 )); then
        rm -f -- "$tmp_file"
        return "$DBMS_RC_RECORD_NOT_FOUND"
    fi

    if ! mv -f -- "$tmp_file" "$rows_path"; then
        rm -f -- "$tmp_file"
        return "$DBMS_RC_IO_ERROR"
    fi

    return "$DBMS_RC_OK"
}

record_update_by_pk() {
    local database_name="${1-}"
    local table_name="${2-}"
    local target_pk_value="${3-}"
    shift 3
    local -a new_values=("$@")

    local schema_path=""
    local rows_path=""
    local -a col_names=()
    local -a col_types=()
    local pk_index=-1
    local i=0
    local line=""
    local row_num=0
    local -a fields=()
    local tmp_file=""
    local updated=0
    local updated_row=""

    _record_resolve_paths "$database_name" "$table_name" schema_path rows_path || return $?
    record_load_schema "$database_name" "$table_name" col_names col_types pk_index || return $?

    if (( ${#new_values[@]} != ${#col_names[@]} )); then
        return "$DBMS_RC_INVALID_VALUE"
    fi

    for ((i = 0; i < ${#col_names[@]}; i++)); do
        if ! validation_is_value_for_type "${col_types[$i]}" "${new_values[$i]}"; then
            return "$DBMS_RC_INVALID_VALUE"
        fi
    done

    tmp_file="$(mktemp "${rows_path}.tmp.XXXXXX")" || return "$DBMS_RC_IO_ERROR"

    while IFS= read -r line || [[ -n "$line" ]]; do
        [[ -z "$line" ]] && continue
        row_num=$((row_num + 1))
        IFS='|' read -r -a fields <<< "$line"

        if [[ "${fields[$pk_index]-}" == "$target_pk_value" && $updated -eq 0 ]]; then
            if record_pk_exists "$database_name" "$table_name" "${new_values[$pk_index]}" "$row_num"; then
                rm -f -- "$tmp_file"
                return "$DBMS_RC_DUPLICATE_PK"
            fi

            updated_row="$(IFS='|'; printf '%s' "${new_values[*]}")"
            if ! printf '%s\n' "$updated_row" >> "$tmp_file"; then
                rm -f -- "$tmp_file"
                return "$DBMS_RC_IO_ERROR"
            fi
            updated=1
        else
            if ! printf '%s\n' "$line" >> "$tmp_file"; then
                rm -f -- "$tmp_file"
                return "$DBMS_RC_IO_ERROR"
            fi
        fi
    done < "$rows_path"

    if (( updated == 0 )); then
        rm -f -- "$tmp_file"
        return "$DBMS_RC_RECORD_NOT_FOUND"
    fi

    if ! mv -f -- "$tmp_file" "$rows_path"; then
        rm -f -- "$tmp_file"
        return "$DBMS_RC_IO_ERROR"
    fi

    return "$DBMS_RC_OK"
}