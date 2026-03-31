# Customer Feedback Analyzer — Build Plan

## Overview

Customer feedback analysis pipeline — scrapes reviews from configured web pages via
Playwright MCP, runs sentiment analysis on each review, extracts recurring themes and
feature requests, correlates sentiment with product areas, generates prioritized product
recommendations with evidence, and creates executive summaries with satisfaction trends.
Uses memory MCP for historical sentiment tracking across runs.

All operations use real, existing tools: Playwright MCP for browser-based review scraping,
filesystem MCP for data persistence and report generation, memory MCP for historical
sentiment baselines and trend tracking, sequential-thinking MCP for complex theme
correlation analysis, and fetch MCP for lightweight page retrieval.

---

## Agents (5)

| Agent | Model | Role |
|---|---|---|
| **review-scraper** | claude-haiku-4-5 | Fast scraper — navigates review pages via Playwright, extracts structured review data |
| **sentiment-analyzer** | claude-sonnet-4-6 | Analyzes sentiment per review — classifies positive/neutral/negative/mixed, scores 0-1, flags urgency |
| **theme-extractor** | claude-sonnet-4-6 | Extracts recurring themes, feature requests, and pain points from analyzed reviews |
| **recommendation-writer** | claude-opus-4-6 | Synthesizes themes + sentiment into prioritized product recommendations with evidence |
| **executive-summarizer** | claude-sonnet-4-6 | Generates executive summaries, satisfaction trends, and weekly/monthly digests |

### MCP Servers Used by Agents

- **filesystem** — all agents read/write JSON data files and reports
- **playwright** (@playwright/mcp --headless) — review-scraper uses for navigating review sites, extracting text, handling pagination
- **memory** (@modelcontextprotocol/server-memory) — sentiment-analyzer stores historical baselines, executive-summarizer reads trends
- **sequential-thinking** (@modelcontextprotocol/server-sequential-thinking) — theme-extractor uses for complex cross-review pattern analysis
- **fetch** (@modelcontextprotocol/server-fetch) — review-scraper uses as fallback for simple pages that don't need JS rendering

---

## Workflows (3)

### 1. `daily-scrape` (primary — scheduled daily at 6am UTC)

Scrape new reviews, analyze sentiment, extract themes.

**Phases:**

1. **scrape-reviews** (agent: review-scraper)
   - Reads review source config from `config/sources.yaml`
   - For each configured source (e.g., G2, Capterra, App Store, Trustpilot pages):
     - Navigates to the review page via Playwright MCP
     - Handles pagination to collect all new reviews since last scrape
     - Extracts per review: author, date, rating (if available), title, body text, source URL
     - Deduplicates against existing reviews in `data/reviews/`
   - Falls back to fetch MCP for simple static pages
   - Writes new reviews to `data/reviews/{date}.json`
   - Writes scrape metadata to `data/scrape-log.json` (timestamp, source, count, errors)
   - Decision contract: `{verdict: "sufficient" | "insufficient", new_review_count, reasoning}`
     - "sufficient" = 5+ new reviews found → proceed to analysis
     - "insufficient" = fewer than 5 new reviews → end early (not enough data)

2. **analyze-sentiment** (agent: sentiment-analyzer)
   - Only runs on verdict "sufficient"
   - Reads new reviews from `data/reviews/{date}.json`
   - For each review, determines:
     - **Sentiment**: positive / neutral / negative / mixed
     - **Sentiment score**: 0.0 (very negative) to 1.0 (very positive)
     - **Urgency**: none / low / medium / high (based on frustration signals, churn risk)
     - **Product area**: maps review content to configured product areas from `config/product-areas.yaml`
     - **Key phrases**: 3-5 representative phrases from the review
   - Retrieves historical sentiment baseline from memory MCP
   - Detects sentiment shifts: compares today's average vs 7-day and 30-day rolling averages
   - Updates memory MCP with latest sentiment data
   - Writes analyzed reviews to `data/analyzed/{date}.json`
   - Writes daily sentiment summary to `data/sentiment/daily/{date}.json`

3. **extract-themes** (agent: theme-extractor)
   - Reads analyzed reviews from `data/analyzed/{date}.json`
   - Reads existing theme registry from `data/themes/registry.json`
   - Uses sequential-thinking for cross-review pattern analysis
   - Identifies:
     - **Recurring themes**: group reviews by shared topics (e.g., "onboarding confusing", "mobile app slow")
     - **Feature requests**: explicit asks for new functionality, ranked by frequency
     - **Pain points**: common complaints or frustrations, ranked by severity x frequency
     - **Praise patterns**: what customers consistently love (important for retention)
   - Updates `data/themes/registry.json` with new/updated themes
   - Writes daily theme report to `data/themes/daily/{date}.json`
   - Each theme entry: `{id, name, category, frequency, avg_sentiment, sample_quotes, first_seen, last_seen, trend}`

**Routing:**
- `scrape-reviews` on verdict "insufficient" → end workflow (skip analysis)
- `scrape-reviews` on verdict "sufficient" → proceed to analyze-sentiment

