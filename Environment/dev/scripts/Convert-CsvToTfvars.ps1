#!/bin/bash

set -e

# ------------------------------------------------------------
# Determine dev environment folder
# ------------------------------------------------------------

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DEV_FOLDER="$(cd "$SCRIPT_DIR/.." && pwd)"

# ------------------------------------------------------------
# Default paths
# ------------------------------------------------------------

CSV_PATH="${1:-$DEV_FOLDER/resource-groups.csv}"
TFVARS_PATH="${2:-$DEV_FOLDER/terraform.tfvars}"

echo "============================================"
echo " CSV to Terraform Variables Conversion"
echo "============================================"
echo ""

echo "Environment Folder : $DEV_FOLDER"
echo "CSV File            : $CSV_PATH"
echo "TFVARS File         : $TFVARS_PATH"
echo ""

# ------------------------------------------------------------
# Validate CSV file
# ------------------------------------------------------------

if [ ! -f "$CSV_PATH" ]; then
    echo "ERROR: CSV file not found: $CSV_PATH"
    exit 1
fi

echo "CSV file found."
echo ""

# ------------------------------------------------------------
# Read CSV
# ------------------------------------------------------------

RESOURCE_GROUP_COUNT=$(tail -n +2 "$CSV_PATH" | grep -v '^[[:space:]]*$' | wc -l | tr -d ' ')

if [ "$RESOURCE_GROUP_COUNT" -eq 0 ]; then
    echo "ERROR: CSV file is empty."
    exit 1
fi

echo "Resource groups found: $RESOURCE_GROUP_COUNT"
echo ""

# ------------------------------------------------------------
# Validate CSV headers
# ------------------------------------------------------------

HEADER=$(head -n 1 "$CSV_PATH")

if ! echo "$HEADER" | grep -q "resource_group_name"; then
    echo "ERROR: Required CSV column 'resource_group_name' is missing."
    exit 1
fi

if ! echo "$HEADER" | grep -q "location"; then
    echo "ERROR: Required CSV column 'location' is missing."
    exit 1
fi

# ------------------------------------------------------------
# Create temporary file
# ------------------------------------------------------------

TEMP_FILE=$(mktemp)

trap 'rm -f "$TEMP_FILE"' EXIT

# Terraform variable start
echo 'resource_groups = {' > "$TEMP_FILE"

# ------------------------------------------------------------
# Read CSV
# ------------------------------------------------------------

tail -n +2 "$CSV_PATH" | while IFS=',' read -r RG_NAME LOCATION
do

    # Remove surrounding spaces
    RG_NAME=$(echo "$RG_NAME" | xargs)
    LOCATION=$(echo "$LOCATION" | xargs)

    # --------------------------------------------------------
    # Validate resource group name
    # --------------------------------------------------------

    if [ -z "$RG_NAME" ]; then
        echo "ERROR: Resource group name cannot be empty."
        exit 1
    fi

    # --------------------------------------------------------
    # Validate location
    # --------------------------------------------------------

    if [ -z "$LOCATION" ]; then
        echo "ERROR: Location cannot be empty for resource group '$RG_NAME'."
        exit 1
    fi

    # --------------------------------------------------------
    # Detect duplicate resource groups
    # --------------------------------------------------------

    DUPLICATE_COUNT=$(tail -n +2 "$CSV_PATH" \
        | cut -d',' -f1 \
        | sed 's/^ *//;s/ *$//' \
        | grep -Fx "$RG_NAME" \
        | wc -l \
        | tr -d ' ')

    if [ "$DUPLICATE_COUNT" -gt 1 ]; then
        echo "ERROR: Duplicate resource group found: '$RG_NAME'."
        exit 1
    fi

    # --------------------------------------------------------
    # Add Terraform configuration
    # --------------------------------------------------------

    echo "" >> "$TEMP_FILE"

    echo "  \"$RG_NAME\" = {" >> "$TEMP_FILE"
    echo "    name     = \"$RG_NAME\"" >> "$TEMP_FILE"
    echo "    location = \"$LOCATION\"" >> "$TEMP_FILE"
    echo "  }" >> "$TEMP_FILE"

done

echo "}" >> "$TEMP_FILE"

# ------------------------------------------------------------
# Write terraform.tfvars
# ------------------------------------------------------------

mv "$TEMP_FILE" "$TFVARS_PATH"

echo ""
echo "============================================"
echo " SUCCESS"
echo "============================================"
echo ""
echo "terraform.tfvars created successfully."
echo ""
echo "Output:"
echo "$TFVARS_PATH"
echo ""