#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")"

# Monochrome theme
export NEWT_COLORS='
root=,black
window=,black
border=white,black
title=white,black
textbox=gray,black
checkbox=white,black
checkbutton=white,black
actcheckbox=black,white
actcheckbutton=black,white
'

stacks=()
for d in proxy database/* apps/*; do
  [[ -f "$d/docker-compose.yml" ]] && stacks+=("$d")
done

name()   { grep -m1 'container_name:' "$1/docker-compose.yml" 2>/dev/null | awk '{print $2}'; }
running(){ docker compose -f "$1/docker-compose.yml" ps -q 2>/dev/null | grep -q .; }

# ==========================================
# ACTION MENU
# ==========================================

while true; do

  action="$(
    whiptail --title "Docker Manager" \
      --menu "Select an action:" \
      15 60 5 \
      "stacks"         "Manage Docker stacks" \
      "ps"             "docker ps" \
      "prune-images"   "docker system prune -a --volumes" \
      "restart-docker" "systemctl restart docker" \
      3>&1 1>&2 2>&3
  )" || exit 0

  case "$action" in

    ps)
      clear
      watch docker ps
      ;;

    prune-images)
      clear
      docker system prune -a --volumes
      echo
      read -rp "Press Enter to return to the menu..."
      ;;

    restart-docker)
      clear
      sudo systemctl restart docker
      echo
      read -rp "Press Enter to return to the menu..."
      ;;

    stacks)
      # ==========================================
      # STACK CHECKLIST
      # ==========================================

      args=()
      for d in "${stacks[@]}"; do
        s="OFF"
        running "$d" && s="ON"
        args+=("$d" "$(name "$d")" "$s")
      done

      r="$(
        whiptail --title "Docker Stacks" --separate-output \
          --checklist "SPACE=toggle  TAB=buttons  ENTER=confirm  ESC=cancel" \
          $(( ${#stacks[@]} + 10 )) 60 ${#stacks[@]} \
          "${args[@]}" 2>&1 >/dev/tty || true
      )"

      checked=()
      while read -r d; do
        [[ -n "$d" ]] && checked+=("$d")
      done <<< "$r"

      stops=()
      starts=()

      for d in "${stacks[@]}"; do
        want="no"

        for c in "${checked[@]}"; do
          [[ "$c" == "$d" ]] && want="yes"
        done

        if running "$d"; then
          [[ "$want" == "yes" ]] || stops+=("$d")
        else
          [[ "$want" == "yes" ]] && starts+=("$d")
        fi
      done

      for (( i=${#stops[@]}-1; i>=0; i-- )); do
        echo "Stopping $(name "${stops[$i]}")"
        (
          cd "${stops[$i]}"
          docker compose stop
        )
      done

      for d in "${stacks[@]}"; do
        for s in "${starts[@]}"; do
          if [[ "$s" == "$d" ]]; then
            echo "Starting $(name "$d")"
            (
              cd "$d"
              docker compose up -d
            )
          fi
        done
      done

      [[ ${#stops[@]} -eq 0 && ${#starts[@]} -eq 0 ]] &&
        echo "Nothing to do."

      echo
      read -rp "Press Enter to return to the menu..."
      ;;

  esac

done


# ==========================================
# EXISTING STACK CHECKLIST
# ==========================================

args=()
for d in "${stacks[@]}"; do
  s="OFF"; running "$d" && s="ON"
  args+=("$d" "$(name "$d")" "$s")
done

r="$(whiptail --title "Docker Stacks" --separate-output \
  --checklist "SPACE=toggle  TAB=buttons  ENTER=confirm  ESC=cancel" \
  $(( ${#stacks[@]} + 10 )) 60 ${#stacks[@]} "${args[@]}" 2>&1 >/dev/tty || true)"

checked=()
while read -r d; do [[ -n "$d" ]] && checked+=("$d"); done <<< "$r"

stops=(); starts=()
for d in "${stacks[@]}"; do
  want="no"
  for c in "${checked[@]}"; do [[ "$c" == "$d" ]] && want="yes"; done
  if running "$d"; then
    [[ "$want" == "yes" ]] || stops+=("$d")
  else
    [[ "$want" == "yes" ]] && starts+=("$d")
  fi
done

for (( i=${#stops[@]}-1; i>=0; i-- )); do
  echo "Stopping $(name "${stops[$i]}")"
  ( cd "${stops[$i]}" && docker compose stop )
done

for d in "${stacks[@]}"; do
  for s in "${starts[@]}"; do
    if [[ "$s" == "$d" ]]; then
      echo "Starting $(name "$d")"
      ( cd "$d" && docker compose up -d )
    fi
  done
done

[[ ${#stops[@]} -eq 0 && ${#starts[@]} -eq 0 ]] && echo "Nothing to do."
