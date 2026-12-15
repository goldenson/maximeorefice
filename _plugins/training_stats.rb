require "date"

module Jekyll
  # Weekly training streaks, computed from site.data.trainings (loaded by jekyll-sqlite,
  # which runs at :high priority, before this generator).
  #
  # A week (Monday–Sunday) counts when it has at least WEEKLY_GOAL trainings.
  # The current week only extends the streak once the goal is reached; until then it
  # neither counts nor breaks it.
  #
  # Exposes site.data["training_stats"]:
  #   "goal"           => WEEKLY_GOAL
  #   "current_streak" => consecutive qualifying weeks ending now
  #   "years"          => { "2026" => { "best_streak" => n }, ... }
  #     (a week belongs to the year of its Monday; streaks carry across New Year)
  #   "last_year"      => { "year" => "2025", "to_date" => trainings from Jan 1 to the
  #                         same day last year, "diff" => this year's count minus that }
  class TrainingStatsGenerator < Generator
    WEEKLY_GOAL = 3

    def generate(site)
      rows = site.data["trainings"] || []
      today = site.time.to_date

      counts = Hash.new(0)
      this_year = 0
      last_year = 0
      same_day_last_year = today.prev_year
      rows.each do |row|
        date = Date.parse(row["date"].to_s)
        next if date > today

        showup = row["showup"].to_i
        counts[monday(date)] += showup
        this_year += showup if date.year == today.year
        last_year += showup if date.year == same_day_last_year.year && date <= same_day_last_year
      end
      return if counts.empty?

      current_monday = monday(today)
      years = Hash.new { |h, k| h[k] = { "best_streak" => 0 } }
      run = 0

      (counts.keys.min..current_monday).step(7).each do |week|
        if counts[week] >= WEEKLY_GOAL
          run += 1
        elsif week != current_monday
          run = 0
        end
        year = years[week.year.to_s]
        year["best_streak"] = run if run > year["best_streak"]
      end

      site.data["training_stats"] = {
        "goal" => WEEKLY_GOAL,
        "current_streak" => run,
        "years" => years.to_h,
        "last_year" => {
          "year" => same_day_last_year.year.to_s,
          "to_date" => last_year,
          "diff" => this_year - last_year
        }
      }
    end

    private

    def monday(date)
      date - (date.cwday - 1)
    end
  end
end
