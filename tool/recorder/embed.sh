#!/bin/sh
set -eu
recorder_source="$SRCROOT/recorder/ipcam-recorder"
recorder_destination="$TARGET_BUILD_DIR/$CONTENTS_FOLDER_PATH/Helpers/ipcam-recorder"
mkdir -p "$(dirname "$recorder_destination")" "$TARGET_BUILD_DIR/$UNLOCALIZED_RESOURCES_FOLDER_PATH/RecorderLicenses"
cp "$recorder_source" "$recorder_destination"
chmod 755 "$recorder_destination"
cp "$SRCROOT/recorder/COPYING.LGPLv2.1" "$SRCROOT/recorder/NOTICE.md" "$TARGET_BUILD_DIR/$UNLOCALIZED_RESOURCES_FOLDER_PATH/RecorderLicenses/"
/usr/bin/codesign --force --sign "${EXPANDED_CODE_SIGN_IDENTITY:--}" \
  --identifier "$PRODUCT_BUNDLE_IDENTIFIER.recorder" --options runtime \
  --entitlements "$SRCROOT/recorder/Helper.entitlements" "$recorder_destination"
