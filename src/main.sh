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
    "${DBMS_PROJECT_ROOT}/src/modules/ui.sh" \
    "${DBMS_PROJECT_ROOT}/src/modules/storage.sh" \
    "${DBMS_PROJECT_ROOT}/src/modules/database.sh"; do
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
                ui_show_info 'Create Table not available yet.'
                ;;
            2)
                ui_show_info 'List Tables not available yet.'
                ;;
            3)
                ui_show_info 'Drop Table not available yet.'
                ;;
            4)
                ui_show_info 'Insert not available yet.'
                ;;
            5)
                ui_show_info 'Select not available yet.'
                ;;
            6)
                ui_show_info 'Delete not available yet.'
                ;;
            7)
                ui_show_info 'Update not available yet.'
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
