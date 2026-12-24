#!/bin/bash
# Archive CommuteApp and upload it to TestFlight (internal testing only).
#   scripts/testflight.sh --check               unsigned archive, no upload
#   TEAM_ID=XXXXXXXXXX scripts/testflight.sh    signed archive + upload
# Uploading needs Xcode signed in to the paid account and an app record in
# App Store Connect for the bundle ID.
set -euo pipefail
cd "$(dirname "$0")/.."

DB=CommuteApp/Resources/njtransit_gtfs.sqlite
LAST=$(sqlite3 -readonly "$DB" "select max(date) from calendar_dates")
if [[ -z "$LAST" || "$LAST" < "$(date +%Y%m%d)" ]]; then
  echo "Bus schedule ended ${LAST:-unknown}. Delete scripts/.cache/bus_data.zip and run scripts/build_gtfs_db.py first." >&2
  exit 1
fi
echo "Bus schedule valid through $LAST"

BUILD=$(date -u +%Y%m%d%H%M)
OUT=$(mktemp -d "${TMPDIR:-/tmp}/commute-testflight.XXXXXX")
ARCHIVE="$OUT/CommuteApp.xcarchive"
ARGS=(-project CommuteApp.xcodeproj -scheme CommuteApp -configuration Release
      -destination 'generic/platform=iOS' -archivePath "$ARCHIVE" -quiet
      "CURRENT_PROJECT_VERSION=$BUILD")

if [[ "${1:-}" == "--check" ]]; then
  xcodebuild archive "${ARGS[@]}" CODE_SIGNING_ALLOWED=NO
  echo "Check passed: build $BUILD at $ARCHIVE"
  exit 0
fi

: "${TEAM_ID:?Set TEAM_ID to your paid team ID (developer.apple.com/account, Membership details)}"
xcodebuild archive "${ARGS[@]}" "DEVELOPMENT_TEAM=$TEAM_ID" -allowProvisioningUpdates

cat > "$OUT/ExportOptions.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>method</key><string>app-store-connect</string>
  <key>destination</key><string>upload</string>
  <key>signingStyle</key><string>automatic</string>
  <key>teamID</key><string>$TEAM_ID</string>
  <key>testFlightInternalTestingOnly</key><true/>
  <key>manageAppVersionAndBuildNumber</key><false/>
</dict></plist>
PLIST
xcodebuild -exportArchive -archivePath "$ARCHIVE" -exportPath "$OUT/export" \
  -exportOptionsPlist "$OUT/ExportOptions.plist" -allowProvisioningUpdates
echo "Uploaded build $BUILD. It appears in TestFlight once Apple finishes processing."
