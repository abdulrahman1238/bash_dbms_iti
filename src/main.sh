#!/usr/bin/env bash

DBMS_MAIN_SOURCE="${BASH_SOURCE[0]}"
DBMS_MAIN_DIR="$(cd  "$(dirname -- "$DBMS_MAIN_SOURCE")" 2>/dev/null && pwd -P)" || {
    printf '%s\n' 'Error: could not resolve the src directory.' >&2
    exit 1
}
DBMS_PROJECT_ROOT="$(cd -- "${DBMS_MAIN_DIR}/.." 2>/dev/null && pwd -P)" || {
    printf '%s\n' 'Error: could not resolve the project root.' >&2
    exit 1
}

for DBMS_MODULE in \
    "${DBMS_PROJECT_ROOT}/src/modules/storage.sh" \
    "${DBMS_PROJECT_ROOT}/src/modules/validation.sh" \
    "${DBMS_PROJECT_ROOT}/src/modules/database.sh" \
    "${DBMS_PROJECT_ROOT}/src/modules/table.sh" \
    "${DBMS_PROJECT_ROOT}/src/modules/record.sh" \
    "${DBMS_PROJECT_ROOT}/src/modules/ui.sh"; do
    if [[ ! -r "$DBMS_MODULE" ]]; then
        printf 'Error: required module not found: %s\n' "$DBMS_MODULE" >&2
        exit 1
    fi
    if ! source "$DBMS_MODULE"; then
        printf 'Error: could not load module: %s\n' "$DBMS_MODULE" >&2
        exit 1
    fi
done

main_report_database_error() {
    local action="${1:-operation}"
    local database_name="${2:-}"
    local return_code="${3:-1}"

    case "$return_code" in
        "$DBMS_RC_INVALID_NAME")
            ui_show_error "Invalid database name. Use 1-64 characters: a letter followed by letters, digits, or underscores."
            ;;
        "$DBMS_RC_ALREADY_EXISTS")
            ui_show_error "Database '${database_name}' already exists."
            ;;
        "$DBMS_RC_NOT_FOUND")
            ui_show_error "Database '${database_name}' was not found."
            ;;
        "$DBMS_RC_IO_ERROR")
            ui_show_error "The database ${action} failed because of a filesystem error. Check permissions and available disk space."
            ;;
        "$DBMS_RC_ALREADY_CONNECTED")
            ui_show_error 'Disconnect from the current database before connecting to another one.'
            ;;
        "$DBMS_RC_CONNECTED_DATABASE")
            ui_show_error 'Disconnect from this database before dropping it.'
            ;;
        "$DBMS_RC_CORRUPT_DATABASE")
            ui_show_error "Database '${database_name}' is incomplete: its tables directory is missing or invalid."
            ;;
        "$DBMS_RC_NOT_CONFIGURED")
            ui_show_error 'Storage is not initialized. Restart the application and check the project directory permissions.'
            ;;
        *)
            ui_show_error "Could not ${action} database '${database_name}'. Unexpected error code: ${return_code}."
            ;;
    esac
}

main_handle_create_database() {
    local database_name=""
    local return_code=0

    if ! ui_read_line 'Enter database name: ' database_name; then
        ui_show_info 'No input received. Returning to the main menu.'
        return 0
    fi

    if database_create "$database_name"; then
        ui_show_success "Database '${database_name}' created successfully."
    else
        return_code=$?
        main_report_database_error 'creation' "$database_name" "$return_code"
    fi
}

main_handle_list_databases() {
    local database_names_output=""
    local database_name=""
    local -a database_names=()

    if ! database_names_output="$(database_list)"; then
        ui_show_error 'Could not read the database list.'
        return 0
    fi

    if [[ -n "$database_names_output" ]]; then
        while IFS= read -r database_name; do
            database_names+=("$database_name")
        done <<< "$database_names_output"
    fi

    ui_show_database_list "${database_names[@]}"
}

