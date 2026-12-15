# frozen_string_literal: true

# One-time sign-in to Resawod, to get the refresh token scripts/sync_trainings.rb uses.
#
#   ruby scripts/resawod_login.rb
#
# Asks for the Resawod email and password (the password is never stored or shown),
# then writes RESAWOD_REFRESH_TOKEN to .env (gitignored) rather than printing it.
# Copy that value into the GitLab CI/CD variable RESAWOD_REFRESH_TOKEN (masked).

require 'io/console'
require_relative 'resawod'

ENV_FILE = File.expand_path('../.env', __dir__)

begin
  print 'Email Resawod : '
  email = $stdin.gets.to_s.strip
  print 'Mot de passe : '
  password = $stdin.noecho(&:gets).to_s.chomp
  puts

  token = Resawod.new.login(email, password)

  lines = File.exist?(ENV_FILE) ? File.readlines(ENV_FILE, chomp: true) : []
  lines.reject! { |l| l.start_with?('RESAWOD_REFRESH_TOKEN=') }
  lines << "RESAWOD_REFRESH_TOKEN=#{token}"
  File.write(ENV_FILE, "#{lines.join("\n")}\n")
  File.chmod(0o600, ENV_FILE)

  puts "✅ Connecté. RESAWOD_REFRESH_TOKEN écrit dans .env (#{token.length} caractères)."
  puts '   Copie-le dans GitLab › Settings › CI/CD › Variables, en variable masquée.'
rescue Resawod::Error => e
  abort "❌ #{e.message}"
end
