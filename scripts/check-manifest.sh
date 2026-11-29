#!/usr/bin/env bash
# Checks the plugin folder against the Omarchy marketplace publishing rules
# (https://plugins.omarchy.org/publish.html). Runs in CI and locally:
#   scripts/check-manifest.sh [plugin-dir]
set -euo pipefail

dir=${1:-.}
cd "$dir"
status=0
fail() { echo "::error::$*"; status=1; }

[[ -f manifest.json ]] || { fail "manifest.json missing from the repository root"; exit 1; }
jq empty manifest.json 2>/dev/null || { fail "manifest.json is not valid JSON"; exit 1; }

for field in schemaVersion id name version author description kinds entryPoints; do
  jq -e --arg f "$field" 'has($f) and .[$f] != null and .[$f] != ""' manifest.json >/dev/null \
    || fail "manifest.json: required field '$field' is missing or empty"
done

jq -e '.schemaVersion == 1' manifest.json >/dev/null || fail "manifest.json: schemaVersion must be 1"

id=$(jq -r '.id' manifest.json)
[[ $id =~ ^[a-z0-9]+(-[a-z0-9]+)*(\.[a-z0-9]+(-[a-z0-9]+)*)+$ ]] \
  || fail "manifest.json: id '$id' must be a lowercase namespaced identifier (e.g. io.github.yourname.plugin)"
[[ $id == omarchy.* ]] && fail "manifest.json: the omarchy.* namespace is reserved"

version=$(jq -r '.version' manifest.json)
(( ${#version} <= 64 )) || fail "manifest.json: version is longer than 64 characters"

jq -e '.omarchy.clonedFrom? == null' manifest.json >/dev/null \
  || fail "manifest.json: remove the omarchy.clonedFrom marker before publishing"

# Each kind must have its entry point, and every entry point must be a safe
# relative path to a file that exists.
declare -A key_for=([bar-widget]=barWidget [panel]=panel [overlay]=overlay [menu]=menu [service]=service [bar]=bar)
while read -r kind; do
  key=${key_for[$kind]:-}
  [[ -n $key ]] || { fail "manifest.json: unknown kind '$kind'"; continue; }
  jq -e --arg k "$key" '.entryPoints[$k] | type == "string"' manifest.json >/dev/null \
    || fail "manifest.json: kind '$kind' needs entryPoints.$key"
done < <(jq -r '.kinds[]' manifest.json)

while read -r entry; do
  if [[ $entry == /* || $entry == *..* ]]; then
    fail "manifest.json: entry point '$entry' must be a relative path inside the plugin"
  elif [[ ! -f $entry ]]; then
    fail "entry point file not found: '$entry'"
  fi
done < <(jq -r '.entryPoints[]' manifest.json)

links=$(find . -path ./.git -prune -o -type l -print)
[[ -z $links ]] || fail "plugin folders cannot contain symlinks: $links"

compgen -G 'README*' >/dev/null || fail "a root README is required"
compgen -G 'LICENSE*' >/dev/null || compgen -G 'COPYING*' >/dev/null || fail "a root license file is required"

if (( status == 0 )); then echo "manifest OK: $id $version"; fi
exit $status