main_report_table_error() {
    local action="${1:-operation}"
    local table_name="${2:-}"
    local return_code="${3:-1}"

    case "$return_code" in
        "$DBMS_RC_INVALID_NAME")
            ui_show_error 'Invalid table or database name. Use 1-64 characters: a letter followed by letters, digits, or underscores.'
            ;;
        "$DBMS_RC_ALREADY_EXISTS")
            ui_show_error "Table '${table_name}' already exists."
            ;;
        "$DBMS_RC_NOT_FOUND")
            ui_show_error "Table or database '${table_name}' was not found."
            ;;
        "$DBMS_RC_IO_ERROR")
            ui_show_error "The table ${action} failed because of a filesystem error. Check permissions and available disk space."
            ;;
        "$DBMS_RC_CORRUPT_DATABASE")
            ui_show_error "The connected database '${DBMS_CURRENT_DATABASE}' has an incomplete tables directory."
            ;;
        "$DBMS_RC_INVALID_SCHEMA")
            ui_show_error 'The table schema is invalid. Check column definitions, data types, duplicates, and primary-key selection.'
            ;;
        "$DBMS_RC_CORRUPT_TABLE")
            ui_show_error "Table '${table_name}' is incomplete: schema.txt or rows.txt is missing or invalid."
            ;;
        "$DBMS_RC_NOT_CONFIGURED")
            ui_show_error 'Storage is not initialized. Restart the application and check the project directory permissions.'
            ;;
        *)
            ui_show_error "Could not ${action} table '${table_name}'. Unexpected error code: ${return_code}."
            ;;
    esac
}

main_handle_create_table() {
    local table_name=""
    local column_count_input=""
    local column_count=0
    local column_index=0
    local column_name=""
    local data_type_choice=""
    local data_type=""
    local primary_key_choice=""
    local primary_key_column=""
    local existing_name=""
    local return_code=0
    local -a column_names=()
    local -a column_definitions=()

    if ! database_is_connected; then
        ui_show_error 'Connect to a database before creating a table.'
        return 0
    fi

    if ! ui_read_line 'Enter table name: ' table_name; then
        ui_show_info 'Table creation cancelled because input ended.'
        return 0
    fi
    if ! validation_is_identifier "$table_name"; then
        ui_show_error 'Invalid table name. Use 1-64 characters: a letter followed by letters, digits, or underscores.'
        return 0
    fi
    if table_exists "$DBMS_CURRENT_DATABASE" "$table_name"; then
        ui_show_error "Table '${table_name}' already exists."
        return 0
    fi

    while true; do
        if ! ui_read_line "Enter number of columns (1-${DBMS_MAX_COLUMNS}): " column_count_input; then
            ui_show_info 'Table creation cancelled because input ended.'
            return 0
        fi
        if validation_is_column_count "$column_count_input"; then
            column_count=$((10#$column_count_input))
            break
        fi
        ui_show_error "Enter a whole number between 1 and ${DBMS_MAX_COLUMNS}."
    done

    for ((column_index = 0; column_index < column_count; column_index++)); do
        while true; do
            if ! ui_read_line "Column $((column_index + 1)) name: " column_name; then
                ui_show_info 'Table creation cancelled because input ended.'
                return 0
            fi
            if ! validation_is_identifier "$column_name"; then
                ui_show_error 'Invalid column name. Use a letter first, followed by letters, digits, or underscores (maximum 64 characters).'
                continue
            fi

            local duplicate_column=0
            for existing_name in "${column_names[@]}"; do
                if [[ "$existing_name" == "$column_name" ]]; then
                    duplicate_column=1
                    break
                fi
            done
            if (( duplicate_column == 1 )); then
                ui_show_error "Column '${column_name}' is already defined. Choose a unique column name."
                continue
            fi
            break
        done

        while true; do
            ui_show_data_type_menu
            if ! ui_read_line "Data type for '${column_name}': " data_type_choice; then
                ui_show_info 'Table creation cancelled because input ended.'
                return 0
            fi
            case "$data_type_choice" in
                1|int)
                    data_type='int'
                    break
                    ;;
                2|string)
                    data_type='string'
                    break
                    ;;
                *)
                    ui_show_error 'Invalid data type. Select 1 for int or 2 for string.'
                    ;;
            esac
        done

        column_names+=("$column_name")
        column_definitions+=("$column_name" "$data_type")
    done

    while true; do
        ui_show_primary_key_choices "${column_definitions[@]}"
        if ! ui_read_line 'Primary-key column number: ' primary_key_choice; then
            ui_show_info 'Table creation cancelled because input ended.'
            return 0
        fi
        if validation_is_menu_selection "$primary_key_choice" "$column_count"; then
            primary_key_column="${column_names[$((10#$primary_key_choice - 1))]}"
            break
        fi
        ui_show_error "Select a column number between 1 and ${column_count}."
    done

    if table_create "$DBMS_CURRENT_DATABASE" "$table_name" \
        "$primary_key_column" "${column_definitions[@]}"; then
        ui_show_success "Table '${table_name}' created successfully."
        printf 'Primary key: %s\n' "$primary_key_column"
        return 0
    else
        return_code=$?
        main_report_table_error 'creation' "$table_name" "$return_code"
    fi
}

