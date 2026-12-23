#!/usr/bin/env bash
# Build, package, tag, and publish a Snapzy release to GitHub Releases.
#
# Usage:
#   ./scripts/release.sh                 # Release current MARKETING_VERSION
#   ./scripts/release.sh 1.33.0          # Bump to 1.33.0, commit, tag, build, and publish
#   ./scripts/release.sh v1.33.0         # Leading "v" is stripped automatically
#   ./scripts/release.sh --dry-run 1.33.0
set -euo pipefail

APP_NAME="Snapzy"
PBXPROJ="Snapzy.xcodeproj/project.pbxproj"
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DIST_DIR="$ROOT_DIR/dist"

DRY_RUN=0
ALLOW_DIRTY=0
SKIP_BUILD=0
SIGN_FLAG=""
REQUESTED_VERSION=""

if [[ -t 1 ]]; then
  BLUE=$'\033[0;34m'
  GREEN=$'\033[0;32m'
  YELLOW=$'\033[0;33m'
  RED=$'\033[0;31m'
  BOLD=$'\033[1m'
  NC=$'\033[0m'
else
  BLUE=""
  GREEN=""
  YELLOW=""
  RED=""
  BOLD=""
  NC=""
fi

info() { printf "%sinfo:%s %s\n" "$BLUE$BOLD" "$NC" "$1"; }
warn() { printf "%swarn:%s %s\n" "$YELLOW$BOLD" "$NC" "$1" >&2; }
success() { printf "%ssuccess:%s %s\n" "$GREEN$BOLD" "$NC" "$1"; }
fail() {
  printf "%serror:%s %s\n" "$RED$BOLD" "$NC" "$1" >&2
  exit 1
}

usage() {
  cat <<USAGE
${BOLD}Usage:${NC} $0 [options] [version]

Build Snapzy (Release), package .dmg / .zip / SHA256SUMS.txt, create & push
git tag v<version>, and publish to GitHub Releases via gh.

${BOLD}Options:${NC}
  --dry-run        Build and package locally without committing, tagging, or uploading
  --allow-dirty    Allow releasing with uncommitted changes in the working tree
  --skip-build     Reuse existing dist/Snapzy.app if its version matches
  --ad-hoc         Pass --ad-hoc to build_and_copy.sh
  --unsigned       Pass --unsigned to build_and_copy.sh
  --signed         Pass --signed to build_and_copy.sh
  -h, --help       Show this help

${BOLD}Examples:${NC}
  $0
  $0 1.33.0
  $0 --dry-run 1.33.0
USAGE
}

require_command() {
  command -v "$1" >/dev/null 2>&1 || fail "Missing required command: $1"
}

read_current_version() {
  grep -m1 'MARKETING_VERSION' "$ROOT_DIR/$PBXPROJ" | sed 's/.*= //; s/;.*//' | tr -d ' '
}

read_current_build() {
  grep -m1 'CURRENT_PROJECT_VERSION' "$ROOT_DIR/$PBXPROJ" | sed 's/.*= //; s/;.*//' | tr -d ' '
}

parse_args() {
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --dry-run)
        DRY_RUN=1
        shift
        ;;
      --allow-dirty)
        ALLOW_DIRTY=1
        shift
        ;;
      --skip-build)
        SKIP_BUILD=1
        shift
        ;;
      --ad-hoc|--unsigned|--signed)
        SIGN_FLAG="$1"
        shift
        ;;
      -h|--help)
        usage
        exit 0
        ;;
      -*)
        fail "Unknown option: $1"
        ;;
      *)
        [[ -z "$REQUESTED_VERSION" ]] || fail "Unexpected extra argument: $1"
        REQUESTED_VERSION="${1#v}"
        shift
        ;;
    esac
  done
}

update_project_version() {
  local current_version="$1"
  local new_version="$2"
  local current_build new_build

  current_build="$(read_current_build)"
  new_build=$((current_build + 1))

  info "Updating $PBXPROJ: $current_version (build $current_build) -> $new_version (build $new_build)"
  sed "s/MARKETING_VERSION = ${current_version};/MARKETING_VERSION = ${new_version};/g" \
    "$ROOT_DIR/$PBXPROJ" > "$ROOT_DIR/${PBXPROJ}.tmp"
  mv "$ROOT_DIR/${PBXPROJ}.tmp" "$ROOT_DIR/$PBXPROJ"

  sed "s/CURRENT_PROJECT_VERSION = ${current_build};/CURRENT_PROJECT_VERSION = ${new_build};/g" \
    "$ROOT_DIR/$PBXPROJ" > "$ROOT_DIR/${PBXPROJ}.tmp"
  mv "$ROOT_DIR/${PBXPROJ}.tmp" "$ROOT_DIR/$PBXPROJ"
}

