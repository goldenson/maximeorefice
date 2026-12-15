# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Overview

Personal website at https://maximeorefice.com, built with **Jekyll** (Ruby 4.0.5, see `.ruby-version`; CI uses the matching `ruby:4.0.5` image) and deployed as a static site. The repo also contains standalone Ruby scripts that run as scheduled GitLab CI jobs (Telegram bots), unrelated to the website's HTTP serving.

## Commands

```bash
bundle install                       # install gems
bundle exec jekyll serve             # local dev server with live reload (http://localhost:4000)
bundle exec jekyll build             # generate static site into _site/
bundle exec rake generate_cover_name # rename assets/images/covers/1.jpg to match the first book in _data/books.yml
bundle exec rake thumbs              # resized WebP copies in assets/images/thumbs/ (needs ImageMagick; commit them)

ruby scripts/db_setup.rb             # (re)create the trainings table in _data/database.sqlite
bundle exec ruby scripts/daily_birthday.rb  # run the birthday Telegram bot locally (needs env vars)
```

There is no test suite.

## Architecture

### Jekyll site
- **Content** lives in `_posts/` (blog posts, `YYYY-MM-DD-slug.md` with `layout: post` front matter), and top-level `*.markdown` pages (`index`, `present`, `books`, `post`, `voyages`). Permalinks use the `pretty` style.
- **Layouts** in `_layouts/` (`default`, `home`, `page`, `post`, `book`), partials in `_includes/`, styles in `_sass/`. The `book` layout renders `_data/books.yml`: newest first, each with `started_at`, `finished_at` (empty = still reading; set it to the finish date when a book is done — there is no `finished` flag), `grade` (1–5) and `comment`. The /livres/ stats count books by `finished_at` year.
- **Images**: photos and covers are served as WebP thumbs from `assets/images/thumbs/{240,480,800,1600}/` via the `thumb` filter and a post hook (`_plugins/thumbs.rb`); a missing thumb falls back to the original, so run `rake thumbs` after adding images (`generate_cover_name` does it for covers).
- **Plugins** (see `_config.yml`): sitemap, seo-tag, relative-links, target-blank, last-modified-at, and **`jekyll_sqlite`**.

### SQLite-backed data (the non-obvious part)
The CrossFit training heatmap is driven by a SQLite database, not a YAML file:
- `_data/database.sqlite` holds a `trainings` table (`date`, `showup`). Schema is defined in `scripts/db_setup.rb`.
- The `jekyll_sqlite` plugin runs the query in `_config.yml`'s `sqlite:` block at build time and exposes the rows as `site.data.trainings`.
- `_includes/crossfit-graph.html` reads `site.data.trainings` to render the year-by-year heatmap.
- Rows are written by `telegram/crossfit_bot.rb`, which directly INSERTs/UPDATEs into the same `.sqlite` file based on a daily Telegram yes/no prompt. So the DB is the shared source of truth between the bot and the site build — committing an updated `database.sqlite` is what publishes new training data.

### Telegram bots (`telegram/`, `scripts/`)
Standalone Ruby scripts, each a class configured entirely via `ENV` (loaded with `dotenv` locally, GitLab CI variables in CI):
- `birthday_bot.rb` — reads `_data/_birthdays.yml`, posts daily/monthly birthday messages (`TELEGRAM_TOKEN`, `GROUP_ID`).
- `crossfit_bot.rb` — interactive bot writing to `database.sqlite`. It asks at 14:00 (after the lunch session) and listens until 3 min after the last tap (45 min max), so a wrong tap can be fixed by tapping the other button; it then writes the answer to `tmp/training_answer.json`.
- `scripts/*.rb` are thin entrypoints wrapping the bot classes, plus `scripts/publish_training_update.rb`, which applies that answer to the *latest* `database.sqlite` on the default branch (fetched via the GitLab API, `GITLAB_PUSH_TOKEN`) and commits it with `last_commit_id`, retrying on conflict, so changes pushed while the bot was waiting are kept. Commit message: `update trainings`.

## CI (`.gitlab-ci.yml`)
- **On every push to the default branch (`master`)**: `build_site` runs `jekyll build`, then `deploy` runs `kamal deploy`. Pushing to `master` *is* deploying — there is no manual deploy step.
- **Scheduled pipelines** never build or deploy. They run one task, selected by the `SCHEDULE_TASK` variable:
  - `birthday_job` (default schedule) — `scripts/daily_birthday.rb`.
  - `crossfit_job` (`SCHEDULE_TASK=crossfit`) — runs the CrossFit bot, then `publish_training_update.rb`. Its `update trainings` commit is a normal push, so it triggers a build + deploy.
- Because the bot pushes to `master` on its own, `origin/master` often has `update trainings` commits you don't have locally: fetch/rebase before pushing.

## Deployment
Normally automatic via CI on push to `master` (see above). What that pipeline does:
- `bundle exec jekyll build` produces `_site/`.
- The `Dockerfile` copies `_site/` into an `nginx` image.
- **Kamal** (`config/deploy.yml`) deploys that image (`goldenson/maximeorefice`, pushed to the GitLab registry) to the production server with Let's Encrypt SSL. Secrets come from `.env` / `.kamal/secrets`.
