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

# Copy the addon into the game folder (WOW_FOREVER_DIR overrides the place); then /reload in the game
install:
    test -d "{{game}}/Interface/AddOns"
    rsync -rt --delete --include='/Ravenpost.toc' --include='/Bindings.xml' --include='/*.lua' --include='/Core/***' --include='/UI/***' --include='/Media/***' --exclude='*' ./ "{{game}}/Interface/AddOns/Ravenpost/"