### 2. `weekly-report` (scheduled every Monday 8am UTC)

Generate weekly product recommendations and executive summary.

**Phases:**

1. **aggregate-weekly** (command)
   - Script: `scripts/aggregate-weekly.sh`
   - Reads all daily sentiment summaries from `data/sentiment/daily/` for the past 7 days
   - Reads all daily theme reports from `data/themes/daily/` for the past 7 days
   - Calculates:
     - Weekly average sentiment by product area
     - Theme frequency rankings (top 10 themes, top 10 feature requests, top 10 pain points)
     - Sentiment trend (week-over-week change per product area)
     - Total reviews analyzed, breakdown by source
   - Writes `data/summaries/weekly/{date}.json`

2. **generate-recommendations** (agent: recommendation-writer)
   - Reads weekly summary from `data/summaries/weekly/{date}.json`
   - Reads theme registry from `data/themes/registry.json`
   - Reads product area config from `config/product-areas.yaml`
   - Retrieves historical recommendation history from memory MCP
   - Produces `output/recommendations/weekly-{date}.md`:
     - **Priority matrix**: themes ranked by (frequency x severity x sentiment-impact)
     - **Product recommendations**: top 5 actionable items with:
       - What to fix/build, why (with customer quote evidence), expected impact, effort estimate
     - **Feature request ranking**: validated by frequency + sentiment correlation
     - **Churn risk signals**: customers showing frustration patterns
     - **Wins to celebrate**: themes where sentiment improved this week
   - Decision contract: `{verdict: "actionable" | "stable", critical_issues_count, top_recommendation, reasoning}`

3. **write-executive-summary** (agent: executive-summarizer)
   - Reads weekly summary and recommendations
   - Reads historical trends from memory MCP (30-day, 90-day)
   - Retrieves last 4 weekly summaries for trend comparison
   - Produces `output/reports/executive-{date}.md`:
     - **One-paragraph TL;DR**: overall customer satisfaction state
     - **Satisfaction scorecard**: overall NPS-like score, by product area, trend arrows
     - **Key metrics table**: total reviews, avg sentiment, response rate, theme count
     - **Critical alerts**: any product area with sentiment below threshold
     - **Week-over-week comparison**: what improved, what regressed
     - **90-day trend chart** (text-based): satisfaction trajectory
   - Updates memory MCP with this week's summary for future trend analysis

**Routing:**
- `generate-recommendations` on verdict "actionable" → proceed to write-executive-summary
- `generate-recommendations` on verdict "stable" → proceed to write-executive-summary (always generate summary)
- No rework loop — recommendations are advisory, not gatekept

### 3. `monthly-deep-dive` (scheduled 1st of month, 9am UTC)

Comprehensive monthly analysis with long-term trends.

**Phases:**

1. **aggregate-monthly** (command)
   - Script: `scripts/aggregate-monthly.sh`
   - Reads all weekly summaries from `data/summaries/weekly/` for the past month
   - Reads full theme registry from `data/themes/registry.json`
   - Calculates:
     - Monthly sentiment averages and distribution by product area
     - Theme lifecycle analysis: emerging, growing, stable, declining themes
     - Source quality analysis: which review sources produce most actionable feedback
     - Month-over-month comparison with previous 3 months
   - Writes `data/summaries/monthly/{date}.json`

2. **generate-monthly-report** (agent: recommendation-writer)
   - Reads monthly summary
   - Retrieves 90-day historical data from memory MCP
   - Produces `output/reports/monthly-{date}.md`:
     - **Monthly satisfaction overview**: score, trend, distribution
     - **Theme evolution matrix**: which themes grew, shrank, emerged, resolved
     - **Product area deep-dive**: per-area sentiment, top themes, recommendations
     - **Strategic recommendations**: longer-term product direction informed by feedback
     - **Competitive signals**: mentions of competitors or alternatives in reviews
     - **Data quality report**: review volume, source health, deduplication stats
   - Updates memory MCP with monthly snapshot

---

## Decision Contracts

### scrape-reviews verdict
```json
{
  "verdict": "sufficient | insufficient",
  "new_review_count": 23,
  "sources_scraped": 4,
  "sources_failed": 0,
  "reasoning": "23 new reviews found across 4 sources, sufficient for daily analysis"
}
```

### generate-recommendations verdict
```json
{
  "verdict": "actionable | stable",
  "critical_issues_count": 2,
  "top_recommendation": "Fix onboarding flow — 40% of negative reviews mention setup confusion",
  "avg_sentiment_score": 0.62,
  "sentiment_change_pct": -3.5,
  "reasoning": "Two product areas showing sentiment decline; actionable improvements identified"
}
```

---

## Directory Layout