main_handle_list_tables() {
    local table_names_output=""
    local table_name=""
    local return_code=0
    local -a table_names=()

    if ! database_is_connected; then
        ui_show_error 'Connect to a database before listing tables.'
        return 0
    fi

    if table_names_output="$(table_list "$DBMS_CURRENT_DATABASE")"; then
        :
    else
        return_code=$?
        main_report_table_error 'listing' "$DBMS_CURRENT_DATABASE" "$return_code"
        return 0
    fi

    if [[ -n "$table_names_output" ]]; then
        while IFS= read -r table_name; do
            table_names+=("$table_name")
        done <<< "$table_names_output"
    fi

    ui_show_table_list "${table_names[@]}"
}

main_handle_drop_table() {
    local table_name=""
    local return_code=0

    if ! database_is_connected; then
        ui_show_error 'Connect to a database before dropping a table.'
        return 0
    fi

    if ! ui_read_line 'Enter table name to drop: ' table_name; then
        ui_show_info 'No input received. Returning to the database menu.'
        return 0
    fi

    if ! ui_confirm "Permanently delete table '${table_name}' and all its records? [y/N]: "; then
        ui_show_info 'Drop table operation cancelled.'
        return 0
    fi

    if table_drop "$DBMS_CURRENT_DATABASE" "$table_name"; then
        ui_show_success "Table '${table_name}' dropped successfully."
    else
        return_code=$?
        main_report_table_error 'deletion' "$table_name" "$return_code"
    fi
}

main_report_record_error() {
    local action="${1:-operation}"
    local return_code="${2:-1}"

    case "$return_code" in
        "$DBMS_RC_INVALID_NAME")
            ui_show_error 'Invalid database or table name.'
            ;;
        "$DBMS_RC_NOT_FOUND")
            ui_show_error 'Database or table was not found.'
            ;;
        "$DBMS_RC_CORRUPT_DATABASE")
            ui_show_error "Database '${DBMS_CURRENT_DATABASE}' is missing its tables directory."
            ;;
        "$DBMS_RC_CORRUPT_TABLE")
            ui_show_error 'Table files (schema.txt or rows.txt) are missing or corrupted.'
            ;;
        "$DBMS_RC_INVALID_VALUE")
            ui_show_error 'Invalid column name or invalid value for the column data type (no empty strings or |).'
            ;;
        "$DBMS_RC_DUPLICATE_PK")
            ui_show_error 'Primary key value already exists in this table.'
            ;;
        "$DBMS_RC_RECORD_NOT_FOUND")
            ui_show_error 'No matching record found.'
            ;;
        "$DBMS_RC_IO_ERROR")
            ui_show_error "Record ${action} failed due to a filesystem error."
            ;;
        *)
            ui_show_error "Could not ${action} record. Unexpected code: ${return_code}."
            ;;
    esac
}

