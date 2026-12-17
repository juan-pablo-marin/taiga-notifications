# Taiga Notifications

[![tests](https://github.com/juan-pablo-marin/taiga-notifications/actions/workflows/tests.yml/badge.svg)](https://github.com/juan-pablo-marin/taiga-notifications/actions/workflows/tests.yml)
![Bash](https://img.shields.io/badge/Bash-jq-4EAA25?logo=gnubash&logoColor=white)
![Python](https://img.shields.io/badge/Python-FastAPI-009688?logo=fastapi&logoColor=white)
![Docker](https://img.shields.io/badge/Docker-Compose-2496ED?logo=docker&logoColor=white)

Daily deadline reminders and a team workload dashboard for [Taiga](https://taiga.io) projects.

I built this for a QA and development team that tracked its work in Taiga. People missed due dates because Taiga has no proactive notifications, so the tool:

- **Sends Discord DMs** every morning to each assignee with tasks **due tomorrow**, **due today** or **overdue**.
- **Sends a daily summary** of the whole team to the team lead(s).
- **Publishes a web dashboard** with open tasks, user stories and issues per person and per status, with filters and CSV export.

## Architecture

```text
               ┌──────────────────────────────┐
  cron 08:00   │  taiga-discord-reminders     │   Discord API
 ─────────────▶│  (Alpine + supercronic)      │──────────────▶  DMs to assignees
               │  scripts/remind.sh           │                 + lead summary
               │  scripts/export_tasks_html.sh│──┐
               └──────────────┬───────────────┘  │ writes
                              │ Taiga REST API   ▼
                              │            output/tareas_activas.html
               ┌──────────────┴───────────────┐  ▲
  browser ────▶│  taiga-dashboard (FastAPI)   │──┘ serves / regenerates
               └──────────────────────────────┘
```

| Component | Tech | Responsibility |
|---|---|---|
| `scripts/remind.sh` | Bash, `curl`, `jq` | Fetches open items, classifies them by due date, maps Taiga users to Discord IDs and sends DMs. Keeps a state file so nobody gets the same message twice in a day. |
| `scripts/export_tasks_html.sh` | Bash, `jq` | Generates a self-contained HTML report with KPIs, due-date badges, filters, column sorting and CSV export. No server needed to view it. |
| `dashboard/` | Python 3.12, FastAPI, httpx, Jinja2 | Serves the report (`/`), a per-person status matrix (`/resumen`), on-demand regeneration (`POST /regenerate`) and a health check (`/healthz`). |
| `docker-compose.yml` | Docker Compose | Runs both services with a persistent volume for the notification state. |

## Getting started

Requirements: Docker and Docker Compose.

```bash
git clone https://github.com/juan-pablo-marin/taiga-notifications.git
cd taiga-notifications
cp .env.example .env      # fill in Taiga credentials and the Discord bot token
docker compose up -d --build
```

- Dashboard: <http://localhost:8086/>
- Reminders run every day at 08:00 in the configured `TZ`.

Run the reminder once, by hand:

```bash
docker compose run --rm --no-deps taiga-discord-reminders /scripts/remind.sh
```

Run only one of the services:

```bash
docker compose up -d --build taiga-dashboard
docker compose up -d --build taiga-discord-reminders
```

## Configuration

All settings live in `.env` (see [`.env.example`](.env.example)):

| Variable | Description |
|---|---|
| `TAIGA_BASE_URL`, `TAIGA_PROJECT_ID`, `TAIGA_PROJECT_SLUG` | Taiga instance and project |
| `TAIGA_USERNAME` + `TAIGA_PASSWORD` or `TAIGA_AUTH_TOKEN` | Read-only credentials |
| `DISCORD_BOT_TOKEN` | Bot used to send direct messages |
| `DISCORD_USER_MAP_JSON` | `{"email": "discord_user_id"}` mapping |
| `DISCORD_LEAD_EMAILS` | Leads who get the daily team summary |
| `TAIGA_EMAIL_DOMAIN` | Fallback domain to match usernames without an email |
| `TAIGA_NOTIFY_ONLY_LEAD` / `TAIGA_NOTIFY_EXCLUDE_LEAD` | Send only the lead summary, or only the assignee DMs |
| `TZ` | Time zone used to decide what is "today" |

## Testing

The test suite runs on every push with GitHub Actions:

- **Shell tests** (`tests/*.sh`) stub the Taiga and Discord APIs and check the notification rules. They cover leads who also have tasks, already-notified users, the only-lead and exclude-lead modes, and making sure a failed export never overwrites the last good report.
- **Dashboard tests** (`tests/test_*.py`) check the FastAPI routes.
- **Docker build** of both images.

Run them locally:

```bash
for t in tests/test_*.sh; do bash "$t"; done          # needs bash + jq
pip install -r dashboard/requirements.txt
python -m unittest discover -s tests -p "test_*.py"
```

## Security notes

- The dashboard has **no authentication**. On a server, bind it to localhost (`127.0.0.1:8086:8086`) and put it behind a reverse proxy with auth.
- The tool only **reads** from Taiga. It never changes tasks.
- Secrets are read from `.env`, which is git-ignored.
