#!/usr/bin/env bash
# Builds the website and publishes it to the Cloudflare Pages project
# 'myhealthpro' (https://myhealthpro.pages.dev), as a push to main would.
#
#   CLOUDFLARE_API_TOKEN=... scripts/deploy_web.sh
#
# CLOUDFLARE_API_TOKEN: dash.cloudflare.com/profile/api-tokens -> Create Token ->
# Custom token, permission Account -> Cloudflare Pages -> Edit. (Or run
# `npx wrangler login` once instead.)
# Needs apps/health_pro_app/env.json (scripts/deploy_supabase.sh writes it).
#
# It publishes whatever is checked out as the live site, so it runs only on
# main: on another branch (the green theme's new-theme) it stops. That
# branch's own site (myhealthpro-green) builds itself from a push.
set -euo pipefail
cd "$(dirname "$0")/.."

branch="$(git rev-parse --abbrev-ref HEAD 2>/dev/null || echo unknown)"
if [[ "$branch" != main ]]; then
  echo "scripts/deploy_web.sh publishes the live site (myhealthpro.pages.dev), so it runs only on main;" >&2
  echo "this is '$branch'. Switch with 'git checkout main', or push this branch for its own site." >&2
  exit 1
fi

[[ -f apps/health_pro_app/env.json ]] || { echo "apps/health_pro_app/env.json is missing (README, 'Run the app')." >&2; exit 1; }
bash scripts/build_web.sh
export npm_config_cache="${TMPDIR:-/tmp}/health-pro-npm-cache"
npx -y wrangler@4 pages deploy apps/health_pro_app/build/web --project-name myhealthpro --branch main --commit-dirty=true
