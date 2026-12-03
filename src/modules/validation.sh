#!/usr/bin/env bash

# ============================================================
# validation.sh
# Validation helpers for the Bash DBMS.
#
# Rules for every function in this file:
#   - It never reads input and never prints messages.
#   - It reports the result with its return status
#     (0 = valid, 1 = invalid).
# ============================================================


# ============================================================
# Constants
# ============================================================

# Field separator used in data files and metadata files.
# Keep an existing value or use "|" as the default.
DELIMITER="${DELIMITER:-|}"

# Maximum length of a database / table / column name.
MAX_IDENTIFIER_LENGTH=64


# ============================================================
# Identifier Validation
# ============================================================

# Validate whether an identifier follows the naming rules.
# Rules: starts with a letter, then letters, digits, or "_".
#        Maximum length is MAX_IDENTIFIER_LENGTH.
# Input: identifier.
# Output: No output.
# Return: 0 if valid, 1 otherwise.
validate_identifier() {
    local identifier="$1"

    [[ "${#identifier}" -le "$MAX_IDENTIFIER_LENGTH" ]] || return 1

    [[ "$identifier" =~ ^[A-Za-z][A-Za-z0-9_]*$ ]]
}


# ============================================================
# Datatype Validation
# ============================================================

# Validate whether the given datatype is supported.
# Supported datatypes: INT, STRING (case-insensitive).
# Input: datatype.
# Output: No output.
# Return: 0 if valid, 1 otherwise.
validate_data_type() {
    local data_type="${1^^}"

    [[ "$data_type" == "INT" || "$data_type" == "STRING" ]]
}


# ============================================================
# Integer Normalization
# ============================================================

# Normalize an integer string by removing its sign and
# leading zeros.
# Examples: "+007" -> "7", "-0" -> "0", "-012" -> "-12".
# Input: integer string.
# Output: Normalized integer through stdout.
# Return: 0 if successful, 1 if invalid.
normalize_integer() {
    local value="$1"
    local sign=""
    local digits=""

    [[ "$value" =~ ^[+-]?[0-9]+$ ]] || return 1

    case "$value" in
        -*)
            sign="-"
            digits="${value#-}"
            ;;
        +*)
            digits="${value#+}"
            ;;
        *)
            digits="$value"
            ;;
    esac

    # Remove leading zeros while keeping at least one digit.
    while [[ "${#digits}" -gt 1 && "$digits" == 0* ]]; do
        digits="${digits#0}"
    done

    # Normalize positive and negative zero.
    [[ "$digits" == "0" ]] && sign=""

    printf '%s%s\n' "$sign" "$digits"
}


# ============================================================
# Integer Validation
# ============================================================

# Validate whether a value is a signed 64-bit integer.
# Range: -9223372036854775808 to 9223372036854775807.
# Input: integer string.
# Output: No output.
# Return: 0 if valid, 1 otherwise.
is_int() {
    local value="$1"
    local normalized=""
    local digits=""
    local max_digits=""
    local LC_ALL=C

    normalized=$(normalize_integer "$value") || return 1

    if [[ "$normalized" == -* ]]; then
        digits="${normalized#-}"
        max_digits="9223372036854775808"
    else
        digits="$normalized"
        max_digits="9223372036854775807"
    fi

    # Compare digit lengths first.
    [[ "${#digits}" -lt "${#max_digits}" ]] && return 0
    [[ "${#digits}" -gt "${#max_digits}" ]] && return 1

    # Compare values lexicographically.
    [[ ! "$digits" > "$max_digits" ]]
}


# ============================================================
# Positive Integer Validation
# ============================================================

# Validate whether a value is a positive signed 64-bit integer.
# Input: integer string.
# Output: No output.
# Return: 0 if valid, 1 otherwise.
validate_positive_integer() {
    local value="$1"
    local normalized=""

    is_int "$value" || return 1

    normalized=$(normalize_integer "$value") || return 1

    [[ "$normalized" != -* && "$normalized" != "0" ]]
}


# ============================================================
# String Validation
# ============================================================

# Validate whether a value is a safe, non-empty string.
# Rejected: empty strings, whitespace-only strings,
# delimiter characters, and newline characters.
# Input: string.
# Output: No output.
# Return: 0 if valid, 1 otherwise.
is_str() {
    local value="$1"

    # Reject empty strings.
    [[ -n "$value" ]] || return 1

    # Reject whitespace-only strings.
    [[ ! "$value" =~ ^[[:space:]]*$ ]] || return 1

    # Reject the storage delimiter.
    [[ "$value" != *"$DELIMITER"* ]] || return 1

    # Reject newline and carriage return characters.
    [[ "$value" != *$'\n'* && "$value" != *$'\r'* ]]
}