main_handle_insert_record() {
    local table_name=""
    local -a col_names=()
    local -a col_types=()
    local pk_index=-1
    local -a values=()
    local val=""
    local i=0
    local rc=0

    if ! database_is_connected; then
        ui_show_error 'Connect to a database first.'
        return 0
    fi

    if ! ui_read_line 'Enter table name: ' table_name; then
        return 0
    fi

    if ! record_load_schema "$DBMS_CURRENT_DATABASE" "$table_name" col_names col_types pk_index; then
        rc=$?
        main_report_record_error 'insert' "$rc"
        return 0
    fi

    for ((i = 0; i < ${#col_names[@]}; i++)); do
        while true; do
            if ! ui_read_line "Enter ${col_names[$i]} (${col_types[$i]}): " val; then
                ui_show_info 'Insert cancelled.'
                return 0
            fi
            if validation_is_value_for_type "${col_types[$i]}" "$val"; then
                values+=("$val")
                break
            fi
            ui_show_error "Invalid ${col_types[$i]} value for '${col_names[$i]}'."
        done
    done

    if record_insert "$DBMS_CURRENT_DATABASE" "$table_name" "${values[@]}"; then
        ui_show_success 'Record inserted successfully.'
    else
        rc=$?
        main_report_record_error 'insert' "$rc"
    fi
}

main_handle_select_records() {
    local table_name=""
    local filter_mode=""
    local filter_col=""
    local filter_val=""
    local rc=0

    if ! database_is_connected; then
        ui_show_error 'Connect to a database first.'
        return 0
    fi

    if ! ui_read_line 'Enter table name: ' table_name; then
        return 0
    fi

    if ! ui_read_line 'Filter by column? [y/N]: ' filter_mode; then
        return 0
    fi

    if [[ "${filter_mode,,}" == "y" || "${filter_mode,,}" == "yes" ]]; then
        if ! ui_read_line 'Column name: ' filter_col; then
            return 0
        fi
        if ! ui_read_line 'Value to match: ' filter_val; then
            return 0
        fi
    fi

    printf '\n'
    if ! record_select "$DBMS_CURRENT_DATABASE" "$table_name" "$filter_col" "$filter_val"; then
        rc=$?
        main_report_record_error 'select' "$rc"
    fi
    printf '\n'
}

main_handle_delete_record() {
    local table_name=""
    local pk_value=""
    local rc=0

    if ! database_is_connected; then
        ui_show_error 'Connect to a database first.'
        return 0
    fi

    if ! ui_read_line 'Enter table name: ' table_name; then
        return 0
    fi

    if ! ui_read_line 'Enter primary key value to delete: ' pk_value; then
        return 0
    fi

    if ! ui_confirm "Delete record with primary key '${pk_value}'? [y/N]: "; then
        ui_show_info 'Delete cancelled.'
        return 0
    fi

    if record_delete_by_pk "$DBMS_CURRENT_DATABASE" "$table_name" "$pk_value"; then
        ui_show_success 'Record deleted successfully.'
    else
        rc=$?
        main_report_record_error 'delete' "$rc"
    fi
}

main_handle_update_record() {
    local table_name=""
    local target_pk=""
    local -a col_names=()
    local -a col_types=()
    local pk_index=-1
    local -a new_values=()
    local val=""
    local i=0
    local rc=0

    if ! database_is_connected; then
        ui_show_error 'Connect to a database first.'
        return 0
    fi

    if ! ui_read_line 'Enter table name: ' table_name; then
        return 0
    fi

    if ! record_load_schema "$DBMS_CURRENT_DATABASE" "$table_name" col_names col_types pk_index; then
        rc=$?
        main_report_record_error 'update' "$rc"
        return 0
    fi

    if ! ui_read_line "Enter current primary key (${col_names[$pk_index]}) to update: " target_pk; then
        return 0
    fi

    if ! record_pk_exists "$DBMS_CURRENT_DATABASE" "$table_name" "$target_pk"; then
        ui_show_error 'No matching record found.'
        return 0
    fi

    for ((i = 0; i < ${#col_names[@]}; i++)); do
        while true; do
            if ! ui_read_line "New value for ${col_names[$i]} (${col_types[$i]}): " val; then
                ui_show_info 'Update cancelled.'
                return 0
            fi
            if validation_is_value_for_type "${col_types[$i]}" "$val"; then
                new_values+=("$val")
                break
            fi
            ui_show_error "Invalid ${col_types[$i]} value for '${col_names[$i]}'."
        done
    done

    if record_update_by_pk "$DBMS_CURRENT_DATABASE" "$table_name" "$target_pk" "${new_values[@]}"; then
        ui_show_success 'Record updated successfully.'
    else
        rc=$?
        main_report_record_error 'update' "$rc"
    fi
}

main_database_menu_loop() {
    local choice=""
    local connected_database="${DBMS_CURRENT_DATABASE}"

    while database_is_connected; do
        ui_show_database_menu "$connected_database"

        if ! ui_read_line 'Enter your choice: ' choice; then
            ui_show_info 'Input ended. Disconnecting from the current database.'
            database_disconnect
            return 0
        fi

        case "$choice" in
            1)
                main_handle_create_table
                ;;
            2)
                main_handle_list_tables
                ;;
            3)
                main_handle_drop_table
                ;;
            4)
                main_handle_insert_record
                ;;
            5)
                main_handle_select_records
                ;;
            6)
                main_handle_delete_record
                ;;
            7)
                main_handle_update_record
                ;;
            8)
                database_disconnect
                ui_show_info 'Disconnected. Returning to the main menu.'
                ;;
            *)
                ui_show_error 'Invalid choice. Please select an option from 1 to 8.'
                ;;
        esac
    done
}

