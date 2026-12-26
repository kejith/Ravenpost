# Task runner for Ravenpost. Run `just --list` to see all recipes.

set shell := ["bash", "-euo", "pipefail", "-c"]

game := env("WOW_FOREVER_DIR", "/mnt/c/Program Files (x86)/World of Warcraft/_forever_")

# List all available recipes
default:
    @just --list

# Fast iteration check (seconds): the addon in the simulated client
check-fast:
    for t in tests/test_*.py; do echo "==> $t"; uv run "$t"; done

# Full check, what CI runs
check: check-fast
    python3 tests/check_changelog.py
    stylua --check .
    uv run scripts/screenshots.py > /dev/null

# Format all Lua files
fmt:
    stylua .

# Paint every screen into build/shots, e.g. just shots --locale deDE
shots *args:
    uv run scripts/screenshots.py {{args}}

# Refresh the pictures of the README
images: shots
    mkdir -p docs/images
    cp build/shots/{window,guild,theme-day,settings-notify}.png docs/images/

# Renew the banner and the pictures of the CurseForge page (needs build/gameart)
store:
    uv run scripts/store_images.py
    @# The WowUp Hub shows the screenshots of this folder.
    @rm -rf .previews && mkdir .previews && cp docs/store/[0-9]*.jpg .previews/

# What has to be updated by hand on CurseForge since the last release
store-status:
    @uv run scripts/store_images.py --check
    @last=$(git describe --tags --abbrev=0 --match 'v*' 2>/dev/null || true); \
    if [ -z "$last" ]; then echo "no release yet: upload everything in docs/store and paste docs/curseforge-description.md"; \
    else echo "since $last:"; git diff --name-status "$last" -- docs/store docs/curseforge-description.md; fi

# Copy the addon into the game folder (WOW_FOREVER_DIR overrides the place); then /reload in the game
install:
    test -d "{{game}}/Interface/AddOns"
    rsync -rt --delete --include='/Ravenpost.toc' --include='/Bindings.xml' --include='/*.lua' --include='/Core/***' --include='/UI/***' --include='/Media/***' --exclude='*' ./ "{{game}}/Interface/AddOns/Ravenpost/"
