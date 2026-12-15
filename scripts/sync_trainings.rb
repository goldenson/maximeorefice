# frozen_string_literal: true

# Mirrors the last WINDOW_DAYS of CrossFit trainings from Resawod into the
# `trainings` table of _data/database.sqlite: a day with a (not cancelled) class
# booking is showup=1, any other past day is showup=0. Older history is left
# alone. Also makes sure every day of the current year has a row, so the heatmap
# shows the whole year.
#
#   ruby scripts/sync_trainings.rb            # CI: commit the latest database on the branch via the GitLab API
#   ruby scripts/sync_trainings.rb --local    # write the local _data/database.sqlite
#   ruby scripts/sync_trainings.rb --dry-run  # only print what would change in the local database
#
# Needs RESAWOD_REFRESH_TOKEN (see scripts/resawod_login.rb); in CI also
# GITLAB_PUSH_TOKEN and the predefined CI_* variables.

ENV['TZ'] = 'Europe/Zurich' # the box's days, whatever the runner's zone

require 'net/http'
require 'json'
require 'base64'
require 'uri'
require 'date'
require 'sqlite3'
require 'tempfile'
require_relative 'resawod'

begin
  require 'dotenv'
  Dotenv.load(File.expand_path('../.env', __dir__))
rescue LoadError
  nil # dotenv is a development gem; CI passes real variables
end

DB_FILE = '_data/database.sqlite'
WINDOW_DAYS = 30
ATTEMPTS = 3

# Applies the Resawod dates to an open database. Returns the changes, as
# ["2026-12-15", old_showup_or_nil, new_showup] for the synced window.
def apply(db, training_dates, since:, today:)
  wanted = training_dates.to_h { |d| [d, 1] }
  changes = []

  (since..today).each do |day|
    date = day.iso8601
    showup = wanted.fetch(date, 0)
    before = db.get_first_value('SELECT showup FROM trainings WHERE date = ?', [date])
    next if before == showup

    db.execute(
      'INSERT INTO trainings (date, showup) VALUES (?, ?) ON CONFLICT(date) DO UPDATE SET showup = excluded.showup',
      [date, showup]
    )
    changes << [date, before, showup]
  end

  # The rest of the year: empty days, for the heatmap grid.
  (today + 1..Date.new(today.year, 12, 31)).each do |day|
    db.execute('INSERT OR IGNORE INTO trainings (date, showup) VALUES (?, 0)', [day.iso8601])
  end

  changes
end

def describe(changes)
  return 'aucun changement' if changes.empty?

  changes.map { |date, before, after| "#{date}: #{before.nil? ? '∅' : before} → #{after}" }.join(', ')
end

# --- GitLab (CI) -------------------------------------------------------------

def gitlab(request)
  request['PRIVATE-TOKEN'] = ENV.fetch('GITLAB_PUSH_TOKEN')
  uri = request.uri
  Net::HTTP.start(uri.hostname, uri.port, use_ssl: uri.scheme == 'https') { |http| http.request(request) }
end

def project_url(path)
  URI("#{ENV.fetch('CI_API_V4_URL')}/projects/#{ENV.fetch('CI_PROJECT_ID')}/#{path}")
end

def branch = ENV.fetch('CI_COMMIT_REF_NAME')

def fetch_database
  path = URI.encode_www_form_component(DB_FILE)
  response = gitlab(Net::HTTP::Get.new(project_url("repository/files/#{path}?ref=#{URI.encode_www_form_component(branch)}")))
  raise "Could not fetch #{DB_FILE}: #{response.code} #{response.body}" unless response.is_a?(Net::HTTPSuccess)

  file = JSON.parse(response.body)
  [Base64.decode64(file.fetch('content')), file.fetch('last_commit_id')]
end

