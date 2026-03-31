# Customer Feedback Analyzer — Agent Context

This project is an autonomous customer feedback analysis pipeline built on AO.
It scrapes reviews from configured sources, analyzes sentiment, extracts themes,
and generates product recommendations and executive summaries on daily/weekly/monthly schedules.

## Project Purpose

Convert raw customer reviews into actionable product insights:
- **Daily**: scrape → sentiment analysis → theme extraction
- **Weekly**: aggregate → product recommendations → executive summary
- **Monthly**: deep-dive trend analysis with strategic recommendations

## Directory Layout

```
config/
├── sources.yaml        # Review sources: URLs, CSS selectors, pagination
├── product-areas.yaml  # Product area taxonomy for classifying feedback
├── thresholds.yaml     # Sentiment thresholds, urgency rules, alert triggers
└── report-config.yaml  # Report formatting preferences

scripts/
├── aggregate-weekly.sh     # Aggregates 7 days of daily data → weekly summary
└── aggregate-monthly.sh    # Aggregates weekly data → monthly summary

data/
├── reviews/{date}.json             # Raw scraped reviews per day
├── analyzed/{date}.json            # Sentiment-analyzed reviews
├── sentiment/daily/{date}.json     # Daily sentiment summary
├── themes/
│   ├── registry.json               # Master theme registry (cumulative, updated daily)
│   └── daily/{date}.json           # Daily theme extraction results
├── summaries/
│   ├── weekly/{date}.json          # Weekly aggregated data
│   └── monthly/{date}.json         # Monthly aggregated data
└── scrape-log.json                 # Scrape run history and errors

output/
├── recommendations/weekly-{date}.md   # Weekly product recommendations
└── reports/
    ├── executive-{date}.md            # Weekly executive summary
    └── monthly-{date}.md              # Monthly deep-dive
```

## Key Data Schemas

### Review record (data/reviews/{date}.json)
```json
{
  "scrape_date": "2026-03-31",
  "source": "g2",
  "reviews": [
    {
      "id": "g2-20260331-001",
      "author": "J. Smith",
      "date": "2026-03-30",
      "rating": 3,
      "title": "Great features but setup was painful",
      "body": "Love the dashboard and analytics. But onboarding took 3 hours...",
      "source_url": "https://www.g2.com/products/example/reviews",
      "scraped_at": "2026-03-31T06:02:15Z"
    }
  ]
}
```

### Sentiment summary (data/sentiment/daily/{date}.json)
```json
{
  "date": "2026-03-31",
  "total_reviews": 23,
  "avg_sentiment_score": 0.65,
  "sentiment_distribution": {"positive": 10, "neutral": 5, "negative": 6, "mixed": 2},
  "by_product_area": {"onboarding": {"count": 8, "avg_sentiment": 0.42}},
  "urgency_distribution": {"none": 15, "low": 5, "medium": 2, "high": 1},
  "sentiment_vs_7day": 2.5,
  "sentiment_vs_30day": -1.2,
  "top_pain_points": ["complex setup", "slow mobile app"],
  "top_feature_requests": ["bulk import", "dark mode"]
}
```

### Theme entry (data/themes/registry.json)
```json
{
  "themes": [
    {
      "id": "theme-onboarding-complexity",
      "name": "Onboarding Complexity",
      "category": "pain_point",
      "frequency": 34,
      "avg_sentiment": 0.32,
      "sample_quotes": ["setup was painful", "took 3 hours to configure"],
      "first_seen": "2026-02-15",
      "last_seen": "2026-03-31",
      "trend": "growing",
      "product_area": "onboarding"
    }
  ],
  "last_updated": "2026-03-31"
}
```

## Decision Contracts

### scrape-reviews
```json
{
  "verdict": "sufficient",
  "new_review_count": 23,
  "sources_scraped": 4,
  "sources_failed": 0,
  "reasoning": "23 new reviews found across 4 sources"
}
```
- `sufficient` (5+ reviews) → proceed to sentiment analysis
- `insufficient` (< 5 reviews) → end workflow, skip analysis

### generate-recommendations
```json
{
  "verdict": "actionable",
  "critical_issues_count": 2,
  "top_recommendation": "Fix onboarding flow — 40% of negative reviews mention setup",
  "avg_sentiment_score": 0.62,
  "sentiment_change_pct": -3.5,
  "reasoning": "Two product areas showing decline; clear improvements identified"
}
```
- Both `actionable` and `stable` proceed to executive summary

## Workflows

- **daily-scrape**: scrape-reviews → analyze-sentiment → extract-themes
- **weekly-report**: aggregate-weekly → generate-recommendations → write-executive-summary
- **monthly-deep-dive**: aggregate-monthly → generate-monthly-report

## Schedules

- Daily scrape: `0 6 * * *` (6am UTC every day)
- Weekly report: `0 8 * * 1` (Monday 8am UTC)
- Monthly deep-dive: `0 9 1 * *` (1st of month, 9am UTC)

## Important Notes

- The `data/themes/registry.json` is cumulative — it grows over time and tracks all themes ever seen
- Memory MCP is used for sentiment baselines — it persists across workflow runs automatically
- Review deduplication is by `source + author + date` combination
- All date-stamped files use ISO 8601 format: `YYYY-MM-DD`
- The `_end` target in workflows.yaml is an AO built-in that terminates the workflow early
