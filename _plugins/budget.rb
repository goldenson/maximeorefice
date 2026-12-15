require "cgi"

module Jekyll
  # The "## 💰 Budget" table of a travel note, rendered as a summary: the total
  # as a big number, a proportional bar of where the money went, and the lines.
  # Notes keep writing a two-column markdown table (Type | Budget) ending with
  # a "Total" row. An amount without digits ("€", "$") is "not filled yet".
  module Budget
    HEADING = %r{<h2 id="[^"]*budget">.*?</h2>\s*}m
    TABLE = %r{<table>.*?</table>}m
    SHADES = 4 # .budget-shade-0..3 in _travel.scss

    def self.rewrite(html)
      html.sub(/(#{HEADING})(#{TABLE})/o) do
        heading, table = Regexp.last_match(1), Regexp.last_match(2)
        summary = render(table)
        summary ? heading + summary : heading + table
      end
    end

    def self.render(table)
      rows = table[%r{<tbody>.*?</tbody>}m].to_s.scan(%r{<tr>(.*?)</tr>}m)
        .map { |(tr)| Itinerary.cells(tr).map { |c| Itinerary.strip(c) } }
        .select { |r| r.size >= 2 }
      return if rows.empty?

      total_row = rows.find { |r| r[0].casecmp?("total") }
      items = (rows - [total_row]).map { |label, amount| { label: label, amount: amount, value: number(amount) } }
      known = items.select { |i| i[:value] }
      sum = known.sum { |i| i[:value] }
      currency = (total_row&.dig(1).to_s + items.map { |i| i[:amount] }.join)[/[€$£]/] || "€"

      total_text, total_label =
        if total_row && number(total_row[1])
          [total_row[1], "budget total"]
        elsif known.any?
          [format(sum, currency), "dépensés (budget incomplet)"]
        end
      return unless total_text

      <<~HTML
        <div class="budget">
          <p class="budget-total"><span class="budget-total-number">#{CGI.escapeHTML(total_text)}</span><span class="budget-total-label">#{total_label}</span></p>
          #{bar(known, sum)}
          #{list(items)}
        </div>
      HTML
    end

    def self.bar(known, sum)
      return "" if known.size < 2 || sum.zero?

      segments = known.each_with_index.map do |item, i|
        pct = (item[:value] * 100.0 / sum).round(2)
        next if pct.zero?

        %(<span class="budget-bar-segment budget-shade-#{i % SHADES}" style="width: #{pct}%" title="#{CGI.escapeHTML(item[:label])} · #{pct.round}%"></span>)
      end.compact.join
      %(<div class="budget-bar" aria-hidden="true">#{segments}</div>)
    end

    def self.list(items)
      return "" if items.empty?

      shade = -1
      lis = items.map do |item|
        dot = item[:value] ? %(<span class="budget-dot budget-shade-#{(shade += 1) % SHADES}"></span>) : %(<span class="budget-dot budget-dot-empty"></span>)
        amount = item[:value] ? CGI.escapeHTML(item[:amount]) : %(<span class="budget-missing" title="Pas encore renseigné">—</span>)
        %(<li>#{dot}<span class="budget-label">#{CGI.escapeHTML(item[:label])}</span><span class="budget-amount">#{amount}</span></li>)
      end.join
      %(<ul class="budget-list">#{lis}</ul>)
    end

    # "2 841€", "~$5344", " 7 146€ " -> 2841.0 ; "€", "~€" -> nil
    def self.number(text)
      digits = text.to_s.gsub(/[^\d.,]/, "").tr(",", ".")
      digits.empty? ? nil : digits.to_f
    end

    def self.format(value, currency)
      grouped = value.round.to_s.reverse.scan(/\d{1,3}/).join(" ").reverse
      currency == "$" ? "~$#{grouped}" : "~#{grouped}#{currency}"
    end
  end
end

Jekyll::Hooks.register :posts, :post_convert do |post|
  post.content = Jekyll::Budget.rewrite(post.content) if post.content.match?(/<h2 id="[^"]*budget">/)
end
