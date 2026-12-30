# Build products stay on this Mac's own disk: the project may live on a slower network drive.
CACHE="$HOME/Library/Caches/Maestra"
cd "$(dirname "${BASH_SOURCE[0]}")/.."

# Some Macs keep a stale Swift 5.10 interface file after a Command Line Tools update, which makes
# every Package.swift fail to link. Use a private copy without it; system files are not touched.
PM_LIBS="/Library/Developer/CommandLineTools/usr/lib/swift/pm"
if [[ "$(xcode-select -p)" == "/Library/Developer/CommandLineTools" ]] &&
   grep -qs "Swift version 5.10 " "$PM_LIBS"/ManifestAPI/PackageDescription.swiftmodule/*.private.swiftinterface; then
  export SWIFTPM_CUSTOM_LIBS_DIR="$CACHE/swiftpm-libs"
  mkdir -p "$SWIFTPM_CUSTOM_LIBS_DIR"
  rsync -a --delete --exclude '*.private.swiftinterface' "$PM_LIBS/ManifestAPI" "$PM_LIBS/PluginAPI" "$SWIFTPM_CUSTOM_LIBS_DIR/"
fi
