#!/bin/bash
# Claude Code status line - shows context window usage percentage

input=$(cat)

# Exit gracefully if no input or invalid JSON
if [ -z "$input" ]; then
    exit 0
fi

MODEL=$(echo "$input" | jq -r '.model.display_name // empty' 2>/dev/null)
MODEL_ID=$(echo "$input" | jq -r '.model.id // empty' 2>/dev/null)
CONTEXT_SIZE=$(echo "$input" | jq -r '.context_window.context_window_size // empty' 2>/dev/null)
USAGE=$(echo "$input" | jq '.context_window.current_usage // null' 2>/dev/null)

# Exit if missing critical data
if [ -z "$MODEL" ] || [ -z "$CONTEXT_SIZE" ] || [ "$CONTEXT_SIZE" = "null" ] || [ "$CONTEXT_SIZE" -eq 0 ] 2>/dev/null; then
    exit 0
fi

# Max output tokens - default is 32000 unless CLAUDE_CODE_MAX_OUTPUT_TOKENS is set
# The model-specific limits only matter if env var is set higher
DEFAULT_MAX=32000
if [ -n "$CLAUDE_CODE_MAX_OUTPUT_TOKENS" ]; then
    # Get model's max limit
    case "$MODEL_ID" in
        *opus-4-5*|*sonnet-4*|*haiku-4*) MODEL_MAX=64000 ;;
        *opus-4*)      MODEL_MAX=32000 ;;
        *3-5*)         MODEL_MAX=8192 ;;
        *claude-3-opus*) MODEL_MAX=4096 ;;
        *claude-3-sonnet*) MODEL_MAX=8192 ;;
        *claude-3-haiku*) MODEL_MAX=4096 ;;
        *)             MODEL_MAX=32000 ;;
    esac
    # Cap to 64000 max, then take min with model limit
    ENV_VAL=$CLAUDE_CODE_MAX_OUTPUT_TOKENS
    [ "$ENV_VAL" -gt 64000 ] && ENV_VAL=64000
    [ "$ENV_VAL" -lt "$MODEL_MAX" ] && MAX_OUTPUT=$ENV_VAL || MAX_OUTPUT=$MODEL_MAX
else
    MAX_OUTPUT=$DEFAULT_MAX
fi

# Calculate autocompact buffer
# EHA = contextSize - maxOutputTokens (available context)
EHA=$((CONTEXT_SIZE - MAX_OUTPUT))

if [ -n "$CLAUDE_AUTOCOMPACT_PCT_OVERRIDE" ]; then
    # threshold = min(EHA * pct/100, EHA - 13000)
    PCT_THRESHOLD=$((EHA * CLAUDE_AUTOCOMPACT_PCT_OVERRIDE / 100))
    DEFAULT_THRESHOLD=$((EHA - 13000))
    if [ "$PCT_THRESHOLD" -lt "$DEFAULT_THRESHOLD" ]; then
        THRESHOLD=$PCT_THRESHOLD
    else
        THRESHOLD=$DEFAULT_THRESHOLD
    fi
else
    THRESHOLD=$((EHA - 13000))
fi

# Buffer = contextSize - threshold (only if autocompact enabled)
# Check env vars and config file
AUTOCOMPACT_ENABLED=1
# Check DISABLE_COMPACT env var
if [ -n "$DISABLE_COMPACT" ] && [ "$DISABLE_COMPACT" != "0" ] && [ "$DISABLE_COMPACT" != "false" ]; then
    AUTOCOMPACT_ENABLED=0
fi
# Check DISABLE_AUTO_COMPACT env var
if [ -n "$DISABLE_AUTO_COMPACT" ] && [ "$DISABLE_AUTO_COMPACT" != "0" ] && [ "$DISABLE_AUTO_COMPACT" != "false" ]; then
    AUTOCOMPACT_ENABLED=0
fi
# Check config file (defaults to true if not set)
CONFIG_FILE="$HOME/.claude.json"
if [ -f "$CONFIG_FILE" ]; then
    CONFIG_VAL=$(jq -r 'if has("autoCompactEnabled") then .autoCompactEnabled else true end' "$CONFIG_FILE" 2>/dev/null)
    if [ "$CONFIG_VAL" = "false" ]; then
        AUTOCOMPACT_ENABLED=0
    fi
fi

# Calculate buffer based on compact settings
# - Full autocompact enabled: use full threshold buffer
# - Autocompact disabled but compact enabled: use 3k blocking buffer
# - All compact disabled: no buffer
COMPACT_DISABLED=0
if [ -n "$DISABLE_COMPACT" ] && [ "$DISABLE_COMPACT" != "0" ] && [ "$DISABLE_COMPACT" != "false" ]; then
    COMPACT_DISABLED=1
fi

if [ "$AUTOCOMPACT_ENABLED" = "1" ]; then
    BUFFER=$((CONTEXT_SIZE - THRESHOLD))
elif [ "$COMPACT_DISABLED" = "0" ]; then
    BUFFER=3000
else
    BUFFER=0
fi

if [ "$USAGE" != "null" ]; then
    # Calculate current context from current_usage fields
    CURRENT_TOKENS=$(echo "$USAGE" | jq '.input_tokens + .cache_creation_input_tokens + .cache_read_input_tokens')
    # Claude Code reserves MAX_OUTPUT tokens for response
    # Total = input tokens + reserved output space
    TOTAL_USED=$((CURRENT_TOKENS + MAX_OUTPUT))

    # Percentage of full context window
    PERCENT_USED=$((TOTAL_USED * 100 / CONTEXT_SIZE))

    # Progress bar (10 chars wide)
    BAR_WIDTH=10
    FILLED=$((PERCENT_USED * BAR_WIDTH / 100))
    [ "$FILLED" -gt "$BAR_WIDTH" ] && FILLED=$BAR_WIDTH
    EMPTY=$((BAR_WIDTH - FILLED))

    BAR=$(printf '%*s' "$FILLED" '' | tr ' ' '▓')
    BAR="${BAR}$(printf '%*s' "$EMPTY" '' | tr ' ' '░')"

    OUTPUT="[$MODEL] ${BAR} ${PERCENT_USED}%"

    # Right align
    TERM_WIDTH=$(tput cols 2>/dev/null || echo 80)
    OUTPUT_LEN=${#OUTPUT}
    PADDING=$((TERM_WIDTH - OUTPUT_LEN))
    [ "$PADDING" -lt 0 ] && PADDING=0

    printf '%*s%s\n' "$PADDING" '' "$OUTPUT"
else
    echo "[$MODEL] Context: n/a"
fi