```
config/
├── sources.yaml            # Review sources: URLs, selectors, pagination config
├── product-areas.yaml      # Product area taxonomy for categorizing feedback
├── thresholds.yaml         # Sentiment thresholds, urgency rules, alert triggers
└── report-config.yaml      # Report formatting, distribution, branding

scripts/
├── aggregate-weekly.sh     # Aggregate daily data into weekly summaries
└── aggregate-monthly.sh    # Aggregate weekly data into monthly summaries

data/
├── reviews/{date}.json             # Raw scraped reviews per day
├── analyzed/{date}.json            # Sentiment-analyzed reviews per day
├── sentiment/
│   └── daily/{date}.json           # Daily sentiment summary
├── themes/
│   ├── registry.json               # Master theme registry (cumulative)
│   └── daily/{date}.json           # Daily theme extraction results
├── summaries/
│   ├── weekly/{date}.json          # Weekly aggregated data
│   └── monthly/{date}.json         # Monthly aggregated data
└── scrape-log.json                 # Scrape metadata and error tracking

output/
├── recommendations/
│   └── weekly-{date}.md            # Weekly product recommendations
└── reports/
    ├── executive-{date}.md         # Weekly executive summary
    └── monthly-{date}.md           # Monthly deep-dive report
```

---

## Sample Data Formats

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
      "body": "Love the dashboard and analytics. But the initial onboarding took 3 hours...",
      "source_url": "https://www.g2.com/products/example/reviews",
      "scraped_at": "2026-03-31T06:02:15Z"
    }
  ]
}
```

### Analyzed review (data/analyzed/{date}.json)
```json
{
  "id": "g2-20260331-001",
  "sentiment": "mixed",
  "sentiment_score": 0.45,
  "urgency": "medium",
  "product_areas": ["onboarding", "dashboard"],
  "key_phrases": ["setup was painful", "love the dashboard", "took 3 hours"],
  "feature_requests": [],
  "pain_points": ["complex onboarding process"]
}
```

### Theme entry (data/themes/registry.json)
```json
{
  "id": "theme-onboarding-complexity",
  "name": "Onboarding Complexity",
  "category": "pain_point",
  "frequency": 34,
  "avg_sentiment": 0.32,
  "sample_quotes": [
    "setup was painful",
    "took 3 hours to configure",
    "wish there was a guided wizard"
  ],
  "first_seen": "2026-02-15",
  "last_seen": "2026-03-31",
  "trend": "growing",
  "product_area": "onboarding"
}
```

---

## Config File Templates

### sources.yaml
```yaml
sources:
  - id: g2
    name: "G2 Reviews"
    url: "https://www.g2.com/products/example/reviews"
    type: browser  # requires playwright
    selectors:
      review_container: "[data-review-id]"
      title: ".review-title"
      body: ".review-body"
      rating: ".star-rating"
      author: ".reviewer-name"
      date: ".review-date"
    pagination:
      type: click
      next_button: ".pagination-next"
      max_pages: 5
  - id: trustpilot
    name: "Trustpilot"
    url: "https://www.trustpilot.com/review/example.com"
    type: browser
    selectors:
      review_container: "[data-review-id]"
      title: "h2[data-review-title]"
      body: "[data-review-body]"
      rating: "[data-rating]"
      author: "[data-consumer-name]"
      date: "time"
    pagination:
      type: url_param
      param: page
      max_pages: 3
```

### product-areas.yaml
```yaml
product_areas:
  - id: onboarding
    name: "Onboarding & Setup"
    keywords: ["setup", "onboarding", "getting started", "install", "configure", "first time"]
  - id: dashboard
    name: "Dashboard & Analytics"
    keywords: ["dashboard", "analytics", "reports", "charts", "metrics", "data"]
  - id: integrations
    name: "Integrations"
    keywords: ["integration", "connect", "api", "webhook", "sync", "import", "export"]
  - id: performance
    name: "Performance"
    keywords: ["slow", "fast", "speed", "loading", "lag", "performance", "responsive"]
  - id: pricing
    name: "Pricing & Billing"
    keywords: ["price", "cost", "expensive", "billing", "plan", "subscription", "value"]
  - id: support
    name: "Customer Support"
    keywords: ["support", "help", "response time", "ticket", "customer service"]
  - id: mobile
    name: "Mobile Experience"
    keywords: ["mobile", "app", "phone", "tablet", "ios", "android"]
  - id: ux
    name: "User Experience"
    keywords: ["ui", "ux", "interface", "design", "intuitive", "confusing", "easy to use"]
```

### thresholds.yaml
```yaml
sentiment:
  positive_threshold: 0.7    # score >= 0.7 is positive
  negative_threshold: 0.3    # score <= 0.3 is negative
  # between 0.3 and 0.7 is neutral or mixed

urgency:
  high_keywords: ["cancel", "leaving", "switching", "unacceptable", "broken", "furious"]
  medium_keywords: ["frustrated", "disappointed", "annoying", "bug", "issue", "problem"]

alerts:
  sentiment_drop_threshold: -10  # alert if weekly sentiment drops >10%
  min_reviews_for_analysis: 5    # skip daily analysis below this count
  critical_theme_frequency: 20   # flag theme as critical above this count
```
