#!/usr/bin/env bash
# 02-seed.sh: prints CQL statements (to stdout) with fictitious events for products 1..8
# over the last 30 days. Deterministic: no randomness, only arithmetic.
# The daily counters are computed from the same numbers used to create the events,
# so counters and events always match.
set -euo pipefail

product=0; d=0; day=""; day_start=0; k=0

# emit <event_type> <count>: prints <count> INSERT statements for the current product and day
emit() {
  local type=$1 count=$2 i offset visitor
  for (( i = 0; i < count; i++ )); do
    offset=$(( ((k * 977 + product * 131) % 86400) * 1000 ))
    visitor=$(( (product * 131 + d * 17 + k * 29) % 400 + 1 ))
    printf "INSERT INTO shop.product_events (product_id, day, event_time, event_id, event_type, visitor_id) VALUES (%d, '%s', %d, uuid(), '%s', 'visitor-%05d');\n" \
      "$product" "$day" "$(( day_start + offset ))" "$type" "$visitor"
    k=$(( k + 1 ))
  done
}

for product in 1 2 3 4 5 6 7 8; do
  for d in $(seq 0 29); do
    day=$(date -u -d "-$d day" +%F)
    day_start=$(( $(date -u -d "$day 00:00:00" +%s) * 1000 ))

    views=$(( 5 + (product * 7 + d * 5) % 10 ))        # 5 to 14 views a day
    carts=$(( views * (2 + product % 3) / 10 ))        # about 20% to 40% of the views
    likes=$(( views / 6 ))                             # 0 to 2 likes a day

    k=0
    emit view "$views"
    emit add_to_cart "$carts"
    emit like "$likes"

    printf "UPDATE shop.product_daily_counts SET views = views + %d, add_to_carts = add_to_carts + %d, likes = likes + %d WHERE product_id = %d AND day = '%s';\n" \
      "$views" "$carts" "$likes" "$product" "$day"
  done
done