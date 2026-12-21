#!/bin/bash
# Prints the Co-authored-by trailer for a GitHub user, using their noreply
# address so GitHub links the commit to their profile.
#   scripts/coauthor.sh tapariapurv
set -euo pipefail
[[ $# -eq 1 ]] || { echo "usage: $0 <github-login>" >&2; exit 2; }
gh api "users/$1" --jq '"Co-authored-by: \(.name // .login) <\(.id)+\(.login)@users.noreply.github.com>"'
