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
  class TrainingStatsGenerator < Generator
    WEEKLY_GOAL = 3

    def generate(site)
      rows = site.data["trainings"] || []
      today = site.time.to_date

      counts = Hash.new(0)
      rows.each do |row|
        date = Date.parse(row["date"].to_s)
        next if date > today

        counts[monday(date)] += row["showup"].to_i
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
        "years" => years.to_h
      }
    end

    private

    def monday(date)
      date - (date.cwday - 1)
    end
  end
end
