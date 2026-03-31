# Customer Feedback Analyzer

Automated pipeline that scrapes customer reviews from G2, Trustpilot, and other review sites, runs sentiment analysis, extracts recurring themes and feature requests, and generates prioritized product recommendations and executive summaries — all on a daily/weekly/monthly cadence.

## Workflow Diagram

```
DAILY (6am UTC)
─────────────────────────────────────────────────────────────────
  [scrape-reviews]
      │ playwright MCP → navigate review pages (JS-rendered and static)
      │
      ├── verdict: insufficient (< 5 reviews) → END
      │
      └── verdict: sufficient ──→ [analyze-sentiment]
                                       │ sentiment score 0-1
                                       │ urgency classification
                                       │ memory MCP ← historical baselines
                                       │
                                       └──→ [extract-themes]
                                                │ sequential-thinking MCP
                                                │ cluster reviews by topic
                                                └── update theme registry

WEEKLY (Monday 8am UTC)
─────────────────────────────────────────────────────────────────
  [aggregate-weekly] (bash script)
      └──→ [generate-recommendations]
               │ opus model: strategic depth
               │ priority matrix: freq × severity × sentiment
               │
               ├── verdict: actionable ──→ [write-executive-summary]
               └── verdict: stable    ──→ [write-executive-summary]

MONTHLY (1st of month, 9am UTC)
─────────────────────────────────────────────────────────────────
  [aggregate-monthly] (bash script)
      └──→ [generate-monthly-report]
               │ 90-day trend analysis
               └── strategic recommendations
```

## Quick Start

```bash
cd examples/customer-feedback-analyzer

# Configure review sources
# Edit config/sources.yaml with your actual review page URLs

# Initialize data directories
mkdir -p data/reviews data/analyzed data/sentiment/daily \
         data/themes/daily data/summaries/weekly data/summaries/monthly \
         output/recommendations output/reports

# Create initial empty theme registry
echo '{"themes": [], "last_updated": null}' > data/themes/registry.json
echo '{"sources": {}, "last_run": null}' > data/scrape-log.json

# Start the daemon
ao daemon start --autonomous

# Watch it run
ao daemon stream --pretty

# Or trigger manually
ao workflow run daily-scrape
ao workflow run weekly-report
ao workflow run monthly-deep-dive
```

## Agents

| Agent | Model | Role |
|---|---|---|
| **review-scraper** | claude-haiku-4-5 | Navigates review pages via Playwright, extracts and deduplicates reviews |
| **sentiment-analyzer** | claude-sonnet-4-6 | Classifies sentiment, scores 0-1, maps to product areas, detects urgency |
| **theme-extractor** | claude-sonnet-4-6 | Clusters reviews into themes using sequential-thinking for pattern analysis |
| **recommendation-writer** | claude-opus-4-6 | Synthesizes themes into prioritized product recommendations with evidence |
| **executive-summarizer** | claude-sonnet-4-6 | Produces executive summaries with scorecards and trend comparisons |

## AO Features Demonstrated

| Feature | Where Used |
|---|---|
| **Decision routing** | `scrape-reviews` routes to `_end` on `insufficient` verdict |
| **Command phases** | `aggregate-weekly` and `aggregate-monthly` run bash scripts |
| **Memory across runs** | sentiment-analyzer and executive-summarizer use memory MCP for historical baselines |
| **Multiple workflows** | Three separate pipelines: daily, weekly, monthly |
| **Cron schedules** | Three schedules: 6am daily, Monday 8am, 1st of month 9am |
| **Multi-model agents** | haiku for speed (scraping), sonnet for analysis, opus for strategic synthesis |
| **Sequential thinking** | theme-extractor uses structured reasoning for cross-review clustering |
| **Playwright MCP** | review-scraper navigates JS-rendered review pages with pagination |

## Requirements

### API Keys
None required — all analysis is done by Claude.

### Tools Needed
- Node.js 18+ (for npx and MCP servers)
- `ao` CLI installed and configured

### MCP Servers (auto-installed via npx)
| Server | Purpose |
|---|---|
| `@modelcontextprotocol/server-filesystem` | Read/write data files and reports |
| `@playwright/mcp` | Browser automation for all review pages (JS-rendered and static) |
| `@modelcontextprotocol/server-memory` | Persistent sentiment baselines across runs |
| `@modelcontextprotocol/server-sequential-thinking` | Structured theme clustering |

## Configuration

### `config/sources.yaml`
Define which review sites to scrape, with CSS selectors for each field and pagination config. Playwright handles all page types including JS-rendered and static HTML.

### `config/product-areas.yaml`
Define your product taxonomy — the areas reviews get classified into (e.g., onboarding, dashboard, integrations). Add keywords for each area.

### `config/thresholds.yaml`
Set sentiment thresholds, urgency keywords, and alert triggers (e.g., "alert if weekly sentiment drops >10%").

### `config/report-config.yaml`
Report formatting, branding, and output preferences.

## Output Files

```
output/
├── recommendations/
│   └── weekly-2026-03-31.md    # Top 5 prioritized product recommendations
└── reports/
    ├── executive-2026-03-31.md  # Executive summary with scorecard + trends
    └── monthly-2026-03-01.md    # Monthly deep-dive with strategic analysis
```