# ============================================================
# General Value Validation
# ============================================================

# Validate a value according to its specified datatype.
# Input: value, datatype.
# Output: No output.
# Return: 0 if valid, 1 otherwise.
validate_value() {
    local value="$1"
    local data_type="${2^^}"

    case "$data_type" in
        INT)
            is_int "$value"
            ;;
        STRING)
            is_str "$value"
            ;;
        *)
            return 1
            ;;
    esac
}


# ============================================================
# Record Validation
# ============================================================

# Validate a complete record against a table's metadata file.
# Metadata format: column_name|datatype|constraint
# Constraint must be PK or NONE.
# Checks field count and datatype compatibility.
# Input: record, metadata file path.
# Output: No output.
# Return: 0 if valid, 1 otherwise.
validate_record() {
    local record="$1"
    local metadata_file="$2"

    local column_name=""
    local data_type=""
    local constraint=""
    local delimiters=""
    local actual_fields=0
    local expected_fields=0
    local i=0

    local -a fields=()
    local -a data_types=()

    # Check whether metadata file exists.
    [[ -f "$metadata_file" ]] || return 1

    # Reject records containing newline characters.
    [[ "$record" != *$'\n'* && "$record" != *$'\r'* ]] || return 1

    # Count fields using the number of delimiters.
    delimiters="${record//[^"$DELIMITER"]/}"
    actual_fields=$(( ${#delimiters} + 1 ))

    # Split the record into fields.
    IFS="$DELIMITER" read -r -a fields <<< "$record"

    # Read and validate metadata.
    while IFS="$DELIMITER" read -r column_name data_type constraint ||
          [[ -n "$column_name$data_type$constraint" ]]; do

        # Reject incomplete metadata entries.
        [[ -n "$column_name" && -n "$data_type" && -n "$constraint" ]] || return 1

        # Validate column name and datatype.
        validate_identifier "$column_name" || return 1
        validate_data_type "$data_type" || return 1

        # Validate supported constraints.
        constraint="${constraint^^}"
        [[ "$constraint" == "PK" || "$constraint" == "NONE" ]] || return 1

        data_types+=("$data_type")
        expected_fields=$(( expected_fields + 1 ))

    done < "$metadata_file"

    # Reject empty metadata or mismatched field counts.
    [[ "$expected_fields" -gt 0 ]] || return 1
    [[ "$actual_fields" -eq "$expected_fields" ]] || return 1

    # Validate every field according to its datatype.
    for (( i = 0; i < expected_fields; i++ )); do
        validate_value "${fields[i]-}" "${data_types[i]}" || return 1
    done

    return 0
}


# ============================================================
# Primary Key Definition Validation
# ============================================================

# Validate the number of primary key columns in a table.
# Allowed: zero or one primary key.
# Input: number of primary key columns.
# Output: No output.
# Return: 0 if valid, 1 otherwise.
validate_pk_definition() {
    local pk_count="$1"

    is_int "$pk_count" || return 1

    pk_count=$(normalize_integer "$pk_count") || return 1

    [[ "$pk_count" == "0" || "$pk_count" == "1" ]]
}


# ============================================================
# Primary Key Uniqueness Validation
# ============================================================

# Check whether a primary key value is unique in a data file.
# INT values must be normalized before calling this function.
# The data file must already exist (create it with touch when
# the table is created).
# Input: data file path, column number (starting from 1), value.
# Output: No output.
# Return: 0 if unique, 1 if duplicate or invalid input.
is_unique_pk() {
    local data_file="$1"
    local column="$2"
    local value="$3"

    local LC_ALL=C

    # Validate input arguments.
    [[ -f "$data_file" ]] || return 1
    validate_positive_integer "$column" || return 1
    is_str "$value" || return 1

    # An empty data file has no duplicates.
    [[ -s "$data_file" ]] || return 0

    # Search for an exact textual match in the specified column.
    ! PK_VALUE="$value" awk \
        -F'[|]' \
        -v col="$column" '
        ("x" $col) == ("x" ENVIRON["PK_VALUE"]) {
            found = 1
            exit
        }
        END {
            exit !found
        }
    ' "$data_file"
}
