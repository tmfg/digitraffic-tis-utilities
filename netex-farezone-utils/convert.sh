#!/usr/bin/env bash
# Converts a fare zone GeoJSON file to a NeTEx FareZone file.
#
# Usage: convert.sh <input_file> <output_file_base> <namespace>
#   input_file        GeoJSON file, each feature has a "Zone" attribute
#   output_file_base  the NeTEx file is written to <output_file_base>.xml
#   namespace         codespace of the authority that owns the zones, exactly as in VACO,
#                     case included. ABC gives the zone ids ABC:FareZone:<zone> and the
#                     AuthorityRef ABC:Authority:ABC
#
# Requires docker (runs ogr2ogr from the GDAL image) and xsltproc.
# farezone.xslt is read from the folder of this script. The intermediate GML file is
# written to a temporary folder and removed at exit.
set -euo pipefail

GDAL_IMAGE="ghcr.io/osgeo/gdal:alpine-small-3.12.2"

if [ "$#" -ne 3 ]; then
    echo "Usage: $0 <input_file> <output_file_base> <namespace>" >&2
    exit 1
fi

INPUT_FILE=$1
OUTPUT_BASE=$2
NAMESPACE=$3

SELF="$(readlink -f "${BASH_SOURCE[0]}" 2>/dev/null || echo "${BASH_SOURCE[0]}")"
SCRIPT_DIR="$(cd -- "$(dirname -- "$SELF")" && pwd)"
XSLT_FILE="${SCRIPT_DIR}/farezone.xslt"

if [ ! -f "$INPUT_FILE" ]; then
    echo "Error: Input file '$INPUT_FILE' not found." >&2
    exit 1
fi

if [ ! -f "$XSLT_FILE" ]; then
    echo "Error: '$XSLT_FILE' not found. Restore farezone.xslt next to convert.sh." >&2
    exit 1
fi

# The namespace is part of every NeTEx id, so it must not hold ':' or spaces
if ! [[ "$NAMESPACE" =~ ^[A-Za-z0-9_-]+$ ]]; then
    echo "Error: <namespace> must match [A-Za-z0-9_-]+, for example ABC. Got '$NAMESPACE'." >&2
    exit 1
fi

OUTPUT_DIR="$(dirname -- "$OUTPUT_BASE")"
if [ ! -d "$OUTPUT_DIR" ]; then
    echo "Error: Output folder '$OUTPUT_DIR' does not exist. Create it with: mkdir -p '$OUTPUT_DIR'" >&2
    exit 1
fi
XML_OUTPUT_FILE="${OUTPUT_BASE}.xml"
if [ -d "$XML_OUTPUT_FILE" ]; then
    echo "Error: '$XML_OUTPUT_FILE' is a directory. Choose another <output_file_base> or remove it." >&2
    exit 1
fi

if ! command -v docker >/dev/null 2>&1; then
    echo "Error: docker is not installed. Install Docker, then run this script again." >&2
    exit 1
fi
if ! command -v xsltproc >/dev/null 2>&1; then
    echo "Error: xsltproc is not installed. Install it with: sudo apt install xsltproc" >&2
    exit 1
fi

INPUT_ABS_DIR="$(cd -- "$(dirname -- "$INPUT_FILE")" && pwd)"
INPUT_NAME="$(basename -- "$INPUT_FILE")"

WORK_DIR="$(mktemp -d)"
trap 'rm -rf "$WORK_DIR"' EXIT

# Step 1: GeoJSON to GML. No shell runs in the container, so file names are never interpreted.
docker run --rm --user "$(id -u):$(id -g)" \
    -v "${INPUT_ABS_DIR}:/in:ro" -v "${WORK_DIR}:/work" \
    "$GDAL_IMAGE" \
    ogr2ogr -f GML -nlt MULTIPOLYGON -s_srs EPSG:4326 -t_srs EPSG:4326 \
        /work/zones.gml "/in/${INPUT_NAME}"

# Step 2: GML to NeTEx. The result replaces the output file only when the transform succeeds.
xsltproc --stringparam namespace "$NAMESPACE" \
    --stringparam current-timestamp "$(date -u +'%Y-%m-%dT%H:%M:%S')" \
    --stringparam current-epoch "$(date +%s)" \
    "$XSLT_FILE" "${WORK_DIR}/zones.gml" > "${WORK_DIR}/zones.xml"

mv -- "${WORK_DIR}/zones.xml" "$XML_OUTPUT_FILE"

echo "Processing complete. Output written to '${XML_OUTPUT_FILE}'."