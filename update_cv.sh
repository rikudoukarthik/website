#!/bin/bash
set -e  # Exit on any error

# === CONFIGURATION ===
USER="rikudoukarthik"       # GitHub username/org
REPO="vitae"                # Repo containing CV
BRANCH="main"               # Branch name
REMOTE_FILE="CV.pdf"        # Path to PDF in that repo
RAW_URL="https://raw.githubusercontent.com/$USER/$REPO/$BRANCH/$REMOTE_FILE"

DEST_DIR="docs"
ABOUT_FILE="about.qmd"      # Single Quarto About page at root

NAME_PREFIX="CV_K-Thrikkadeeri"
YEAR=$(date +"%Y")
MONTH=$(date +"%m")
MONTH_NAME=$(date +"%b")  # Short month name for text (e.g., Dec)
NEW_FILENAME="${NAME_PREFIX}_${YEAR}${MONTH}.pdf"


# ===== DOWNLOAD =====
echo "Downloading latest CV..."
curl -sL "$RAW_URL" -o "${DEST_DIR}/${NEW_FILENAME}"

# ===== REMOVE OLD FILE(S) =====
echo "Removing old CV file(s)..."
find "$DEST_DIR" -type f -name "${NAME_PREFIX}_*.pdf" ! -name "$NEW_FILENAME" -delete

# ===== UPDATE ABOUT PAGE =====
echo "Updating ${ABOUT_FILE}..."
# changing link label (text: CV (Mon YYYY))
sed -E "s/CV \([A-Za-z]{3} [0-9]{4}\)/CV (${MONTH_NAME} ${YEAR})/" "$ABOUT_FILE" > "${ABOUT_FILE}.tmp" && mv "${ABOUT_FILE}.tmp" "$ABOUT_FILE"
# changing filename call (href path: docs/CV_K-Thrikkadeeri_YYYYMM.pdf)
sed -E "s/${NAME_PREFIX}_[0-9]{6}\.pdf/${NEW_FILENAME}/" "$ABOUT_FILE" > "${ABOUT_FILE}.tmp" && mv "${ABOUT_FILE}.tmp" "$ABOUT_FILE"

echo "Done! New CV: $NEW_FILENAME"
