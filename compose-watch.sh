#!/bin/bash

# Ensure we cleanly exit the watch loop when Ctrl+C is pressed
trap "echo -e '\nExiting dashboard...'; exit 0" SIGINT SIGTERM

# Check if a docker-compose file exists in the current directory
if [ ! -f "docker-compose.yml" ] && [ ! -f "compose.yaml" ] && [ ! -f "docker-compose.yaml" ] && [ ! -f "compose.yml" ]; then
  echo "Error: No docker-compose file found in the current directory."
  exit 1
fi

# The logic to generate the dashboard layout
generate_layout() {
  # 1. Get the list of services first to count them
  local services
  services=$(docker compose config --services 2>/dev/null)
  local total_count
  total_count=$(echo "$services" | grep -c '^')

  # 2. Print a live metadata ticker at the very top
  echo -e "\e[2mRefreshed: $(date '+%H:%M:%S') | Monitored Services: $total_count\e[0m"
  echo ""

  # 3. Print the Header (Plain white/standard text)
  printf "%-30s %-15s %s\n" "SERVICE" "STATE" "STATUS"
  printf "%-30s %-15s %s\n" "-------" "-----" "------"

  # 4. Generate, color-code, and sort the rows
  echo "$services" | while read -r service; do
    [ -z "$service" ] && continue

    status=$(docker compose ps --all --format '{{.State}}' "$service" 2>/dev/null)
    info=$(docker compose ps --all --format '{{.Status}}' "$service" 2>/dev/null)
    
    if [ -z "$status" ]; then
      # Entire row Yellow (\e[33m)
      printf "\e[33m%-30s %-15s %s\e[0m\n" "$service" "not_started" "Never deployed/built"
    elif [[ "$status" =~ ^(exited|dead|restarting)$ ]]; then
      # Entire row Red (\e[31m)
      printf "\e[31m%-30s %-15s %s\e[0m\n" "$service" "$status" "$info"
    elif [[ "$status" =~ ^(paused|created)$ ]]; then
      # Entire row Yellow (\e[33m)
      printf "\e[33m%-30s %-15s %s\e[0m\n" "$service" "$status" "$info"
    else
      # Entire row Green (\e[32m) for running/healthy services
      printf "\e[32m%-30s %-15s %s\e[0m\n" "$service" "$status" "$info"
    fi
  done | sort
}

# If the script is called with the internal flag "--run-logic", run layout and exit
if [ "$1" == "--run-logic" ]; then
  generate_layout
  exit 0
fi

# Otherwise, pass the script's OWN path back into watch
SCRIPT_PATH="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/$(basename "${BASH_SOURCE[0]}")"
watch --color -n 2 "$SCRIPT_PATH --run-logic"