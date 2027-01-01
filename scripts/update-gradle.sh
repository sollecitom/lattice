#!/usr/bin/env bash
set -euo pipefail
# Command substitutions fail the script too where bash supports it (4.4+); each download is also checked explicitly.
shopt -s inherit_errexit 2>/dev/null || true

props_file="gradle/wrapper/gradle-wrapper.properties"
# A release is adopted only once its distribution has been published for the run's minimum release age, none unless the workspace update sets one, and
# --skip-release-age-for=gradle takes one now (the workspace's release-age.sh, which a run with no minimum age doesn't need, so it runs outside the workspace).
readonly release_age_helper="../scripts/release-age.sh"
readonly release_age_name="gradle"
if [ -f "$release_age_helper" ]; then
    source "$release_age_helper"
    minimum_release_age_seconds=$(release_age_minimum_seconds) || exit 1
elif [ -z "${WORKSPACE_MINIMUM_RELEASE_AGE_SECONDS:-}" ] || [ "$WORKSPACE_MINIMUM_RELEASE_AGE_SECONDS" = 0 ]; then
    minimum_release_age_seconds=0
else
    echo "A minimum release age needs the workspace's $release_age_helper, which isn't there" >&2
    exit 1
fi
adoptable_until_epoch_seconds=$(( $(date -u +%s) - minimum_release_age_seconds ))
current_url=$(grep '^distributionUrl=' "$props_file" | cut -d= -f2- | sed 's/\\//g')
current_checksum=$(grep '^distributionSha256Sum=' "$props_file" | cut -d= -f2- || true)
current_version=$(printf '%s\n' "$current_url" | sed -nE 's#.*/gradle-([^/]+)-(all|bin)\.zip$#\1#p')

distribution_url() {
    printf 'https://services.gradle.org/distributions/gradle-%s-all.zip\n' "$1"
}

is_higher_version() {
    local candidate="$1" reference="$2"
    [ "$candidate" != "$reference" ] && [ "$(printf '%s\n%s\n' "$candidate" "$reference" | sort -V | tail -1)" = "$candidate" ]
}

# GNU date (Linux) and BSD date (macOS) spell the same conversion differently.
if date --version >/dev/null 2>&1; then
    http_date_epoch_seconds() { LC_ALL=C date -u -d "$1" +%s; }
else
    http_date_epoch_seconds() { LC_ALL=C date -j -u -f '%a, %d %b %Y %H:%M:%S GMT' "$1" +%s; }
fi

# When the distribution was published, in epoch seconds: the Last-Modified time of the file that services.gradle.org
# redirects to, set by the server when the file was uploaded (the versions list's buildTime is written by the build,
# before the upload). Prints nothing when the server gives no such time.
distribution_published_epoch_seconds() {
    local headers last_modified
    headers=$(curl -fsSIL "$(distribution_url "$1")") || return 0
    last_modified=$(printf '%s\n' "$headers" | tr -d '\r' | awk 'tolower($1) == "last-modified:" { sub(/^[^:]*: */, ""); value = $0 } END { print value }')
    [ -n "$last_modified" ] || return 0
    http_date_epoch_seconds "$last_modified" 2>/dev/null || true
}

# Final releases, highest first; fails when the list can't be fetched or read.
final_versions() {
    local versions_json
    versions_json=$(curl -fsSL https://services.gradle.org/versions/all) || return 1
    printf '%s\n' "$versions_json" \
        | jq -er '.[] | select(.final == true and .released == true and .broken == false and .snapshot == false and .nightly == false and .releaseNightly == false) | .version' \
        | sort -V -r
}

# The highest final release published at least the minimum age ago, or taken now by name, or the current version when none
# higher is; prints a line for each higher release held back. With no minimum age, the highest final release, whose age is
# never looked up.
adoptable_version() {
    local versions version published
    versions=$(final_versions) || { echo "Failed to read Gradle's list of releases" >&2; exit 1; }
    [ -n "$versions" ] || { echo "Gradle's list of releases holds no final release" >&2; exit 1; }
    while IFS= read -r version; do
        if ! is_higher_version "$version" "$current_version"; then
            break
        fi
        if [ "$minimum_release_age_seconds" -eq 0 ]; then
            printf '%s\n' "$version"
            return 0
        fi
        published=$(distribution_published_epoch_seconds "$version")
        # Adoption is the one explicit branch: anything that isn't a readable, old enough time holds the release back, unless it's taken now by name.
        if [[ "$published" =~ ^[0-9]+$ ]] && [ "$published" -le "$adoptable_until_epoch_seconds" ]; then
            printf '%s\n' "$version"
            return 0
        elif release_age_skipped_for "$release_age_name"; then
            release_age_allowing_line "Gradle $version" "$release_age_name" >&2
            printf '%s\n' "$version"
            return 0
        elif ! [[ "$published" =~ ^[0-9]+$ ]]; then
            echo "Holding back Gradle: not upgrading to $version (currently $current_version): $(release_age_unknown_clause "its distribution has no readable publication time" "$minimum_release_age_seconds" "$release_age_name")" >&2
        else
            echo "Holding back Gradle: not upgrading to $version (currently $current_version) $(release_age_held_clause published "$published" "$minimum_release_age_seconds" "$release_age_name")" >&2
        fi
    done <<< "$versions"
    printf '%s\n' "$current_version"
}

latest_version=$(adoptable_version) || exit 1
[ -n "$latest_version" ]

updated_url=$(distribution_url "$latest_version")
updated_checksum=$(curl -fsSL "${updated_url}.sha256") || { echo "Failed to fetch the checksum of $updated_url" >&2; exit 1; }

# The wrapper task overwrites the version update's Gradle problems report; inside the workspace pipeline, keep it for the
# pipeline's warnings summary (a no-op elsewhere).
if [ -f ../scripts/build-warnings.sh ]; then
    bash ../scripts/build-warnings.sh keep
fi
./gradlew \
    wrapper \
    --gradle-version "$latest_version" \
    --distribution-type all \
    --gradle-distribution-sha256-sum "$updated_checksum" \
    --no-validate-url

if grep -q '^validateDistributionUrl=' "$props_file"; then
    sed -i.bak 's/validateDistributionUrl=.*/validateDistributionUrl=true/' "$props_file" && rm "$props_file.bak"
else
    printf '\nvalidateDistributionUrl=true\n' >> "$props_file"
fi

if [ "$current_url" = "$updated_url" ]; then
    exit 0
fi

if [ "$current_checksum" = "$updated_checksum" ]; then
    exit 0
fi

echo "Updated wrapper checksum: ${updated_checksum}"
