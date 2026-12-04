#!/bin/bash
set -euo pipefail
project_root="$(cd "$(dirname "$0")/.." && pwd)"
verification_dir="${TWR_VERIFY_DIR:-/private/tmp/tower-window-recall-qa/core}"
mkdir -p "$verification_dir"
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
core_dir="$project_root/TowerWindowRecall/TowerWindowRecall/Core"
xcrun --sdk macosx swiftc -parse-as-library -swift-version 5 \
  "$core_dir/GameModels.swift" \
  "$core_dir/ContentCatalog.swift" \
  "$core_dir/PatternGenerator.swift" \
  "$core_dir/ProgressStore.swift" \
  "$project_root/Tools/VerifyGameCore.swift" \
  -o "$verification_dir/core-verification"
"$verification_dir/core-verification" \
  "$project_root/TowerWindowRecall/TowerWindowRecall/content.json" \
  "$verification_dir"
