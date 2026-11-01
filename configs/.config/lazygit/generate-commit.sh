#!/usr/bin/env bash
# Generate a conventional git commit message using Antigravity (agy)

set -uo pipefail

# Ensure agy is available
if ! command -v agy >/dev/null 2>&1; then
    echo "Error: 'agy' command not found in PATH."
    read -n 1 -s -r -p "Press any key to return..."
    exit 1
fi

# Ensure inside a git repo
if ! git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
    echo "Error: Not inside a git repository."
    read -n 1 -s -r -p "Press any key to return..."
    exit 1
fi

# Check staged changes
DIFF=$(git diff --cached)

if [ -z "$DIFF" ]; then
    UNSTAGED_DIFF=$(git diff)
    if [ -n "$UNSTAGED_DIFF" ]; then
        echo "No changes are staged, but working tree changes exist."
        read -r -p "Stage all tracked changes (git add -u) and proceed? [y/N]: " stage_reply
        if [[ "$stage_reply" =~ ^[Yy]$ ]]; then
            git add -u
            DIFF=$(git diff --cached)
        else
            echo "Cancelled. Stage files before committing."
            sleep 1
            exit 0
        fi
    else
        echo "No staged or unstaged changes found to commit."
        read -n 1 -s -r -p "Press any key to return..."
        exit 0
    fi
fi

# Truncate diff if extremely large to maintain responsiveness
TRUNCATED_DIFF=$(printf "%s\n" "$DIFF" | head -n 1500)

PROMPT="You are an expert developer. Generate a concise, high-quality Git commit message following the Conventional Commits specification (e.g. feat(scope): description, fix(scope): description, chore, refactor, etc.) based on this git diff.
Output ONLY the raw commit message text (a single summary line, optionally followed by a blank line and brief bullet points if multifaceted).
Do NOT include markdown backticks or code blocks.
Do NOT include preamble, greeting, or explanation."

while true; do
    echo "Generating commit message with Antigravity..."
    RAW_MSG=$(printf "%s\n" "$TRUNCATED_DIFF" | agy --effort low --disable-slash-commands -p "$PROMPT" 2>/dev/null || true)

    # Strip code block fences if any
    MSG=$(printf "%s\n" "$RAW_MSG" | sed -e '1{/^```/d}' -e '${/^```/d}')
    # Strip leading/trailing blank lines
    MSG=$(printf "%s\n" "$MSG" | awk 'NF{found=1} found' | tac | awk 'NF{found=1} found' | tac)

    if [ -z "$MSG" ]; then
        echo "Failed to generate commit message from Antigravity."
        read -r -p "Retry? [y/N]: " retry_reply
        if [[ "$retry_reply" =~ ^[Yy]$ ]]; then
            continue
        else
            exit 1
        fi
    fi

    echo ""
    echo "=================================================="
    echo "           Antigravity Commit Message"
    echo "=================================================="
    printf "%s\n" "$MSG"
    echo "=================================================="
    echo "[Enter / y] Accept and commit"
    echo "[e]         Edit before committing in \$EDITOR"
    echo "[r]         Regenerate"
    echo "[n / q]     Cancel"
    echo "=================================================="
    read -r -p "Select option [Y/e/r/n]: " choice

    case "$choice" in
        ""|[Yy]*)
            if git commit -m "$MSG"; then
                echo "Committed successfully."
            else
                read -n 1 -s -r -p "Commit failed. Press any key to continue..."
            fi
            break
            ;;
        [Ee]*)
            TMPFILE=$(mktemp /tmp/git-commit-msg.XXXXXX)
            printf "%s\n" "$MSG" > "$TMPFILE"
            if git commit -e -F "$TMPFILE"; then
                echo "Committed successfully."
            else
                read -n 1 -s -r -p "Commit failed or aborted. Press any key to continue..."
            fi
            rm -f "$TMPFILE"
            break
            ;;
        [Rr]*)
            echo ""
            continue
            ;;
        *)
            echo "Cancelled."
            break
            ;;
    esac
done
