# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Overview

Personal website at https://maximeorefice.com, built with **Jekyll** (Ruby 4.0.5, see `.ruby-version`; CI uses the matching `ruby:4.0.5` image) and deployed as a static site. The repo also contains standalone Ruby scripts that run as scheduled GitLab CI jobs (a Telegram birthday bot and the Resawod training sync), unrelated to the website's HTTP serving.

## Commands

```bash
bundle install                       # install gems
bundle exec jekyll serve             # local dev server with live reload (http://localhost:4000)
bundle exec jekyll build             # generate static site into _site/
bundle exec rake generate_cover_name # rename assets/images/covers/1.jpg to match the first book in _data/books.yml
bundle exec rake thumbs              # resized WebP copies in assets/images/thumbs/ (needs ImageMagick; commit them)

ruby scripts/db_setup.rb             # (re)create the trainings table in _data/database.sqlite
bundle exec ruby scripts/daily_birthday.rb  # run the birthday Telegram bot locally (needs env vars)
ruby scripts/resawod_login.rb        # one-time Resawod sign-in: writes RESAWOD_REFRESH_TOKEN to .env
bundle exec ruby scripts/sync_trainings.rb --dry-run  # what the Resawod sync would change (--local writes it)
```

There is no test suite.

## Architecture

### Jekyll site
- **Content** lives in `_posts/` (blog posts, `YYYY-MM-DD-slug.md` with `layout: post` front matter), and top-level `*.markdown` pages (`index`, `present`, `books`, `post`, `voyages`). Permalinks use the `pretty` style.
- **Layouts** in `_layouts/` (`default`, `home`, `page`, `post`, `book`), partials in `_includes/`, styles in `_sass/`. The `book` layout renders `_data/books.yml`: newest first, each with `started_at`, `finished_at` (empty = still reading; set it to the finish date when a book is done — there is no `finished` flag), `grade` (1–5) and `comment`. The /livres/ stats count books by `finished_at` year.
- **Note titles** are written with a leading emoji (`title: "🇮🇹 Roma"`); `_plugins/title_emoji.rb` splits it into `post.emoji` at build time, so headings, `<title>`, share previews and RSS get the plain title and only the note lists show the emoji. Keep writing titles that way: editing front matter to move it would bump every note's "Mis à jour le" date (from git).
- **Images**: photos and covers are served as WebP thumbs from `assets/images/thumbs/{240,480,800,1600}/` via the `thumb` filter and a post hook (`_plugins/thumbs.rb`); a missing thumb falls back to the original, so run `rake thumbs` after adding images (`generate_cover_name` does it for covers).
- **Plugins** (see `_config.yml`): sitemap, seo-tag, relative-links, target-blank, last-modified-at, and **`jekyll_sqlite`**.

### SQLite-backed data (the non-obvious part)
The CrossFit training heatmap is driven by a SQLite database, not a YAML file:
- `_data/database.sqlite` holds a `trainings` table (`date`, `showup`). Schema is defined in `scripts/db_setup.rb`.
- The `jekyll_sqlite` plugin runs the query in `_config.yml`'s `sqlite:` block at build time and exposes the rows as `site.data.trainings`.
- `_includes/crossfit-graph.html` reads `site.data.trainings` to render the year-by-year heatmap.
- One row per day (`showup` 1 or 0), every day of each year. Rows are written by `scripts/sync_trainings.rb`, which mirrors the **last 30 days** of class bookings from Resawod (the box's booking app; client in `scripts/resawod.rb`, adapted from the crossfit-recap app): a day with a non-cancelled booking is 1, any other past day 0; kids classes and the APERO don't count. Older history is never touched, so days entered by hand stay. It also adds the rest of the current year's days. Committing an updated `database.sqlite` is what publishes new training data.

### Scheduled scripts (`telegram/`, `scripts/`)
Standalone Ruby scripts configured entirely via `ENV` (loaded with `dotenv` locally, GitLab CI variables in CI):
- `telegram/birthday_bot.rb` (entrypoint `scripts/daily_birthday.rb`) — reads `_data/_birthdays.yml`, posts daily/monthly birthday messages (`TELEGRAM_TOKEN`, `GROUP_ID`).
- `scripts/sync_trainings.rb` — the CrossFit training sync (replaced the old Telegram yes/no bot). Signs in to Resawod with `RESAWOD_REFRESH_TOKEN` (never a password; get one with `scripts/resawod_login.rb`, which writes it to `.env`). In CI it applies the changes to the *latest* `database.sqlite` on the default branch (fetched via the GitLab API, `GITLAB_PUSH_TOKEN`) and commits it with `last_commit_id`, retrying on conflict. Commit message: `update trainings`. If Resawod ever hands out a new refresh token, it tries to update the CI variable; a refused token fails the job with a message saying to sign in again.

## CI (`.gitlab-ci.yml`)
- **On every push to the default branch (`master`)**: `build_site` runs `jekyll build`, then `deploy` runs `kamal deploy`. Pushing to `master` *is* deploying — there is no manual deploy step.
- **Scheduled pipelines** never build or deploy. They run one task, selected by the `SCHEDULE_TASK` variable:
  - `birthday_job` (default schedule) — `scripts/daily_birthday.rb`.
  - `crossfit_job` (`SCHEDULE_TASK=crossfit`) — runs `scripts/sync_trainings.rb` (schedule it after the usual class time: Resawod only returns classes that have started). Its `update trainings` commit is a normal push, so it triggers a build + deploy.
- Because the sync pushes to `master` on its own, `origin/master` often has `update trainings` commits you don't have locally: fetch/rebase before pushing.

## Deployment
Normally automatic via CI on push to `master` (see above). What that pipeline does:
- `bundle exec jekyll build` produces `_site/`.
- The `Dockerfile` copies `_site/` into an `nginx` image.
- **Kamal** (`config/deploy.yml`) deploys that image (`goldenson/maximeorefice`, pushed to the GitLab registry) to the production server with Let's Encrypt SSL. Secrets come from `.env` / `.kamal/secrets`.
