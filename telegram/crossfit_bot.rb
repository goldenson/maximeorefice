require 'telegram/bot'
require 'sqlite3'
require 'json'
require 'dotenv/load'

# Runs once a day in the scheduled `crossfit_job` (CI): asks whether you trained today,
# records the answer in DB_FILE, and writes ANSWER_FILE for scripts/publish_training_update.rb,
# which applies it to the latest database on the default branch.
#
# The bot listens until a deadline so a wrong tap can be fixed by tapping the other
# button (the last answer wins):
#   - at most MAX_WAIT after the question (the CI job itself times out after 1h);
#   - CORRECTION_WINDOW after the latest answer.
class CrossfitBot
  DB_FILE = '_data/database.sqlite'
  ANSWER_FILE = 'tmp/training_answer.json'
  MAX_WAIT = 45 * 60
  CORRECTION_WINDOW = 10 * 60
  POLL_TIMEOUT = 20

  def initialize
    @token = ENV.fetch('TELEGRAM_CROSSFIT_TOKEN')
    @chat_id = ENV.fetch('CROSSFIT_CHAT_ID')
  end

  def execute
    Telegram::Bot::Client.run(token, timeout: POLL_TIMEOUT) do |bot|
      prompt_message_id = send_daily_message(bot).message_id
      date_today = Time.now.strftime('%Y-%m-%d')
      hard_deadline = Time.now + MAX_WAIT
      deadline = hard_deadline
      reply_message_id = nil
      showup = nil

      while (remaining = deadline - Time.now).positive?
        bot.options[:timeout] = [POLL_TIMEOUT, remaining.ceil].min
        bot.fetch_updates do |message|
          next unless message.is_a?(Telegram::Bot::Types::CallbackQuery)
          next unless message.message&.message_id == prompt_message_id

          showup = message.data == 'yes' ? 1 : 0
          save_training(date_today, showup)
          deadline = [Time.now + CORRECTION_WINDOW, hard_deadline].min

          safely { mark_selected_answer(bot, message) }
          safely { bot.api.answer_callback_query(callback_query_id: message.id, text: 'Merci pour votre réponse !') }
          reply_message_id = send_or_update_reply(bot, reply_message_id, showup)
        end
      end

      if showup.nil?
        puts 'No answer before the deadline, nothing recorded.'
      else
        write_answer(date_today, showup)
        puts "Recorded #{date_today}: showup=#{showup}"
      end
    end
  end

  private

  attr_reader :token, :chat_id

  def safely
    yield
  rescue Telegram::Bot::Exceptions::ResponseError => e
    puts "Telegram error: #{e.message}"
  end

  def save_training(date, showup)
    db = SQLite3::Database.new(DB_FILE)
    db.execute(
      "INSERT INTO trainings (date, showup) VALUES (?, ?) ON CONFLICT(date) DO UPDATE SET showup = excluded.showup",
      [date, showup]
    )
  ensure
    db&.close
  end

  def write_answer(date, showup)
    Dir.mkdir(File.dirname(ANSWER_FILE)) unless Dir.exist?(File.dirname(ANSWER_FILE))
    File.write(ANSWER_FILE, JSON.generate(date: date, showup: showup))
  end

  def monthly_training_count
    db = SQLite3::Database.new(DB_FILE)
    month_prefix = Time.now.strftime('%Y-%m')
    db.execute("SELECT COUNT(*) FROM trainings WHERE showup = 1 AND date LIKE ?", ["#{month_prefix}%"]).first.first
  ensure
    db&.close
  end

  # One reply per day: sent on the first answer, edited if the answer changes.
  def send_or_update_reply(bot, reply_message_id, showup)
    count = monthly_training_count
    text = if showup == 1
             "Bravo champion ! Tu t'es entraîné #{count} fois ce mois-ci 💪"
           else
             "Dommage, la fiotte ! Tu t'es entraîné #{count} fois ce mois-ci."
           end

    if reply_message_id
      safely { bot.api.edit_message_text(chat_id: chat_id, message_id: reply_message_id, text: text) }
      reply_message_id
    else
      bot.api.send_message(chat_id: chat_id, text: text).message_id
    end
  end

  def mark_selected_answer(bot, message)
    bot.api.edit_message_reply_markup(
      chat_id: message.message.chat.id,
      message_id: message.message.message_id,
      reply_markup: keyboard(message.data)
    )
  end

  def keyboard(selected = nil)
    Telegram::Bot::Types::InlineKeyboardMarkup.new(
      inline_keyboard: [
        [
          Telegram::Bot::Types::InlineKeyboardButton.new(text: selected == 'yes' ? '✅ Oui' : 'Oui', callback_data: 'yes'),
          Telegram::Bot::Types::InlineKeyboardButton.new(text: selected == 'no' ? '✅ Non' : 'Non', callback_data: 'no')
        ]
      ]
    )
  end

  def send_daily_message(bot)
    bot.api.send_message(chat_id: chat_id, text: "Est-ce que tu t'es entraîné aujourd’hui ?", reply_markup: keyboard)
  end
end
