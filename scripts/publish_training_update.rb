# frozen_string_literal: true

# Publishes the CrossFit bot's answer (telegram/crossfit_bot.rb writes ANSWER_FILE).
#
# The job's own checkout of the database can be up to an hour old by now, so instead of
# uploading it, this fetches the latest database from the branch, applies the answer to
# it, and commits with `last_commit_id`: GitLab refuses the commit if the file changed in
# between, in which case it starts over.

require 'net/http'
require 'json'
require 'base64'
require 'uri'
require 'sqlite3'
require 'tempfile'

DB_FILE = '_data/database.sqlite'
ANSWER_FILE = 'tmp/training_answer.json'
ATTEMPTS = 3

unless File.exist?(ANSWER_FILE)
  puts 'No training answer recorded, nothing to publish.'
  exit
end

answer = JSON.parse(File.read(ANSWER_FILE))
date = answer.fetch('date')
showup = Integer(answer.fetch('showup'))

API = ENV.fetch('CI_API_V4_URL')
PROJECT = ENV.fetch('CI_PROJECT_ID')
BRANCH = ENV.fetch('CI_COMMIT_REF_NAME')
TOKEN = ENV.fetch('GITLAB_PUSH_TOKEN')

def api(request)
  uri = request.uri
  request['PRIVATE-TOKEN'] = TOKEN
  Net::HTTP.start(uri.hostname, uri.port, use_ssl: uri.scheme == 'https') { |http| http.request(request) }
end

def fetch_database
  path = URI.encode_www_form_component(DB_FILE)
  uri = URI("#{API}/projects/#{PROJECT}/repository/files/#{path}?ref=#{URI.encode_www_form_component(BRANCH)}")
  response = api(Net::HTTP::Get.new(uri))
  raise "Could not fetch #{DB_FILE}: #{response.code} #{response.body}" unless response.is_a?(Net::HTTPSuccess)

  file = JSON.parse(response.body)
  [Base64.decode64(file.fetch('content')), file.fetch('last_commit_id')]
end

def apply_answer(content, date, showup)
  Tempfile.create(['trainings', '.sqlite'], binmode: true) do |tmp|
    tmp.write(content)
    tmp.flush
    db = SQLite3::Database.new(tmp.path)
    before = db.get_first_value('SELECT showup FROM trainings WHERE date = ?', [date])
    db.execute(
      'INSERT INTO trainings (date, showup) VALUES (?, ?) ON CONFLICT(date) DO UPDATE SET showup = excluded.showup',
      [date, showup]
    )
    db.close
    return nil if before == showup

    File.binread(tmp.path)
  end
end

def commit(content, last_commit_id)
  uri = URI("#{API}/projects/#{PROJECT}/repository/commits")
  request = Net::HTTP::Post.new(uri)
  request['Content-Type'] = 'application/json'
  request.body = {
    branch: BRANCH,
    commit_message: 'update trainings',
    actions: [
      {
        action: 'update',
        file_path: DB_FILE,
        content: Base64.strict_encode64(content),
        encoding: 'base64',
        last_commit_id: last_commit_id
      }
    ]
  }.to_json
  api(request)
end

ATTEMPTS.times do |attempt|
  content, last_commit_id = fetch_database
  updated = apply_answer(content, date, showup)
  if updated.nil?
    puts "#{date} is already showup=#{showup} on #{BRANCH}, nothing to publish."
    exit
  end

  response = commit(updated, last_commit_id)
  if response.is_a?(Net::HTTPSuccess)
    puts "Published #{date}: showup=#{showup} via GitLab API."
    exit
  end

  # 400 = the database changed on the branch since we fetched it: start over.
  raise "Failed to publish training update: #{response.code} #{response.body}" unless response.code == '400'

  puts "#{DB_FILE} changed on #{BRANCH} (attempt #{attempt + 1}/#{ATTEMPTS}): #{response.body}"
end

abort 'Gave up publishing the training update after repeated conflicts.'
