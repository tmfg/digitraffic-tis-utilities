#!/usr/bin/env bash
# Converts a fare zone GeoJSON file to a NeTEx FareZone file.
#
# Usage: convert.sh <input_file> <output_file_base> <namespace> [authorities]
#   input_file        GeoJSON file, each feature has a "Zone" attribute
#   output_file_base  the NeTEx file is written to <output_file_base>.xml
#   namespace         prefix of the zone ids and names, as given. ABC gives the zone ids
#                     ABC:FareZone:<zone>. The script finds the published authority
#                     <namespace>:Authority:<namespace> with case ignored and writes its id
#                     as the AuthorityRef. It stops when none or more than one matches.
#   authorities       optional. A local authorities.xml, a local zip that holds
#                     authorities.xml, or the http(s) URL of such a zip.
#                     Default: the public PETI-all-NeTEx.zip.
#
# Requires docker (runs ogr2ogr from the GDAL image), xsltproc, curl and unzip.
# farezone.xslt is read from the folder of this script. The intermediate GML file is
# written to a temporary folder and removed at exit.
set -euo pipefail

GDAL_IMAGE="ghcr.io/osgeo/gdal:alpine-small-3.12.2"

DEFAULT_AUTHORITIES_URL="https://rae.fintraffic.fi/exports/PETI-all-NeTEx.zip"

if [ "$#" -lt 3 ] || [ "$#" -gt 4 ]; then
    echo "Usage: $0 <input_file> <output_file_base> <namespace> [authorities]" >&2
    exit 1
fi

INPUT_FILE=$1
OUTPUT_BASE=$2
NAMESPACE=$3
AUTHORITIES_SOURCE=${4:-$DEFAULT_AUTHORITIES_URL}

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
if ! command -v curl >/dev/null 2>&1; then
    echo "Error: curl is not installed. Install it with: sudo apt install curl" >&2
    exit 1
fi
if ! command -v unzip >/dev/null 2>&1; then
    echo "Error: unzip is not installed. Install it with: sudo apt install unzip" >&2
    exit 1
fi

INPUT_ABS_DIR="$(cd -- "$(dirname -- "$INPUT_FILE")" && pwd)"
INPUT_NAME="$(basename -- "$INPUT_FILE")"

WORK_DIR="$(mktemp -d)"
trap 'rm -rf "$WORK_DIR"' EXIT

# Step 0: find the published authority. Every error here happens before any output is written.
AUTHORITIES_XML="${WORK_DIR}/authorities.xml"
case "$AUTHORITIES_SOURCE" in
    http://* | https://*)
        if ! curl -fsSL --max-time 300 -o "${WORK_DIR}/authorities.zip" "$AUTHORITIES_SOURCE"; then
            echo "Error: Download of '$AUTHORITIES_SOURCE' failed. Check the URL and the network, or pass a local authorities.xml as the 4th argument." >&2
            exit 1
        fi
        AUTHORITIES_ZIP="${WORK_DIR}/authorities.zip"
        ;;
    *)
        if [ ! -f "$AUTHORITIES_SOURCE" ]; then
            echo "Error: '$AUTHORITIES_SOURCE' is not a file or an http(s) URL." >&2
            exit 1
        fi
        if unzip -tq "$AUTHORITIES_SOURCE" >/dev/null 2>&1; then
            AUTHORITIES_ZIP="$AUTHORITIES_SOURCE"
        else
            AUTHORITIES_ZIP=""
            cp -- "$AUTHORITIES_SOURCE" "$AUTHORITIES_XML"
        fi
        ;;
esac
if [ -n "$AUTHORITIES_ZIP" ]; then
    if ! unzip -p "$AUTHORITIES_ZIP" authorities.xml > "$AUTHORITIES_XML" 2>/dev/null; then
        echo "Error: '$AUTHORITIES_SOURCE' has no authorities.xml. Use a complete PETI-all-NeTEx.zip or pass an authorities.xml file as the 4th argument." >&2
        exit 1
    fi
fi

# Case-insensitive match. The namespace holds only [A-Za-z0-9_-], so it is safe in a pattern.
MATCHES=()
while IFS= read -r line; do
    if [ -n "$line" ]; then
        line="${line#*id=\"}"
        MATCHES+=("${line%\"}")
    fi
done < <(tr '\n' ' ' < "$AUTHORITIES_XML" \
    | grep -oiE "<Authority[^>]*[[:space:]]id=\"${NAMESPACE}:Authority:${NAMESPACE}\"" || true)

if [ "${#MATCHES[@]}" -eq 0 ]; then
    echo "Error: No published authority has the id '${NAMESPACE}:Authority:${NAMESPACE}' (case ignored). Check <namespace> against the codespaces in authorities.xml." >&2
    exit 1
fi
if [ "${#MATCHES[@]}" -gt 1 ]; then
    echo "Error: More than one published authority matches '${NAMESPACE}:Authority:${NAMESPACE}' (case ignored): ${MATCHES[*]}" >&2
    exit 1
fi
AUTHORITY_REF="${MATCHES[0]}"
echo "Using authority ${AUTHORITY_REF}"

# Step 1: GeoJSON to GML. No shell runs in the container, so file names are never interpreted.
docker run --rm --user "$(id -u):$(id -g)" \
    -v "${INPUT_ABS_DIR}:/in:ro" -v "${WORK_DIR}:/work" \
    "$GDAL_IMAGE" \
    ogr2ogr -f GML -nlt MULTIPOLYGON -s_srs EPSG:4326 -t_srs EPSG:4326 \
        /work/zones.gml "/in/${INPUT_NAME}"

# Step 2: GML to NeTEx. The result replaces the output file only when the transform succeeds.
xsltproc --stringparam namespace "$NAMESPACE" \
    --stringparam authority-ref "$AUTHORITY_REF" \
    --stringparam current-timestamp "$(date -u +'%Y-%m-%dT%H:%M:%S')" \
    --stringparam current-epoch "$(date +%s)" \
    "$XSLT_FILE" "${WORK_DIR}/zones.gml" > "${WORK_DIR}/zones.xml"

mv -- "${WORK_DIR}/zones.xml" "$XML_OUTPUT_FILE"

echo "Processing complete. Output written to '${XML_OUTPUT_FILE}'."