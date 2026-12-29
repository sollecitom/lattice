#!/usr/bin/env bash
set -euo pipefail

props_file="gradle/wrapper/gradle-wrapper.properties"
# A release is adopted only once its distribution has been published this long, so a malicious release can be found and pulled before we adopt it.
readonly minimum_release_age_days=7
adoptable_until_epoch_seconds=$(( $(date -u +%s) - minimum_release_age_days * 24 * 60 * 60 ))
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

utc_time() {
    date -u -r "$1" '+%Y-%m-%d %H:%M UTC'
}

# When the distribution was published, in epoch seconds: the Last-Modified time of the file that services.gradle.org
# redirects to, set by the server when the file was uploaded (the versions list's buildTime is written by the build,
# before the upload). Prints nothing when the server gives no such time.
distribution_published_epoch_seconds() {
    local last_modified
    last_modified=$(curl -fsSIL "$(distribution_url "$1")" | tr -d '\r' | awk 'tolower($1) == "last-modified:" { sub(/^[^:]*: */, ""); value = $0 } END { print value }')
    [ -n "$last_modified" ] || return 0
    LC_ALL=C date -j -u -f '%a, %d %b %Y %H:%M:%S GMT' "$last_modified" +%s 2>/dev/null || true
}

# Final releases, highest first.
final_versions() {
    curl -fsSL https://services.gradle.org/versions/all \
        | jq -r '.[] | select(.final == true and .released == true and .broken == false and .snapshot == false and .nightly == false and .releaseNightly == false) | .version' \
        | sort -V -r
}

# The highest final release published at least the minimum age ago, or the current version when none higher is;
# prints a line for each higher release held back.
adoptable_version() {
    local version published
    for version in $(final_versions); do
        if ! is_higher_version "$version" "$current_version"; then
            break
        fi
        published=$(distribution_published_epoch_seconds "$version")
        if [ -z "$published" ]; then
            echo "Holding back Gradle $version (its distribution has no publication time, so its age is unknown)" >&2
        elif [ "$published" -gt "$adoptable_until_epoch_seconds" ]; then
            echo "Holding back Gradle $version until $(utc_time $(( published + minimum_release_age_days * 24 * 60 * 60 ))) (published $(utc_time "$published"); minimum release age $minimum_release_age_days days)" >&2
        else
            printf '%s\n' "$version"
            return 0
        fi
    done
    printf '%s\n' "$current_version"
}

latest_version=$(adoptable_version)
[ -n "$latest_version" ]

updated_url=$(distribution_url "$latest_version")
updated_checksum=$(curl -fsSL "${updated_url}.sha256")

./gradlew \
    wrapper \
    --gradle-version "$latest_version" \
    --distribution-type all \
    --gradle-distribution-sha256-sum "$updated_checksum" \
    --no-validate-url

if grep -q '^validateDistributionUrl=' "$props_file"; then
    sed -i '' 's/validateDistributionUrl=.*/validateDistributionUrl=true/' "$props_file"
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
