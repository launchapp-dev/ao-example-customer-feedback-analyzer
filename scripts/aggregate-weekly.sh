#!/usr/bin/env bash
# aggregate-weekly.sh — Aggregate the past 7 days of daily data into a weekly summary
# Reads: data/sentiment/daily/*.json, data/themes/daily/*.json
# Writes: data/summaries/weekly/{date}.json

set -euo pipefail

DATE=$(date -u +%Y-%m-%d)
OUTPUT_FILE="data/summaries/weekly/${DATE}.json"

mkdir -p data/summaries/weekly

echo "Aggregating weekly data for week ending ${DATE}..."

# Collect daily sentiment files for the past 7 days
SENTIMENT_FILES=()
THEME_FILES=()
for i in $(seq 0 6); do
  if [[ "$(uname)" == "Darwin" ]]; then
    DAY=$(date -u -v-${i}d +%Y-%m-%d)
  else
    DAY=$(date -u -d "${i} days ago" +%Y-%m-%d)
  fi
  SFILE="data/sentiment/daily/${DAY}.json"
  TFILE="data/themes/daily/${DAY}.json"
  [[ -f "$SFILE" ]] && SENTIMENT_FILES+=("$SFILE")
  [[ -f "$TFILE" ]] && THEME_FILES+=("$TFILE")
done

SENTIMENT_COUNT=${#SENTIMENT_FILES[@]}
THEME_COUNT=${#THEME_FILES[@]}

echo "Found ${SENTIMENT_COUNT} daily sentiment files, ${THEME_COUNT} daily theme files"

if [[ $SENTIMENT_COUNT -eq 0 ]]; then
  echo "No daily sentiment data found for the past 7 days. Exiting."
  echo '{"error": "no_data", "date": "'"${DATE}"'", "days_with_data": 0}' > "$OUTPUT_FILE"
  exit 0
fi

# Use python3 for JSON aggregation
python3 - "${DATE}" "${SENTIMENT_FILES[@]}" << 'PYEOF'
import json
import sys
from collections import defaultdict

date = sys.argv[1]
sentiment_files = sys.argv[2:]

all_sentiment = []
total_reviews = 0
sentiment_sum = 0.0
area_data = defaultdict(lambda: {"count": 0, "sentiment_sum": 0.0})
urgency_totals = defaultdict(int)
pain_points = defaultdict(int)
feature_requests = defaultdict(int)
sources = defaultdict(int)

for fpath in sentiment_files:
    try:
        with open(fpath) as f:
            day = json.load(f)
        all_sentiment.append(day)
        n = day.get("total_reviews", 0)
        total_reviews += n
        sentiment_sum += day.get("avg_sentiment_score", 0) * n

        for area, data in day.get("by_product_area", {}).items():
            area_data[area]["count"] += data.get("count", 0)
            area_data[area]["sentiment_sum"] += data.get("avg_sentiment", 0) * data.get("count", 0)

        for level, count in day.get("urgency_distribution", {}).items():
            urgency_totals[level] += count

        for pp in day.get("top_pain_points", []):
            pain_points[pp] += 1
        for fr in day.get("top_feature_requests", []):
            feature_requests[fr] += 1

    except Exception as e:
        print(f"Warning: could not read {fpath}: {e}", file=sys.stderr)

avg_sentiment = sentiment_sum / total_reviews if total_reviews > 0 else 0

# Compute per-area averages
area_summary = {}
for area, data in area_data.items():
    count = data["count"]
    area_summary[area] = {
        "count": count,
        "avg_sentiment": round(data["sentiment_sum"] / count, 3) if count > 0 else 0
    }

# Top pain points and feature requests by frequency across days
top_pain = sorted(pain_points.items(), key=lambda x: -x[1])[:10]
top_fr = sorted(feature_requests.items(), key=lambda x: -x[1])[:10]

summary = {
    "week_ending": date,
    "days_with_data": len(all_sentiment),
    "total_reviews": total_reviews,
    "avg_sentiment_score": round(avg_sentiment, 3),
    "by_product_area": area_summary,
    "urgency_distribution": dict(urgency_totals),
    "top_pain_points": [pp for pp, _ in top_pain],
    "top_feature_requests": [fr for fr, _ in top_fr],
    "daily_breakdown": [
        {"date": d.get("date"), "reviews": d.get("total_reviews", 0), "avg_sentiment": d.get("avg_sentiment_score", 0)}
        for d in all_sentiment
    ]
}

output_path = f"data/summaries/weekly/{date}.json"
with open(output_path, "w") as f:
    json.dump(summary, f, indent=2)

print(f"Weekly summary written to {output_path}")
print(f"Total reviews: {total_reviews}, Avg sentiment: {avg_sentiment:.3f}")
PYEOF

echo "Weekly aggregation complete: ${OUTPUT_FILE}"