def commit(content, last_commit_id, message)
  request = Net::HTTP::Post.new(project_url('repository/commits'))
  request['Content-Type'] = 'application/json'
  request.body = {
    branch: branch,
    commit_message: message,
    actions: [{ action: 'update', file_path: DB_FILE, content: Base64.strict_encode64(content),
                encoding: 'base64', last_commit_id: last_commit_id }]
  }.to_json
  gitlab(request)
end

# The job's checkout can be stale: apply to the branch's latest database and commit
# with last_commit_id, starting over if it changed in between (HTTP 400).
def publish(training_dates, since:, today:)
  ATTEMPTS.times do |attempt|
    content, last_commit_id = fetch_database
    changes, updated = Tempfile.create(['trainings', '.sqlite'], binmode: true) do |tmp|
      tmp.write(content)
      tmp.flush
      db = SQLite3::Database.new(tmp.path)
      before = db.get_first_value('SELECT count(*) FROM trainings')
      changes = apply(db, training_dates, since: since, today: today)
      grew = db.get_first_value('SELECT count(*) FROM trainings') != before
      db.close
      [changes, changes.any? || grew ? File.binread(tmp.path) : nil]
    end

    if updated.nil?
      puts "Déjà à jour sur #{branch}, rien à publier."
      return
    end

    response = commit(updated, last_commit_id, 'update trainings')
    if response.is_a?(Net::HTTPSuccess)
      puts "Publié : #{describe(changes)}"
      return
    end
    raise "Commit refused: #{response.code} #{response.body}" unless response.code == '400'

    puts "#{DB_FILE} a changé sur #{branch} (essai #{attempt + 1}/#{ATTEMPTS}), on recommence."
  end

  abort 'Abandon après plusieurs conflits.'
end

# Resawod has always given the same refresh token back; should it ever hand out a
# new one, keep it so the next run still signs in.
def keep_refresh_token(token)
  return if token.nil? || token == ENV['RESAWOD_REFRESH_TOKEN']

  if ENV['CI']
    request = Net::HTTP::Put.new(project_url('variables/RESAWOD_REFRESH_TOKEN'))
    request.set_form_data(value: token)
    response = gitlab(request)
    if response.is_a?(Net::HTTPSuccess)
      puts 'Resawod a renouvelé le refresh token : variable CI mise à jour.'
    else
      warn "⚠️ Resawod a renouvelé le refresh token mais la variable CI n'a pas pu être mise à jour (HTTP #{response.code}). " \
           'Relance scripts/resawod_login.rb et mets à jour RESAWOD_REFRESH_TOKEN.'
    end
  else
    env_file = File.expand_path('../.env', __dir__)
    lines = File.exist?(env_file) ? File.readlines(env_file, chomp: true) : []
    lines.reject! { |l| l.start_with?('RESAWOD_REFRESH_TOKEN=') }
    File.write(env_file, "#{(lines << "RESAWOD_REFRESH_TOKEN=#{token}").join("\n")}\n")
    puts 'Resawod a renouvelé le refresh token : .env mis à jour.'
  end
end

# --- main --------------------------------------------------------------------

today = Date.today
since = today - (WINDOW_DAYS - 1)
mode = ARGV.first

begin
  client = Resawod.new(refresh_token: ENV['RESAWOD_REFRESH_TOKEN'])
  dates = client.training_dates(since: since)
  puts "Resawod : #{dates.size} entraînement(s) du #{since} au #{today}."
  keep_refresh_token(client.refresh_token)
rescue Resawod::Expired => e
  abort "❌ #{e.message}. Relance scripts/resawod_login.rb puis mets à jour la variable CI RESAWOD_REFRESH_TOKEN."
rescue Resawod::Error => e
  abort "❌ #{e.message}"
end

case mode
when '--local', '--dry-run'
  db = SQLite3::Database.new(DB_FILE)
  db.transaction
  changes = apply(db, dates, since: since, today: today)
  mode == '--dry-run' ? db.rollback : db.commit
  puts "#{mode == '--dry-run' ? 'Changements prévus' : 'Base locale mise à jour'} : #{describe(changes)}"
else
  publish(dates, since: since, today: today)
end