package_artifacts() {
  local version="$1"
  local app_path="$DIST_DIR/${APP_NAME}.app"
  local zip_path="$DIST_DIR/${APP_NAME}-v${version}.zip"
  local dmg_path="$DIST_DIR/${APP_NAME}-v${version}.dmg"
  local checksums_path="$DIST_DIR/SHA256SUMS.txt"
  local staging_dir

  [[ -d "$app_path" ]] || fail "App bundle not found: $app_path"

  rm -f "$zip_path" "$dmg_path" "$checksums_path"

  info "Creating zip archive: $(basename "$zip_path")"
  /usr/bin/ditto -c -k --sequesterRsrc --keepParent "$app_path" "$zip_path"

  info "Creating DMG image: $(basename "$dmg_path")"
  staging_dir="$(mktemp -d)"
  trap 'rm -rf "${staging_dir:-}"' RETURN
  /usr/bin/ditto "$app_path" "$staging_dir/${APP_NAME}.app"
  ln -s /Applications "$staging_dir/Applications"
  hdiutil create \
    -volname "$APP_NAME" \
    -srcfolder "$staging_dir" \
    -ov \
    -format UDZO \
    "$dmg_path" >/dev/null
  rm -rf "$staging_dir"
  trap - RETURN

  info "Generating SHA256SUMS.txt"
  (
    cd "$DIST_DIR"
    shasum -a 256 "$(basename "$dmg_path")" "$(basename "$zip_path")" > "$checksums_path"
  )

  success "Packaged artifacts in $DIST_DIR:"
  printf "  - %s\n" "$(basename "$dmg_path")"
  printf "  - %s\n" "$(basename "$zip_path")"
  printf "  - %s\n" "$(basename "$checksums_path")"
}

main() {
  parse_args "$@"
  cd "$ROOT_DIR"

  require_command git
  require_command ditto
  require_command hdiutil
  require_command shasum

  if [[ "$DRY_RUN" -eq 0 ]]; then
    require_command gh
    gh auth status >/dev/null 2>&1 || fail "GitHub CLI is not authenticated. Run 'gh auth login' first."
  fi

  local current_version target_version tag_name branch_name
  current_version="$(read_current_version)"
  [[ -n "$current_version" ]] || fail "Could not read MARKETING_VERSION from $PBXPROJ"

  target_version="${REQUESTED_VERSION:-$current_version}"
  tag_name="v${target_version}"
  branch_name="$(git branch --show-current)"

  if [[ "$DRY_RUN" -eq 0 && "$ALLOW_DIRTY" -eq 0 ]]; then
    if [[ -n "$(git status --porcelain)" ]]; then
      fail "Working tree is not clean. Commit/stash your changes first, or pass --allow-dirty."
    fi
  fi

  if [[ "$DRY_RUN" -eq 0 ]]; then
    if git rev-parse "$tag_name" >/dev/null 2>&1; then
      fail "Git tag '$tag_name' already exists. Specify a new version (e.g. make release v=1.33.0)."
    fi
  fi

  if [[ "$target_version" != "$current_version" ]]; then
    if [[ "$DRY_RUN" -eq 1 ]]; then
      warn "[dry-run] Would bump MARKETING_VERSION from $current_version to $target_version"
    else
      update_project_version "$current_version" "$target_version"
      git add "$PBXPROJ"
      git commit -m "chore(release): 发布 ${tag_name}"
    fi
  fi

  local app_path="$DIST_DIR/${APP_NAME}.app"
  local need_build=1
  if [[ "$SKIP_BUILD" -eq 1 && -d "$app_path" ]]; then
    local built_version
    built_version="$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$app_path/Contents/Info.plist" 2>/dev/null || true)"
    if [[ "$built_version" == "$target_version" ]]; then
      info "Reusing existing $app_path (version $built_version)"
      need_build=0
    fi
  fi

  if [[ "$need_build" -eq 1 ]]; then
    local build_cmd=("$ROOT_DIR/scripts/build_and_copy.sh" --configuration Release --output "$DIST_DIR")
    if [[ -n "$SIGN_FLAG" ]]; then
      build_cmd+=("$SIGN_FLAG")
    fi
    "${build_cmd[@]}"
  fi

  package_artifacts "$target_version"

  local dmg_path="$DIST_DIR/${APP_NAME}-v${target_version}.dmg"
  local zip_path="$DIST_DIR/${APP_NAME}-v${target_version}.zip"
  local checksums_path="$DIST_DIR/SHA256SUMS.txt"

  if [[ "$DRY_RUN" -eq 1 ]]; then
    warn "[dry-run] Skipping git tag, git push, and GitHub Release upload for ${tag_name}."
    exit 0
  fi

  info "Creating git tag ${tag_name}..."
  git tag -a "$tag_name" -m "Release ${tag_name}"

  info "Pushing ${branch_name} and ${tag_name} to origin..."
  git push origin "$branch_name"
  git push origin "$tag_name"

  local gh_args=(
    release create "$tag_name"
    "$dmg_path"
    "$zip_path"
    "$checksums_path"
    --title "${APP_NAME} ${tag_name}"
    --generate-notes
  )
  if [[ "$target_version" == *-* ]]; then
    gh_args+=(--prerelease)
  fi

  info "Publishing GitHub Release ${tag_name}..."
  gh "${gh_args[@]}"
  success "Released ${APP_NAME} ${tag_name} to GitHub Releases."
}

main "$@"
