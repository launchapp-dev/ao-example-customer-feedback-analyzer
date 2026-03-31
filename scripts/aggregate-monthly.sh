#!/usr/bin/env bash
# aggregate-monthly.sh — Aggregate the past month of weekly summaries into a monthly summary
# Reads: data/summaries/weekly/*.json, data/themes/registry.json
# Writes: data/summaries/monthly/{date}.json

set -euo pipefail

DATE=$(date -u +%Y-%m-%d)
YEAR=$(date -u +%Y)
MONTH=$(date -u +%m)
OUTPUT_FILE="data/summaries/monthly/${DATE}.json"

mkdir -p data/summaries/monthly

echo "Aggregating monthly data for ${YEAR}-${MONTH}..."

# Collect weekly summary files from current month + previous month (covers ~5 weeks)
WEEKLY_FILES=()
for fpath in data/summaries/weekly/*.json; do
  [[ -f "$fpath" ]] && WEEKLY_FILES+=("$fpath")
done

WEEKLY_COUNT=${#WEEKLY_FILES[@]}
echo "Found ${WEEKLY_COUNT} weekly summary files"

if [[ $WEEKLY_COUNT -eq 0 ]]; then
  echo "No weekly summaries found. Exiting."
  echo '{"error": "no_data", "date": "'"${DATE}"'", "weeks_with_data": 0}' > "$OUTPUT_FILE"
  exit 0
fi

THEME_REGISTRY="data/themes/registry.json"
THEME_ARG=""
[[ -f "$THEME_REGISTRY" ]] && THEME_ARG="$THEME_REGISTRY"

python3 - "${DATE}" "${YEAR}" "${MONTH}" "${THEME_ARG}" "${WEEKLY_FILES[@]}" << 'PYEOF'
import json
import sys
from collections import defaultdict

date = sys.argv[1]
year = sys.argv[2]
month = sys.argv[3]
theme_registry_path = sys.argv[4] if sys.argv[4] else None
weekly_files = sys.argv[5:]

# Filter weekly files to current and previous month
target_months = [f"{year}-{month}"]
if int(month) == 1:
    target_months.append(f"{int(year)-1}-12")
else:
    prev_month = f"{int(month)-1:02d}"
    target_months.append(f"{year}-{prev_month}")

relevant_files = []
for fpath in weekly_files:
    try:
        with open(fpath) as f:
            data = json.load(f)
        week_end = data.get("week_ending", "")
        if any(week_end.startswith(m) for m in target_months):
            relevant_files.append((week_end, data))
    except Exception as e:
        print(f"Warning: could not read {fpath}: {e}", file=sys.stderr)

relevant_files.sort(key=lambda x: x[0])

if not relevant_files:
    print("No weekly data found for target months", file=sys.stderr)
    relevant_files_all = []
    for fpath in weekly_files:
        try:
            with open(fpath) as f:
                data = json.load(f)
            relevant_files_all.append((data.get("week_ending", ""), data))
        except:
            pass
    relevant_files_all.sort(key=lambda x: x[0])
    relevant_files = relevant_files_all[-4:] if relevant_files_all else []

total_reviews = 0
sentiment_sum = 0.0
area_data = defaultdict(lambda: {"count": 0, "sentiment_sum": 0.0})
urgency_totals = defaultdict(int)
all_pain_points = defaultdict(int)
all_feature_requests = defaultdict(int)

for week_end, week in relevant_files:
    n = week.get("total_reviews", 0)
    total_reviews += n
    sentiment_sum += week.get("avg_sentiment_score", 0) * n

    for area, data in week.get("by_product_area", {}).items():
        area_data[area]["count"] += data.get("count", 0)
        area_data[area]["sentiment_sum"] += data.get("avg_sentiment", 0) * data.get("count", 0)

    for level, count in week.get("urgency_distribution", {}).items():
        urgency_totals[level] += count

    for pp in week.get("top_pain_points", []):
        all_pain_points[pp] += 1
    for fr in week.get("top_feature_requests", []):
        all_feature_requests[fr] += 1

avg_sentiment = sentiment_sum / total_reviews if total_reviews > 0 else 0

area_summary = {}
for area, data in area_data.items():
    count = data["count"]
    area_summary[area] = {
        "count": count,
        "avg_sentiment": round(data["sentiment_sum"] / count, 3) if count > 0 else 0
    }

# Load theme registry for evolution analysis
theme_evolution = {"emerging": [], "growing": [], "stable": [], "declining": []}
if theme_registry_path:
    try:
        with open(theme_registry_path) as f:
            registry = json.load(f)
        for theme in registry.get("themes", []):
            trend = theme.get("trend", "stable")
            if trend in theme_evolution:
                theme_evolution[trend].append({
                    "id": theme.get("id"),
                    "name": theme.get("name"),
                    "frequency": theme.get("frequency"),
                    "avg_sentiment": theme.get("avg_sentiment")
                })
    except Exception as e:
        print(f"Warning: could not load theme registry: {e}", file=sys.stderr)

summary = {
    "month": f"{year}-{month}",
    "generated_date": date,
    "weeks_included": len(relevant_files),
    "week_dates": [w for w, _ in relevant_files],
    "total_reviews": total_reviews,
    "avg_sentiment_score": round(avg_sentiment, 3),
    "by_product_area": area_summary,
    "urgency_distribution": dict(urgency_totals),
    "top_pain_points": sorted(all_pain_points.items(), key=lambda x: -x[1])[:15],
    "top_feature_requests": sorted(all_feature_requests.items(), key=lambda x: -x[1])[:15],
    "theme_evolution": theme_evolution,
    "weekly_trend": [
        {"week": w, "reviews": d.get("total_reviews", 0), "avg_sentiment": d.get("avg_sentiment_score", 0)}
        for w, d in relevant_files
    ]
}

with open(f"data/summaries/monthly/{date}.json", "w") as f:
    json.dump(summary, f, indent=2)

print(f"Monthly summary written: {date}.json")
print(f"Weeks included: {len(relevant_files)}, Total reviews: {total_reviews}, Avg sentiment: {avg_sentiment:.3f}")
PYEOF

echo "Monthly aggregation complete: ${OUTPUT_FILE}"
