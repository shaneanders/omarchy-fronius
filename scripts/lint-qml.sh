#!/usr/bin/env bash
# Lints the plugin's QML against an Omarchy shell tree, the way Omarchy's own
# test/shell.d/qmllint-test.sh does: the shell is exposed under the `qs` import
# URI so `import qs.Commons` and `import qs.Ui` resolve.
#   scripts/lint-qml.sh [omarchy-shell-dir]   (default: $OMARCHY_PATH/shell)
set -euo pipefail

shell_dir=${1:-${OMARCHY_PATH:-/usr/share/omarchy}/shell}
[[ -d $shell_dir/Commons ]] || { echo "Omarchy shell not found at $shell_dir" >&2; exit 2; }

qmllint=/usr/lib/qt6/bin/qmllint
[[ -x $qmllint ]] || qmllint=$(command -v qmllint || command -v qmllint6) \
  || { echo "qmllint not installed (qt6-declarative)" >&2; exit 2; }

import_root=$(mktemp -d)
trap 'rm -rf "$import_root"' EXIT
ln -s "$(realpath "$shell_dir")" "$import_root/qs"
args=(-I "$import_root")
[[ -d /usr/lib/qt6/qml ]] && args+=(-I /usr/lib/qt6/qml)
# Same categories Omarchy's shell/.qmllint.ini disables: Quickshell .qmltypes
# gaps make them noise for anything that touches the bar or Style singletons.
for category in incompatible-type stale-property-read uncreatable-type \
    block-scope-var-declaration id-shadows-member missing-property \
    property-override renamed-type unqualified; do
  args+=("--$category" disable)
done
args+=(--max-warnings 0)

mapfile -t files < <(find . -path ./.git -prune -o -name '*.qml' -type f -print | sort)
"$qmllint" "${args[@]}" "${files[@]}"