main_handle_connect_database() {
    local database_name=""
    local return_code=0

    if ! ui_read_line 'Enter database name to connect: ' database_name; then
        ui_show_info 'No input received. Returning to the main menu.'
        return 0
    fi

    if database_connect "$database_name"; then
        ui_show_success "Connected to database '${database_name}'."
        main_database_menu_loop
    else
        return_code=$?
        main_report_database_error 'connection' "$database_name" "$return_code"
    fi
}

main_handle_drop_database() {
    local database_name=""
    local return_code=0

    if ! ui_read_line 'Enter database name to drop: ' database_name; then
        ui_show_info 'No input received. Returning to the main menu.'
        return 0
    fi

    if ! ui_confirm "Permanently delete database '${database_name}' and all its tables? [y/N]: "; then
        ui_show_info 'Drop operation cancelled.'
        return 0
    fi

    if database_drop "$database_name"; then
        ui_show_success "Database '${database_name}' dropped successfully."
    else
        return_code=$?
        main_report_database_error 'deletion' "$database_name" "$return_code"
    fi
}

main_cleanup() {
    database_disconnect >/dev/null 2>&1 || true
}

main_run() {
    local choice=""

    if ! storage_configure "$DBMS_PROJECT_ROOT"; then
        ui_show_error 'Could not configure the project storage directory.'
        return 1
    fi

    if ! storage_init; then
        ui_show_error "Could not initialize storage at '${DBMS_DATABASES_DIR}'. Check directory permissions."
        return 1
    fi

    trap main_cleanup EXIT

    while true; do
        ui_show_main_menu

        if ! ui_read_line 'Enter your choice: ' choice; then
            ui_show_info 'Input ended. Exiting Bash DBMS.'
            break
        fi

        case "$choice" in
            1)
                main_handle_create_database
                ;;
            2)
                main_handle_list_databases
                ;;
            3)
                main_handle_connect_database
                ;;
            4)
                main_handle_drop_database
                ;;
            5|q|Q)
                ui_show_info 'Goodbye.'
                break
                ;;
            *)
                ui_show_error 'Invalid choice. Please select an option from 1 to 5.'
                ;;
        esac
    done

    return 0
}

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    main_run "$@"
    exit $?
fi