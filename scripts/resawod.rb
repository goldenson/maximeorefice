# frozen_string_literal: true

require 'net/http'
require 'json'
require 'uri'
require 'time'
require 'date'

# Minimal client for the API behind box.resawod.com, adapted from crossfit-recap
# (app/models/resawod/client.rb): Resasocial signs in, Nubapp serves the bookings.
#
# Signs in with a refresh token (never a stored password): get one once with
# scripts/resawod_login.rb. Resawod has given the same refresh token back on
# refresh so far; `refresh_token` holds the latest one should it change.
class Resawod
  class Error < StandardError; end
  class Expired < Error; end

  SOCIAL_API = 'https://api.resasocial.com/'
  SPORT_API = 'https://sport.nubapp.com/api/v4/'
  APP_VERSION = '7.13.0'
  MAX_PAGES = 200

  # Bookings that aren't one's own training: kids classes are coached alongside
  # one's session, and the APERO is a drink (same rule as crossfit-recap).
  NOT_TRAINING = /teens|kids|ap[ée]ro/i

  attr_reader :refresh_token

  def initialize(refresh_token: nil)
    @refresh_token = refresh_token
  end

  # Email + password sign-in, only for scripts/resawod_login.rb. Returns the refresh token.
  def login(email, password)
    response = request(:post, "#{SOCIAL_API}user/login", json: { username: email, password: password })
    raise Error, 'Email ou mot de passe incorrect' if %w[400 401 403 404].include?(response.code)

    data = parse(response)
    @social_token = data.fetch('jwt_token') { raise Error, 'Email ou mot de passe incorrect' }
    @refresh_token = data.fetch('refresh_token')
  end

  # Dates (YYYY-MM-DD, box time) of the past, not cancelled training bookings,
  # across all the member's boxes, back to `since` (a Date).
  def training_dates(since:)
    sport_sessions.flat_map { |session| past_bookings(session, since: since) }
                  .select { |b| b['type'] == 'activity' && !b['cancelled'] }
                  .reject { |b| booking_name(b).match?(NOT_TRAINING) }
                  .filter_map { |b| local_date(b['start_timestamp']) }
                  .select { |date| date >= since.iso8601 }
                  .uniq.sort
  end

  private

  def booking_name(booking)
    (booking['name'] || booking['activity_name']).to_s
  end

  def social_token
    @social_token ||= refresh
  end

  def refresh
    raise Expired, 'RESAWOD_REFRESH_TOKEN manquant' if @refresh_token.to_s.empty?

    response = request(:post, "#{SOCIAL_API}token/refresh", json: { refresh_token: @refresh_token })
    raise Expired, 'Resawod a refusé le refresh token' if %w[400 401 403 404].include?(response.code)

    data = parse(response)
    @refresh_token = data['refresh_token'] unless data['refresh_token'].to_s.empty?
    data.fetch('token') { raise Expired, 'Resawod a refusé le refresh token' }
  end

  # [[account, sport_token], ...]: one per box the member belongs to.
  def sport_sessions
    accounts = Array(parse(request(:get, "#{SOCIAL_API}secure/user/getSportAccountsByUser", token: social_token)))
               .map { |a| { id_user: a['resa_user_id'], id_application: a['resa_application_id'] } }

    accounts.map do |account|
      data = parse(request(:get, "#{SOCIAL_API}secure/user/getSportUserToken", token: social_token, params: account))
      [account, data.fetch('jwt_token') { raise Error, "Pas de jeton pour la box #{account[:id_application]}" }]
    end
  end

  # The API pages backwards in time: each call returns bookings before `timestamp`.
  def past_bookings(session, since:)
    account, sport_token = session
    bookings = {}
    before = Time.now

    MAX_PAGES.times do
      form = account.merge(app_version: APP_VERSION, timestamp: before.strftime('%Y-%m-%d %H:%M:%S'))
      response = request(:post, "#{SPORT_API}bookings/getAllTypePastBookings.php", token: sport_token, nubapp: true, form: form)
      page = Array(parse(response).dig('data', 'bookings'))
      new_ones = page.reject { |b| bookings.key?(b['id']) }
      break if new_ones.empty?

      new_ones.each { |b| bookings[b['id']] = b }
      oldest = new_ones.filter_map { |b| parse_time(b['start_timestamp']) }.min
      break if oldest.nil? || oldest >= before || oldest.to_date < since

      before = oldest
    end

    bookings.values
  end

  # Box local date: a "YYYY-MM-DD HH:MM:SS" string is already local, an epoch is
  # converted in the process time zone (the scripts set TZ=Europe/Zurich).
  def local_date(value)
    case value
    when Integer, /\A\d+\z/ then Time.at(value.to_i).strftime('%F')
    when /\A(\d{4}-\d{2}-\d{2})/ then Regexp.last_match(1)
    end
  end

  def parse_time(value)
    case value
    when Integer, /\A\d+\z/ then Time.at(value.to_i)
    when String then Time.parse(value)
    end
  rescue ArgumentError
    nil
  end

  def request(method, url, token: nil, params: nil, json: nil, form: nil, nubapp: false)
    uri = URI(url)
    uri.query = URI.encode_www_form(params) if params

    req = (method == :post ? Net::HTTP::Post : Net::HTTP::Get).new(uri)
    req['Accept'] = 'application/json'
    req['Authorization'] = "Bearer #{token}" if token
    req['Nubapp-Origin'] = 'user_apps' if nubapp
    if json
      req['Content-Type'] = 'application/json'
      req.body = json.to_json
    elsif form
      req.set_form_data(form)
    end

    Net::HTTP.start(uri.host, uri.port, use_ssl: true, open_timeout: 10, read_timeout: 30) { |http| http.request(req) }
  rescue SocketError, Timeout::Error, Errno::ECONNREFUSED, OpenSSL::SSL::SSLError => e
    raise Error, "Resawod injoignable (#{e.class})"
  end

  def parse(response)
    raise Error, "Réponse inattendue de Resawod (HTTP #{response.code})" unless response.is_a?(Net::HTTPSuccess)

    JSON.parse(response.body)
  rescue JSON::ParserError
    raise Error, 'Réponse illisible de Resawod'
  end
end
